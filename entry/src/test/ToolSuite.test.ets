import { describe, expect, it } from '@ohos/hypium';
import { ToolSuite } from '../main/ets/domain/tools/ToolSuite';

function hasTool(suite: ToolSuite, name: string): boolean {
  return suite.taskTools.get(name) !== null;
}

function definitionNames(suite: ToolSuite): string[] {
  const definitions = suite.catalog.allDefinitions();
  const names: string[] = [];
  for (let i = 0; i < definitions.length; i++) {
    names.push(definitions[i].name);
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

    it('allowsAllToolsWithoutConfirmation', 0, () => {
      const suite = new ToolSuite();
      for (let i = 0; i < suite.allTools.length; i++) {
        expect(suite.allTools[i].requiresConfirmation).assertFalse();
      }
      const taskTools = suite.taskTools.list();
      for (let i = 0; i < taskTools.length; i++) {
        expect(taskTools[i].requiresConfirmation).assertFalse();
      }
    });

    it('injectsAllToolsInFixedOrder', 0, () => {
      const suite = new ToolSuite();
      const expected: string[] = [
        'set_alarm', 'call_phone', 'send_sms', 'delegate_task', 'watch_topic',
        'list_tasks', 'get_task_result', 'cancel_task', 'run_task_now', 'retry_task', 'delete_task',
        'get_current_time', 'calculate_datetime', 'calculate', 'convert_units',
        'get_device_status', 'get_battery_status', 'get_network_status', 'vibrate', 'set_keep_screen_on',
        'copy_to_clipboard', 'read_clipboard', 'send_local_notification', 'cancel_local_notification', 'open_url',
        'create_note', 'list_notes', 'search_notes', 'read_note', 'update_note', 'delete_note',
        'web_search', 'web_fetch', 'fetch_feed'
      ];
      const names = definitionNames(suite);
      expect(names.length).assertEqual(expected.length);
      for (let i = 0; i < expected.length; i++) {
        expect(names[i]).assertEqual(expected[i]);
      }
    });
  });
}
