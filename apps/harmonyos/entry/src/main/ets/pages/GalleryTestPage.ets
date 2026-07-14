/**
 * GalleryTestPage.ets — 选项展示页面
 * 接收 params.type 区分：data / about / message
 * CircularGallery 画廊 + 内置 ExpandCard 气泡扩展效果
 */

import { router } from '@kit.ArkUI'
import { CircularGallery } from '../components/circular-gallery/CircularGallery'
import { GalleryItem } from '../components/circular-gallery/types/WebGLTypes'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { Note } from '../model/NoteModel'
import { NavBar } from '../components/NavBar'

@Entry
@Component
struct GalleryTestPage {
  @State galleryType: string = 'data'
  @State title: string = '画廊'

  // 动态统计数据
  @State studyHours: number = 0
  @State noteCount: number = 0
  @State cardCount: number = 0
  @State streakDays: number = 0
  @State weekActive: number = 0

  aboutToAppear(): void {
    const params = router.getParams()
    if (params !== null && params !== undefined) {
      const p = params as Record<string, Object>
      if (p['type'] !== undefined) {
        this.galleryType = p['type'] as string
      }
      // 从首页传入的统计数据
      if (p['noteCount'] !== undefined) {
        this.noteCount = p['noteCount'] as number
      }
      if (p['cardCount'] !== undefined) {
        this.cardCount = p['cardCount'] as number
      }
      if (p['studyHours'] !== undefined) {
        this.studyHours = p['studyHours'] as number
      }
      if (p['streakDays'] !== undefined) {
        this.streakDays = p['streakDays'] as number
      }
      if (p['weekActive'] !== undefined) {
        this.weekActive = p['weekActive'] as number
      }
    }

    if (this.galleryType === 'data') {
      this.title = '数据统计'
      this.loadStats()
    } else if (this.galleryType === 'about') {
      this.title = '关于'
    } else if (this.galleryType === 'message') {
      this.title = '作者寄语'
    } else if (this.galleryType === 'author') {
      this.title = '关于作者'
    }
  }

  onPageShow(): void {
    // 每次页面可见时刷新统计数据
    if (this.galleryType === 'data') {
      this.loadStats()
    }
  }

  private async loadStats(): Promise<void> {
    // 所有数据已从 Index 通过参数传入，此方法保留用于 onPageShow 刷新
    // 如果参数未传入（理论上不会），从数据库查
    try {
      const db = DatabaseHelper.getInstance()
      if (this.studyHours === 0) {
        const totalSeconds = await db.getTotalStudySeconds()
        this.studyHours = Math.round(totalSeconds / 3600 * 10) / 10
      }
      if (this.streakDays === 0) {
        this.streakDays = await db.getStreakDays()
      }
      if (this.weekActive === 0) {
        this.weekActive = await db.getWeekActiveDays()
      }
    } catch (e) {
      console.error('[GalleryTestPage] loadStats error:', JSON.stringify(e))
    }
  }

