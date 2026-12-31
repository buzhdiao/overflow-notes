import { describe, expect, it } from '@ohos/hypium'
import { autoFiles } from '../main/ets/utils/AutoBackup'
import { validReviewPeriod } from '../main/ets/utils/ReviewBackup'

export default function diaryArchiveTest() {
  describe('DiaryArchive', () => {
    it('checksReviewPeriodBoundaries', 0, () => {
      expect(validReviewPeriod('month', '2024-02-01')).assertTrue()
      expect(validReviewPeriod('month', '2024-02-29')).assertFalse()
      expect(validReviewPeriod('year', '2025-01-01')).assertTrue()
      expect(validReviewPeriod('year', '2025-02-01')).assertFalse()
      expect(validReviewPeriod('week', '2024-12-30')).assertTrue()
      expect(validReviewPeriod('week', '2025-01-01')).assertFalse()
      expect(validReviewPeriod('week', '2025-02-29')).assertFalse()
    })
    it('onlyManagesDatedLocalBackups', 0, () => {
      const files = autoFiles(['auto-2024-02-29.pdca', 'auto-2026-02-29.pdca', 'auto-2025-01-01.pdca',
        'auto-2025-01-02.pdca.tmp', 'manual.pdca', '../auto-2025-02-03.pdca'])
      expect(files.join(',')).assertEqual('auto-2025-01-01.pdca,auto-2024-02-29.pdca')
    })
  })
}
