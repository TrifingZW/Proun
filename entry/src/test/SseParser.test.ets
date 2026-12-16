import { describe, expect, it } from '@ohos/hypium';
import { SseParser } from '../main/ets/infra/llm/SseParser';

export default function sseParserTest() {
  describe('SseParser', () => {
    it('parsesEventsSplitAcrossChunks', 0, () => {
      const parser = new SseParser();
      let outputs: string[] = [];
      outputs = outputs.concat(parser.push('data: {"a":'));
      expect(outputs.length).assertEqual(0);
      outputs = outputs.concat(parser.push('1}\n\ndata: {"b":2}\n\n'));
      expect(outputs.length).assertEqual(2);
      expect(outputs[0]).assertEqual('{"a":1}');
      expect(outputs[1]).assertEqual('{"b":2}');
    });

    it('joinsMultiLineDataAndSkipsComments', 0, () => {
      const parser = new SseParser();
      const outputs = parser.push(': keepalive\nevent: message\ndata: line1\ndata: line2\n\n');
      expect(outputs.length).assertEqual(1);
      expect(outputs[0]).assertEqual('line1\nline2');
    });

    it('handlesCrlfAndDataWithoutSpace', 0, () => {
      const parser = new SseParser();
      const outputs = parser.push('data:{"x":1}\r\n\r\n');
      expect(outputs.length).assertEqual(1);
      expect(outputs[0]).assertEqual('{"x":1}');
    });

    it('flushesTrailingEventOnFinish', 0, () => {
      const parser = new SseParser();
      let outputs = parser.push('data: [DONE]');
      expect(outputs.length).assertEqual(0);
      outputs = parser.finish();
      expect(outputs.length).assertEqual(1);
      expect(outputs[0]).assertEqual('[DONE]');
    });
  });
}
