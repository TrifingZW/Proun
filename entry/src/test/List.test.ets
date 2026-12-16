import localUnitTest from './LocalUnit.test';
import sseParserTest from './SseParser.test';
import chatStreamAccumulatorTest from './ChatStreamAccumulator.test';
import toolSchemaTest from './ToolSchema.test';
import agentRunnerTest from './AgentRunner.test';
import wireMapperTest from './WireMapper.test';
import historyTrimmerTest from './HistoryTrimmer.test';
import cancelTokenTest from './CancelToken.test';

export default function testsuite() {
  localUnitTest();
  sseParserTest();
  chatStreamAccumulatorTest();
  toolSchemaTest();
  agentRunnerTest();
  wireMapperTest();
  historyTrimmerTest();
  cancelTokenTest();
}
