import { describe, expect, it } from '@ohos/hypium'
import { DaySummary, historyFor, monthCells, periodStart, Review, SearchFilter, shiftDays, Summary } from '../main/ets/model/Insights'

export default function insightsTest() {
  describe('Insights', () => {
    it('startsWeeksOnMondayAcrossYears', 0, () => {
      expect(periodStart('week', '2025-01-01')).assertEqual('2024-12-30')
      expect(periodStart('week', '2025-01-05', 1)).assertEqual('2025-01-06')
      expect(periodStart('week', '2025-01-06', -1)).assertEqual('2024-12-30')
      expect(periodStart('month', '2024-03-31', -1)).assertEqual('2024-02-01')
      expect(periodStart('year', '2024-02-29', 1)).assertEqual('2025-01-01')
      expect(shiftDays('2024-03-09', 2)).assertEqual('2024-03-11')
    })
    it('rendersLeapDaysAndPriorAnniversaries', 0, () => {
      const cells = monthCells('2024-02-16')
      expect(cells[0]).assertEqual('2024-01-29')
      expect(cells.length).assertEqual(35)
      expect(cells[31]).assertEqual('2024-02-29')
      expect(monthCells('2024-09-30').length).assertEqual(42)
      const rows = [new DaySummary('2024-02-29', 0, false, false, '', ''),
        new DaySummary('2023-02-28', 0, false, false, '', ''), new DaySummary('2020-02-29', 0, true, false, '', '')]
      const past = historyFor(rows, '2024-02-29')
      expect(past.length).assertEqual(1)
      expect(past[0].day).assertEqual('2020-02-29')
    })
    it('countsExplicitZeroAndSkipsUnratedDays', 0, () => {
      const rows = [
        new DaySummary('2024-03-01', 100, true, false, '', ''),
        new DaySummary('2024-02-29', 0, false, true, '', ''),
        new DaySummary('2024-02-28', 0, true, false, '', ''),
        new DaySummary('2024-02-26', 60, true, false, '', '')
      ]
      const metrics = new Summary(rows, '2024-02-28', '2024-03-02', '2024-03-02')
      expect(metrics.streak).assertEqual(3)
      expect(metrics.days).assertEqual(3)
      expect(metrics.rated).assertEqual(2)
      expect(metrics.average).assertEqual('50.0')
      expect(metrics.low).assertEqual(0)
      expect(metrics.high).assertEqual(100)
      expect(metrics.bands.join(',')).assertEqual('1,0,0,1')
      expect(new Summary(rows, '2024-02-29', '2024-02-29', '2024-03-02').average).assertEqual('—')
    })
    it('keepsManuallyClearedPlansEmpty', 0, () => {
      const entry = new Review('week', '2025-01-01')
      entry.load('', false, '早睡')
      expect(entry.fields[0]).assertEqual('早睡')
      entry.edit(1, '阅读')
      expect(entry.manual).assertEqual(false)
      entry.load('', false, '散步')
      expect(entry.fields[0]).assertEqual('散步')
      entry.edit(0, '')
      expect(entry.manual).assertEqual(true)
      entry.load('', entry.manual, '散步')
      expect(entry.fields[0]).assertEqual('')
      entry.load('手写计划', false, '散步')
      expect(entry.fields[0]).assertEqual('手写计划')
    })
    it('validatesSearchLimits', 0, () => {
      const filter = new SearchFilter()
      filter.start = '2024-03-01'
      filter.end = '2024-02-29'
      expect(filter.validate().length > 0).assertTrue()
      filter.end = '2024-03-01'
      filter.min = '0'
      filter.max = '0'
      expect(filter.validate()).assertEqual('')
      filter.min = '1'
      expect(filter.validate().length > 0).assertTrue()
      filter.max = '101'
      expect(filter.validate().length > 0).assertTrue()
      filter.max = '1.1'
      expect(filter.validate().length > 0).assertTrue()
    })
  })
}
