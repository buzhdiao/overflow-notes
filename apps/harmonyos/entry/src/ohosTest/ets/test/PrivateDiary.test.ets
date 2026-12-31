import { abilityDelegatorRegistry } from '@kit.TestKit'
import { relationalStore } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { describe, expect, it } from '@ohos/hypium'
import { openEncryptedStore } from '../../../main/ets/database/EncryptedStore'
import { PrivateDiary } from '../../../main/ets/database/PrivateDiary'

export default function privateDiaryTest() {
  describe('PrivateDiary', () => {
    it('locksDuringSaveAndRequiresPasswordEveryTime', 0, async () => {
      const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext()
      const name = 'test_' + util.generateRandomUUID() + '.db'
      const db = await openEncryptedStore(context, name)
      const password = util.generateRandomUUID()
      const day = '2026-12-31'
      const first = new PrivateDiary(day, db)
      const next = new PrivateDiary(day, db)
      const other = new PrivateDiary('2027-01-01', db)
      try {
        await PrivateDiary.initialize(db)
        expect(await first.needsPasswordSetup()).assertTrue()
        expect(await first.unlock(password, true)).assertEqual('')
        const text = '仅在密码验证后可见'
        const writing = first.save(text)
        await first.close()
        await writing
        let denied = false
        try {
          await first.save('锁定后禁止写入')
        } catch (_) {
          denied = true
        }
        expect(denied).assertTrue()
        const rows = await db.querySql('SELECT encrypted FROM private_diary WHERE stamp=?', [day])
        try {
          expect(rows.goToFirstRow()).assertTrue()
          expect(rows.getString(0).includes(text)).assertFalse()
        } finally {
          rows.close()
        }
        expect(await next.needsPasswordSetup()).assertFalse()
        denied = false
        try {
          await next.unlock(password + 'x', false)
        } catch (_) {
          denied = true
        }
        expect(denied).assertTrue()
        expect(await next.unlock(password, false)).assertEqual(text)
        await next.close()
        expect(await other.needsPasswordSetup()).assertFalse()
        expect(await other.unlock(password, false)).assertEqual('')
        await other.save('第二天')
        const fresh = util.generateRandomUUID()
        await other.changePassword(password, fresh)
        const rotated = new PrivateDiary(day, db)
        try {
          denied = false
          try {
            await rotated.unlock(password, false)
          } catch (_) {
            denied = true
          }
          expect(denied).assertTrue()
          expect(await rotated.unlock(fresh, false)).assertEqual(text)
          await db.executeSql(`CREATE TRIGGER broken BEFORE INSERT ON private_diary
            BEGIN SELECT RAISE(ABORT, 'write failed'); END`)
          denied = false
          try {
            await rotated.save('重试草稿')
          } catch (_) {
            denied = true
          }
          expect(denied).assertTrue()
          await db.executeSql('DROP TRIGGER broken')
        } finally {
          await rotated.close().catch(() => {})
        }
        const recovered = new PrivateDiary(day, db)
        try {
          expect(await recovered.unlock(fresh, false)).assertEqual('重试草稿')
          expect(recovered.recovered).assertTrue()
          await recovered.save('重试草稿')
          expect(recovered.recovered).assertFalse()
        } finally {
          await recovered.close()
        }
      } finally {
        await first.close()
        await next.close()
        await other.close()
        await db.close()
        await relationalStore.deleteRdbStore(context, name)
      }
    })
  })
}
