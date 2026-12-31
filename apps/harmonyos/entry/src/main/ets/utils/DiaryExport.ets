import { DiaryFormat } from '../model/DiaryFormat'
import { Zip, ZipDeflate, ZipPassThrough, ZipInputFile, FlateError } from 'fflate'
import { common } from '@kit.AbilityKit'
import { ArchiveOutput, archiveName, saveArchive } from './ArchiveOutput'
import { picker } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { photoBlocks } from '../common/DiaryPhotos'
import { DiaryManifest } from './ArchiveZip'
import { StoredDay } from './DiaryMerge'
import { DiaryStore } from '../database/DiaryStore'
import { DIARY_SECTIONS, JOURNAL_INDEX, DailyWeather, Diary, dayKey } from '../model/Diary'

const HEAD = `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src 'self' file:; style-src 'unsafe-inline'">
<title>PDCA 日记</title><style>
body{max-width:46rem;margin:auto;padding:1rem;color:#193f37;background:#f3f6f0;font:16px/1.7 system-ui}
article{padding:1.4rem;background:var(--paper);border-radius:18px;margin:1rem 0;overflow-wrap:anywhere}
h2,h3,p{margin:.5rem 0}h3{color:#216b56;margin-top:1.4rem}p{white-space:pre-wrap;font-size:var(--size);font-weight:var(--weight);line-height:var(--spacing)}
small{color:#586d63}img{display:block;max-width:100%;max-height:80vh;margin:1rem auto;border-radius:10px}
@media print{body{background:white}article+article{break-before:page}h3{break-after:avoid}}
</style></head><body><h1>PDCA 日记</h1>`

export function escapeDiary(value: string): string {
  return value.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
}

export function weatherLine(entry: Diary, item: DailyWeather | null): string {
  if (!item) return entry.weather
  const place = item.location()
  return (place ? place + ' · ' : '') + item.localClock() + ' ' + item.zone() +
    ' · ' + (item.description() || entry.weather || '暂无天气') + ' ' + item.source
}

function imageType(data: Uint8Array): string {
  if (data[0] === 137) return 'png'
  if (data[0] === 71) return 'gif'
  if (data[0] === 82) return 'webp'
  if (data[0] === 66) return 'bmp'
  if (data[4] === 102 && data[5] === 116) return data[8] === 97 ? 'avif' : 'heic'
  return 'jpeg'
}

// 导入时有压缩比限制。超过 1 MiB 的文本改用 ZIP 存储模式，保证重复文本也能回读。
const COMPRESS_LIMIT = 1024 * 1024

class DiaryWriter {
  private output: ArchiveOutput
  private encoder: util.TextEncoder = new util.TextEncoder()
  private paths: Map<string, string[]> = new Map()
  private files: number = 0
  private bytes: number = 0
  missing: number = 0

  private archive: Zip
  private content?: ZipPassThrough
  private page: Uint8Array[] = []
  private pageSize: number = 0
  private pending: Uint8Array[] = []
  private finished: boolean = false

  constructor(output: ArchiveOutput) {
    this.output = output
    this.archive = new Zip((error: FlateError | null, chunk: Uint8Array, final: boolean) => {
      if (error) throw error
      this.pending.push(chunk)
      this.finished = final
    })
  }

  // 直接写用户选择的 ZIP，应用缓存中不创建明文 HTML 或图片。
  private async drain(): Promise<void> {
    for (const bytes of this.pending) {
      this.bytes += bytes.length
      if (this.bytes >= 0xFFFFFFFF) throw new Error('ZIP32 limit')
      await this.output.write(bytes)
    }
    this.pending = []
  }

  async write(text: string): Promise<void> {
    const bytes = this.encoder.encodeInto(text)
    this.pageSize += bytes.length
    if (this.pageSize <= COMPRESS_LIMIT) {
      this.page.push(bytes)
      return
    }
    if (!this.content) {
      this.content = new ZipPassThrough('index.html')
      this.add(this.content)
      for (const chunk of this.page) this.content.push(chunk)
      this.page = []
    }
    this.content.push(bytes)
    await this.drain()
  }

  async finish(): Promise<void> {
    if (this.content) {
      this.content.push(new Uint8Array(0), true)
    } else {
      const file = new ZipDeflate('index.html', { level: 1 })
      this.add(file)
      for (const chunk of this.page) file.push(chunk)
      file.push(new Uint8Array(0), true)
    }
    this.archive.end()
    await this.drain()
    if (!this.finished) throw new Error('Incomplete ZIP')
  }

  private add(file: ZipInputFile): void {
    if (++this.files >= 65535) throw new Error('ZIP32 limit')
    this.archive.add(file)
  }

  async metadata(path: string, json: string): Promise<void> {
    const bytes = this.encoder.encodeInto(json)
    if (bytes.length > 16 * 1024 * 1024) throw new Error('Oversized diary metadata')
    const file = bytes.length > COMPRESS_LIMIT ? new ZipPassThrough(path) : new ZipDeflate(path, { level: 1 })
    this.add(file)
    file.push(bytes, true)
    await this.drain()
  }

