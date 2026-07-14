/**
 * SafeAreaHelper.ets — 动态获取安全区域高度
 * 用于响应式适配状态栏，避免硬编码 padding
 */

import { window } from '@kit.ArkUI'

export class SafeAreaHelper {
  /**
   * 获取状态栏高度（px）
   * @param context UIContext 或 Context
   * @returns 状态栏高度，单位 vp
   */
  static async getStatusBarHeight(context: Context): Promise<number> {
    try {
      let windowClass = await window.getLastWindow(context)
      let avoidArea = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
      const height = avoidArea.topRect.height
      // px 转 vp：鸿蒙全局函数 px2vp
      return px2vp(height)
    } catch (e) {
      console.error('[SafeAreaHelper] getStatusBarHeight error:', JSON.stringify(e))
      return 24 // 回退值
    }
  }

  /**
   * 获取底部导航栏高度（vp）
   */
  static async getNavBarHeight(context: Context): Promise<number> {
    try {
      let windowClass = await window.getLastWindow(context)
      let avoidArea = windowClass.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
      return px2vp(avoidArea.bottomRect.height)
    } catch (e) {
      return 0
    }
  }
}
