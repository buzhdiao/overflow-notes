import { image } from '@kit.ImageKit'
import { photoBuffer } from './DiaryPhotos'
import { MediaStore } from '../database/MediaStore'

const waiting: Array<() => void> = []
let active = 0

async function decode(data: ArrayBuffer, bound: number): Promise<image.PixelMap> {
  const source = image.createImageSource(data)
  try {
    const size = (await source.getImageInfo()).size
    const scale = Math.min(1, bound / Math.max(size.width, size.height))
    return await source.createPixelMap({
      desiredSize: { width: Math.max(1, Math.round(size.width * scale)),
        height: Math.max(1, Math.round(size.height * scale)) }
    })
  } finally {
    source.release()
  }
}

async function storePreview(store: MediaStore, name: string, pixels: image.PixelMap): Promise<void> {
  const packer = image.createImagePacker()
  try {
    const data = await packer.packToData(pixels, { format: 'image/jpeg', quality: 80 })
    await store.cache(name, data)
  } finally {
    packer.release()
  }
}

export async function loadPixels(name: string, expanded: boolean, needed: () => boolean): Promise<image.PixelMap | undefined> {
  if (active >= 2) await new Promise<void>((resolve) => { waiting.push(resolve) })
  else active++
  try {
    if (!needed()) return undefined
    const store = new MediaStore()
    if (!expanded) {
      try {
        const data = await store.cached(name)
        if (data) return await decode(data, 256)
      } catch (_) {
        // 缓存损坏时重新从原图生成。
      }
    }
    if (!needed()) return undefined
    const data = await photoBuffer(name)
    if (!needed()) return undefined
    const pixels = await decode(data, expanded ? 2048 : 256)
    if (!expanded) {
      await storePreview(store, name, pixels).catch(() => { console.warn('Thumbnail cache unavailable') })
    }
    return pixels
  } finally {
    const next = waiting.shift()
    if (next) next()
    else active--
  }
}
