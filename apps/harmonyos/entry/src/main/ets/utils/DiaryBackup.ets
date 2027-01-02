import { writeReviews, restoreReviews } from './ReviewBackup'
import { archiveName, ArchiveOutput, saveArchive } from './ArchiveOutput'
import { writePrivate, restorePrivate } from './PrivateBackup'
import { writeNotebooks, restoreNotebooks } from './NotebookBackup'
import { common } from '@kit.AbilityKit'
import { fileIo, picker } from '@kit.CoreFileKit'
import { photoBlocks } from '../common/DiaryPhotos'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { DiaryStore } from '../database/DiaryStore'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { dayKey } from '../model/Diary'
import { BackupStream } from './BackupStream'
import { checkRestoreRange, DiaryMerge, RestoreOptions, StoredDay } from './DiaryMerge'
import { importZip } from './DiaryZipImport'

export async function writeBackup(fd: number, store: DiaryStore, password: string,
  progress: (message: string) => void): Promise<void> {
  await writeArchive(new ArchiveOutput(fd), store, password, progress)
}

export async function writeArchive(output: ArchiveOutput, store: DiaryStore, password: string,
  progress: (message: string) => void): Promise<void> {
  const days = await store.exportDays('')
  const delayed = await store.exportTasks(days)
  const stream = await BackupStream.open(output.fd, password, true, output)
  try {
    await stream.writeText(String(days.length))
    for (let i = 0; i < days.length; i++) {
      progress('正在备份 ' + (i + 1) + '/' + days.length)
      const entry = await store.read(days[i], delayed)
      const record: StoredDay = { entry: entry, observation: await store.observation(days[i]) }
      await stream.writeText(JSON.stringify(record))
      for (const name of entry.photos) {
        const count = await photoBlocks(name, async (data: Uint8Array) => {
          const block = new Uint8Array(data.length + 1)
          block[0] = 1
          block.set(data, 1)
          await stream.write(block)
        })
        if (!count) throw new Error('Photo unavailable')
        await stream.write(new Uint8Array([0]))
      }
    }
    await writeReviews(stream)
    progress('正在备份笔记本')
    await writePrivate(stream)
    await writeNotebooks(stream)
    await stream.writeText('END')
  } finally {
    stream.close()
  }
}

async function readBackup(fd: number, merge: DiaryMerge, password: string,
  progress: (message: string) => void): Promise<void> {
  const stream = await BackupStream.open(fd, password, false)
  try {
    const total = await stream.readText()
    const days = Number(total)
    if (!/^\d+$/.test(total) || !Number.isSafeInteger(days)) throw new Error('Invalid record count')
    for (let i = 0; i < days; i++) {
      progress('正在校验 ' + (i + 1) + '/' + days)
      const record = JSON.parse(await stream.readText()) as StoredDay
      const entry = record.entry
      // 兼容仅有 PDCA 四栏的旧备份。
      if (Array.isArray(entry.fields) && entry.fields.length === 4) entry.fields.push('')
      await merge.begin(entry)
      const names = entry.photos
      if (!Array.isArray(names)) throw new Error('Invalid photo list')
      entry.photos = []
      for (const name of names) {
        if (typeof name !== 'string' || !/^[0-7]_/.test(name)) throw new Error('Invalid image section')
        await merge.photo(Number(name[0]), entry.photos, async () => {
          const part = await stream.read()
          if (part.length === 1 && part[0] === 0) return new Uint8Array(0)
          if (part[0] !== 1 || part.length < 2) throw new Error('Invalid image data')
          return part.slice(1)
        })
      }
      await merge.finish(entry, record.observation)
    }
    let marker = await stream.readText()
    if (marker === 'REVIEWS1') {
      const before = merge.options.reviews ? await merge.recordCount(false) : 0
      merge.reviewsRead = await restoreReviews(stream, merge.transaction(), merge.options.reviews)
      if (merge.options.reviews) merge.reviewsAdded = await merge.recordCount(false) - before
      marker = await stream.readText()
    }
    if (marker === 'PRIVATE1') {
      if (await restorePrivate(stream, merge)) merge.conflicts++
      marker = await stream.readText()
    }
    if (marker === 'BOOKS1') {
      progress(merge.options.notebooks ? '正在恢复笔记本' : '正在校验笔记本')
      const before = merge.options.notebooks ? await merge.recordCount(true) : 0
      merge.notesRead = await restoreNotebooks(stream, merge)
      if (merge.options.notebooks) merge.notesAdded = await merge.recordCount(true) - before
    } else if (marker !== 'END') {
      throw new Error('Invalid notebook section')
    }
    if (await fileIo.read(fd, new ArrayBuffer(1)) !== 0) {
      throw new Error('Invalid end of backup')
    }
  } finally {
    stream.close()
  }
}

