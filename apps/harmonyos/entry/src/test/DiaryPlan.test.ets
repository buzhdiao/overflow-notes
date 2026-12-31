import { tasks, toggleTask, appendTask } from '../main/ets/model/Tasks'
import { describe, expect, it } from '@ohos/hypium'
import { Diary, JOURNAL_INDEX, previousDay, validScore } from '../main/ets/model/Diary'

export default function diaryPlanTest() {
  describe('DiaryPlan', () => {
    it('preservesTextAndCarriesOnlySelectedItems', 0, () => {
      const text = '随记\n- [ ] 第一项\n- [X] 第二项'
      expect(toggleTask(text, 1)).assertEqual('随记\n- [x] 第一项\n- [X] 第二项')
      expect(tasks(text)[1].done).assertTrue()
      expect(appendTask(text, '第一项')).assertEqual(text)
      expect(appendTask('明天', tasks(text)[0].text)).assertEqual('明天\n- [ ] 第一项')
    })
    it('usesPreviousCalendarDay', 0, () => {
      expect(previousDay('2027-01-01')).assertEqual('2026-12-31')
      expect(previousDay('2024-03-01')).assertEqual('2024-02-29')
      expect(previousDay('2026-03-01')).assertEqual('2026-02-28')
    })
    it('scoresEachDayIndependently', 0, () => {
      const entry = new Diary('2026-12-31')
      expect(entry.score).assertEqual(0)
      expect(entry.hasContent()).assertEqual(false)
      entry.scored = true
      expect(entry.hasContent()).assertTrue()
      entry.scored = false
      entry.score = 85
      expect(entry.hasContent()).assertEqual(true)
      expect(new Diary('2027-01-01').score).assertEqual(0)
      expect(validScore(0)).assertTrue()
      expect(validScore(100)).assertTrue()
      expect(validScore(-1)).assertFalse()
      expect(validScore(101)).assertFalse()
      expect(validScore(1.5)).assertFalse()
    })
    it('keepsPersonalWritingSeparateFromPlans', 0, () => {
      const entry = new Diary('2026-12-31')
      entry.fields[JOURNAL_INDEX] = '和朋友散步，心情很好。'
      expect(entry.hasContent()).assertEqual(true)
      entry.loadPlan('', false, '提前十分钟出门')
      expect(entry.fields[JOURNAL_INDEX]).assertEqual('和朋友散步，心情很好。')
      expect(entry.fields[3]).assertEqual('')
    })
    it('followsYesterdayUntilEdited', 0, () => {
      const entry = new Diary('2026-12-31')
      entry.loadPlan('', false, '复盘\n调整')
      expect(entry.fields[0]).assertEqual('复盘\n调整')
      expect(entry.manualPlan).assertEqual(false)
      entry.loadPlan('', false, '   ')
      expect(entry.fields[0]).assertEqual('')
      entry.loadPlan('原计划', false, '调整')
      expect(entry.fields[0]).assertEqual('原计划')
      entry.loadPlan('', true, '调整')
      expect(entry.fields[0]).assertEqual('')
    })
  })
}