  async day(entry: Diary, observation: DailyWeather | null): Promise<void> {
    const paths: string[] = []
    const original = entry.photos
    for (let i = 0; i < original.length; i++) {
      const name = original[i]
      if (!/^[0-4]_/.test(name)) throw new Error('Invalid photo section')
      let image = new ZipPassThrough('')
      let first = true
      const count = await photoBlocks(name, async (bytes: Uint8Array) => {
        if (first) {
          const path = 'images/' + entry.day + '-' + name[0] + '-' + i + '.' + imageType(bytes)
          paths.push(path)
          image = new ZipPassThrough(path)
          this.add(image)
          first = false
        }
        image.push(bytes)
        await this.drain()
      })
      if (!count) {
        this.missing++
      } else {
        image.push(new Uint8Array(0), true)
        await this.drain()
      }
    }
    this.paths.set(entry.day, paths)
    entry.photos = paths
    const record: StoredDay = { entry: entry, observation: observation, missing: original.length - paths.length }
    await this.metadata('diary/' + entry.day + '.json', JSON.stringify(record))
  }

  async article(entry: Diary, weather: DailyWeather | null): Promise<void> {
    await this.write('<article><h2>' + escapeDiary(entry.day) + '</h2><small>' +
      escapeDiary(weatherLine(entry, weather)) + '</small>' +
      (entry.scored && entry.score === 0 ? '<p data-scored="1">' : '<p>') +
      '每日分数：' + (entry.scored || entry.score !== 0 ? entry.score + ' 分' : '未评分') + '</p>')
    const paths = this.paths.get(entry.day) || []
    const labels = (entry.favorite ? '★ 收藏  ' : '') + entry.mood + ' ' + entry.tags.join(' · ')
    if (labels.trim()) await this.write('<small>' + escapeDiary(labels) + '</small>')
    for (const index of [JOURNAL_INDEX, 0, 1, 2, 3]) {
      const inherited = index === 0 && !entry.manualPlan && entry.fields[0].length > 0
      const origin = entry.incoming?.length ? (entry.inherited ? '来自前一天的改进和延期事项' : '来自延期事项') :
        '来自前一天的改进'
      await this.write('<h3>' + DIARY_SECTIONS[index] + '</h3>' +
        (inherited ? '<small>' + origin + '</small>' : '') +
        '<p>' + (entry.fields[index] ? escapeDiary(entry.fields[index]).replace(/^—$/, '&#8212;') : '—') + '</p>')
      for (const path of paths) {
        if (path.startsWith('images/' + entry.day + '-' + index + '-')) {
          await this.write('<img loading="lazy" alt="日记图片" src="' + path + '">')
        }
      }
    }
    if (paths.length < entry.photos.length) await this.write('<small>部分原图不可用</small>')
    await this.write('</article>')
  }
}

export async function exportDiary(context: common.UIAbilityContext, store: DiaryStore,
  prefix: string, progress: (status: string) => void, format: DiaryFormat = new DiaryFormat()): Promise<string> {
  const days = await store.exportDays(prefix)
  if (days.length === 0) return '该范围没有日记'
  progress('选择保存位置')
  const options = new picker.DocumentSaveOptions()
  options.newFileNames = [archiveName('PDCA日记-' + (prefix || '整本-' + dayKey(new Date())), '.zip')]
  const uris = await new picker.DocumentViewPicker(context).save(options)
  if (!uris.length) return '已取消导出'
  let missing = 0
  await saveArchive(uris[0], false, async (output: ArchiveOutput) => {
    const writer = new DiaryWriter(output)
    const delayed = await store.exportTasks(days)
    const manifest = new DiaryManifest()
    manifest.days = days
    await writer.metadata('manifest.json', JSON.stringify(manifest))
    for (let i = 0; i < days.length; i++) {
      progress('导出 ' + (i + 1) + '/' + days.length)
      await writer.day(await store.read(days[i], delayed), await store.observation(days[i]))
    }
    const style = format.copy()
    const rule = ':root{--paper:' + style.paper + ';--size:' + style.size + 'px;--spacing:' +
      style.spacing + ';--weight:' + (style.bold ? '700' : '400') + '}'
    await writer.write(HEAD.replace('</style>', rule + '</style>') + '<small>' + escapeDiary(days[0]) + ' 至 ' + escapeDiary(days[days.length - 1]) +
      ' · ' + days.length + ' 天</small>')
    for (let i = 0; i < days.length; i++) {
      progress('生成阅读页 ' + (i + 1) + '/' + days.length)
      await writer.article(await store.read(days[i], delayed), await store.observation(days[i]))
    }
    await writer.write('</body></html>')
    await writer.finish()
    missing = writer.missing
    progress('正在校验 ZIP')
  })
  return '已导出 ' + days.length + ' 天日记' + (missing ? '，有 ' + missing + ' 张图片不可用' : '')
}
