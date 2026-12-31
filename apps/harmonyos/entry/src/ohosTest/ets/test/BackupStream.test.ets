import { abilityDelegatorRegistry } from '@kit.TestKit'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { describe, expect, it } from '@ohos/hypium'
import { BackupStream } from '../../../main/ets/utils/BackupStream'

export default function backupStreamTest() {
  describe('DiaryBackup', () => {
    it('roundTripAndWrongPassword', 0, async () => {
      const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext()
      const path = context.cacheDir + '/' + util.generateRandomUUID() + '.pdca'
      const password = util.generateRandomUUID()
      const photo = new Uint8Array(192 * 1024 + 1)
      photo.fill(55)
      const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY)
      try {
        try {
          const writer = await BackupStream.open(file.fd, password, true)
          try {
            await writer.writeText('昨日改进 → 今日计划')
            await writer.write(photo)
          } finally {
            writer.close()
          }
        } finally {
          await fileIo.close(file)
        }
        const input = await fileIo.open(path, fileIo.OpenMode.READ_ONLY)
        try {
          const reader = await BackupStream.open(input.fd, password, false)
          try {
            expect(await reader.readText()).assertEqual('昨日改进 → 今日计划')
            const result = await reader.read()
            expect(result.length).assertEqual(photo.length)
            expect(result.every((value: number) => value === 55)).assertTrue()
          } finally {
            reader.close()
          }
        } finally {
          await fileIo.close(input)
        }
        const wrong = await fileIo.open(path, fileIo.OpenMode.READ_ONLY)
        try {
          const reader = await BackupStream.open(wrong.fd, password + 'x', false)
          let rejected = false
          try {
            await reader.readText()
          } catch (_) {
            rejected = true
          } finally {
            reader.close()
          }
          expect(rejected).assertTrue()
        } finally {
          await fileIo.close(wrong)
        }
      } finally {
        await fileIo.unlink(path)
      }
    })
  })
}
