/**
 * LoadingAnimSelector v9 鈥?鍗?WebView 閲嶆瀯
 * 灏?13 涓�鐙�绔?Web 缁勪欢鍚堝苟涓?1 涓?HTML 杞�鎾�椤甸潰
 *   - 甯冨眬鐢?CSS flexbox 绮剧‘鎺у埗锛屼笉鍐嶄緷璧?ArkTS margin 纭�鍑�
 *   - 鎷栨嫿鐢?HTML 鍘熺敓 touch/mouse 浜嬩欢澶勭悊锛屼笉鍐嶄緷璧?PanGesture
 *   - Lottie JSON 鐢?ArkTS 璇诲彇 rawfile 鍚庢敞鍏?
 *   - 鏇茬嚎鍔ㄧ敾鍦?HTML Canvas 涓�鑷�椹卞姩
 * 鍙傝�冨疄鐜? LottieTest 椤圭洰 (宸查獙璇佸彲鐢?
 */
import { webview } from '@kit.ArkWeb'
import { common } from '@kit.AbilityKit'
import util from '@ohos.util'
import { ThemeTokens } from '../common/ThemeManager'

// Lottie 鏂囦欢鍚嶅垪琛�锛堜笉鍚� .json 鍚庣紑锛?
const LOTTIE_FILES: string[] = [
  'home_element',
  'orange_ballerina',
  'yay_jump',
  'cool',
  'sliding_quad_cubes',
  'euro_2024_logo',
  'dice_roll',
  'doodle_404',
  'coming_soon',
  'cute_mascot',
  'like_a_boss',
  'love_is_blind',
  'spooky_ghost',
  'sushi'
]

@Component
export struct LoadingAnimSelector {
  @StorageLink('themeTokens') tokens: ThemeTokens = {
    bg: '#1A1A2E', surface: '#2D2B48',
    glass: 'rgba(196,181,253,0.22)', glassBorder: 'rgba(196,181,253,0.28)',
    glassLight: 'rgba(196,181,253,0.08)', gradientEnd: '#3d3a5c',
    secondary: '#67E8F9', secondaryGlass: '#b8d4e8',
    secondaryLight: 'rgba(103,232,249,0.06)',
    textPrimary: '#F0E6FF', textMuted: '#8A82A6',
    textSecondary: '#D0C5E8',
    primary: '#C4B5FD', primaryGlass: 'rgba(196,181,253,0.25)',
    primaryDark: '#6b5fa0', primaryLight: '#a89cc8',
    accentDark: '#8b5f7a',
    secondaryBg: '#4a3f5c'
  }
  @Link selectedIndex: number
  onConfirm: (index: number, name: string) => void = () => {}

  private controller: webview.WebviewController = new webview.WebviewController()
  private context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext
  private pageLoaded: boolean = false

  build() {
    Web({ src: $rawfile('lottie/anim_preview.html'), controller: this.controller })
      .width('100%')
      .height('100%')
      .backgroundColor(this.tokens.surface)
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .onPageEnd(() => {
        this.pageLoaded = true
        this.injectThemeColors()
        this.preloadAllLottie()
        this.controller.runJavaScript('goTo(' + this.selectedIndex + ')')
      })
      .onConsole((event) => {
        this.handleConsole(event.message.getMessage())
        return false
      })
  }

  // 椤甸潰鍔犺浇瀹屾垚鍚庯紝棰勬敞鍏ユ墍鏈?Lottie JSON
  private injectThemeColors(): void {
    const t = this.tokens
    const cmd = "setThemeColors('" + t.bg + "','" + t.glass + "','" + t.secondary + "','" + t.textPrimary + "','" + t.textPrimary + "','" + t.textMuted + "','" + t.primary + "','" + t.secondary + "','" + t.secondary + "')"
    this.controller.runJavaScript(cmd)
  }

  private preloadAllLottie(): void {
    for (const file of LOTTIE_FILES) {
      this.injectLottieData(file)
    }
  }

  // 娉ㄥ叆鍗曚釜 Lottie JSON 鍒?HTML
  private injectLottieData(fileName: string): void {
    this.context.resourceManager.getRawFileContent(
      'lottie/' + fileName + '.json',
      (err: Error, data: Uint8Array) => {
        if (err) {
          console.error('[AnimSelector] read fail: ' + fileName + ' - ' + err.message)
          return
        }
        try {
          const td = util.TextDecoder.create('utf-8', { ignoreBOM: true })
          const json = td.decodeToString(new Uint8Array(data.buffer))
          const esc = json
            .replace(/\\/g, '\\\\')
            .replace(/'/g, "\\'")
            .replace(/\n/g, '\\n')
            .replace(/\r/g, '\\r')
          this.controller.runJavaScript(
            "injectLottieData('" + fileName + "', JSON.parse('" + esc + "'))"
          )
        } catch (e) {
          console.error('[AnimSelector] inject fail: ' + fileName + ' - ' + e)
        }
      }
    )
  }

  // 澶勭悊 HTML 鍙戞潵鐨?console 娑堟伅
  private handleConsole(message: string): void {
    if (message.startsWith('SELECT:')) {
      // 鏍煎紡: SELECT:index:name:type:file
      const parts = message.split(':')
      if (parts.length >= 5) {
        const index = parseInt(parts[1])
        const name = parts[2]
        if (!isNaN(index)) {
          this.selectedIndex = index
          this.onConfirm(index, name)
        }
      }
    } else if (message.startsWith('LOAD:')) {
      // HTML 璇锋眰娉ㄥ叆鏌愪釜 Lottie 鏁版嵁
      const fileName = message.substring(5)
      this.injectLottieData(fileName)
    }
  }
}
