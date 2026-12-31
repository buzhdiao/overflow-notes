import { DiaryStore } from '../database/DiaryStore'
import { NotebookStore } from '../database/NotebookStore'
import { PrivateDiary } from '../database/PrivateDiary'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { DiaryHistory } from '../database/DiaryHistory'
import { migratePhotos } from './DiaryPhotos'

let opening: Promise<void> | undefined = undefined

async function initialize(context: Context, store: DiaryStore): Promise<void> {
  await store.open(context)
  await migratePhotos(context)
  await new NotebookStore().initialize()
  await PrivateDiary.initialize(DatabaseHelper.getInstance().getStore())
  await new DiaryHistory().purge()
}

// 前台和后台共用初始化过程，避免同时迁移旧照片或重复新增笔记本列。
export async function openDiary(context: Context, store: DiaryStore): Promise<void> {
  if (opening) return opening
  opening = initialize(context, store)
  try {
    await opening
  } finally {
    opening = undefined
  }
}
