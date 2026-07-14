/**
 * 溢出笔记 — 首页 Index v3.0
 * D10-11: Spotify风格首页升级（Hero重写 + 搜索栏毛玻璃 + 笔记卡片标签）
 */

import { router, UIContext } from '@kit.ArkUI'
import { webview } from '@kit.ArkWeb'
import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import util from '@ohos.util'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { Note, NoteListItem } from '../model/NoteModel'
import { DesignTokens as DT } from '../common/DesignTokens'
import { IconTokens as I } from '../common/IconTokens'
import { ExpandableNav } from '../components/ExpandableNav'
import { RoseSpinner } from '../components/RoseSpinner'
import { LoadingAnimSelector } from '../components/LoadingAnimSelector'
import { NoteCardItem } from '../components/NoteCardItem'
import { ProfileCard } from '../components/ProfileCard'
import { ThemeSelector } from '../components/ThemeSelector'
import { ThemeManager, ThemeTokens } from '../common/ThemeManager'
import { SafeAreaHelper } from '../common/SafeAreaHelper'

// ── 彩色边框配色方案 ──
interface BorderColors {
  a: string;
  b: string;
  c: string;
}

interface HeroAnimItem {
  type: string;
  file: string;
}
const BORDER_SCHEMES: BorderColors[] = [
  { a: '#c4b5fd', b: '#67e8f9', c: '#f472b6' },  // purple-cyan-pink
  { a: '#fbbf24', b: '#f97316', c: '#ef4444' },  // gold-orange-red
  { a: '#34d399', b: '#67e8f9', c: '#a78bfa' },  // green-cyan-violet
  { a: '#f472b6', b: '#c4b5fd', c: '#67e8f9' },  // pink-purple-cyan
]

// ── 预设卡片数据 ──
interface PresetCard {
  title: string;
  preview: string;
  time: string;
  tag: string;
  image: string;
  overlay: string;
}

const PRESET_CARDS: PresetCard[] = [
  {
    title: '我的第一篇笔记',
    preview: '在安静的夜晚,伴着轻柔的音乐写下今天的灵感。溢出笔记让记录变成一种享受。',
    time: '2小时前',
    tag: '笔记',
    image: 'scenes/mountain-forest.png',
    overlay: 'rgba(107,140,100,0.15)'
  },
  {
    title: '周末灵感清单',
    preview: '整理本周收集的设计参考与配色方案,准备用于下一个卡片模板。',
    time: '昨天',
    tag: '卡片',
    image: 'scenes/sunset-city.png',
    overlay: 'rgba(180,120,80,0.15)'
  },
  {
    title: '雨声里的思考',
    preview: '听着雨声白噪音,把脑海里漂浮的想法慢慢沉淀成文字。',
    time: '3天前',
    tag: '笔记',
    image: 'scenes/ocean-dawn.png',
    overlay: 'rgba(80,130,180,0.15)'
  }
]

interface QuoteItem {
  text: string
  source: string
}

