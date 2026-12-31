import { abilityDelegatorRegistry } from '@kit.TestKit'
import { relationalStore } from '@kit.ArkData'
import { fileIo } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { describe, expect, it } from '@ohos/hypium'
import { openEncryptedStore } from '../../../main/ets/database/EncryptedStore'

async function checkStore(migrate: boolean): Promise<void> {
  const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext()
  const name = 'test_' + util.generateRandomUUID() + '.db'
  const payload = new Uint8Array([17, 42, 69, 99])
  try {
    const initial = migrate ? await relationalStore.getRdbStore(context, {
      name: name, securityLevel: relationalStore.SecurityLevel.S1, encrypt: false
    }) : await openEncryptedStore(context, name)
    try {
      await initial.executeSql('CREATE TABLE sample (note TEXT, photo BLOB)')
      await initial.executeSql('INSERT INTO sample VALUES (?, ?)', ['加密日记', payload])
    } finally {
      await initial.close()
    }

    for (let pass = 0; pass < 2; pass++) {
      const db = await openEncryptedStore(context, name)
      try {
        const rows = await db.querySql('SELECT note, photo FROM sample')
        try {
          expect(rows.goToFirstRow()).assertTrue()
          expect(rows.getString(0)).assertEqual('加密日记')
          expect(rows.getBlob(1).join(',')).assertEqual(payload.join(','))
        } finally {
          rows.close()
        }
      } finally {
        await db.close()
      }
      const file = await fileIo.open(context.databaseDir + '/rdb/' + name, fileIo.OpenMode.READ_ONLY)
      try {
        const header = new ArrayBuffer(16)
        expect(await fileIo.read(file.fd, header)).assertEqual(16)
        const magic = new util.TextEncoder().encodeInto('SQLite format 3\x00')
        expect(new Uint8Array(header).join(',') === magic.join(',')).assertFalse()
      } finally {
        await fileIo.close(file)
      }
    }
  } finally {
    await relationalStore.deleteRdbStore(context, name)
  }
}

export default function encryptedStoreTest() {
  describe('EncryptedDiaryStore', () => {
    it('createsAndReopensEncryptedDatabase', 0, async () => { await checkStore(false) })
    it('preservesTextAndImagesDuringMigration', 0, async () => { await checkStore(true) })
  })
}
