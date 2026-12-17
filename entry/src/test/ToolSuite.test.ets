import { describe, expect, it } from '@ohos/hypium';
import { ToolSuite } from '../main/ets/domain/tools/ToolSuite';

function hasTool(suite: ToolSuite, name: string): boolean {
  return suite.taskTools.get(name) !== null;
}

function selectedNames(suite: ToolSuite, query: string): string[] {
  const tools = suite.catalog.selectTools(query);
  const names: string[] = [];
  for (let i = 0; i < tools.length; i++) {
    names.push(tools[i].name);
  }
  return names;
}

export default function toolSuiteTest() {
  describe('ToolSuite', () => {
    it('providesInformationAndSystemToolsToDelegatedTasks', 0, () => {
      const suite = new ToolSuite();
      expect(hasTool(suite, 'set_alarm')).assertTrue();
      expect(hasTool(suite, 'call_phone')).assertTrue();
      expect(hasTool(suite, 'send_sms')).assertTrue();
      expect(hasTool(suite, 'web_fetch')).assertTrue();
      expect(hasTool(suite, 'web_search')).assertTrue();
      expect(hasTool(suite, 'fetch_feed')).assertTrue();
      expect(hasTool(suite, 'get_current_time')).assertTrue();
      expect(hasTool(suite, 'calculate')).assertTrue();
      expect(hasTool(suite, 'get_device_status')).assertTrue();
      expect(hasTool(suite, 'create_note')).assertTrue();
    });

    it('excludesTaskCreationAndManagementFromDelegatedTasks', 0, () => {
      const suite = new ToolSuite();
      expect(hasTool(suite, 'delegate_task')).assertFalse();
      expect(hasTool(suite, 'watch_topic')).assertFalse();
      expect(hasTool(suite, 'list_tasks')).assertFalse();
      expect(hasTool(suite, 'cancel_task')).assertFalse();
      expect(hasTool(suite, 'run_task_now')).assertFalse();
      expect(hasTool(suite, 'delete_task')).assertFalse();
    });

    it('selectsWebToolsForHotTopicRequests', 0, () => {
      const suite = new ToolSuite();
      const names = selectedNames(suite, '帮我拉取 BiliBili 热点');
      expect(names.indexOf('delegate_task') >= 0).assertTrue();
      expect(names.indexOf('web_fetch') >= 0).assertTrue();
      expect(names.indexOf('web_search') >= 0).assertTrue();
      expect(names.indexOf('fetch_feed') >= 0).assertTrue();
    });
  });
}