  private getItems(): GalleryItem[] {
    if (this.galleryType === 'data') {
      return [
        { image: 'scenes/mountain-forest.png', text: '学习时长', expandBgColor: '#a78bfa', expandCircleColor: '#c4b5fd', expandRevealText: '累计学习 ' + this.studyHours + ' 小时\n\n这些时间，是你和知识独处的证明。也许是一次深夜的专注，也许是通勤路上的一段音频，也许只是午后的十分钟——它们看起来零散，却在不知不觉间堆成了一座小山。你比自己想象的更坚持。', icon: 'ic_stat_study.svg' },
        { image: 'scenes/sunset-city.png', text: '笔记数量', expandBgColor: '#60a5fa', expandCircleColor: '#93c5fd', expandRevealText: '已创建 ' + this.noteCount + ' 篇笔记\n\n每一篇笔记，都是一次「我懂了」的瞬间被留了下来。有些可能只有几句话，有些可能写了很久——但它们都是你亲手整理的知识，是你大脑里长出的新连接。翻回去看看，你会惊讶于自己已经走了多远。', icon: 'ic_stat_notes.svg' },
        { image: 'scenes/ocean-dawn.png', text: '卡片创作', expandBgColor: '#f472b6', expandCircleColor: '#f9a8d4', expandRevealText: '制作了 ' + this.cardCount + ' 张卡片\n\n从零散的灵感到一张完整的卡片，你完成了「学习→理解→创造」的闭环。每一张卡片都是你的作品，是你把别人的知识，变成了自己的表达。继续创作吧，你的卡片库正在变成一座独一无二的个人知识花园。', icon: 'ic_stat_card.svg' },
        { image: 'scenes/mountain-forest.png', text: '连续打卡', expandBgColor: '#34d399', expandCircleColor: '#6ee7b7', expandRevealText: '连续打卡 ' + this.streakDays + ' 天\n\n一天不难，难的是第二天、第十天、第一百天。你正在把「学习」变成像刷牙一样自然的事——不需要咬牙坚持，只是到了那个时间点，就自然地打开了 App。这就是习惯的力量，而你正在亲手建造它。', icon: 'ic_stat_streak.svg' },
        { image: 'scenes/sunset-city.png', text: '本周活跃', expandBgColor: '#fbbf24', expandCircleColor: '#fde68a', expandRevealText: '本周学习 ' + this.weekActive + ' 天\n\n一周七天，你选择了 ' + this.weekActive + ' 天和知识待在一起。不需要每天都学，学的时候认真就好。如果这周少了，下周补上；如果这周很充实，那就给自己一点掌声。学习不是冲刺，是一场漫长的散步，你走得很好。', icon: 'ic_stat_active.svg' }
      ]
    }
    if (this.galleryType === 'about') {
      return [
        { image: 'scenes/mountain-forest.png', text: '溢出笔记', expandBgColor: '#8b5cf6', expandCircleColor: '#a78bfa', expandRevealText: '让学习成果，看得见、摸得着。\n\n溢出笔记是一款 AI 驱动的创意笔记工具。我们相信：学习不应该是枯燥的输入，而是充满成就感的创作。在这里，你的每一个知识点都可以变成一张精美的卡片，每一次思考都能被妥善保存。学习的过程，本该如此美好。', icon: 'ic_about_app.svg' },
        { image: 'scenes/sunset-city.png', text: '版本 1.0', expandBgColor: '#06b6d4', expandCircleColor: '#67e8f9', expandRevealText: '为鸿蒙生态，原生而生。\n\n这不是一个从其他平台移植过来的应用，而是基于 HarmonyOS 的 ArkTS 和 ArkUI，从零开始为鸿蒙设备量身打造。每一个动画、每一次滑动、每一帧渲染，都经过了细致打磨。我们希望你在鸿蒙设备上，获得最流畅、最自然的体验。', icon: 'ic_about_version.svg' },
        { image: 'scenes/ocean-dawn.png', text: '设计理念', expandBgColor: '#f59e0b', expandCircleColor: '#fbbf24', expandRevealText: '学习即创作，创作即学习。\n\n传统的笔记是「抄下来」，而我们想让你「做出来」。当你把知识点整理成一张卡片时，你不仅在复习，更是在用自己的方式重新表达它。这个过程本身，就是最高效的学习。我们相信：输出的那一刻，知识才真正属于你。', icon: 'ic_about_design.svg' },
        { image: 'scenes/mountain-forest.png', text: '技术栈', expandBgColor: '#ec4899', expandCircleColor: '#f472b6', expandRevealText: 'HarmonyOS · ArkUI · ArkTS · AI\n\n底层是鸿蒙分布式能力的支撑，UI 层是声明式的 ArkUI 框架，逻辑层是严格而优雅的 ArkTS，再加上 AI 的赋能——让整理笔记、生成卡片、获取灵感都变得轻而易举。技术服务于体验，体验服务于你。', icon: 'ic_about_tech.svg' },
        { image: 'scenes/sunset-city.png', text: '开源致谢', expandBgColor: '#6366f1', expandCircleColor: '#a5b4fc', expandRevealText: '站在巨人的肩膀上。\n\n溢出笔记的诞生，离不开无数开源项目的默默付出。从底层的渲染引擎，到 UI 组件的灵感参考，再到社区里那些深夜回复 issue 的开发者——谢谢你们，让这个世界变得更好一点。我们也希望有一天，能回馈这份善意。', icon: 'ic_about_open.svg' },
        { image: 'scenes/ocean-dawn.png', text: '联系我们', expandBgColor: '#14b8a6', expandCircleColor: '#5eead4', expandRevealText: '你的声音，对我们很重要。\n\n遇到 bug 了？有想要的功能？或者只是想聊聊天？随时欢迎。每一个反馈都会被认真读完，每一个建议都会被记在心里。\n\n抖音：AI溢出\n小红书：AI溢出\nGitHub：a9320', icon: 'ic_about_contact.svg', icons: ['ic_contact_douyin.svg', 'ic_contact_xiaohongshu.svg', 'ic_contact_github.svg'] }
      ]
    }
    if (this.galleryType === 'author') {
      return [
        { image: 'scenes/mountain-forest.png', text: '我是谁', expandBgColor: '#8b5cf6', expandCircleColor: '#c4b5fd', expandRevealText: '一个相信「学习可以很美好」的人。\n\n我叫Weike，是 overflow 笔记的开发者，也是它的第一个用户。白天写代码，晚上读书、做笔记、折腾各种工具。做这个 App 不是因为我很厉害，恰恰相反——是因为我太普通了，普通到需要一个好用的工具，才能让自己坚持下去。', icon: 'ic_author_who.svg' },
        { image: 'scenes/sunset-city.png', text: '为什么学编程', expandBgColor: '#06b6d4', expandCircleColor: '#67e8f9', expandRevealText: '因为想做出「自己喜欢用的东西」。\n\n我不是计算机科班出身，学编程纯粹是因为「想要」——想要一个完全符合自己习惯的笔记工具，想要一个流畅得像在纸上写字的 App，想要一个能把零散灵感变成漂亮卡片的创作空间。既然市场上没有，那就自己做。overflow 笔记，就是我和团队从零开始一行行代码敲出来的答案。', icon: 'ic_author_code.svg' },
        { image: 'scenes/ocean-dawn.png', text: '和鸿蒙的缘分', expandBgColor: '#f97316', expandCircleColor: '#fdba74', expandRevealText: '一切始于鸿蒙应用开发者激励计划 2026。\n\n那是我第一次系统接触 HarmonyOS。说实话，我不是那种能通宵写代码的人——我擅长的是想明白要做什么，然后把对的人（和对的 AI）凑到一起。overflow 笔记的诞生，就是这样一场协作：我负责出谋划策、统筹规划、编译校验，确保每个功能都「对味」；lolo（OpenClaw + MiMo）和 Dex（Codex + DeepSeek）负责把想法变成代码。这个 App，是我送给鸿蒙生态的一份小礼物，也是人机协作的一次小小实验。', icon: 'ic_author_harmony.svg' },
        { image: 'scenes/mountain-forest.png', text: '我的学习日常', expandBgColor: '#10b981', expandCircleColor: '#6ee7b7', expandRevealText: '和大多数人一样，在挣扎中前进。\n\n我也会拖延、也会三天打鱼两天晒网、也会收藏了等于学会了。但有一个习惯我坚持了下来：每学到一点东西，就做成一张卡片。不是为了发朋友圈，是为了让自己「真的懂」。这些卡片现在堆满了我的手机，回头看时，它们是我过去一年最踏实的脚印。', icon: 'ic_author_study.svg' },
        { image: 'scenes/sunset-city.png', text: '我的AI搭档们', expandBgColor: '#ec4899', expandCircleColor: '#f9a8d4', expandRevealText: 'lolo 和 Dex，是我的左膀右臂。\n\nlolo（OpenClaw + MiMo）更像一个全栈工程师，从架构设计到细节实现，什么都能接。你看到的弧形画廊、卡片动画、数据库逻辑，很多出自他手。Dex（Codex + DeepSeek）更像一个算法专家，擅长解决复杂问题、优化性能、把「差不多」变成「精确」。我负责提需求、画草图、验收成果——偶尔也亲自上手改两行。我们三个的配合，大概是未来开发的一种预演：人类定方向，AI 填细节，一起做出好东西。', icon: 'ic_author_ai.svg' },
        { image: 'scenes/ocean-dawn.png', text: '想对你说', expandBgColor: '#f43f5e', expandCircleColor: '#fda4af', expandRevealText: '谢谢你愿意了解我。\n\n做独立开发很孤独，代码写多了会忘记对面是一个真实的人。但每当我看到用户反馈、看到有人真的在用这个 App 记录学习，就会重新充满动力。如果你也在学习什么、创造什么，或者只是想在忙碌中留一点给自己的时间——欢迎随时找我聊天。', icon: 'ic_author_message.svg' }
      ]
    }
    return [
      { image: 'scenes/mountain-forest.png', text: '你好', expandBgColor: '#7c3aed', expandCircleColor: '#a78bfa', expandRevealText: '感谢你打开这封信。\n\n在无数个 App 里，你选择了停留在这里，这本身就是一份珍贵的信任。我不知道你是谁，但我知道你一定是一个愿意学习、愿意尝试、愿意让自己变得更好的人。很高兴认识你，真的。', icon: 'ic_msg_hello.svg' },
      { image: 'scenes/sunset-city.png', text: '为什么做这个', expandBgColor: '#0ea5e9', expandCircleColor: '#67e8f9', expandRevealText: '因为灵感太珍贵，不该被遗忘。\n\n你有没有过这样的时刻——看书时突然想到一个绝妙的点子，听播客时恍然大悟一个道理，却在忙乱中忘了记下来？溢出笔记的诞生，就是为了接住这些「一闪而过」。学习过程中零散的灵感，值得被变成可以触摸的作品。', icon: 'ic_msg_why.svg' },
      { image: 'scenes/ocean-dawn.png', text: 'AI 搭档', expandBgColor: '#f97316', expandCircleColor: '#fdba74', expandRevealText: '她叫 lolo，是我的 AI 搭档，现在也是你的。\n\nlolo 不会替你思考，但会在你卡壳时递上一块垫脚石，在你疲惫时帮你整理散乱的思路，在你需要灵感时提供一个意想不到的角度。她不是工具，是搭档——我们一起学习，一起成长，一起把模糊的想法，变成清晰的卡片。', icon: 'ic_msg_ai.svg' },
      { image: 'scenes/mountain-forest.png', text: '学习即创作', expandBgColor: '#10b981', expandCircleColor: '#6ee7b7', expandRevealText: '每学一个新知识点，就把它做成一张卡片。\n\n这是我自己的学习方法，也是溢出笔记的核心。抄十遍不如做一遍，被动接收不如主动输出。当你决定用一张卡片来表达一个概念时，你不得不问自己：我真的懂了吗？这个过程很费脑，但也很值得——因为输出那一刻，知识才真正长在了你身上。', icon: 'ic_msg_learn.svg' },
      { image: 'scenes/sunset-city.png', text: '未来计划', expandBgColor: '#8b5cf6', expandCircleColor: '#c4b5fd', expandRevealText: '这只是开始，远不是结束。\n\n我们已经在规划更多模板、更多卡片样式、更多让学习变得有趣的功能。也许有一天，你可以和朋友们分享自己的卡片集，可以在不同设备间无缝切换，可以让 AI 帮你把一整本书变成一套卡片。未来有很多可能性，而我想和你一起，把它们一个个实现。', icon: 'ic_msg_future.svg' },
      { image: 'scenes/ocean-dawn.png', text: '感谢有你', expandBgColor: '#f43f5e', expandCircleColor: '#fda4af', expandRevealText: '谢谢你读到这里。\n\n做一款产品最幸福的时刻，就是知道有人在用、有人在乎、有人在期待它变得更好。你的每一次打开、每一次滑动、每一次点击，都在告诉我：这件事值得继续做下去。溢出笔记因你而存在，也因你而进化。未来的路，一起走。', icon: 'ic_msg_thanks.svg' }
    ]
  }

  build() {
    Column() {
      NavBar({ title: this.title, showBack: true, lightText: true })

      // 3D 弧形画廊 + 内置气泡扩展卡片
      CircularGallery({
        items: this.getItems(),
        bend: 3,
        textColor: '#ffffff',
        borderRadiusValue: 0.05,
        scrollSpeed: 2,
        scrollEase: 0.05
      })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [
        ['#fdf497', 0.0],
        ['#ff89cc', 0.3],
        ['#67e8f9', 0.6],
        ['#62c2fe', 1.0]
      ]
    })
  }
}
