import { router } from '@kit.ArkUI'

@Entry
@Component
struct SplashPage {
  @State fadeOpacity: number = 0

  build() {
    Stack() {
      Column() {
        Text('Overflow Notes')
          .fontSize(46)
          .fontWeight(FontWeight.Bold)
          .fontFamily('Nunito')
          .fontColor('#FFFFFF')
          .opacity(this.fadeOpacity)

        Text('from')
          .fontSize(20)
          .fontWeight(FontWeight.Normal)
          .fontFamily('Nunito')
          .fontColor('#FFFFFF')
          .opacity(this.fadeOpacity * 0.8)
          .margin({ top: 16 })

        Text('Overflow AI')
          .fontSize(30)
          .fontWeight(FontWeight.Medium)
          .fontFamily('Nunito')
          .fontColor('#FFFFFF')
          .opacity(this.fadeOpacity * 0.9)
          .margin({ top: 8 })
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#fc4450')
    .onAppear(() => {
      animateTo({
        duration: 800,
        curve: Curve.EaseOut
      }, () => {
        this.fadeOpacity = 1
      })

      setTimeout(() => {
        router.replaceUrl({ url: 'pages/Index' })
      }, 3000)
    })
  }
}
