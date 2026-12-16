import { describe, expect, it } from '@ohos/hypium';
import { asRecord, readArray, readRecord, readString } from '../main/ets/common/JsonUtil';
import { ChatMessage, MessageRole, ToolCall } from '../main/ets/domain/models/ChatMessage';
import { ModelConfig } from '../main/ets/domain/models/ModelConfig';
import { ToolDefinition } from '../main/ets/domain/models/ToolDefinition';
import { buildChatEndpoint, buildChatRequestBody, buildRequestHeaders, buildWireMessages } from '../main/ets/infra/llm/WireMapper';
import { LlmRequest } from '../main/ets/infra/llm/LlmClient';

export default function wireMapperTest() {
  describe('WireMapper', () => {
    it('mapsSystemUserAssistantAndToolMessages', 0, () => {
      const user = new ChatMessage(MessageRole.USER, '你好');
      const assistant = new ChatMessage(MessageRole.ASSISTANT, '');
      assistant.toolCalls = [new ToolCall('call_1', 'set_alarm', '{"hour":7,"minute":0}')];
      const tool = new ChatMessage(MessageRole.TOOL, '已设置');
      tool.toolCallId = 'call_1';
      tool.toolName = 'set_alarm';

      const records = buildWireMessages('系统提示', [user, assistant, tool]);
      expect(records.length).assertEqual(4);
      const system = asRecord(records[0]);
      expect(readString(system, 'role')).assertEqual('system');
      expect(readString(system, 'content')).assertEqual('系统提示');

      const assistantRecord = asRecord(records[2]);
      expect(readString(assistantRecord, 'role')).assertEqual('assistant');
      const toolCalls = readArray(assistantRecord, 'tool_calls');
      expect(toolCalls.length).assertEqual(1);
      const callRecord = asRecord(toolCalls[0]);
      expect(readString(callRecord, 'id')).assertEqual('call_1');
      const fn = readRecord(callRecord, 'function');
      expect(readString(fn, 'name')).assertEqual('set_alarm');
      expect(readString(fn, 'arguments')).assertEqual('{"hour":7,"minute":0}');

      const toolRecord = asRecord(records[3]);
      expect(readString(toolRecord, 'role')).assertEqual('tool');
      expect(readString(toolRecord, 'tool_call_id')).assertEqual('call_1');
      expect(readString(toolRecord, 'content')).assertEqual('已设置');
    });

    it('buildsRequestBodyWithToolsAndStreamFlag', 0, () => {
      const config = new ModelConfig('cfg_1', '测试', 'https://example.com/v1', 'model-x', 0.5, 1024, true);
      const params: Record<string, Object> = {};
      params['type'] = 'object';
      const tools = [new ToolDefinition('set_alarm', '设置闹钟', params)];
      const request = new LlmRequest(config, 'sk-test', 'sys', [new ChatMessage(MessageRole.USER, 'hi')], tools);
      const body = buildChatRequestBody(request, true);
      expect(readString(body, 'model')).assertEqual('model-x');
      expect(body['stream'] === true).assertTrue();
      const bodyTools = readArray(body, 'tools');
      expect(bodyTools.length).assertEqual(1);
      const bodyTool = asRecord(bodyTools[0]);
      expect(readString(bodyTool, 'type')).assertEqual('function');
      const fn = readRecord(bodyTool, 'function');
      expect(readString(fn, 'name')).assertEqual('set_alarm');
    });

    it('omitsToolsWhenEmpty', 0, () => {
      const config = new ModelConfig('cfg_1', '测试', 'https://example.com/v1', 'model-x');
      const request = new LlmRequest(config, '', 'sys', [], []);
      const body = buildChatRequestBody(request, false);
      expect(body['tools'] === undefined).assertTrue();
      expect(body['stream'] === false).assertTrue();
    });

    it('buildsEndpointAndHeaders', 0, () => {
      expect(buildChatEndpoint('https://example.com/v1/')).assertEqual('https://example.com/v1/chat/completions');
      expect(buildChatEndpoint('https://example.com/v1/chat/completions'))
        .assertEqual('https://example.com/v1/chat/completions');
      const headers = buildRequestHeaders(' sk-123 ', true);
      expect(headers['Authorization']).assertEqual('Bearer sk-123');
      expect(headers['Accept']).assertEqual('text/event-stream');
      const noKey = buildRequestHeaders('   ', false);
      expect(noKey['Authorization'] === undefined).assertTrue();
      expect(noKey['Accept']).assertEqual('application/json');
    });
  });
}
