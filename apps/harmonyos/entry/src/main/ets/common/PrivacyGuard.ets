import { commonEventManager } from '@kit.BasicServicesKit'
import { window } from '@kit.ArkUI'
import { common } from '@kit.AbilityKit'

// 同一窗口的退出和再次解锁按顺序切换，避免迟到的 stop 取消新会话的保护。
export class PrivacyGuard {
  private static switching: Promise<void> = Promise.resolve()
  private static users: number = 0
  private static restore?: window.Window
  private subscriber?: commonEventManager.CommonEventSubscriber
  private hidden: () => void
  private context: common.UIAbilityContext
  private closed: boolean = false
  private protectedWindow: boolean = false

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
    const start = PrivacyGuard.switching.then(async () => {
      if (this.closed) return
      const win = await window.getLastWindow(this.context)
      if (!win.getWindowProperties().isPrivacyMode) {
        await win.setWindowPrivacyMode(true)
        PrivacyGuard.restore = win
      }
      PrivacyGuard.users++
      this.protectedWindow = true
    })
    PrivacyGuard.switching = start.catch(() => {})
    await start
  }

  async stop(): Promise<void> {
    if (this.closed) return
    this.closed = true
    this.context.eventHub.off('diaryBackground', this.hidden)
    if (this.subscriber) {
      try { commonEventManager.unsubscribe(this.subscriber) } catch (_) {}
    }
    PrivacyGuard.switching = PrivacyGuard.switching.then(async () => {
      if (!this.protectedWindow) return
      PrivacyGuard.users--
      if (!PrivacyGuard.users && PrivacyGuard.restore) {
        await PrivacyGuard.restore.setWindowPrivacyMode(false)
        PrivacyGuard.restore = undefined
      }
    }).catch(() => {})
    await PrivacyGuard.switching
  }
}
