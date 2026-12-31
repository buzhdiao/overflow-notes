import insightsTest from './Insights.test';
import diaryArchiveTest from './DiaryArchive.test';
import diaryPlanTest from './DiaryPlan.test';
import localUnitTest from './LocalUnit.test';

export default function testsuite() {
  localUnitTest();
  diaryPlanTest();
  insightsTest();
  diaryArchiveTest();
}
