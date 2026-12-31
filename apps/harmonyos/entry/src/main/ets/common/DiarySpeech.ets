import { abilityAccessCtrl, common } from '@kit.AbilityKit'
import { speechRecognizer } from '@kit.CoreSpeechKit'

export class DiarySpeech {
  private engine?: speechRecognizer.SpeechRecognitionEngine
  private closed: boolean = false
  private id: string = 'diary_' + Date.now()
  private timeout: number = -1
  private confirmed: string = ''
  private pending: string = ''
  private update: (text: string) => void
  private done: (text: string, error: string) => void

  constructor(update: (text: string) => void, done: (text: string, error: string) => void) {
    this.update = update
    this.done = done
  }

  async start(context: common.UIAbilityContext): Promise<void> {
    try {
      const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(
        context, ['ohos.permission.MICROPHONE'])
      if (this.closed) return
      if (result.authResults[0] !== 0) {
        this.complete('请在应用设置中允许使用麦克风')
        return
      }
      const params: Record<string, Object> = { 'locate': 'CN', 'recognizerMode': 'long' }
      const engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1, extraParams: params })
      if (this.closed) {
        engine.shutdown()
        return
      }
      this.engine = engine
      const listener: speechRecognizer.RecognitionListener = {
        onStart: () => { if (!this.closed) this.update('正在听…') },
        onEvent: () => {},
        onResult: (id: string, result: speechRecognizer.SpeechRecognitionResult) => {
          if (this.closed || id !== this.id || !result.result) return
          if (result.isFinal) {
            this.confirmed += result.result
            this.pending = ''
          } else {
            this.pending = result.result
          }
          this.update(this.confirmed + this.pending)
        },
        onComplete: () => { this.complete('') },
        onError: () => { this.complete('语音识别中断，请重试') }
      }
      engine.setListener(listener)
      const options: Record<string, Object> = { 'recognitionMode': 0 }
      engine.startListening({
        sessionId: this.id,
        audioInfo: { audioType: 'pcm', sampleRate: 16000, soundChannel: 1, sampleBit: 16 },
        extraParams: options
      })
    } catch (_) {
      this.complete('无法启动中文语音识别，请检查设备支持及麦克风权限')
    }
  }

  finish(): void {
    if (this.closed) return
    if (!this.engine) {
      this.complete('')
      return
    }
    try {
      this.timeout = setTimeout(() => { this.complete('识别超时，请核对文字') }, 5000)
      this.engine.finish(this.id)
    } catch (_) {
      this.complete('语音结束异常，请核对文字')
    }
  }

  cancel(): void {
    if (this.closed) return
    this.closed = true
    clearTimeout(this.timeout)
    try { this.engine?.cancel(this.id) } catch (_) {}
    this.release()
  }

  private complete(error: string): void {
    if (this.closed) return
    this.closed = true
    clearTimeout(this.timeout)
    this.release()
    this.done((this.confirmed + this.pending).trim(), error)
  }

  private release(): void {
    try { this.engine?.shutdown() } catch (_) {}
    this.engine = undefined
  }
}