const QUOTES: QuoteItem[] = [
  // 电影经典
  { text: '生活就像一盒巧克力，你永远不知道下一颗是什么味道，但每一颗都值得品尝。', source: '《阿甘正传》' },
  { text: '希望是美好的，也许是人间至善，而美好的事物，是永远不会消逝的。', source: '《肖申克的救赎》' },
  { text: '如果你有梦想，就要去捍卫它，那些一事无成的人，才想告诉你你也做不到。', source: '《当幸福来敲门》' },
  { text: '我们笑着说再见，却深知再见遥遥无期，所以珍惜此刻，勇敢拥抱当下。', source: '《海上钢琴师》' },
  { text: '不管前方的路有多苦，只要方向正确，都比站在原地更接近幸福，继续走吧。', source: '《千与千寻》' },
  { text: '假如再也见不到你，祝你早安、午安、晚安，然后勇敢地走向真实的世界。', source: '《楚门的世界》' },
  { text: '不要温和地走进那个良夜，怒斥光明的消逝，拼尽全力，燃烧到最后一刻。', source: '《星际穿越》' },
  { text: '抓住当下，让你的生命不同寻常，因为我们在世上，只活一次，别辜负了。', source: '《死亡诗社》' },
  { text: '没有人的人生是完美的，但生命的每一刻，都可以是美丽的，只要你愿意看见。', source: '《美丽人生》' },
  { text: '追求卓越，成功就会在不经意间追上你，别被恐惧束缚，勇敢做自己。', source: '《三傻大闹宝莱坞》' },
  { text: 'May the force be with you.', source: '《星球大战》' },
  // 名著经典
  { text: '一个人可以被毁灭，但不能被打败，真正的勇气，是明知会输依然全力以赴。', source: '《老人与海》海明威' },
  { text: '人最宝贵的是生命，生命只有一次，不因虚度年华而悔恨，不因碌碌无为而羞愧。', source: '《钢铁是怎样炼成的》' },
  { text: '生活不能等待别人来安排，要自己去争取和奋斗，不论结果是喜是悲，值得欣慰。', source: '《平凡的世界》路遥' },
  { text: '人是为了活着本身而活着，而不是为了活着之外的任何事物，活着，就是最大的勇气。', source: '《活着》余华' },
  { text: '真正重要的东西，用眼睛是看不见的，只有用心去看，才能看得清楚明白。', source: '《小王子》圣埃克苏佩里' },
  { text: '于是我们奋力前行，却如同逆水行舟，注定要不停地退回过去，但别停止划桨。', source: '《了不起的盖茨比》' },
  { text: '为你，千千万万遍。每个人心中都有一只风筝，勇敢去追，才能赎回自己的灵魂。', source: '《追风筝的人》' },
  { text: '勇敢是，当你还未开始就已知道自己会输，可你依然要去做，并且坚持到底。', source: '《杀死一只知更鸟》' },
  { text: '满地都是六便士，他却抬头看见了月亮，别让世俗淹没了你心中的诗和远方。', source: '《月亮与六便士》毛姆' },
  { text: '我步入丛林，因为我希望生活得有意义，活得深刻，吸取生命中所有的精华。', source: '《瓦尔登湖》梭罗' },
  // 小说经典
  { text: '决定我们成为什么样人的，不是我们的能力，而是我们的选择，选择善良与勇敢。', source: '《哈利·波特》J.K.罗琳' },
  { text: '当你真心渴望某样东西时，整个宇宙都会联合起来，帮助你完成心愿，相信它。', source: '《牧羊少年奇幻之旅》' },
  { text: '地图是一张白纸，这当然很伤脑筋，但正因为是白纸，才可以随心所欲描绘。', source: '《解忧杂货店》东野圭吾' },
  { text: '世上有两样东西不可直视，一是太阳，二是人心，但请相信，光始终存在。', source: '《白夜行》东野圭吾' },
  { text: '迷失的人迷失了，相逢的人会再相逢，不必强求，该来的总会来，该走的留不住。', source: '《挪威的森林》村上春树' },
  { text: '人生是围城，城外的人想进去，城里的人想出来，但每一次选择，都是成长的印记。', source: '《围城》钱钟书' },
  { text: '一个人的头脑越深刻，越有独创性，就越会发现那些懒惰的头脑永远不会发现的奇异。', source: '《红与黑》司汤达' },
  { text: '将感情埋藏得太深有时是件坏事，勇敢表达爱意，别让骄傲与偏见错过了幸福。', source: '《傲慢与偏见》简·奥斯汀' },
  { text: '生命中真正重要的不是你遭遇了什么，而是你记住了哪些事，又是如何铭记的。', source: '《百年孤独》马尔克斯' },
  { text: '明天又是新的一天，无论今天多糟糕，太阳照常升起，希望永远在前方等待。', source: '《飘》玛格丽特·米切尔' },
  // 中国古典文学
  { text: '三人行，必有我师焉。择其善者而从之，其不善者而改之，终身学习，日日精进。', source: '《论语》孔子' },
  { text: '千里之行，始于足下。再远的路，也要从脚下第一步开始，别怕慢，只怕站。', source: '《道德经》老子' },
  { text: '人固有一死，或重于泰山，或轻于鸿毛，用之所趋异也，活出生命的重量与意义。', source: '《史记》司马迁' },
  { text: '宠辱不惊，闲看庭前花开花落；去留无意，漫随天外云卷云舒，心自在，天地宽。', source: '《菜根谭》洪应明' },
  { text: '世事洞明皆学问，人情练达即文章，在复杂世界里保持清醒，也是一种难得的智慧。', source: '《红楼梦》曹雪芹' },
]

@Entry
@Component
struct Index {
  @State notes: NoteListItem[] = []
  @State currentIndex: number = 0
  @State encouragementIndex: number = 0
  @State encouragementOpacity: number = 1
  @State searchFocused: boolean = false
  @State searchText: string = ''
  @State isSearching: boolean = false
  @State searchResultCount: number = 0
  @State cardCount: number = 0
  @State templateCount: number = 10
  @State todayCount: number = 0
  @State pressedIndex: number = -1
  @State showCardMenu: boolean = false
  @State cardMenuIndex: number = -1
  @State showNoteMenu: boolean = false
  @State noteMenuId: number = -1
  @State noteMenuTitle: string = ''
  @State showProfile: boolean = false
  @StorageLink('themeTokens') tokens: ThemeTokens = {
    bg: '#1A1A2E', surface: '#2D2B48',
    glass: 'rgba(196,181,253,0.22)', glassBorder: 'rgba(196,181,253,0.28)',
    glassLight: 'rgba(196,181,253,0.08)', gradientEnd: '#3d3a5c',
    secondary: '#67E8F9', secondaryGlass: 'rgba(103,232,249,0.15)',
    secondaryLight: 'rgba(103,232,249,0.06)',
    textPrimary: '#F0E6FF', textMuted: '#8A82A6',
    textSecondary: '#D0C5E8',
    primary: '#C4B5FD', primaryGlass: 'rgba(196,181,253,0.25)',
    primaryDark: '#6b5fa0', primaryLight: '#a89cc8',
    accentDark: '#8b5f7a',
    secondaryBg: '#4a3f5c'
  }
  @State showThemeSelector: boolean = false
  @State showAnimSelector: boolean = false
  @Watch('onAnimIndexChanged') @State selectedAnimIndex: number = 0


