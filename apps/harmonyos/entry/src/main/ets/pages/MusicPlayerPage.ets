/**
 * 溢出笔记 — 音乐播放器 WebView 版
 * 用 WebView 1:1 复刻 Bolt.new 设计
 * JSBridge 桥接原生 AVPlayer
 */

import { webview } from '@kit.ArkWeb'
import { media } from '@kit.MediaKit'
import { BusinessError } from '@kit.BasicServicesKit'

interface SceneData {
  name: string
  audioFile: string
}

interface MediaBridge {
  play: () => void
  pause: () => void
  seekTo: (seconds: number) => void
  selectScene: (idx: number) => void
  prevTrack: () => void
  nextTrack: () => void
  showPlaylist: () => void
  setRepeat: (mode: number) => void
}

const SCENES: SceneData[] = [
  { name: 'Rain',      audioFile: 'audio/rain_ambience.mp3' },
  { name: 'Ocean',     audioFile: 'audio/ocean_waves.mp3' },
  { name: 'Forest',    audioFile: 'audio/forest_birds.mp3' },
  { name: 'Cafe',      audioFile: 'audio/cafe_ambience.mp3' },
  { name: 'Piano',     audioFile: 'audio/piano_sakamoto.mp3' },
  { name: 'Fireplace', audioFile: 'audio/fireplace_crackling.mp3' }
]

@Entry
@Component
struct MusicPlayerPage {
  private controller: webview.WebviewController = new webview.WebviewController()
  private avPlayer: media.AVPlayer | null = null
  @State activeScene: number = 0
  @State isPlaying: boolean = false
  @State loopMode: number = 0  // 0=??? 1=?? 2=??
  private isLoading: boolean = false

  aboutToAppear(): void {
    webview.WebviewController.initializeWebEngine()
  }

  aboutToDisappear(): void {
    this.avPlayer?.release()
  }

  // ═══ AVPlayer 逻辑 ═══
  async initPlayer(sceneIdx: number): Promise<void> {
    try {
      if (this.avPlayer) {
        await this.avPlayer.release()
      }
      this.avPlayer = await media.createAVPlayer()

      this.avPlayer.on('stateChange', (state: string) => {
        if (state === 'initialized') {
          this.avPlayer?.prepare()
        } else if (state === 'prepared') {
          this.avPlayer?.play()
        } else if (state === 'playing') {
          this.isPlaying = true
          this.notifyWebView('playing')
        } else if (state === 'paused') {
          this.isPlaying = false
          this.notifyWebView('paused')
        } else if (state === 'completed') {
          this.handleCompleted()
        } else if (state === 'stopped') {
          this.isPlaying = false
          this.notifyWebView('paused')
        }
      })

      this.avPlayer.on('timeUpdate', (timeMs: number) => {
        const sec = Math.round(timeMs / 1000)
        const durationMs = this.avPlayer?.duration ?? 0
        const durationSec = Math.round(durationMs / 1000)
        this.controller.runJavaScript(
          `window.updateFromNative('playing', ${sec}, ${durationSec})`
        )
      })

      this.avPlayer.on('durationUpdate', (durationMs: number) => {
        const durationSec = Math.round(durationMs / 1000)
        this.controller.runJavaScript(
          `window.updateFromNative('duration', 0, ${durationSec})`
        )
      })

      this.avPlayer.on('error', (err: BusinessError) => {
        console.error('[MusicPlayer] AVPlayer error:', JSON.stringify(err))
      })

      const ctx = getContext(this) as Context
      const rawFd = await ctx.resourceManager.getRawFd(SCENES[sceneIdx].audioFile)
      this.avPlayer.fdSrc = { fd: rawFd.fd, offset: rawFd.offset, length: rawFd.length }
    } catch (e) {
      console.error('[MusicPlayer] initPlayer failed:', JSON.stringify(e))
    }
  }

  // ??? ?????? ???
  handleCompleted(): void {
    if (this.loopMode === 1) {
      this.avPlayer?.seek(0)
      this.avPlayer?.play()
    } else if (this.loopMode === 2) {
      this.activeScene = (this.activeScene + 1) % SCENES.length
      this.isLoading = true
      this.initPlayer(this.activeScene).finally(() => { this.isLoading = false })
    } else {
      this.isPlaying = false
      this.notifyWebView('paused')
    }
  }

  notifyWebView(state: string): void {
    try {
      this.controller.runJavaScript(
        `window.updateFromNative('${state}', 0, 0)`
      )
    } catch (e) {
      // WebView 可能还没加载完，忽略
    }
  }

  // ═══ JSBridge ═══
  getBridgeObject(): MediaBridge {
    const self = this
    return {
      play: () => {
        if (self.isLoading) return  // 防抖：正在加载中不响应
        if (self.avPlayer && !self.isPlaying) {
          // 暂停状态 → 恢复播放（保留进度）
          self.avPlayer.play()
        } else if (!self.avPlayer) {
          // 首次播放 → 初始化 AVPlayer
          self.isLoading = true
          self.initPlayer(self.activeScene).finally(() => { self.isLoading = false })
        }
        // 已在播放中 → 忽略重复点击
      },
      pause: () => {
        self.avPlayer?.pause()
      },
      seekTo: (seconds: number) => {
        if (self.avPlayer) {
          self.avPlayer.seek(seconds * 1000)
        }
      },
      selectScene: (idx: number) => {
        self.activeScene = idx
        if (self.isPlaying) {
          self.isLoading = true
          self.initPlayer(idx).finally(() => { self.isLoading = false })
        }
      },
      prevTrack: () => {
        if (self.isLoading) return
        self.activeScene = (self.activeScene - 1 + SCENES.length) % SCENES.length
        if (self.isPlaying) {
          self.isLoading = true
          self.initPlayer(self.activeScene).finally(() => { self.isLoading = false })
        }
      },
      nextTrack: () => {
        if (self.isLoading) return
        self.activeScene = (self.activeScene + 1) % SCENES.length
        if (self.isPlaying) {
          self.isLoading = true
          self.initPlayer(self.activeScene).finally(() => { self.isLoading = false })
        }
      },
      showPlaylist: () => {
        // 通知 WebView 显示播放列表
        self.controller.runJavaScript('window.showPlaylistUI()')
      },
      setRepeat: (mode: number) => {
        self.loopMode = mode
        console.log('[MusicPlayer] loopMode:', mode)
      }
    }
  }

  build() {
    Column() {
      Web({
        src: $rawfile('musicplayer/index.html'),
        controller: this.controller
      })
        .width('100%')
        .height('100%')
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .zoomAccess(false)
        .javaScriptProxy({
          object: this.getBridgeObject(),
          name: 'HarmonyBridge',
          methodList: ['play', 'pause', 'seekTo', 'selectScene', 'prevTrack', 'nextTrack', 'showPlaylist', 'setRepeat'],
          controller: this.controller
        })
        .onPageEnd(() => {
          console.log('[MusicPlayer] WebView loaded')
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tokens.bg)
  }
}
