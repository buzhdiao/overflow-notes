/**
 * CircularGallery.ets — 3D 弧形画廊组件 v6（原生 ArkUI）
 *
 * 架构：
 * - 预计算 @State cardTransforms[] 驱动 UI
 * - 每张卡片内置 ExpandCard 气泡扩展效果
 * - setInterval 平滑吸附 + rotateZ 倾斜
 */

import { GalleryItem } from './types/WebGLTypes';

// ── 接口定义 ──

interface CardTransform {
  translateX: number;
  translateY: number;
  scale: number;
  rotateZ: number;
  opacity: number;
  zIndex: number;
}

interface CardExpandData {
  bgColor: string;
  circleColor: string;
  title: string;
  revealText: string;
  icon?: string;
  icons?: string[];
}

// ── 子组件：带气泡扩展效果的画廊卡片 ──

@Component
struct GalleryExpandCard {
  @Prop item: GalleryItem = { image: '', text: '' }
  @Prop transformData: CardTransform = { translateX: 0, translateY: 0, scale: 1, rotateZ: 0, opacity: 1, zIndex: 0 }
  @Prop cardWidth: number = 280
  @Prop cardHeight: number = 380
  @Prop cardBorderRadius: number = 16
  @Prop cardTextColor: string = '#ffffff'
  @Prop expandBgColor: string = '#a78bfa'
  @Prop expandCircleColor: string = '#c4b5fd'
  @Prop expandRevealText: string = ''
  @Prop expandIcon: string = ''
  @Prop expandIcons: string[] = []

  @State isExpanded: boolean = false

  private animDuration: number = 500

  private toggleExpand(): void {
    animateTo({ duration: this.animDuration, curve: Curve.EaseInOut }, () => {
      this.isExpanded = !this.isExpanded
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 主卡片背景
      Column()
        .width(this.cardWidth)
        .height(this.cardHeight)
        .borderRadius(this.cardBorderRadius)
        .backgroundColor(this.expandBgColor)

      // 左上角圆形（膨胀覆盖）
      Column()
        .width(this.isExpanded ? this.cardWidth * 1.4 : this.cardWidth * 0.5)
        .height(this.isExpanded ? this.cardHeight * 1.4 : this.cardHeight * 0.45)
        .borderRadius(999)
        .backgroundColor(this.expandCircleColor)
        .position({
          x: this.isExpanded ? -this.cardWidth * 0.2 : -this.cardWidth * 0.25,
          y: this.isExpanded ? -this.cardHeight * 0.2 : -this.cardHeight * 0.4
        })

      // 右下角圆形（移入 + 变方形）
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(this.isExpanded ? this.cardWidth : this.cardWidth * 0.6)
          .height(this.isExpanded ? this.cardHeight : this.cardHeight * 0.45)
          .borderRadius(this.isExpanded ? 0 : 999)
          .backgroundColor(this.expandCircleColor)

        Scroll() {
          Text(this.expandRevealText)
            .fontSize(14)
            .fontColor('#ffffff')
            .fontWeight(FontWeight.Medium)
            .textAlign(TextAlign.Center)
            .lineHeight(22)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        }
        .width(this.isExpanded ? this.cardWidth : this.cardWidth * 0.6)
        .height(this.isExpanded ? this.cardHeight : this.cardHeight * 0.45)
        .opacity(this.isExpanded ? 1 : 0)
        .animation({ duration: this.animDuration, curve: Curve.EaseInOut })
      }
      .position({
        x: this.isExpanded ? 0 : this.cardWidth * 0.4 + this.cardWidth * 0.25,
        y: this.isExpanded ? 0 : this.cardHeight * 0.55 + this.cardHeight * 0.4
      })

      // 初始文字 + 图标
      Column({ space: 8 }) {
        if (this.expandIcons.length > 0) {
          Row({ space: 10 }) {
            ForEach(this.expandIcons, (iconPath: string) => {
              Image($rawfile(iconPath))
                .width(36)
                .height(36)
                .objectFit(ImageFit.Contain)
            }, (iconPath: string) => iconPath)
          }
        } else if (this.expandIcon.length > 0) {
          Image($rawfile(this.expandIcon))
            .width(50)
            .height(50)
            .objectFit(ImageFit.Contain)
        }
        Text(this.item.text)
          .fontSize(20)
          .fontColor('#ffffff')
          .fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center)
          .textCase(TextCase.UpperCase)
      }
      .alignItems(HorizontalAlign.Center)
      .opacity(this.isExpanded ? 0 : 1)
      .animation({ duration: this.animDuration, curve: Curve.EaseInOut })
    }
    .width(this.cardWidth)
    .height(this.cardHeight)
    .borderRadius(this.cardBorderRadius)
    .clip(true)
    .shadow({
      radius: 20,
      color: 'rgba(0,0,0,0.4)',
      offsetX: 0,
      offsetY: 10
    })
    .position({
      x: this.transformData.translateX,
      y: this.transformData.translateY
    })
    .scale({
      x: this.transformData.scale,
      y: this.transformData.scale
    })
    .rotate({
      angle: this.transformData.rotateZ,
      centerX: this.cardWidth / 2,
      centerY: this.cardHeight / 2
    })
    .opacity(this.transformData.opacity)
    .zIndex(this.transformData.zIndex)
    .onClick(() => {
      this.toggleExpand()
    })
  }
}

