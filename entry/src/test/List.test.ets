import localUnitTest from './LocalUnit.test';
import sseParserTest from './SseParser.test';
import chatStreamAccumulatorTest from './ChatStreamAccumulator.test';
import toolSchemaTest from './ToolSchema.test';
import agentRunnerTest from './AgentRunner.test';
import wireMapperTest from './WireMapper.test';
import historyTrimmerTest from './HistoryTrimmer.test';
import cancelTokenTest from './CancelToken.test';
import taskScheduleTest from './TaskSchedule.test';
import delegateTaskToolTest from './DelegateTaskTool.test';
import taskServiceTest from './TaskService.test';
import watchTopicToolTest from './WatchTopicTool.test';
import webParsingTest from './WebParsing.test';
import watchExecutorTest from './WatchExecutor.test';
import markdownParserTest from './MarkdownParser.test';

export default function testsuite() {
  localUnitTest();
  sseParserTest();
  chatStreamAccumulatorTest();
  toolSchemaTest();
  agentRunnerTest();
  wireMapperTest();
  historyTrimmerTest();
  cancelTokenTest();
  taskScheduleTest();
  delegateTaskToolTest();
  taskServiceTest();
  watchTopicToolTest();
  webParsingTest();
  watchExecutorTest();
  markdownParserTest();
}
