/**
 * MusicPlayerManager — 音乐播放器管理（单例）
 * avPlayer 由 Index 创建并持有，MusicPage 通过 manager 操作同一个播放器
 */

import { media } from '@kit.MediaKit'
import { BusinessError } from '@kit.BasicServicesKit'

export class MusicPlayerManager {
  private static instance: MusicPlayerManager | null = null

  private avPlayer: media.AVPlayer | null = null
  private _context: Context | null = null
  private _isPlaying: boolean = false
  private _currentIndex: number = -1
  private _currentTimeSec: number = 0
  private _durationSec: number = 0
  private _isLoading: boolean = false
  private _currentLabel: string = ''
  private _currentArtist: string = ''
  private _currentIcon: string = ''
  private _currentAudioFile: string = ''
  private _initialized: boolean = false

  private listeners: Array<() => void> = []

  static getInstance(): MusicPlayerManager {
    if (!MusicPlayerManager.instance) {
      MusicPlayerManager.instance = new MusicPlayerManager()
    }
    return MusicPlayerManager.instance
  }

  get isPlaying(): boolean { return this._isPlaying }
  get isInitialized(): boolean { return this._initialized }
  get currentIndex(): number { return this._currentIndex }
  get currentTimeSec(): number { return this._currentTimeSec }
  get durationSec(): number { return this._durationSec }
  get isLoading(): boolean { return this._isLoading }
  get currentLabel(): string { return this._currentLabel }
  get currentArtist(): string { return this._currentArtist }
  get currentIcon(): string { return this._currentIcon }
  get currentAudioFile(): string { return this._currentAudioFile }

  get progressPercent(): number {
    return this._durationSec > 0 ? (this._currentTimeSec / this._durationSec) * 100 : 0
  }

  addListener(fn: () => void): void { this.listeners.push(fn) }
  removeListener(fn: () => void): void { this.listeners = this.listeners.filter(l => l !== fn) }
  private notify(): void {
    for (const fn of this.listeners) { try { fn() } catch (_e) { /* ignore */ } }
  }

  /**
   * 初始化播放器（在 Index 的 aboutToAppear 调用）
   */
  async init(context: Context): Promise<void> {
    if (this._initialized) return
    try {
      this._context = context
      this.avPlayer = await media.createAVPlayer()
      this.avPlayer.on('stateChange', (state: string) => {
        if (state === 'initialized') {
          this.avPlayer?.prepare()
        } else if (state === 'prepared') {
          this._durationSec = Math.round((this.avPlayer?.duration ?? 0) / 1000)
          this._isLoading = false
          this.avPlayer?.play()
        } else if (state === 'playing') {
          this._isPlaying = true
        } else if (state === 'paused') {
          this._isPlaying = false
        } else if (state === 'stopped' || state === 'idle') {
          this._isPlaying = false
        }
        this._isLoading = state === 'preparing'
        this.notify()
      })
      this.avPlayer.on('timeUpdate', (timeMs: number) => {
        this._currentTimeSec = Math.round(timeMs / 1000)
        this.notify()
      })
      this.avPlayer.on('error', (err: BusinessError) => {
        console.error('[MusicManager] error:', JSON.stringify(err))
      })
      this._initialized = true
    } catch (e) {
      console.error('[MusicManager] init failed:', String(e))
    }
  }

  /**
   * 播放指定曲目
   */
  async playTrack(index: number, audioFile: string, label: string = '', artist: string = '', icon: string = ''): Promise<void> {
    if (!this.avPlayer || !this._context) return
    try {
      this._currentIndex = index
      this._currentTimeSec = 0
      this._currentAudioFile = audioFile
      this._currentLabel = label
      this._currentArtist = artist
      this._currentIcon = icon
      await this.avPlayer.reset()
      const rawFd = await this._context.resourceManager.getRawFd(audioFile)
      this.avPlayer.fdSrc = { fd: rawFd.fd, offset: rawFd.offset, length: rawFd.length }
      this.notify()
    } catch (e) {
      console.error('[MusicManager] playTrack error:', String(e))
    }
  }

  /**
   * 播放/暂停
   */
  async togglePlay(): Promise<void> {
    if (!this.avPlayer) return
    try {
      if (this._isPlaying) {
        await this.avPlayer.pause()
      } else {
        await this.avPlayer.play()
      }
    } catch (e) {
      console.error('[MusicManager] togglePlay error:', String(e))
    }
  }

  /**
   * 跳转
   */
  async seekTo(sec: number): Promise<void> {
    if (!this.avPlayer) return
    try {
      await this.avPlayer.seek(sec * 1000)
    } catch (e) {
      console.error('[MusicManager] seekTo error:', String(e))
    }
  }
}