export async function mergeFile(fd: number, store: DiaryStore, zip: boolean, password: string,
  progress: (message: string) => void, skipConflicts: boolean = false,
  options: RestoreOptions = new RestoreOptions(), check?: () => Promise<void>): Promise<string> {
  checkRestoreRange(options)
  const tx = await DatabaseHelper.getInstance().getStore().createTransaction()
  const merge = new DiaryMerge(tx, store, skipConflicts, options)
  try {
    if (zip) await importZip(fd, merge, progress)
    else await readBackup(fd, merge, password, progress)
    if (check) await check()
    if (merge.conflicts && !merge.skipConflicts) throw new Error('Protected conflict')
    if (options.preview) await tx.rollback()
    else await tx.commit()
  } catch (error) {
    await tx.rollback()
    throw new Error(String(error))
  }
  return merge.summary()
}

// 持有用户刚选择的 URI。确认时比对同一份文件，防止预览后被替换为不同内容。
export class ArchiveSource {
  path: string
  zip: boolean
  private digest: string = ''

  constructor(path: string, zip: boolean) {
    this.path = path
    this.zip = zip
  }

  private async verify(fd: number, preview: boolean): Promise<void> {
    const hash = cryptoFramework.createMd('SHA256')
    const length = (await fileIo.stat(fd)).size
    const buffer = new ArrayBuffer(192 * 1024)
    let offset = 0
    while (offset < length) {
      const size = await fileIo.read(fd, buffer, { offset: offset })
      if (size <= 0) throw new Error('Truncated backup')
      await hash.update({ data: new Uint8Array(buffer.slice(0, size)) })
      offset += size
    }
    const digest = (await hash.digest()).data.join(',')
    if (offset !== length || (!preview && digest !== this.digest)) throw new Error('Archive changed')
    this.digest = digest
  }

  async read(store: DiaryStore, password: string, progress: (message: string) => void,
    skip: boolean, options: RestoreOptions): Promise<string> {
    progress('正在检查文件')
    if (!options.preview && !this.digest) throw new Error('Missing preview')
    const file = await fileIo.open(this.path, fileIo.OpenMode.READ_ONLY)
    try {
      return await mergeFile(file.fd, store, this.zip, password, progress, skip, options,
        async () => { await this.verify(file.fd, options.preview) })
    } finally {
      await fileIo.close(file)
    }
  }
}

export async function chooseArchive(context: common.UIAbilityContext, zip: boolean): Promise<ArchiveSource | null> {
  const options = new picker.DocumentSelectOptions()
  options.maxSelectNumber = 1
  options.fileSuffixFilters = [zip ? '.zip' : '.pdca']
  const paths = await new picker.DocumentViewPicker(context).select(options)
  return paths.length ? new ArchiveSource(paths[0], zip) : null
}

export async function saveBackup(context: common.UIAbilityContext, store: DiaryStore,
  password: string, progress: (message: string) => void): Promise<string> {
  const options = new picker.DocumentSaveOptions()
  options.newFileNames = [archiveName('PDCA备份-' + dayKey(new Date()), '.pdca')]
  const paths = await new picker.DocumentViewPicker(context).save(options)
  if (!paths.length) return ''
  await saveArchive(paths[0], false, async (output: ArchiveOutput) => {
    await writeArchive(output, store, password, progress)
    progress('正在校验备份')
  })
  return '已保存并校验加密备份'
}