// ── 主组件 ──

@Component
export struct CircularGallery {
  @Prop items: GalleryItem[] = []
  @Prop bend: number = 3
  @Prop textColor: string = '#ffffff'
  @Prop borderRadiusValue: number = 0.05
  @Prop scrollSpeed: number = 2
  @Prop scrollEase: number = 0.05

  @State scrollOffset: number = 0
  @State containerWidth: number = 0
  @State containerHeight: number = 0
  @State cardTransforms: CardTransform[] = []
  @State displayItems: GalleryItem[] = []
  @State expandDataList: CardExpandData[] = []

  private isDragging: boolean = false
  private dragStartX: number = 0
  private dragStartOffset: number = 0
  private velocity: number = 0
  private intervalId: number = -1

  private readonly cardWidth: number = 280
  private readonly cardHeight: number = 380
  private readonly cardGap: number = 20

  // 默认气泡配色（可按需扩展）
  private expandColors: CardExpandData[] = [
    { bgColor: '#a78bfa', circleColor: '#c4b5fd', title: '', revealText: '详细数据 ✨' },
    { bgColor: '#60a5fa', circleColor: '#93c5fd', title: '', revealText: '更多内容 📊' },
    { bgColor: '#f472b6', circleColor: '#f9a8d4', title: '', revealText: '精彩继续 🎨' },
    { bgColor: '#34d399', circleColor: '#6ee7b7', title: '', revealText: '点击查看 🔍' },
    { bgColor: '#fbbf24', circleColor: '#fde68a', title: '', revealText: '发现更多 💡' },
    { bgColor: '#f87171', circleColor: '#fca5a5', title: '', revealText: '惊喜不断 🎉' }
  ]

  // ── 数学辅助 ──

  private sign(x: number): number {
    if (x > 0) return 1;
    if (x < 0) return -1;
    return 0;
  }

  private computeTransform(index: number): CardTransform {
    const totalWidth: number = this.cardWidth + this.cardGap;
    const centerX: number = this.containerWidth / 2;
    const cardCenterX: number = index * totalWidth - this.scrollOffset + this.cardWidth / 2;
    const dist: number = (cardCenterX - centerX) / Math.max(centerX, 1);

    const H: number = this.containerWidth / 2;
    const B_abs: number = Math.abs(this.bend * 50);
    const R: number = B_abs > 1 ? (H * H + B_abs * B_abs) / (2 * B_abs) : 99999;
    const effectiveX: number = Math.min(Math.abs(dist * H), H);
    const arc: number = R - Math.sqrt(R * R - effectiveX * effectiveX);
    const translateY: number = (this.containerHeight - this.cardHeight) / 2 - 30 + (this.bend > 0 ? arc : -arc);

    const scale: number = 1 - Math.abs(dist) * 0.15;
    const opacity: number = Math.max(0.4, 1 - Math.abs(dist) * 0.6);

    const angle: number = B_abs > 1 ? Math.asin(Math.min(effectiveX / R, 1.0)) * (180 / Math.PI) * 0.3 : 0;
    const rotateZ: number = this.bend > 0
      ? -this.sign(dist) * angle
      : this.sign(dist) * angle;

    return {
      translateX: cardCenterX - this.cardWidth / 2,
      translateY: translateY,
      scale: scale,
      rotateZ: rotateZ,
      opacity: opacity,
      zIndex: Math.round((1 - Math.abs(dist)) * 100)
    };
  }

  private updateTransforms(): void {
    const transforms: CardTransform[] = [];
    for (let i: number = 0; i < this.displayItems.length; i++) {
      transforms.push(this.computeTransform(i));
    }
    this.cardTransforms = transforms;
  }

  // ── 生命周期 ──

  aboutToAppear(): void {
    this.displayItems = this.items.concat(this.items);
    // 预计算 expandColors：优先用 item 自带数据，否则用默认配色
    const expandList: CardExpandData[] = [];
    for (let i: number = 0; i < this.displayItems.length; i++) {
      const item: GalleryItem = this.displayItems[i];
      const defaultColor: CardExpandData = this.expandColors[i % this.expandColors.length];
      expandList.push({
        bgColor: item.expandBgColor ?? defaultColor.bgColor,
        circleColor: item.expandCircleColor ?? defaultColor.circleColor,
        title: item.text,
        revealText: item.expandRevealText ?? defaultColor.revealText,
        icon: item.icon ?? '',
        icons: item.icons ?? []
      });
    }
    this.expandDataList = expandList;
    this.updateTransforms();
  }

