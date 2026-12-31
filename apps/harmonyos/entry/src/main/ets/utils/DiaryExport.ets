import { DiaryFormat } from '../model/DiaryFormat'
import { Zip, ZipDeflate, FlateError } from 'fflate'
import { common } from '@kit.AbilityKit'
import { fileIo, picker } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { photoBlocks } from '../common/DiaryPhotos'
import { clockText } from '../common/DiaryWeather'
import { DiaryStore } from '../database/DiaryStore'
import { DIARY_SECTIONS, JOURNAL_INDEX, DailyWeather, Diary, dayKey } from '../model/Diary'

const HEAD = `<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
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
  return (place ? place + ' · ' : '') + clockText(new Date(item.captured)) +
    ' · ' + (item.summary || entry.weather || '暂无天气') + ' ' + item.source
}

function imageType(data: Uint8Array): string {
  if (data[0] === 137) return 'png'
  if (data[0] === 71) return 'gif'
  if (data[0] === 82) return 'webp'
  if (data[0] === 66) return 'bmp'
  if (data[4] === 102 && data[5] === 116) return data[8] === 97 ? 'avif' : 'heic'
  return 'jpeg'
}

class DiaryWriter {
  private fd: number
  private encoder: util.TextEncoder = new util.TextEncoder()
  private base64: util.Base64Helper = new util.Base64Helper()
  missing: number = 0

  private archive: Zip
  private content: ZipDeflate = new ZipDeflate('index.html', { level: 1 })
  private pending: Uint8Array[] = []
  private finished: boolean = false

  constructor(fd: number) {
    this.fd = fd
    this.archive = new Zip((error: FlateError | null, chunk: Uint8Array, final: boolean) => {
      if (error) throw error
      this.pending.push(chunk)
      this.finished = final
    })
    this.archive.add(this.content)
  }

  // 直接写用户选择的 ZIP，应用缓存中不创建明文 HTML 或图片。
  private async drain(): Promise<void> {
    for (const bytes of this.pending) {
      let offset = 0
      while (offset < bytes.length) {
        const count = await fileIo.write(this.fd, bytes.buffer.slice(bytes.byteOffset + offset,
          bytes.byteOffset + bytes.byteLength))
        if (count <= 0) throw new Error('Incomplete diary export')
        offset += count
      }
    }
    this.pending = []
  }

  async write(text: string): Promise<void> {
    this.content.push(this.encoder.encodeInto(text))
    await this.drain()
  }

  async finish(): Promise<void> {
    this.content.push(new Uint8Array(0), true)
    this.archive.end()
    await this.drain()
    if (!this.finished) throw new Error('Incomplete ZIP')
  }

  async image(name: string): Promise<void> {
    let first = true
    const count = await photoBlocks(name, async (bytes: Uint8Array) => {
      if (first) {
        await this.write('<img loading="lazy" alt="日记图片" src="data:image/' + imageType(bytes) + ';base64,')
        first = false
      }
      await this.write(this.base64.encodeToStringSync(bytes))
    })
    if (count === 0) {
      this.missing++
      await this.write('<small>原图不可用</small>')
    } else {
      await this.write('">')
    }
  }

  async article(entry: Diary, weather: DailyWeather | null): Promise<void> {
    await this.write('<article><h2>' + escapeDiary(entry.day) + '</h2><small>' +
      escapeDiary(weatherLine(entry, weather)) + '</small><p>每日分数：' + entry.score + ' 分</p>')
    for (const index of [JOURNAL_INDEX, 0, 1, 2, 3]) {
      const inherited = index === 0 && !entry.manualPlan && entry.fields[0].length > 0
      await this.write('<h3>' + DIARY_SECTIONS[index] + '</h3>' +
        (inherited ? '<small>来自前一天的改进</small>' : '') +
        '<p>' + (entry.fields[index] ? escapeDiary(entry.fields[index]).replace(/^—$/, '&#8212;') : '—') + '</p>')
      for (const name of entry.photos) {
        if (name.startsWith(index + '_')) await this.image(name)
      }
    }
    await this.write('</article>')
  }
}

export async function exportDiary(context: common.UIAbilityContext, store: DiaryStore,
  prefix: string, progress: (status: string) => void, format: DiaryFormat = new DiaryFormat()): Promise<string> {
  const days = await store.exportDays(prefix)
  if (days.length === 0) return '该范围没有日记'
  progress('选择保存位置')
  const options = new picker.DocumentSaveOptions()
  options.newFileNames = ['PDCA日记-' + (prefix || '整本-' + dayKey(new Date())) + '.zip']
  const uris = await new picker.DocumentViewPicker(context).save(options)
  if (!uris.length) return '已取消导出'
  const target = await fileIo.open(uris[0], fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
  try {
    const writer = new DiaryWriter(target.fd)
    const style = format.copy()
    const rule = ':root{--paper:' + style.paper + ';--size:' + style.size + 'px;--spacing:' +
      style.spacing + ';--weight:' + (style.bold ? '700' : '400') + '}'
    await writer.write(HEAD.replace('</style>', rule + '</style>') + '<small>' + escapeDiary(days[0]) + ' 至 ' + escapeDiary(days[days.length - 1]) +
      ' · ' + days.length + ' 天</small>')
    for (let i = 0; i < days.length; i++) {
      progress('导出 ' + (i + 1) + '/' + days.length)
      await writer.article(await store.read(days[i]), await store.observation(days[i]))
    }
    await writer.write('</body></html>')
    await writer.finish()
    return '已导出 ' + days.length + ' 天日记' + (writer.missing ? '，有 ' + writer.missing + ' 张图片不可用' : '')
  } catch (error) {
    try { await fileIo.truncate(target.fd, 0) } catch (_) { console.warn('Could not clear incomplete export') }
    throw new Error(String(error))
  } finally {
    await fileIo.close(target)
  }
}
