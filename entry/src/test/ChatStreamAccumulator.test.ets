import { describe, expect, it } from '@ohos/hypium';
import { parseJsonObject } from '../main/ets/common/JsonUtil';
import { ChatStreamAccumulator, parseCompletionResponse } from '../main/ets/infra/llm/ChatStreamAccumulator';

export default function chatStreamAccumulatorTest() {
  describe('ChatStreamAccumulator', () => {
    it('accumulatesContentDeltas', 0, () => {
      const accumulator = new ChatStreamAccumulator();
      const delta1 = accumulator.consumeChunk(parseJsonObject(
        '{"choices":[{"delta":{"content":"你"},"finish_reason":null}]}'
      ));
      const delta2 = accumulator.consumeChunk(parseJsonObject(
        '{"choices":[{"delta":{"content":"好"},"finish_reason":"stop"}]}'
      ));
      expect(delta1).assertEqual('你');
      expect(delta2).assertEqual('好');
      expect(accumulator.getContent()).assertEqual('你好');
      expect(accumulator.getFinishReason()).assertEqual('stop');
      expect(accumulator.toToolCalls().length).assertEqual(0);
    });

    it('accumulatesFragmentedToolCalls', 0, () => {
      const accumulator = new ChatStreamAccumulator();
      accumulator.consumeChunk(parseJsonObject(
        '{"choices":[{"delta":{"tool_calls":[{"index":1,"id":"call_b","type":"function",' +
          '"function":{"name":"call_phone","arguments":"{\\"number\\":\\"100"}}]}}]}'
      ));
      accumulator.consumeChunk(parseJsonObject(
        '{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_a","type":"function",' +
          '"function":{"name":"set_alarm","arguments":""}}]}}]}'
      ));
      accumulator.consumeChunk(parseJsonObject(
        '{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\\"hour\\":7,\\"minute\\":0}"}}, ' +
          '{"index":1,"function":{"arguments":"86\\"}"}}]},"finish_reason":"tool_calls"}]}'
      ));
      const calls = accumulator.toToolCalls();
      expect(calls.length).assertEqual(2);
      expect(calls[0].id).assertEqual('call_a');
      expect(calls[0].name).assertEqual('set_alarm');
      expect(calls[0].argumentsJson).assertEqual('{"hour":7,"minute":0}');
      expect(calls[1].id).assertEqual('call_b');
      expect(calls[1].name).assertEqual('call_phone');
      expect(calls[1].argumentsJson).assertEqual('{"number":"10086"}');
      expect(accumulator.getFinishReason()).assertEqual('tool_calls');
    });

    it('fillsDefaultArgumentsAndId', 0, () => {
      const accumulator = new ChatStreamAccumulator();
      accumulator.consumeChunk(parseJsonObject(
        '{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"name":"set_alarm","arguments":""}}]}}]}'
      ));
      const calls = accumulator.toToolCalls();
      expect(calls.length).assertEqual(1);
      expect(calls[0].id).assertEqual('call_0');
      expect(calls[0].argumentsJson).assertEqual('{}');
    });

    it('throwsOnErrorPayload', 0, () => {
      const accumulator = new ChatStreamAccumulator();
      let threw = false;
      try {
        accumulator.consumeChunk(parseJsonObject('{"error":{"message":"invalid api key"}}'));
      } catch (err) {
        threw = (err as Error).message.indexOf('invalid api key') >= 0;
      }
      expect(threw).assertTrue();
    });
  });

  describe('parseCompletionResponse', () => {
    it('parsesTextAndToolCalls', 0, () => {
      const response = parseCompletionResponse(parseJsonObject(
        '{"choices":[{"finish_reason":"tool_calls","message":{"content":"","tool_calls":[' +
          '{"id":"call_1","type":"function","function":{"name":"send_sms","arguments":"{\\"number\\":\\"123\\"}"}}]}}]}'
      ));
      expect(response.content).assertEqual('');
      expect(response.finishReason).assertEqual('tool_calls');
      expect(response.toolCalls.length).assertEqual(1);
      expect(response.toolCalls[0].id).assertEqual('call_1');
      expect(response.toolCalls[0].name).assertEqual('send_sms');
      expect(response.toolCalls[0].argumentsJson).assertEqual('{"number":"123"}');
    });

    it('throwsWhenChoicesMissing', 0, () => {
      let threw = false;
      try {
        parseCompletionResponse(parseJsonObject('{}'));
      } catch (err) {
        threw = (err as Error).message.indexOf('choices') >= 0;
      }
      expect(threw).assertTrue();
    });
  });
}
