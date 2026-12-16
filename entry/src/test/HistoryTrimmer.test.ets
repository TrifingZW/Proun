import { describe, expect, it } from '@ohos/hypium';
import { trimHistoryToBudget } from '../main/ets/domain/agent/HistoryTrimmer';
import { ChatMessage, MessageRole, ToolCall } from '../main/ets/domain/models/ChatMessage';

function repeatText(char: string, count: number): string {
  let result = '';
  for (let i = 0; i < count; i++) {
    result += char;
  }
  return result;
}

export default function historyTrimmerTest() {
  describe('HistoryTrimmer', () => {
    it('keepsAllMessagesWithinBudget', 0, () => {
      const messages: ChatMessage[] = [
        new ChatMessage(MessageRole.USER, '你好'),
        new ChatMessage(MessageRole.ASSISTANT, '你好，有什么可以帮你？')
      ];
      const trimmed = trimHistoryToBudget(messages, 1000);
      expect(trimmed.length).assertEqual(2);
    });

    it('doesNotTrimWhenBudgetDisabled', 0, () => {
      const messages: ChatMessage[] = [
        new ChatMessage(MessageRole.USER, repeatText('a', 100)),
        new ChatMessage(MessageRole.ASSISTANT, repeatText('b', 100))
      ];
      const trimmed = trimHistoryToBudget(messages, 0);
      expect(trimmed.length).assertEqual(2);
    });

    it('dropsOldestMessagesButKeepsToolGroupIntact', 0, () => {
      const first = new ChatMessage(MessageRole.USER, repeatText('a', 50));
      const assistantWithTool = new ChatMessage(MessageRole.ASSISTANT, '');
      assistantWithTool.toolCalls = [new ToolCall('call_1', 'tool', repeatText('x', 20))];
      const toolResult = new ChatMessage(MessageRole.TOOL, repeatText('r', 20));
      toolResult.toolCallId = 'call_1';
      const answer = new ChatMessage(MessageRole.ASSISTANT, '好的');
      const messages: ChatMessage[] = [first, assistantWithTool, toolResult, answer];

      const trimmed = trimHistoryToBudget(messages, 60);
      expect(trimmed.length).assertEqual(3);
      expect(trimmed[0].role).assertEqual(MessageRole.ASSISTANT);
      expect(trimmed[0].toolCalls.length).assertEqual(1);
      expect(trimmed[1].role).assertEqual(MessageRole.TOOL);
      expect(trimmed[1].toolCallId).assertEqual('call_1');
      expect(trimmed[2].content).assertEqual('好的');
    });

    it('dropsWholeToolGroupWhenStillOverBudget', 0, () => {
      const assistantWithTool = new ChatMessage(MessageRole.ASSISTANT, '');
      assistantWithTool.toolCalls = [new ToolCall('call_1', 'tool', repeatText('x', 20))];
      const toolResult = new ChatMessage(MessageRole.TOOL, repeatText('r', 20));
      toolResult.toolCallId = 'call_1';
      const answer = new ChatMessage(MessageRole.ASSISTANT, '好的');
      const latestUser = new ChatMessage(MessageRole.USER, '继续');
      const messages: ChatMessage[] = [assistantWithTool, toolResult, answer, latestUser];

      const trimmed = trimHistoryToBudget(messages, 20);
      expect(trimmed.length).assertEqual(2);
      expect(trimmed[0].role).assertEqual(MessageRole.ASSISTANT);
      expect(trimmed[0].content).assertEqual('好的');
      expect(trimmed[1].content).assertEqual('继续');
    });

    it('alwaysKeepsLatestGroupEvenIfOverBudget', 0, () => {
      const latest = new ChatMessage(MessageRole.USER, repeatText('z', 500));
      const trimmed = trimHistoryToBudget([new ChatMessage(MessageRole.ASSISTANT, 'old'), latest], 10);
      expect(trimmed.length).assertEqual(1);
      expect(trimmed[0].content).assertEqual(latest.content);
    });
  });
}
