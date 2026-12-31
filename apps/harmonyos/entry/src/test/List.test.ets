import diaryPlanTest from './DiaryPlan.test';
import localUnitTest from './LocalUnit.test';

export default function testsuite() {
  localUnitTest();
  diaryPlanTest();
}