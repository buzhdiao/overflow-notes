import { DecodeUTF8, FlateError, Unzip, UnzipFile, UnzipInflate } from 'fflate'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { Diary, DIARY_SECTIONS, JOURNAL_INDEX } from '../model/Diary'
import { DiaryMerge } from './DiaryMerge'
import { readExact } from './BackupStream'

function unescapeDiary(text: string): string {
  return text.replace(/&#8212;/g, '—').replace(/&gt;/g, '>').replace(/&lt;/g, '<').replace(/&amp;/g, '&')
}

async function importArticle(html: string, merge: DiaryMerge): Promise<void> {
  const header = /^<h2>(\d{4}-\d{2}-\d{2})<\/h2><small>([^<]*)<\/small>(?:<p>每日分数：(\d{1,3}) 分<\/p>)?/.exec(html)
  if (!header) throw new Error('Unknown diary HTML')
  const entry = new Diary(header[1])
  entry.weather = unescapeDiary(header[2])
  entry.score = header[3] ? Number(header[3]) : 0
  const sections = html.slice(header[0].length).split('<h3>')
  const count = sections.length - 1
  if ((count !== 4 && count !== DIARY_SECTIONS.length) || sections[0]) throw new Error('Invalid diary sections')
  // 新版随笔置顶，解析前还原为原有存储顺序，保持图片与栏目对应。
  if (count === DIARY_SECTIONS.length && sections[1].startsWith(DIARY_SECTIONS[JOURNAL_INDEX] + '</h3>')) {
    sections.push(sections.splice(1, 1)[0])
  }
  const pictures: string[] = []
  for (let i = 0; i < count; i++) {
    const section = sections[i + 1]
    const match = /^([^<]+)<\/h3>(<small>来自前一天的改进<\/small>)?<p>([^<]*)<\/p>/.exec(section)
    if (!match || match[1] !== DIARY_SECTIONS[i]) throw new Error('Invalid section')
    entry.fields[i] = match[3] === '—' ? '' : unescapeDiary(match[3])
    // 单日 ZIP 可能没有前一天的 A，保留导出时的计划快照。
    if (i === 0) entry.manualPlan = entry.fields[i].length > 0
    pictures.push(section.slice(match[0].length).replace(/<small>原图(不可用|为空)<\/small>/g, () => {
      merge.missing++
      return ''
    }))
  }
  await merge.begin(entry)
  const base64 = new util.Base64Helper()
  for (let i = 0; i < count; i++) {
    let rest = pictures[i]
    while (rest.length) {
      const image = /^<img [^>]*src="data:image\/[a-z0-9]+;base64,([A-Za-z0-9+/]+=*)">/.exec(rest)
      if (!image) throw new Error('Missing or invalid photo')
      let position = 0
      await merge.photo(i, entry.photos, async () => {
        if (position >= image[1].length) return new Uint8Array(0)
        const block = image[1].slice(position, position + 256 * 1024)
        position += block.length
        return base64.decodeSync(block)
      })
      rest = rest.slice(image[0].length)
    }
  }
  await merge.finish(entry, null)
}

// 只解析本应用的固定模板，不执行网页、不按 ZIP 内的路径写文件。
export async function importZip(fd: number, merge: DiaryMerge, progress: (message: string) => void): Promise<void> {
  const size = (await fileIo.stat(fd)).size
  let buffer = ''
  let found = false
  let complete = false
  let started = false
  let count = 0
  let expected = 0
  let expanded = 0
  const decode = new DecodeUTF8((text: string) => { buffer += text })
  const zip = new Unzip((file: UnzipFile) => {
    if (found || file.name !== 'index.html') throw new Error('Unsupported ZIP')
    found = true
    file.ondata = (error: FlateError | null, bytes: Uint8Array, final: boolean) => {
      if (error) throw error
      expanded += bytes.length
      if (expanded > size * 200 + 1048576 || buffer.length + bytes.length > 128 * 1024 * 1024) {
        throw new Error('Oversized diary ZIP')
      }
      decode.push(bytes, final)
      complete = final
    }
    file.start()
  })
  zip.register(UnzipInflate)
  let remaining = size
  let tail = new Uint8Array(0)
  while (remaining > 0) {
    const bytes = await readExact(fd, Math.min(32768, remaining))
    remaining -= bytes.length
    if (remaining < 22) {
      const end = new Uint8Array(tail.length + bytes.length)
      end.set(tail)
      end.set(bytes, tail.length)
      tail = end.slice(-22)
    }
    zip.push(bytes, remaining === 0)
    if (!started && buffer.includes('<article>')) {
      if (!buffer.startsWith('<!doctype html>') || !buffer.includes('<title>PDCA 日记</title>')) {
        throw new Error('Not a PDCA diary')
      }
      const total = / · (\d+) 天<\/small><article>/.exec(buffer)
      if (!total) throw new Error('Missing date count')
      expected = Number(total[1])
      buffer = buffer.slice(buffer.indexOf('<article>'))
      started = true
    }
    let end = buffer.indexOf('</article>')
    while (end >= 0) {
      if (!buffer.startsWith('<article>')) throw new Error('Invalid diary')
      await importArticle(buffer.slice(9, end), merge)
      progress('已读取 ' + (++count) + ' 天')
      buffer = buffer.slice(end + 10)
      end = buffer.indexOf('</article>')
    }
  }
  if (!count || count !== expected || !complete || buffer !== '</body></html>' || tail.length !== 22 ||
    new DataView(tail.buffer).getUint32(0, true) !== 0x06054b50) throw new Error('Incomplete diary ZIP')
}
