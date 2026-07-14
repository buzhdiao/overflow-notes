/**
 * ImportHelper — 文档导入工具
 * 支持 .txt / .md / .docx 三种格式导入为笔记
 */

import fs from '@ohos.file.fs'
import zlib from '@ohos.zlib'
import picker from '@ohos.file.picker'
import { common } from '@kit.AbilityKit'
import util from '@ohos.util'
import { DatabaseHelper } from '../database/DatabaseHelper'

export class ImportHelper {

  /**
   * 打开系统文件选择器
   * @param context 上下文
   * @param suffix 文件后缀（'.txt' / '.md' / '.docx'）
   * @returns 文件 URI 或 null（用户取消）
   */
  static async pickDocument(context: common.UIAbilityContext, suffix: string): Promise<string | null> {
    try {
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context)
      const result: string[] = await documentPicker.select({
        maxSelectNumber: 1,
        fileSuffixFilters: [suffix]
      })
      if (result && result.length > 0) {
        return result[0]
      }
      return null
    } catch (e) {
      console.error('[Import] picker error: ' + e)
      return null
    }
  }

  /**
   * 导入文件为笔记
   * @returns 笔记标题（成功）或 null（失败）
   */
  static async importAsNote(context: common.UIAbilityContext, uri: string): Promise<string | null> {
    const fileName = ImportHelper.extractFileName(uri)
    const ext = fileName.split('.').pop()?.toLowerCase() || ''

    let content: string

    if (ext === 'docx') {
      content = await ImportHelper.parseDocx(uri, context)
    } else {
      content = await ImportHelper.readTextFile(uri)
    }

    if (!content || content.trim().length === 0) {
      throw new Error('EMPTY_CONTENT')
    }

    const title = ImportHelper.extractTitle(fileName)
    const db = DatabaseHelper.getInstance()
    await db.createNote({ title: title, content: content.trim() })

    console.info('[Import] 导入成功: ' + title)
    return title
  }

  /**
   * 读取文本文件（.txt / .md），自动检测 UTF-8 / GBK 编码
   */
  private static async readTextFile(uri: string): Promise<string> {
    try {
      // 读取文件为 ArrayBuffer
      const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY)
      const stat: fs.Stat = fs.statSync(file.fd)

      // 大小检查 1MB
      if (stat.size > 1024 * 1024) {
        fs.closeSync(file.fd)
        throw new Error('FILE_TOO_LARGE')
      }

      const buffer = new ArrayBuffer(stat.size)
      fs.readSync(file.fd, buffer)
      fs.closeSync(file.fd)

      // 先尝试 UTF-8 解码
      const uint8 = new Uint8Array(buffer)
      const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true })
      const text = decoder.decodeToString(uint8)

      // 检查是否有乱码特征（连续 ? 或不可打印字符）
      if (ImportHelper.hasGarbledText(text)) {
        // 回退 GBK
        try {
          const gbkDecoder = util.TextDecoder.create('gbk', { ignoreBOM: true })
          return gbkDecoder.decodeToString(uint8)
        } catch (_e) {
          // GBK 也失败，返回 UTF-8 结果
          return text
        }
      }

      return text
    } catch (e) {
      if (String(e).includes('FILE_TOO_LARGE')) {
        throw new Error('FILE_TOO_LARGE')
      }
      throw new Error('READ_FAILED')
    }
  }

  /**
   * 解析 .docx 文件
   * .docx 是 ZIP 格式，核心文件是 word/document.xml
   */
  private static async parseDocx(uri: string, context: common.UIAbilityContext): Promise<string> {
    const tempDir = context.cacheDir + '/docx_import/'
    const tempDocx = tempDir + 'temp.docx'
    const extractDir = tempDir + 'extracted/'

    try {
      // 1. 创建临时目录
      fs.mkdirSync(tempDir, true)

      // 2. 复制文件到临时目录
      const srcFile: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY)
      const srcStat: fs.Stat = fs.statSync(srcFile.fd)

      // 大小检查 1MB
      if (srcStat.size > 1024 * 1024) {
        fs.closeSync(srcFile.fd)
        throw new Error('FILE_TOO_LARGE')
      }

      const buffer = new ArrayBuffer(srcStat.size)
      fs.readSync(srcFile.fd, buffer)
      fs.closeSync(srcFile.fd)

      const destFile: fs.File = fs.openSync(tempDocx, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE)
      fs.writeSync(destFile.fd, buffer)
      fs.closeSync(destFile.fd)

      // 3. 解压
      fs.mkdirSync(extractDir, true)
      await new Promise<void>((resolve, reject) => {
        zlib.decompressFile(tempDocx, extractDir, (err: Error) => {
          if (err) {
            reject(new Error('DOCX_PARSE_ERROR'))
          } else {
            resolve()
          }
        })
      })

      // 4. 读取 word/document.xml
      const xmlPath = extractDir + 'word/document.xml'
      const xmlFile: fs.File = fs.openSync(xmlPath, fs.OpenMode.READ_ONLY)
      const xmlSize: number = fs.statSync(xmlFile.fd).size
      const xmlBuffer = new ArrayBuffer(xmlSize)
      fs.readSync(xmlFile.fd, xmlBuffer)
      fs.closeSync(xmlFile.fd)

      const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true })
      const xmlContent = decoder.decodeToString(new Uint8Array(xmlBuffer))

      // 5. 正则提取纯文本
      const text = ImportHelper.extractTextFromDocxXml(xmlContent)

      return text
    } catch (e) {
      if (String(e).includes('FILE_TOO_LARGE')) {
        throw new Error('FILE_TOO_LARGE')
      }
      console.error('[Import] parseDocx error: ' + e)
      throw new Error('DOCX_PARSE_ERROR')
    } finally {
      // 6. 清理临时文件
      try {
        fs.rmdirSync(tempDir)
      } catch (_e) {
        // 忽略清理错误
      }
    }
  }

  /**
   * 从 .docx XML 中提取纯文本
   * <w:p> 是段落，<w:t> 是文本节点，<w:br/> 是软换行
   */
  private static extractTextFromDocxXml(xml: string): string {
    const paragraphs: string[] = []

    // 按 <w:p 分段（匹配 <w:p> 或 <w:p ...>）
    const paraParts = xml.split(/<w:p[\s>]/)

    for (let i = 1; i < paraParts.length; i++) {
      const para = paraParts[i]
      const texts: string[] = []

      // 提取 <w:t> 标签内容（可能有属性如 xml:space="preserve"）
      const tMatches = para.match(/<w:t[^>]*>([^<]*)<\/w:t>/g)
      if (tMatches) {
        for (const m of tMatches) {
          const content = m
            .replace(/<w:t[^>]*>/, '')
            .replace(/<\/w:t>/, '')
            .replace(/&amp;/g, '&')
            .replace(/&lt;/g, '<')
            .replace(/&gt;/g, '>')
            .replace(/&quot;/g, '"')
            .replace(/&#39;/g, "'")
          texts.push(content)
        }
      }

      // 检查 <w:br/> 软换行
      if (para.match(/<w:br\s*\/>/)) {
        if (texts.length > 0) {
          texts.push('\n')
        }
      }

      if (texts.length > 0) {
        paragraphs.push(texts.join(''))
      }
    }

    return paragraphs.join('\n')
  }

  /**
   * 从 URI 提取文件名
   */
  private static extractFileName(uri: string): string {
    // content:// URI 可能很长，取最后一段
    const parts = uri.split('/')
    return parts[parts.length - 1] || '导入的笔记'
  }

  /**
   * 从文件名提取标题（去掉扩展名）
   */
  private static extractTitle(fileName: string): string {
    return fileName.replace(/\.(txt|md|docx)$/i, '') || '导入的笔记'
  }

  /**
   * 检测文本是否有乱码特征
   */
  private static hasGarbledText(text: string): boolean {
    // 检查前 500 个字符
    const sample = text.substring(0, 500)
    // 连续 ? 可能是 GBK 被错误解码
    const questionMarks = (sample.match(/\?{3,}/g) || []).length
    if (questionMarks > 2) return true
    // 大量不可打印字符（排除常见的换行、制表符）
    const nonPrintable = (sample.match(/[\x00-\x08\x0e-\x1f]/g) || []).length
    if (nonPrintable > 10) return true
    return false
  }
}
