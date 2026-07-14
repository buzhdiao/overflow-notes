/**
 * RoseSpinner - Dynamic hero animation component
 * Supports both SVG curve and Lottie animations
 */
import { webview } from '@kit.ArkWeb'
import { common } from '@kit.AbilityKit'
import util from '@ohos.util'

@Component
export struct RoseSpinner {
  @Prop animType: string = 'curve'
  @Prop animFile: string = 'rose'
  private controller: webview.WebviewController = new webview.WebviewController()
  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext

  build() {
    if (this.animType === 'lottie') {
      Web({ src: $rawfile('home/lottie_hero.html'), controller: this.controller })
        .width(200)
        .height(200)
        .backgroundColor(Color.Transparent)
        .border({ width: 0 })
        .hitTestBehavior(HitTestMode.Transparent)
        .alignSelf(ItemAlign.Center)
        .offset({ x: -18 })
        .zoomAccess(false)
        .overScrollMode(OverScrollMode.NEVER)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .onPageEnd(() => {
          this.loadLottieData()
        })
    } else {
      Web({ src: $rawfile('home/curve.html'), controller: this.controller })
        .width(200)
        .height(200)
        .backgroundColor(Color.Transparent)
        .border({ width: 0 })
        .hitTestBehavior(HitTestMode.Transparent)
        .alignSelf(ItemAlign.Center)
        .offset({ x: -18 })
        .zoomAccess(false)
        .overScrollMode(OverScrollMode.NEVER)
        .javaScriptAccess(true)
        .onPageEnd(() => {
          this.controller.runJavaScript("setCurve('" + this.animFile + "')")
        })
    }
  }

  private loadLottieData(): void {
    let lottiePath = 'lottie/' + this.animFile + '.json'
    this.context.resourceManager.getRawFileContent(lottiePath, (err: Error, data: Uint8Array) => {
      if (err) {
        console.error('[RoseSpinner] lottie read fail: ' + lottiePath + ' - ' + err.message)
        return
      }
      try {
        let td = util.TextDecoder.create('utf-8', { ignoreBOM: true })
        let json = td.decodeToString(new Uint8Array(data.buffer))
        let esc = json.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\n/g, '\\n').replace(/\r/g, '\\r')
        this.controller.runJavaScript("injectLottieData(JSON.parse('" + esc + "'))")
      } catch (e) {
        console.error('[RoseSpinner] lottie inject fail: ' + lottiePath + ' - ' + e)
      }
    })
  }
}