  aboutToDisappear(): void {
    if (this.intervalId !== -1) {
      clearInterval(this.intervalId);
    }
  }

  // ── 平滑吸附 ──

  private smoothSnapTo(target: number): void {
    if (this.intervalId !== -1) {
      clearInterval(this.intervalId);
    }

    const start: number = this.scrollOffset;
    const distance: number = target - start;
    const duration: number = 300;
    const startTime: number = Date.now();

    this.intervalId = setInterval(() => {
      const elapsed: number = Date.now() - startTime;
      const progress: number = Math.min(elapsed / duration, 1.0);
      const ease: number = 1 - (1 - progress) * (1 - progress);
      this.scrollOffset = start + distance * ease;
      this.updateTransforms();

      if (progress >= 1.0) {
        this.scrollOffset = target;
        this.updateTransforms();
        clearInterval(this.intervalId);
        this.intervalId = -1;
      }
    }, 16);
  }

  // ── UI 构建 ──

  build() {
    Stack() {
      // 画廊容器（不裁剪，允许气泡溢出）
      Stack() {
        ForEach(
          this.displayItems,
          (item: GalleryItem, index: number) => {
            GalleryExpandCard({
              item: item,
              transformData: this.cardTransforms[index] ?? {
                translateX: 0, translateY: 0, scale: 1, rotateZ: 0, opacity: 1, zIndex: 0
              },
              cardWidth: this.cardWidth,
              cardHeight: this.cardHeight,
              cardBorderRadius: this.borderRadiusValue * this.cardWidth,
              cardTextColor: this.textColor,
              expandBgColor: (this.expandDataList[index] ?? { bgColor: '#a78bfa', circleColor: '#c4b5fd', title: '', revealText: '' }).bgColor,
              expandCircleColor: (this.expandDataList[index] ?? { bgColor: '#a78bfa', circleColor: '#c4b5fd', title: '', revealText: '' }).circleColor,
              expandRevealText: (this.expandDataList[index] ?? { bgColor: '#a78bfa', circleColor: '#c4b5fd', title: '', revealText: '' }).revealText,
              expandIcon: (this.expandDataList[index] ?? { bgColor: '#a78bfa', circleColor: '#c4b5fd', title: '', revealText: '' }).icon ?? '',
              expandIcons: (this.expandDataList[index] ?? { bgColor: '#a78bfa', circleColor: '#c4b5fd', title: '', revealText: '' }).icons ?? []
            })
          },
          (item: GalleryItem, index: number) => index.toString()
        )
      }
      .width('100%')
      .height('100%')
      .gesture(
        PanGesture()
          .onActionStart((event: GestureEvent) => {
            this.isDragging = true;
            this.dragStartX = event.fingerList[0].localX;
            this.dragStartOffset = this.scrollOffset;
            this.velocity = 0;
            if (this.intervalId !== -1) {
              clearInterval(this.intervalId);
              this.intervalId = -1;
            }
          })
          .onActionUpdate((event: GestureEvent) => {
            if (!this.isDragging) return;
            const deltaX: number = this.dragStartX - event.fingerList[0].localX;
            this.scrollOffset = this.dragStartOffset + deltaX * this.scrollSpeed * 0.35;
            this.velocity = -event.offsetX * 0.35;

            const maxScroll: number = Math.max(0, this.displayItems.length * (this.cardWidth + this.cardGap) - this.containerWidth);
            if (this.scrollOffset < 0) {
              this.scrollOffset = 0;
            }
            if (this.scrollOffset > maxScroll) {
              this.scrollOffset = maxScroll;
            }

            this.updateTransforms();
          })
          .onActionEnd(() => {
            this.isDragging = false;
            this.velocity = 0;
            // 吸附到最近的卡片（平滑过渡）
            const totalWidth: number = this.cardWidth + this.cardGap;
            const nearestIndex: number = Math.round(this.scrollOffset / totalWidth);
            const snapped: number = nearestIndex * totalWidth;
            const maxScroll: number = Math.max(0, this.displayItems.length * totalWidth - this.containerWidth);
            const target: number = Math.max(0, Math.min(snapped, maxScroll));
            this.smoothSnapTo(target);
          })
      )
      .onAreaChange((_old: Area, newArea: Area) => {
        this.containerWidth = newArea.width as number;
        this.containerHeight = newArea.height as number;
        this.updateTransforms();
      })

      // 提示
      Text('← 左右滑动 · 点击展开 →')
        .fontSize(12)
        .fontColor('rgba(255,255,255,0.3)')
        .position({ x: '50%', y: '90%' })
        .translate({ x: '-50%' })
    }
    .width('100%')
    .height('100%')
  }
}
