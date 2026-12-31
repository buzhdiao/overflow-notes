import { writePrivate, restorePrivate } from './PrivateBackup'
import { writeNotebooks, restoreNotebooks } from './NotebookBackup'
import { common } from '@kit.AbilityKit'
import { fileIo, picker } from '@kit.CoreFileKit'
import { photoBlocks } from '../common/DiaryPhotos'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { DiaryStore } from '../database/DiaryStore'
import { Diary, DailyWeather, dayKey } from '../model/Diary'
import { BackupStream } from './BackupStream'
import { DiaryMerge } from './DiaryMerge'
import { importZip } from './DiaryZipImport'

interface StoredDay {
  entry: Diary
  observation: DailyWeather | null
}

export async function writeBackup(fd: number, store: DiaryStore, password: string,
  progress: (message: string) => void): Promise<void> {
  const days = await store.exportDays('')
  const stream = await BackupStream.open(fd, password, true)
  try {
    await stream.writeText(String(days.length))
    for (let i = 0; i < days.length; i++) {
      progress('正在备份 ' + (i + 1) + '/' + days.length)
      const entry = await store.read(days[i])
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
    const days = Number(await stream.readText())
    if (!Number.isSafeInteger(days) || days < 1) throw new Error('Invalid record count')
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
        if (!/^[0-4]_/.test(name)) throw new Error('Invalid image section')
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
    if (marker === 'PRIVATE1') {
      await restorePrivate(stream, merge.transaction())
      marker = await stream.readText()
    }
    if (marker === 'BOOKS1') {
      progress('正在恢复笔记本')
      merge.notesRead = await restoreNotebooks(stream, merge.transaction())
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
  progress: (message: string) => void): Promise<string> {
  const tx = await DatabaseHelper.getInstance().getStore().createTransaction()
  const merge = new DiaryMerge(tx, store)
  try {
    if (zip) await importZip(fd, merge, progress)
    else await readBackup(fd, merge, password, progress)
    await tx.commit()
  } catch (error) {
    await tx.rollback()
    throw new Error(String(error))
  }
  return '导入 ' + merge.imported + ' 天，保留本地 ' + merge.skipped + ' 天' +
    (merge.notesRead ? '，读取 ' + merge.notesRead + ' 篇笔记' : '') +
    (merge.missing ? '，原包缺少 ' + merge.missing + ' 张图片' : '')
}

export async function transferDiary(context: common.UIAbilityContext, store: DiaryStore,
  mode: string, password: string, progress: (message: string) => void): Promise<string> {
  const dialog = new picker.DocumentViewPicker(context)
  if (mode === 'backup') {
    const options = new picker.DocumentSaveOptions()
    options.newFileNames = ['PDCA备份-' + dayKey(new Date()) + '.pdca']
    const paths = await dialog.save(options)
    if (!paths.length) return ''
    const file = await fileIo.open(paths[0], fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC)
    try {
      await writeBackup(file.fd, store, password, progress)
      return '已保存加密备份'
    } catch (error) {
      try { await fileIo.truncate(file.fd, 0) } catch (_) {}
      throw new Error(String(error))
    } finally {
      await fileIo.close(file)
    }
  }
  const options = new picker.DocumentSelectOptions()
  options.maxSelectNumber = 1
  options.fileSuffixFilters = [mode === 'zip' ? '.zip' : '.pdca']
  const paths = await dialog.select(options)
  if (!paths.length) return ''
  const file = await fileIo.open(paths[0], fileIo.OpenMode.READ_ONLY)
  try {
    return await mergeFile(file.fd, store, mode === 'zip', password, progress)
  } finally {
    await fileIo.close(file)
  }
}
