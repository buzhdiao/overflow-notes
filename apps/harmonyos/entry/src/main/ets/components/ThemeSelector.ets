/**
 * 溢出笔记 — 主题选择器 ThemeSelector v1.0
 * 色块网格 (3列) + 实时预览 + 确认/取消
 *
 * 设计稿: Dex + lolo v1.1 (2026-07-04)
 */

import { ThemeManager, THEMES, deriveTokens, ThemeTokens, ThemeConfig } from "../common/ThemeManager"
import { DesignTokens } from "../common/DesignTokens"

@Component
export struct ThemeSelector {
  @StorageLink("themeIndex") currentIndex: number = 0
  @StorageLink("themeTokens") tokens: ThemeTokens = {
    bg: "#1A1A2E", surface: "#2D2B48",
    glass: "rgba(196,181,253,0.22)",
    glassBorder: "rgba(196,181,253,0.28)", glassLight: "rgba(196,181,253,0.08)",
    gradientEnd: "#3d3a5c",
    secondary: "#67E8F9", secondaryGlass: "rgba(103,232,249,0.15)",
    secondaryLight: "rgba(103,232,249,0.06)",
    textPrimary: "#F0E6FF", textMuted: "#8A82A6",
    textSecondary: "#D0C5E8",
    primary: "#C4B5FD", primaryGlass: "rgba(196,181,253,0.25)",
    primaryDark: "#6b5fa0", primaryLight: "#a89cc8",
    accentDark: "#8b5f7a",
    secondaryBg: "#4a3f5c"
  }
  @State previewTokens: ThemeTokens = this.tokens
  @State previewIndex: number = this.currentIndex
  @State selectedIndex: number = this.currentIndex
  private controller: TabsController = new TabsController()

  aboutToAppear(): void {
    this.previewTokens = this.tokens
    this.previewIndex = this.currentIndex
    this.selectedIndex = this.currentIndex
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text("选择主题")
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.tokens.textPrimary)

        Blank()

        Text("取消")
          .fontSize(14)
          .fontColor(this.tokens.textMuted)
          .onClick(() => {
            // 关闭 bindSheet - 通过回调通知父组件
          })

        Text("  确认  ")
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.tokens.secondary)
          .onClick(() => {
            if (this.selectedIndex !== this.currentIndex) {
              ThemeManager.apply(this.selectedIndex)
            }
          })
      }
      .width("100%")
      .padding({ left: 20, right: 16, top: 16, bottom: 8 })

      // 实时预览区
      Column() {
        this.buildPreview()
      }
      .margin({ top: 4, bottom: 4 })

      // 色块网格
      Scroll() {
        Grid() {
          ForEach(THEMES, (item: ThemeConfig, index: number) => {
            GridItem() {
              this.buildColorBlock(item, index)
            }
          })
        }
        .columnsTemplate("1fr 1fr 1fr")
        .columnsGap(10)
        .rowsGap(10)
        .padding({ left: 16, right: 16, top: 8, bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width("100%")
    .height("100%")
    .backgroundColor(this.tokens.surface)
    .borderRadius({ topLeft: 20, topRight: 20 })
  }

  // =============================================
  // 实时预览区 (280×160)
  // =============================================
  @Builder
  buildPreview() {
    Column() {
      // 模拟毛玻璃卡片
      Column() {
        Row() {
          Text("预览")
            .fontSize(12)
            .fontColor(this.previewTokens.textMuted)

          Blank()

          // 模拟渐变按钮
          Text("按钮")
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.previewTokens.textPrimary)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(DesignTokens.RADIUS_FULL)
            .linearGradient({
              direction: GradientDirection.Right,
              colors: [
                [this.previewTokens.secondary, 0],
                [this.previewTokens.secondary, 1]
              ]
            })
        }
        .width("100%")
        .padding(6)

        Divider()
          .color(this.previewTokens.glassBorder)
          .width("100%")

        // 模拟文字块
        Column() {
          Row() {
            Text("主标题文字")
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.previewTokens.textPrimary)
          }
          .width("100%")

          Row() {
            Text("弱化说明文字")
              .fontSize(10)
              .fontColor(this.previewTokens.textMuted)
          }
          .width("100%")
          .margin({ top: 2 })
        }
        .width("100%")
        .padding(6)
        .alignItems(HorizontalAlign.Start)
      }
      .width(240)
      .padding(6)
      .borderRadius(DesignTokens.RADIUS_LG)
      .backgroundColor(this.previewTokens.glass)
      .border({ width: 1, color: this.previewTokens.glassBorder })

      // 主题名标签
      Row() {
        Text(`${THEMES[this.previewIndex].name}`)
          .fontSize(12)
          .fontColor(this.previewTokens.textPrimary)
      }
      .margin({ top: 8 })
    }
    .width(280)
    .height(160)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .borderRadius(DesignTokens.RADIUS_LG)
    .backgroundColor(this.previewTokens.bg)
    .border({ width: 1, color: this.previewTokens.glassBorder })
  }

  // =============================================
  // 单个色块
  // =============================================
  @Builder
  buildColorBlock(item: ThemeConfig, index: number) {
    Column() {
      // A色纯色块
      Stack() {
        Column()
          .width("100%")
          .height(64)
          .borderRadius(DesignTokens.RADIUS_LG)
          .backgroundColor(item.primary)

        // 右下角 B色小圆点
        Column()
          .width(16)
          .height(16)
          .borderRadius(8)
          .backgroundColor(item.secondary)
          .position({ right: 6, bottom: 6 })

        // 选中态高亮边框
        if (this.selectedIndex === index) {
          Column()
            .width("100%")
            .height(64)
            .borderRadius(DesignTokens.RADIUS_LG)
            .border({ width: 2.5, color: this.tokens.textPrimary })
            .scale({ x: 1.05, y: 1.05 })
        }
      }
      .width("100%")
      .height(64)

      // 主题名
      Text(item.name)
        .fontSize(11)
        .fontColor(this.selectedIndex === index ? this.tokens.secondary : this.tokens.textMuted)
        .margin({ top: 4 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width("100%")
    .padding(4)
    .borderRadius(DesignTokens.RADIUS_MD)
    .onClick(() => {
      this.selectedIndex = index
      const cfg = THEMES[index]
      this.previewTokens = deriveTokens(cfg.primary, cfg.secondary, cfg.name)
      this.previewIndex = index
    })
    .animation({ duration: 200, curve: Curve.EaseOut })
  }
}
