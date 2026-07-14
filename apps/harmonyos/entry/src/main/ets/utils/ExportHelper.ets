/**
 * 溢出笔记 — 卡片导出工具
 * ExportHelper v4.0
 * PNG 无损导出，支持透明通道（圆角卡片）
 */

import { componentSnapshot } from '@kit.ArkUI'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { image } from '@kit.ImageKit'
import { fileIo } from '@kit.CoreFileKit'
import { common } from '@kit.AbilityKit'

// ==========================================
// 导出尺寸预设
// ==========================================

export interface ExportSize {
  label: string
  scale: number
  width: number
  height: number
}

export const EXPORT_SIZES: ExportSize[] = [
  { label: '小红书 3:4', scale: 3.0, width: 1080, height: 1440 },
  { label: '抖音 9:16', scale: 3.0, width: 1080, height: 1920 },
  { label: '朋友圈 1:1', scale: 3.0, width: 1080, height: 1080 }
]

// ==========================================
// 导出工具类
// ==========================================

export class ExportHelper {

  /**
   * 导出卡片为高清 PNG 并保存到相册
   * @param componentId 卡片组件的 ID
   * @param scale 导出倍率（默认 3x 高清）
   * @returns 相册 URI
   */
  static async exportToGallery(
    componentId: string = 'exportable_card',
    scale: number = 3.0
  ): Promise<string> {
    // 1. 截取组件为 PixelMap
    console.info('[ExportHelper] snapshot start, id=' + componentId + ' scale=' + scale)
    const pixelMap: image.PixelMap = await componentSnapshot.get(componentId, {
      scale: scale
    })
    console.info('[ExportHelper] snapshot done')

    // 2. 压缩为 PNG buffer（无损，支持透明通道）
    const pngBuffer: ArrayBuffer = await ExportHelper.pixelMapToPng(pixelMap)
    console.info('[ExportHelper] png size: ' + pngBuffer.byteLength)
    pixelMap.release()

    // 3. 创建相册资源
    const context: common.UIAbilityContext = getContext() as common.UIAbilityContext
    const phHelper: photoAccessHelper.PhotoAccessHelper =
      photoAccessHelper.getPhotoAccessHelper(context)
    const uri: string = await phHelper.createAsset(
      photoAccessHelper.PhotoType.IMAGE,
      'png'
    )
    console.info('[ExportHelper] createAsset uri: ' + uri)

    // 4. 通过 fd 直接写入图片数据
    const file = fileIo.openSync(uri, fileIo.OpenMode.WRITE_ONLY)
    console.info('[ExportHelper] file opened, fd=' + file.fd)
    fileIo.writeSync(file.fd, pngBuffer)
    console.info('[ExportHelper] write done')
    fileIo.closeSync(file.fd)
    console.info('[ExportHelper] file closed')

    return uri
  }

  /**
   * 导出卡片为临时文件（用于分享）
   * @param componentId 卡片组件的 ID
   * @param scale 导出倍率
   * @returns 临时文件路径
   */
  static async exportToTempFile(
    componentId: string = 'exportable_card',
    scale: number = 3.0
  ): Promise<string> {
    const pixelMap: image.PixelMap = await componentSnapshot.get(componentId, {
      scale: scale
    })

    const pngBuffer: ArrayBuffer = await ExportHelper.pixelMapToPng(pixelMap)
    pixelMap.release()

    const cacheDir: string = getContext().cacheDir
    const fileName: string = 'card_' + Date.now() + '.png'
    const filePath: string = cacheDir + '/' + fileName

    const file = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
    fileIo.writeSync(file.fd, pngBuffer)
    fileIo.closeSync(file.fd)

    return filePath
  }

  /**
   * PixelMap 转 PNG ArrayBuffer（无损，支持透明通道）
   */
  private static async pixelMapToPng(
    pixelMap: image.PixelMap
  ): Promise<ArrayBuffer> {
    const packer = image.createImagePacker()
    const buffer: ArrayBuffer = await packer.packing(pixelMap, {
      format: 'image/png',
      quality: 100
    })
    return buffer
  }
}