  private HERO_ANIMS: HeroAnimItem[] = [
    { type: 'curve', file: 'rose' },
    { type: 'curve', file: 'heartWave' },
    { type: 'curve', file: 'lissajous' },
    { type: 'curve', file: 'roseOrbit' },
    { type: 'lottie', file: 'home_element' },
    { type: 'lottie', file: 'orange_ballerina' },
    { type: 'lottie', file: 'yay_jump' },
    { type: 'lottie', file: 'cool' },
    { type: 'lottie', file: 'sliding_quad_cubes' },
    { type: 'lottie', file: 'euro_2024_logo' },
    { type: 'lottie', file: 'dice_roll' },
    { type: 'lottie', file: 'doodle_404' },
    { type: 'lottie', file: 'coming_soon' },
    { type: 'lottie', file: 'cute_mascot' },
    { type: 'lottie', file: 'like_a_boss' },
    { type: 'lottie', file: 'love_is_blind' },
    { type: 'lottie', file: 'spooky_ghost' },
    { type: 'lottie', file: 'sushi' },
  ]
  private heroController: webview.WebviewController = new webview.WebviewController()
  private heroPageReady: boolean = false
  private animReady: boolean = false
  @State heroAnimType: string = 'curve'
  @State heroAnimFile: string = 'rose'
  private db = DatabaseHelper.getInstance()
  private sessionId: number = -1  // 当前学习会话 ID
  @State statusBarHeight: number = 44
  private uiContext: UIContext = this.getUIContext()
  private searchTimer: number = -1

    private onAnimIndexChanged(): void {
    const anim = this.HERO_ANIMS[this.selectedAnimIndex]
    console.info('[DEX] onAnimIndexChanged: idx=' + this.selectedAnimIndex + ' type=' + anim.type + ' file=' + anim.file)
    const typeChanged = this.heroAnimType !== anim.type
    console.info('[DEX] typeChanged=' + typeChanged + ' heroAnimType=' + this.heroAnimType + ' heroPageReady=' + this.heroPageReady)
    this.heroAnimType = anim.type
    this.heroAnimFile = anim.file
    // 持久化选择 — 不依赖 WebView 状态，跨类型切换也能保存
    if (this.animReady) {
      const idx = this.selectedAnimIndex
      preferences.getPreferences(getContext(this), 'hero_anim').then((pref) => {
        pref.putSync('selectedAnimIndex', idx)
        pref.flushSync()
      })
    }
    if (typeChanged) {
      this.heroPageReady = false
      console.info('[DEX] type changed, heroPageReady=false, waiting for onPageEnd')
      return
    }
    if (!this.heroPageReady) {
      console.info('[DEX] heroPageReady=false, skipping')
      return
    }
    if (anim.type === 'curve') {
      console.info('[DEX] calling setCurve: ' + anim.file)
      this.heroController.runJavaScript("setCurve('" + anim.file + "')")
    } else {
      console.info('[DEX] calling loadHeroLottie: ' + anim.file)
      this.loadHeroLottie(anim.file)
    }
  }

  async aboutToAppear(): Promise<void> {
    this.uiContext.getFont().registerFont({
      familyName: 'overflow-icons',
      familySrc: $rawfile('fonts/overflow-icons.ttf')
    })
    this.loadNotes()
    this.loadTodayCount()
    // 动态获取状态栏高度
    SafeAreaHelper.getStatusBarHeight(getContext(this)).then((h: number) => {
      this.statusBarHeight = h
    })
    // ?????????
    try {
      let pref = await preferences.getPreferences(getContext(this), 'hero_anim')
      let saved = await pref.get('selectedAnimIndex', 0) as number
      if (saved > 0) {
        this.selectedAnimIndex = saved
      }
      this.animReady = true
    } catch (e) {
      this.animReady = true
    }
    // 加载上次的名言索引
    try {
      let quotePref = await preferences.getPreferences(getContext(this), 'hero_anim')
      let savedQuote = await quotePref.get('quoteIndex', 0) as number
      if (savedQuote >= 0 && savedQuote < QUOTES.length) {
        this.encouragementIndex = savedQuote
      }
    } catch (_e) {}
    // 鼓励文案轮换定时器
    setInterval(() => {
      this.encouragementOpacity = 0
      setTimeout(() => {
        let next = Math.floor(Math.random() * QUOTES.length)
        while (next === this.encouragementIndex && QUOTES.length > 1) {
          next = Math.floor(Math.random() * QUOTES.length)
        }
        this.encouragementIndex = next
        this.encouragementOpacity = 1
        // 保存当前索引
        try {
          preferences.getPreferences(getContext(this), 'hero_anim').then((pref) => {
            pref.putSync('quoteIndex', next)
            pref.flushSync()
          })
        } catch (_e) {}
      }, 400)
    }, 180000)
  }

  onPageShow(): void {
    this.loadNotes()
    this.loadTodayCount()
    // 开始学习会话
    this.db.startSession().then((id: number) => {
      this.sessionId = id
    })
  }

  onPageHide(): void {
    // 结束学习会话
    if (this.sessionId >= 0) {
      this.db.endSession(this.sessionId)
      this.sessionId = -1
    }
  }

  async loadNotes(): Promise<void> {
    try {
      const allNotes = await this.db.getAllNotes()
      // 用展开运算符创建新数组引用，强制触发 ForEach 重渲染
      this.notes = [...allNotes.map(n => NoteListItem.fromNote(n))]
      this.cardCount = this.notes.length
      console.info('[Index] loadNotes: loaded', this.notes.length, 'notes')
    } catch (e) {
      console.error('[OverflowNotes] Index loadNotes error:', JSON.stringify(e))
    }
  }

  async loadTodayCount(): Promise<void> {
    try {
      const count = await this.db.getTodayCount()
      this.todayCount = count
    } catch (e) {
      console.error('[OverflowNotes] Index loadTodayCount error:', JSON.stringify(e))
    }
  }

