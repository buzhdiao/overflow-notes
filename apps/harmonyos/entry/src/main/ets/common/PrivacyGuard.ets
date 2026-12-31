import { commonEventManager } from '@kit.BasicServicesKit'
import { window } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'

// 每次三击都创建新守卫。退出时撤销订阅，并恢复窗口原有的隐私设置。
export class PrivacyGuard {
  private subscriber?: commonEventManager.CommonEventSubscriber
  private hidden: () => void
  private context: common.UIAbilityContext
  private win?: window.Window
  private closed: boolean = false
  private securing?: Promise<void>

  constructor(context: common.UIAbilityContext, hidden: () => void) {
    this.context = context
    this.hidden = hidden
    context.eventHub.on('diaryBackground', hidden)
  }

  async start(): Promise<void> {
    const subscriber = await commonEventManager.createSubscriber({ events: ['usual.event.SCREEN_OFF'] })
    if (this.closed) return
    this.subscriber = subscriber
    commonEventManager.subscribe(subscriber, () => {
      if (!this.closed) this.hidden()
    })
    const win = await window.getLastWindow(this.context)
    if (this.closed || win.getWindowProperties().isPrivacyMode) return
    this.win = win
    this.securing = win.setWindowPrivacyMode(true)
    await this.securing
  }

  async stop(): Promise<void> {
    this.closed = true
    this.context.eventHub.off('diaryBackground', this.hidden)
    if (this.subscriber) {
      try { commonEventManager.unsubscribe(this.subscriber) } catch (_) {}
    }
    if (this.win) {
      try {
        await this.securing
        await this.win.setWindowPrivacyMode(false)
      } catch (_) {}
    }
  }
}
