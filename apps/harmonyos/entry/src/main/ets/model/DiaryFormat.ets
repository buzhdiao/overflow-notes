import { preferences } from '@kit.ArkData'

export const FONT_SIZES: number[] = [14, 16, 18, 20, 22, 24, 28]
export const LINE_HEIGHTS: number[] = [1.3, 1.6, 2]
export const PAPERS: string[] = ['#FFFFFF', '#FFF7E5', '#E5F3E7']

export class DiaryFormat {
  size: number = 16
  spacing: number = 1.6
  bold: boolean = false
  paper: string = PAPERS[0]

  constructor(size: number = 16, spacing: number = 1.6, bold: boolean = false, paper: string = PAPERS[0]) {
    if (FONT_SIZES.includes(size)) this.size = size
    if (LINE_HEIGHTS.includes(spacing)) this.spacing = spacing
    this.bold = bold === true
    if (PAPERS.includes(paper)) this.paper = paper
  }

  copy(): DiaryFormat {
    return new DiaryFormat(this.size, this.spacing, this.bold, this.paper)
  }

  static load(context: Context): DiaryFormat {
    const prefs = preferences.getPreferencesSync(context, { name: 'diary_format' })
    return new DiaryFormat(prefs.getSync('size', 16) as number, prefs.getSync('spacing', 1.6) as number,
      prefs.getSync('bold', false) as boolean, prefs.getSync('paper', PAPERS[0]) as string)
  }

  async save(context: Context): Promise<void> {
    const prefs = preferences.getPreferencesSync(context, { name: 'diary_format' })
    prefs.putSync('size', this.size)
    prefs.putSync('spacing', this.spacing)
    prefs.putSync('bold', this.bold)
    prefs.putSync('paper', this.paper)
    await prefs.flush()
  }
}
