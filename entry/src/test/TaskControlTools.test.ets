import { describe, expect, it } from '@ohos/hypium';
import {
  CancelTaskTool,
  DeleteTaskTool,
  GetTaskResultTool,
  ListTasksTool,
  RetryTaskTool,
  RunTaskNowTool
} from '../main/ets/domain/tools/TaskControlTools';
import { parseToolArgumentsJson } from '../main/ets/domain/tools/ToolSchema';
import { RecordingTaskGateway, TestToolContext } from './ToolTestDoubles';

export default function taskControlToolsTest() {
  describe('TaskControlTools', () => {
    it('listsAndReadsTaskResults', 0, async () => {
      const gateway = new RecordingTaskGateway();
      const context = new TestToolContext(1000, gateway);
      const list = new ListTasksTool();
      expect(list.requiresConfirmation).assertFalse();
      const listResult = await list.execute({}, context);
      expect(listResult.ok).assertTrue();
      expect(listResult.content.indexOf('任务列表') >= 0).assertTrue();
      expect(gateway.listedCalls).assertEqual(1);

      const getResult = new GetTaskResultTool();
      expect(getResult.requiresConfirmation).assertFalse();
      const result = await getResult.execute(parseToolArgumentsJson('{"taskId":"task_1"}'), context);
      expect(result.ok).assertTrue();
      expect(result.content.indexOf('task_1') >= 0).assertTrue();
      expect(gateway.lastTaskId).assertEqual('task_1');
      expect((await getResult.execute(parseToolArgumentsJson('{}'), context)).ok).assertFalse();
    });

    it('mutatesTasksWithConfirmation', 0, async () => {
      const gateway = new RecordingTaskGateway();
      const context = new TestToolContext(1000, gateway);

      const cancel = new CancelTaskTool();
      expect(cancel.requiresConfirmation).assertFalse();
      expect((await cancel.execute(parseToolArgumentsJson('{"taskId":"task_1"}'), context)).ok).assertTrue();
      expect(gateway.cancelled[0]).assertEqual('task_1');
      expect((await cancel.execute({}, context)).ok).assertFalse();

      const runNow = new RunTaskNowTool();
      expect(runNow.requiresConfirmation).assertFalse();
      expect((await runNow.execute(parseToolArgumentsJson('{"taskId":"task_2"}'), context)).ok).assertTrue();
      expect(gateway.runNowIds[0]).assertEqual('task_2');

      const retry = new RetryTaskTool();
      expect(retry.requiresConfirmation).assertFalse();
      expect((await retry.execute(parseToolArgumentsJson('{"taskId":"task_3"}'), context)).ok).assertTrue();
      expect(gateway.retried[0]).assertEqual('task_3');

      const remove = new DeleteTaskTool();
      expect(remove.requiresConfirmation).assertFalse();
      expect((await remove.execute(parseToolArgumentsJson('{"taskId":"task_4"}'), context)).ok).assertTrue();
      expect(gateway.deleted[0]).assertEqual('task_4');
    });

    it('mapsGatewayFailuresToFailedResults', 0, async () => {
      const gateway = new RecordingTaskGateway();
      gateway.throwOnOperation = true;
      const context = new TestToolContext(1000, gateway);
      expect((await new ListTasksTool().execute({}, context)).ok).assertFalse();
      expect((await new GetTaskResultTool().execute(
        parseToolArgumentsJson('{"taskId":"t"}'), context
      )).ok).assertFalse();
      expect((await new CancelTaskTool().execute(
        parseToolArgumentsJson('{"taskId":"t"}'), context
      )).ok).assertFalse();
      expect((await new RunTaskNowTool().execute(
        parseToolArgumentsJson('{"taskId":"t"}'), context
      )).ok).assertFalse();
      expect((await new RetryTaskTool().execute(
        parseToolArgumentsJson('{"taskId":"t"}'), context
      )).ok).assertFalse();
      expect((await new DeleteTaskTool().execute(
        parseToolArgumentsJson('{"taskId":"t"}'), context
      )).ok).assertFalse();
    });
  });
}
