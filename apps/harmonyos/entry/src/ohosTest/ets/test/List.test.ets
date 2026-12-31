import privateDiaryTest from './PrivateDiary.test';
import notebookTest from './Notebook.test';
import backupStreamTest from './BackupStream.test';
import encryptedStoreTest from './EncryptedStore.test';
import abilityTest from './Ability.test';

export default function testsuite() {
  abilityTest();
  encryptedStoreTest();
  backupStreamTest();
  notebookTest();
  privateDiaryTest();
}