  onSearchChange(value: string): void {
    this.searchText = value
    clearTimeout(this.searchTimer)
    if (value.trim().length > 0) {
      this.searchTimer = setTimeout(() => { this.performSearch() }, 300)
    } else {
      this.isSearching = false
      this.loadNotes()
    }
  }

  async performSearch(): Promise<void> {
    if (this.searchText.trim().length === 0) {
      this.isSearching = false
      this.loadNotes()
      return
    }
    try {
      const results = await this.db.searchNotes(this.searchText.trim())
      this.notes = results.map(n => NoteListItem.fromNote(n))
      this.cardCount = this.notes.length
      this.searchResultCount = this.notes.length
      this.isSearching = true
    } catch (e) {
      console.error('[OverflowNotes] Index search error:', JSON.stringify(e))
    }
  }

  clearSearch(): void {
    this.searchText = ''
    this.isSearching = false
    this.loadNotes()
  }

  getGreeting(): string {
    const hour = new Date().getHours()
    if (hour >= 6 && hour < 12) return '早上好'
    else if (hour >= 12 && hour < 18) return '下午好'
    else return '晚上好'
  }

  formatToday(): string {
    const d = new Date()
    const y = d.getFullYear()
    const m = String(d.getMonth() + 1).padStart(2, '0')
    const day = String(d.getDate()).padStart(2, '0')
    return y + '.' + m + '.' + day
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {


      // ═══ 底层：v0 暖紫渐变背景 ═══
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            [this.tokens.bg, 0.0],
            [this.tokens.surface, 0.3],
            [this.tokens.gradientEnd, 1.0]
          ]
        })

      // ═══ 内容层 ═══
      Scroll() {
        Column() {
          // ── 主题 & "我的"按钮 ──
          Row() {
            Text('主题')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('rgba(255, 255, 255, 0.8)')
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .borderRadius(DT.RADIUS_FULL)
              .backgroundColor(this.tokens.secondaryGlass)
              .backgroundBlurStyle(BlurStyle.BACKGROUND_THIN, { scale: 2.0 })
              .border({ width: 1, color: this.tokens.secondaryGlass })
              .onClick(() => { this.showThemeSelector = true })
              .bindSheet($$this.showThemeSelector, this.themeSelectorSheet, {
                height: '75%',
                backgroundColor: Color.Transparent,
                showClose: false,
                dragBar: false,
                onDisappear: () => {
                  this.heroController.runJavaScript("setCurveColor('" + this.tokens.secondary + "')")
                }
              })
            Blank()
            Text('我的')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('rgba(255, 255, 255, 0.8)')
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .borderRadius(DT.RADIUS_FULL)
              .backgroundColor(this.tokens.secondaryGlass)
              .backgroundBlurStyle(BlurStyle.BACKGROUND_THIN, { scale: 2.0 })
              .border({ width: 1, color: this.tokens.secondaryGlass })
              .onClick(() => { this.showProfile = true })
          }
          .width('100%')
          .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG })

          this.buildHeroArea()
          this.buildSearchBar()
          this.buildRecentCards()
        }
        .width('100%')
        .padding({ top: this.statusBarHeight + 12, bottom: 100 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      // ═══ 预设卡片长按菜单 overlay ═══
      if (this.showCardMenu && this.cardMenuIndex >= 0 && this.cardMenuIndex < PRESET_CARDS.length) {
        // 蒙层
        Column()
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
          .backgroundColor('rgba(0, 0, 0, 0.45)')
          .onClick(() => {
            this.showCardMenu = false
            this.cardMenuIndex = -1
          })

        // 菜单卡片（玻璃质感）
        Column() {
          Text(PRESET_CARDS[this.cardMenuIndex].title)
            .fontSize(12)
            .fontColor(this.tokens.textMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ bottom: 10 })

          // 自定义卡片
          Row() {
            Text(I.CARD)
              .fontFamily(I.FONT_FAMILY)
              .fontSize(14)
              .fontColor(this.tokens.secondary)
            Text('自定义卡片')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.tokens.textPrimary)
              .margin({ left: 12 })
          }
          .width(180)
          .height(46)
          .padding({ left: 16, right: 16 })
          .borderRadius(12)
          .backgroundColor(this.tokens.glassLight)
          .onClick(() => {
            this.showCardMenu = false
            this.cardMenuIndex = -1
            router.pushUrl({ url: 'pages/CardStudioPage' })
          })

          Divider().color('rgba(255,255,255,0.06)').width('80%').margin({ top: 4, bottom: 4 })

          // 创建为笔记
          Row() {
            Text(I.NOTE)
              .fontFamily(I.FONT_FAMILY)
              .fontSize(14)
              .fontColor(this.tokens.secondary)
            Text('创建为笔记')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.tokens.secondary)
              .margin({ left: 12 })
          }
          .width(180)
          .height(46)
          .padding({ left: 16, right: 16 })
          .borderRadius(12)
          .backgroundColor(this.tokens.secondaryGlass)
          .onClick(async () => {
            this.showCardMenu = false
            const card = PRESET_CARDS[this.cardMenuIndex]
            this.cardMenuIndex = -1
            if (card) {
              const noteId = await this.db.createNote({
                title: card.title,
                content: card.preview
              })
              router.pushUrl({ url: 'pages/NoteEditorPage', params: { noteId: noteId } })
            }
          })
        }
        .width(200)
        .padding({ top: 14, bottom: 14, left: 10, right: 10 })
        .borderRadius(18)
        .backgroundColor('rgba(22, 19, 50, 0.92)')
        .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 4.0 })
        .shadow({ radius: 32, color: 'rgba(0, 0, 0, 0.5)', offsetY: 8 })
        .shadow({ radius: 8, color: this.tokens.glassLight, offsetY: 0 })
        .border({ width: 1, color: this.tokens.glass })
        .position({ x: '50%', y: '50%' })
        .translate({ x: '-50%', y: '-50%' })
        .animation({ duration: 250, curve: Curve.EaseOut })
      }

      // ═══ 笔记长按菜单 overlay ═══
      if (this.showNoteMenu && this.noteMenuId > 0) {
        // 蒙层
        Column()
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
          .backgroundColor('rgba(0, 0, 0, 0.45)')
          .onClick(() => {
            this.showNoteMenu = false
            this.noteMenuId = -1
            this.noteMenuTitle = ''
          })

        // 菜单卡片
        Column() {
          Text(this.noteMenuTitle)
            .fontSize(12)
            .fontColor(this.tokens.textMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ bottom: 10 })

          // 编辑笔记
          Row() {
            Text(I.PEN)
              .fontFamily(I.FONT_FAMILY)
              .fontSize(14)
              .fontColor(this.tokens.secondary)
            Text('编辑笔记')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.tokens.textPrimary)
              .margin({ left: 12 })
          }
          .width(180)
          .height(46)
          .padding({ left: 16, right: 16 })
          .borderRadius(12)
          .backgroundColor(this.tokens.glassLight)
          .onClick(() => {
            const id = this.noteMenuId
            this.showNoteMenu = false
            this.noteMenuId = -1
            this.noteMenuTitle = ''
            router.pushUrl({ url: 'pages/NoteEditorPage', params: { noteId: id } })
          })

          Divider().color('rgba(255,255,255,0.06)').width('80%').margin({ top: 4, bottom: 4 })

          // 转为卡片
          Row() {
            Text(I.CARD)
              .fontFamily(I.FONT_FAMILY)
              .fontSize(14)
              .fontColor(this.tokens.secondary)
            Text('转为卡片')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.tokens.secondary)
              .margin({ left: 12 })
          }
          .width(180)
          .height(46)
          .padding({ left: 16, right: 16 })
          .borderRadius(12)
          .backgroundColor(this.tokens.secondaryGlass)
          .onClick(() => {
            const id = this.noteMenuId
            this.showNoteMenu = false
            this.noteMenuId = -1
            this.noteMenuTitle = ''
            router.pushUrl({ url: 'pages/CardStudioPage', params: { noteId: id } })
          })

          Divider().color('rgba(255,255,255,0.06)').width('80%').margin({ top: 4, bottom: 4 })

          // 删除
          Row() {
            Text(I.SHARE)
              .fontFamily(I.FONT_FAMILY)
              .fontSize(14)
              .fontColor(DT.ACCENT_DANGER)
              .rotate({ angle: 180 })
            Text('删除')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(DT.ACCENT_DANGER)
              .margin({ left: 12 })
          }
          .width(180)
          .height(46)
          .padding({ left: 16, right: 16 })
          .borderRadius(12)
          .backgroundColor('rgba(255, 107, 107, 0.08)')
          .onClick(() => {
            const id = this.noteMenuId
            this.showNoteMenu = false
            this.noteMenuId = -1
            this.noteMenuTitle = ''
            this.db.deleteNote(id).then(() => {
              this.loadNotes()
            })
          })
        }
        .width(200)
        .padding({ top: 14, bottom: 14, left: 10, right: 10 })
        .borderRadius(18)
        .backgroundColor('rgba(22, 19, 50, 0.92)')
        .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 4.0 })
        .shadow({ radius: 32, color: 'rgba(0, 0, 0, 0.5)', offsetY: 8 })
        .shadow({ radius: 8, color: this.tokens.glassLight, offsetY: 0 })
        .border({ width: 1, color: this.tokens.glass })
        .position({ x: '50%', y: '50%' })
        .translate({ x: '-50%', y: '-50%' })
        .animation({ duration: 250, curve: Curve.EaseOut })
      }

      // ═══ "我的"卡片 overlay ═══
      ProfileCard({
        visible: this.showProfile,
        onClose: () => { this.showProfile = false },
        onDataTap: () => {
          this.showProfile = false
          const noteCount = this.notes.filter((n: NoteListItem) => n.type !== 'card').length
          const cardCount = this.notes.filter((n: NoteListItem) => n.type === 'card').length
          // 一次性查好所有统计数据，全部传参
          const db = DatabaseHelper.getInstance()
          Promise.all([
            db.getTotalStudySeconds(),
            db.getStreakDays(),
            db.getWeekActiveDays()
          ]).then((results: number[]) => {
            const totalSec = results[0]
            const streak = results[1]
            const weekActive = results[2]
            const studyHours = Math.round(totalSec / 3600 * 10) / 10
            router.pushUrl({
              url: 'pages/GalleryTestPage',
              params: {
                type: 'data',
                noteCount: noteCount,
                cardCount: cardCount,
                studyHours: studyHours,
                streakDays: streak,
                weekActive: weekActive
              }
            })
          })
        },
        onMessageTap: () => {
          this.showProfile = false
          router.pushUrl({ url: 'pages/GalleryTestPage', params: { type: 'message' } })
        },
        onAboutTap: () => {
          this.showProfile = false
          router.pushUrl({ url: 'pages/GalleryTestPage', params: { type: 'about' } })
        },
        onAuthorTap: () => {
          this.showProfile = false
          router.pushUrl({ url: 'pages/GalleryTestPage', params: { type: 'author' } })
        }
      })

      // ═══ 底部展开式导航 ═══
      ExpandableNav({
        onAnimSelect: () => {
          this.showAnimSelector = true
        }
      })
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  // ── Hero 区 v3.0 ──

  // ── 加载动画选择器弹窗 ──
  @Builder
  themeSelectorSheet() {
    ThemeSelector()
  }

  @Builder
  animSelectorSheet() {
    LoadingAnimSelector({
      selectedIndex: $selectedAnimIndex,
      onConfirm: (index: number, name: string) => {
        this.selectedAnimIndex = index
        this.showAnimSelector = false
        console.info('已选择动画: ' + name + ' (index: ' + index + ')')
      }
    })
  }

  // ── 搜索栏（液态玻璃版）──
  @Builder
  buildSearchBar() {
    Stack() {
      // ── 液态玻璃底层 ──
      Column()
        .width('100%')
        .height(40)
        .borderRadius(DT.RADIUS_FULL)
        .backgroundColor(this.tokens.secondaryGlass)
        .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 4.0 })
        .saturate(this.searchFocused ? 3.0 : 2.5)
        .brightness(this.searchFocused ? 1.4 : 1.2)
        .animation({ duration: 200 })

      // ── 边缘色差：左侧紫红偏移 ──
      Column()
        .width('100%').height(40)
        .borderRadius(DT.RADIUS_FULL)
        .backgroundColor(this.tokens.glassLight)
        .offset({ x: -1.5, y: 0 })
        .opacity(this.searchFocused ? 1.0 : 0.4)
        .animation({ duration: 200 })

      // ── 边缘色差：右侧青色偏移 ──
      Column()
        .width('100%').height(40)
        .borderRadius(DT.RADIUS_FULL)
        .backgroundColor(this.tokens.secondaryLight)
        .offset({ x: 1.5, y: 0 })
        .opacity(this.searchFocused ? 1.0 : 0.4)
        .animation({ duration: 200 })

      // ── 内高光上沿 ──
      Row()
        .width('100%').height(1)
        .position({ x: 0, y: 0 })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['rgba(255, 255, 255, 0.35)', 0.0], ['rgba(255, 255, 255, 0)', 1.0]]
        })

      // ── 内高光下沿 ──
      Row()
        .width('100%').height(1)
        .position({ x: 0, y: 39 })
        .linearGradient({
          direction: GradientDirection.Top,
          colors: [['rgba(255, 255, 255, 0.15)', 0.0], ['rgba(255, 255, 255, 0)', 1.0]]
        })

      // ── 聚焦时边缘光晕 ──
      if (this.searchFocused) {
        Column()
          .width('100%').height(40)
          .borderRadius(DT.RADIUS_FULL)
          .border({ width: 1.5, color: this.tokens.secondaryGlass })
          .animation({ duration: 200 })
      }

      // 搜索栏主体
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(11)
          .fontColor([this.searchFocused ? this.tokens.primaryDark : this.tokens.primaryLight])
          .animation({ duration: 200 })

        TextInput({ placeholder: '搜索笔记...', text: this.searchText })
          .fontSize(DT.FONT_BODY)
          .fontColor(this.tokens.primaryDark)
          .placeholderColor(this.tokens.primaryLight)
          .backgroundColor(Color.Transparent)
          .border({ width: 0 })
          .layoutWeight(1)
          .onFocus(() => { this.searchFocused = true })
          .onBlur(() => { this.searchFocused = false })
          .onChange((value: string) => { this.onSearchChange(value) })
          .onSubmit(() => { this.performSearch() })

        // 搜索按钮
        Text(I.SEARCH)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(14)
          .fontColor(this.tokens.primaryDark)
          .onClick(() => { this.performSearch() })

        // 清除按钮（搜索模式时显示）
        if (this.isSearching) {
          Text(I.SEARCH)
            .fontFamily(I.FONT_FAMILY)
            .fontSize(12)
            .fontColor(this.tokens.primaryLight)
            .onClick(() => { this.clearSearch() })
        }

        // 新建笔记按钮
        Text(I.PEN)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(14)
          .fontColor(this.tokens.primaryDark)
          .onClick(() => {
            router.pushUrl({ url: 'pages/CreationCenterPage' })
          })
      }
      .width('100%')
      .height(40)
      .padding({ left: 11, right: 11 })
    }
    .width('100%')
    .height(40)
    .margin({ top: DT.SPACE_LG, bottom: DT.SPACE_MD })
    // 多层阴影（聚焦时增强，模拟玻璃「浮起」）
    .shadow({ radius: this.searchFocused ? 48 : 32, color: this.tokens.secondaryGlass, offsetY: this.searchFocused ? 12 : 8 })
    .shadow({ radius: 16, color: this.tokens.secondaryGlass, offsetY: 4 })
    .shadow({ radius: 2, color: this.tokens.secondaryGlass, offsetY: -1 })
    // 边缘高光
    .border({ width: 1.5, color: this.searchFocused ? this.tokens.secondaryGlass : this.tokens.secondaryLight })
    .animation({ duration: 200 })
    .borderRadius(DT.RADIUS_FULL)
  }
  private loadHeroLottie(fileName: string): void {
    let lottiePath = 'lottie/' + fileName + '.json'
    console.info('[DEX] loadHeroLottie START: ' + lottiePath)
    let ctx = getContext(this) as common.UIAbilityContext
    console.info('[DEX] loadHeroLottie ctx=' + (ctx ? 'ok' : 'null'))
    ctx.resourceManager.getRawFileContent(lottiePath, (err: Error, data: Uint8Array) => {
      if (err) {
        console.error('[DEX] lottie read FAIL: ' + lottiePath + ' err=' + err.message)
        return
      }
      console.info('[DEX] lottie read OK: ' + lottiePath + ' size=' + data.length)
      try {
        let td = util.TextDecoder.create('utf-8', { ignoreBOM: true })
        let json: string = td.decodeToString(data)
        console.info('[DEX] lottie decoded, jsonLen=' + json.length)
        let esc = encodeURIComponent(json)
        console.info('[DEX] lottie encoded, escLen=' + esc.length)
        this.heroController.runJavaScript(
          "injectLottieData(JSON.parse(decodeURIComponent('" + esc + "')))"
        )
        console.info('[DEX] lottie runJavaScript called')
      } catch (e) {
        console.error('[DEX] lottie inject FAIL: ' + lottiePath + ' err=' + e)
      }
    })
  }

  @Builder
  buildHeroArea() {
    Column() {
      // Rose spinner (main visual)
      if (this.heroAnimType === 'lottie') {
        Web({ src: $rawfile('home/lottie_hero.html'), controller: this.heroController })
          .width(260)
          .height(260)
          .backgroundColor(Color.Transparent)
          .borderRadius(16)
          .clip(true)
          .border({ width: 0 })
          .hitTestBehavior(HitTestMode.Transparent)
          .alignSelf(ItemAlign.Center)
          .zoomAccess(false)
          .overScrollMode(OverScrollMode.NEVER)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .onErrorReceive((event) => {
            console.error('[DEX] Web error: ' + JSON.stringify(event))
          })
          .onPageEnd(() => {
            console.info('[DEX] onPageEnd LOTTIE, file=' + this.heroAnimFile)
            this.heroPageReady = true
            this.loadHeroLottie(this.heroAnimFile)
          })
      } else {
        Web({ src: $rawfile('home/curve.html'), controller: this.heroController })
          .width(260)
          .height(260)
          .backgroundColor(Color.Transparent)
          .borderRadius(16)
          .clip(true)
          .border({ width: 0 })
          .hitTestBehavior(HitTestMode.Transparent)
          .alignSelf(ItemAlign.Center)
          .zoomAccess(false)
          .overScrollMode(OverScrollMode.NEVER)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .onPageEnd(() => {
            console.info('[DEX] onPageEnd CURVE, file=' + this.heroAnimFile)
            this.heroPageReady = true
            this.heroController.runJavaScript("setCurve('" + this.heroAnimFile + "')")
            this.heroController.runJavaScript("setCurveColor('" + this.tokens.secondary + "')")
          })
      }
      Blank().height(12)

      // Time greeting (secondary, 点击打开动画选择器)
      Text(this.getGreeting())
        .fontSize(DT.FONT_BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.tokens.textMuted)
        .letterSpacing(1)
        .padding(8)
        .bindSheet($$this.showAnimSelector, this.animSelectorSheet, {
          height: 600,
          backgroundColor: this.tokens.bg,
          dragBar: true
        })

      Blank().height(8)

      // 今日统计
      if (this.todayCount > 0) {
        Text('今天写了 ' + this.todayCount + ' 篇笔记')
          .fontSize(DT.FONT_BODY)
          .fontColor(this.tokens.textMuted)
      }

      // 名言文案（轮换）
      Column() {
        Text(QUOTES[this.encouragementIndex].text)
          .fontSize(DT.FONT_BODY)
          .fontColor(this.tokens.textSecondary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(QUOTES[this.encouragementIndex].source)
          .fontSize(DT.FONT_CAPTION)
          .fontColor(this.tokens.textSecondary)
          .opacity(0.7)
          .textAlign(TextAlign.End)
          .width('100%')
          .margin({ top: 4 })
      }
      .width('100%')
      .opacity(this.encouragementOpacity)
      .animation({ duration: 400, curve: Curve.EaseInOut })

      Blank().height(DT.SPACE_MD)

    }
    .width('100%')
    .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG })
    .alignItems(HorizontalAlign.Center)
  }

  // ── 搜索栏（液态玻璃版）──

  // ── 最近卡片区 ──
  @Builder
  buildRecentCards() {
    Column() {
      // 搜索结果提示
      if (this.isSearching) {
        Row() {
          Text('搜索「' + this.searchText + '」')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.tokens.textPrimary)
          Text(' 找到 ' + this.searchResultCount + ' 篇')
            .fontSize(13)
            .fontColor(this.tokens.textMuted)
          Blank()
          Text('取消')
            .fontSize(13)
            .fontColor(this.tokens.secondary)
            .onClick(() => { this.clearSearch() })
        }
        .width('90%')
        .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG, bottom: DT.SPACE_SM })
      }

      // 标题行
      Row() {
        Text(this.isSearching ? '搜索结果' : '最近卡片')
          .fontSize(DT.FONT_SUBTITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.tokens.textPrimary)

        Blank()

        Text('滑动浏览 →')
          .fontSize(DT.FONT_CAPTION)
          .fontColor(this.tokens.textMuted)
      }
      .width('90%')
      .margin({ bottom: DT.SPACE_SM })
      .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG })

      // 卡片横向滚轮
      Scroll() {
        Row({ space: 12 }) {
          if (this.notes.length === 0) {
            ForEach(PRESET_CARDS, (card: PresetCard, index: number) => {
              this.buildSceneCard(card, index)
            }, (card: PresetCard) => card.title)
          }

          ForEach(this.notes.slice(0, 7), (item: NoteListItem, index: number) => {
            NoteCardItem({
              noteId: item.id,
              title: item.title,
              summary: item.summary,
              tags: item.tags,
              createdAt: item.createdAt,
              index: this.notes.length === 0 ? index + PRESET_CARDS.length : index,
              isSearchResult: this.isSearching,
              isSelected: this.showNoteMenu && this.noteMenuId === item.id,
              type: item.type,
              onLongPress: (noteId: number, title: string) => {
                this.noteMenuId = noteId
                this.noteMenuTitle = title
                this.showNoteMenu = true
              }
            })
          }, (item: NoteListItem) => item.id.toString())
        }
        .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG, bottom: 4 })
      }
      .width('100%')
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .scrollSnap({ snapAlign: ScrollSnapAlign.START })

      // 圆点指示器
      if (PRESET_CARDS.length > 0) {
        Row({ space: 6 }) {
          ForEach(PRESET_CARDS, (_: PresetCard, index: number) => {
            Circle()
              .width(index === this.currentIndex ? 8 : 6)
              .height(index === this.currentIndex ? 8 : 6)
              .fill(index === this.currentIndex ? this.tokens.secondary : DT.BG_HOVER)
              .animation({ duration: 300 })
          })
        }
        .justifyContent(FlexAlign.Center)
        .margin({ top: DT.SPACE_MD, bottom: DT.SPACE_SM })
      }
    }
    .width('100%')
    .margin({ top: DT.SPACE_MD })
  }

  // ── v0风格场景卡片（图片+色罩+毛玻璃+内容+彩色边框）──
  @Builder
  buildSceneCard(card: PresetCard, index: number) {
    Stack({ alignContent: Alignment.Center }) {
      // 彩色边框层1（选中时显示）
      Column()
        .width(286)
        .height(186)
        .borderRadius(18)
        .linearGradient({
          direction: GradientDirection.RightBottom,
          colors: [[BORDER_SCHEMES[index % 4].c, 0.0], [BORDER_SCHEMES[index % 4].a, 1.0]]
        })
        .offset({ x: -1.5, y: -1.5 })
        .opacity((this.pressedIndex === index || (this.showCardMenu && this.cardMenuIndex === index)) ? 1 : 0)
        .animation({ duration: 250, curve: Curve.EaseOut })

      // 彩色边框层2（选中时显示）
      Column()
        .width(286)
        .height(186)
        .borderRadius(18)
        .linearGradient({
          direction: GradientDirection.RightTop,
          colors: [[BORDER_SCHEMES[index % 4].a, 0.0], [BORDER_SCHEMES[index % 4].b, 1.0]]
        })
        .offset({ x: 1.5, y: 1.5 })
        .opacity((this.pressedIndex === index || (this.showCardMenu && this.cardMenuIndex === index)) ? 1 : 0)
        .animation({ duration: 250, curve: Curve.EaseOut })

      // 选中时光晕
      if (this.showCardMenu && this.cardMenuIndex === index) {
        Column()
          .width(286)
          .height(186)
          .borderRadius(18)
          .shadow({ radius: 24, color: BORDER_SCHEMES[index % 4].a, offsetY: 0 })
          .shadow({ radius: 48, color: this.tokens.glassBorder, offsetY: 4 })
      }

      // 卡片内容
      Stack() {
        // Layer 1 — 背景图片
        Image(card.image)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .brightness(0.6)

        // Layer 2 — 色调叠加（减弱）
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(card.overlay)
          .opacity(0.15)

        // Layer 3 — 辅色背景
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.tokens.secondaryGlass)
          .backgroundBlurStyle(BlurStyle.BACKGROUND_REGULAR, { scale: 2.0 })

        // Layer 4 — 内容（底部对齐）
        Column({ space: 6 }) {
          Text(card.title)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.tokens.primaryDark)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(card.preview)
            .fontSize(13)
            .fontColor(this.tokens.primaryLight)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(20)

          Row() {
            Text(card.time)
              .fontSize(DT.FONT_LABEL)
              .fontColor(this.tokens.primaryLight)

            Blank()

            Text(card.tag)
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.tokens.secondary)
              .padding({ left: 10, right: 10, top: 2, bottom: 2 })
              .borderRadius(DT.RADIUS_FULL)
              .backgroundColor(this.tokens.glass)
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .padding(20)
        .justifyContent(FlexAlign.End)
      }
      .width(280)
      .height(180)
      .borderRadius(DT.RADIUS_LG)
      .clip(true)
      .shadow({
        radius: 32,
        color: 'rgba(0, 0, 0, 0.3)',
        offsetY: 8
      })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressedIndex = index
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressedIndex = -1
        }
      })
      .onClick(() => {
        this.currentIndex = index
        router.pushUrl({ url: 'pages/CardStudioPage' })
      })
      .gesture(
        LongPressGesture({ repeat: false })
          .onAction(() => {
            this.cardMenuIndex = index
            this.showCardMenu = true
          })
      )
    }
    .width(292)
    .height(192)
  }

  @Builder
  buildCardContextMenu() {
    // 此 Builder 不再使用，菜单改为 inline overlay
    Column() {}
  }
}
