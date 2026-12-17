import { describe, expect, it } from '@ohos/hypium';
import { CancelToken, CancelledError } from '../main/ets/common/CancelToken';
import { AgentRunRequest, AgentRunner, ToolConfirmationHandler } from '../main/ets/domain/agent/AgentRunner';
import { AgentEvent, AgentEventType, AgentEventListener } from '../main/ets/domain/models/AgentEvent';
import { ChatMessage, MessageRole, MessageStatus, ToolCall } from '../main/ets/domain/models/ChatMessage';
import { ModelConfig } from '../main/ets/domain/models/ModelConfig';
import { ToolResult } from '../main/ets/domain/models/ToolDefinition';
import { TaskGateway } from '../main/ets/domain/tasks/TaskGateway';
import { TaskRule } from '../main/ets/domain/tasks/Task';
import { WatchSpec } from '../main/ets/domain/watch/WatchModels';
import { AgentTool, ReminderGateway, TelephonyGateway, ToolRegistry, ToolRunContext } from '../main/ets/domain/tools/AgentTool';
import { objectSchema } from '../main/ets/domain/tools/ToolSchema';
import { LlmClient, LlmRequest, LlmResponse, LlmStreamListener } from '../main/ets/infra/llm/LlmClient';

class ScriptedLlm implements LlmClient {
  responses: LlmResponse[] = [];
  requests: LlmRequest[] = [];
  private cursor: number = 0;
  streamDeltas: boolean = false;

  async generate(request: LlmRequest, listener: LlmStreamListener, cancelToken: CancelToken): Promise<LlmResponse> {
    this.requests.push(request);
    cancelToken.throwIfCancelled();
    if (this.cursor >= this.responses.length) {
      throw new Error('no scripted response');
    }
    const response = this.responses[this.cursor];
    this.cursor++;
    if (this.streamDeltas && response.content.length > 0) {
      listener.onTextDelta(response.content);
    }
    return response;
  }

  async testConnection(config: ModelConfig, apiKey: string): Promise<string> {
    return 'ok';
  }
}

class PartialThenCancelLlm implements LlmClient {
  requests: LlmRequest[] = [];

  async generate(request: LlmRequest, listener: LlmStreamListener, cancelToken: CancelToken): Promise<LlmResponse> {
    this.requests.push(request);
    listener.onTextDelta('部分回答');
    cancelToken.cancel();
    throw new CancelledError();
  }

  async testConnection(config: ModelConfig, apiKey: string): Promise<string> {
    return 'ok';
  }
}

class FakeReminderGateway implements ReminderGateway {
  async scheduleAlarm(hour: number, minute: number, dayOffset: number, repeatDaily: boolean,
    label: string): Promise<string> {
    return 'alarm-scheduled';
  }
}

class FakeTelephonyGateway implements TelephonyGateway {
  async openCall(number: string): Promise<string> {
    return 'call-opened';
  }

  async openSmsComposer(number: string, message: string): Promise<string> {
    return 'sms-opened';
  }
}

class FakeTaskGateway implements TaskGateway {
  created: number = 0;
  lastGoal: string = '';

  async createTask(goal: string, rule: TaskRule): Promise<string> {
    this.created++;
    this.lastGoal = goal;
    return 'task-created';
  }

  async createWatchTask(topic: string, spec: WatchSpec, rule: TaskRule): Promise<string> {
    return 'watch-created';
  }

  async listTasksSummary(): Promise<string> {
    return 'no tasks';
  }

  async getTaskResultSummary(taskId: string): Promise<string> {
    return 'task-result';
  }

  async cancelTask(taskId: string): Promise<void> {
  }

  async runNow(taskId: string): Promise<void> {
  }

  async retryTask(taskId: string): Promise<void> {
  }

  async deleteTask(taskId: string): Promise<void> {
  }
}

class FakeToolContext implements ToolRunContext {
  readonly reminders: ReminderGateway = new FakeReminderGateway();
  readonly telephony: TelephonyGateway = new FakeTelephonyGateway();
  readonly tasks: TaskGateway = new FakeTaskGateway();

  now(): number {
    return 1000;
  }
}

class FakeTool implements AgentTool {
  readonly name: string;
  readonly description: string = 'fake tool';
  readonly parameters: Record<string, Object> = objectSchema({}, []);
  readonly requiresConfirmation: boolean;
  result: ToolResult;
  throwsError: boolean = false;
  calls: number = 0;

  constructor(name: string, requiresConfirmation: boolean, result: ToolResult) {
    this.name = name;
    this.requiresConfirmation = requiresConfirmation;
    this.result = result;
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    this.calls++;
    if (this.throwsError) {
      throw new Error('boom');
    }
    return this.result;
  }
}

class EventCollector implements AgentEventListener {
  events: AgentEvent[] = [];

  onEvent(event: AgentEvent): void {
    this.events.push(event);
  }

  count(type: AgentEventType): number {
    let total = 0;
    for (let i = 0; i < this.events.length; i++) {
      if (this.events[i].type === type) {
        total++;
      }
    }
    return total;
  }

  find(type: AgentEventType): AgentEvent | null {
    for (let i = 0; i < this.events.length; i++) {
      if (this.events[i].type === type) {
        return this.events[i];
      }
    }
    return null;
  }
}

class StaticConfirmHandler implements ToolConfirmationHandler {
  allowed: boolean;
  calls: number = 0;

  constructor(allowed: boolean) {
    this.allowed = allowed;
  }

  async confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean> {
    this.calls++;
    return this.allowed;
  }
}

class CancellingConfirmHandler implements ToolConfirmationHandler {
  async confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean> {
    cancelToken.cancel();
    return false;
  }
}

class ThrowingConfirmHandler implements ToolConfirmationHandler {
  async confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean> {
    throw new Error('confirm-broken');
  }
}

class ThrowingListener implements AgentEventListener {
  onEvent(event: AgentEvent): void {
    throw new Error('listener-broken');
  }
}

function textResponse(content: string): LlmResponse {
  const response = new LlmResponse();
  response.content = content;
  return response;
}

function toolResponse(calls: ToolCall[]): LlmResponse {
  const response = new LlmResponse();
  response.toolCalls = calls;
  return response;
}

function buildRequest(config: ModelConfig, registry: ToolRegistry, history: ChatMessage[],
  llm: LlmClient, confirmHandler: ToolConfirmationHandler, collector: EventCollector): AgentRunRequest {
  return new AgentRunRequest(
    'session_1',
    config,
    'sk-test',
    history,
    registry.definitions(),
    'system',
    new FakeToolContext(),
    confirmHandler,
    collector,
    new CancelToken()
  );
}

function userHistory(text: string): ChatMessage[] {
  const message = new ChatMessage(MessageRole.USER, text);
  message.sessionId = 'session_1';
  return [message];
}

export default function agentRunnerTest() {
  describe('AgentRunner', () => {
    it('streamsTextAndCompletes', 0, async () => {
      const llm = new ScriptedLlm();
      llm.streamDeltas = true;
      llm.responses.push(textResponse('你好'));
      const registry = new ToolRegistry();
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('hi'), llm, new StaticConfirmHandler(true), collector));

      expect(llm.requests.length).assertEqual(1);
      expect(collector.count(AgentEventType.ASSISTANT_DELTA)).assertEqual(1);
      expect(collector.count(AgentEventType.ASSISTANT_COMPLETED)).assertEqual(1);
      expect(collector.count(AgentEventType.RUN_COMPLETED)).assertEqual(1);
      const completed = collector.find(AgentEventType.RUN_COMPLETED);
      expect(completed !== null ? completed.finalAnswer : '').assertEqual('你好');
    });

    it('executesToolThenAnswers', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', true, ToolResult.success('tool ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(toolResponse([new ToolCall('call_1', 'echo', '{"text":"hi"}')]));
      llm.responses.push(textResponse('完成'));
      const collector = new EventCollector();
      const confirm = new StaticConfirmHandler(true);
      const runner = new AgentRunner(llm, registry);
      const request = buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('请执行'), llm, confirm, collector);
      await runner.run(request);

      expect(tool.calls).assertEqual(1);
      expect(confirm.calls).assertEqual(1);
      expect(collector.count(AgentEventType.TOOL_CONFIRMATION_REQUESTED)).assertEqual(1);
      expect(collector.count(AgentEventType.TOOL_STARTED)).assertEqual(1);
      expect(collector.count(AgentEventType.TOOL_COMPLETED)).assertEqual(1);
      expect(collector.count(AgentEventType.ASSISTANT_COMPLETED)).assertEqual(2);
      expect(llm.requests.length).assertEqual(2);

      const secondHistory = llm.requests[1].messages;
      expect(secondHistory.length).assertEqual(3);
      expect(secondHistory[1].role).assertEqual(MessageRole.ASSISTANT);
      expect(secondHistory[1].toolCalls.length).assertEqual(1);
      expect(secondHistory[1].toolCalls[0].id).assertEqual('call_1');
      expect(secondHistory[2].role).assertEqual(MessageRole.TOOL);
      expect(secondHistory[2].toolCallId).assertEqual('call_1');
      expect(secondHistory[2].toolName).assertEqual('echo');
      expect(secondHistory[2].content).assertEqual('tool ok');
      expect(secondHistory[2].status).assertEqual(MessageStatus.DONE);

      const toolEvent = collector.find(AgentEventType.TOOL_COMPLETED);
      expect(toolEvent !== null && toolEvent.message !== null ? toolEvent.message.status : '')
        .assertEqual(MessageStatus.DONE);
      const done = collector.find(AgentEventType.RUN_COMPLETED);
      expect(done !== null ? done.finalAnswer : '').assertEqual('完成');
    });

    it('recordsDeniedToolWithoutExecuting', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', true, ToolResult.success('tool ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(toolResponse([new ToolCall('call_1', 'echo', '{}')]));
      llm.responses.push(textResponse('已取消操作'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('执行'), llm, new StaticConfirmHandler(false), collector));

      expect(tool.calls).assertEqual(0);
      expect(llm.requests.length).assertEqual(2);
      const history = llm.requests[1].messages;
      expect(history.length).assertEqual(3);
      expect(history[2].role).assertEqual(MessageRole.TOOL);
      expect(history[2].content.indexOf('拒绝') >= 0).assertTrue();
      expect(history[2].status).assertEqual(MessageStatus.ERROR);
      expect(collector.count(AgentEventType.TOOL_STARTED)).assertEqual(0);
    });

    it('convertsToolExceptionIntoErrorObservation', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('boom', false, ToolResult.success('ok'));
      tool.throwsError = true;
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(toolResponse([new ToolCall('call_1', 'boom', '{}')]));
      llm.responses.push(textResponse('工具出错'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('执行'), llm, new StaticConfirmHandler(true), collector));

      const history = llm.requests[1].messages;
      expect(history[2].content.indexOf('工具执行异常') >= 0).assertTrue();
      expect(history[2].status).assertEqual(MessageStatus.ERROR);
      expect(collector.count(AgentEventType.RUN_COMPLETED)).assertEqual(1);
    });

    it('reportsUnknownToolAndContinues', 0, async () => {
      const llm = new ScriptedLlm();
      const registry = new ToolRegistry();
      llm.responses.push(toolResponse([new ToolCall('call_1', 'not_exists', '{}')]));
      llm.responses.push(textResponse('无法执行'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('执行'), llm, new StaticConfirmHandler(true), collector));

      const history = llm.requests[1].messages;
      expect(history[2].content.indexOf('未知工具') >= 0).assertTrue();
      expect(history[2].status).assertEqual(MessageStatus.ERROR);
      expect(collector.count(AgentEventType.RUN_COMPLETED)).assertEqual(1);
    });

    it('executesMultipleToolCallsInOrder', 0, async () => {
      const llm = new ScriptedLlm();
      const first = new FakeTool('first', false, ToolResult.success('first-ok'));
      const second = new FakeTool('second', false, ToolResult.success('second-ok'));
      const registry = new ToolRegistry();
      registry.register(first);
      registry.register(second);
      llm.responses.push(toolResponse([
        new ToolCall('call_1', 'first', '{}'),
        new ToolCall('call_2', 'second', '{}')
      ]));
      llm.responses.push(textResponse('都完成'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('执行两个'), llm, new StaticConfirmHandler(true), collector));

      expect(first.calls).assertEqual(1);
      expect(second.calls).assertEqual(1);
      const history = llm.requests[1].messages;
      expect(history.length).assertEqual(4);
      expect(history[2].toolCallId).assertEqual('call_1');
      expect(history[3].toolCallId).assertEqual('call_2');
    });

    it('requestsFinalAnswerWithoutToolsAfterMaxSteps', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', false, ToolResult.success('ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(toolResponse([new ToolCall('call_1', 'echo', '{}')]));
      llm.responses.push(textResponse('最终回答'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry, 1);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('一直调用工具'), llm, new StaticConfirmHandler(true), collector));

      expect(tool.calls).assertEqual(1);
      expect(llm.requests.length).assertEqual(2);
      expect(llm.requests[0].tools.length).assertEqual(1);
      expect(llm.requests[1].tools.length).assertEqual(0);
      const done = collector.find(AgentEventType.RUN_COMPLETED);
      expect(done !== null ? done.finalAnswer : '').assertEqual('最终回答');
    });

    it('persistsPartialTextOnCancellationDuringStreaming', 0, async () => {
      const llm = new PartialThenCancelLlm();
      const registry = new ToolRegistry();
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('hi'), llm, new StaticConfirmHandler(true), collector));

      expect(collector.count(AgentEventType.RUN_CANCELLED)).assertEqual(1);
      expect(collector.count(AgentEventType.RUN_FAILED)).assertEqual(0);
      const interrupted = collector.find(AgentEventType.ASSISTANT_INTERRUPTED);
      expect(interrupted !== null && interrupted.message !== null ? interrupted.message.content : '')
        .assertEqual('部分回答');
      expect(interrupted !== null && interrupted.message !== null ? interrupted.message.status : '')
        .assertEqual(MessageStatus.INTERRUPTED);
    });

    it('keepsHistoryValidWhenConfirmationHandlerThrows', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', true, ToolResult.success('ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(toolResponse([new ToolCall('call_1', 'echo', '{}')]));
      llm.responses.push(textResponse('未执行'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('执行'), llm, new ThrowingConfirmHandler(), collector));

      expect(tool.calls).assertEqual(0);
      expect(llm.requests.length).assertEqual(2);
      const history = llm.requests[1].messages;
      expect(history.length).assertEqual(3);
      expect(history[2].role).assertEqual(MessageRole.TOOL);
      expect(history[2].toolCallId).assertEqual('call_1');
      expect(history[2].content.indexOf('确认流程异常') >= 0).assertTrue();
      expect(history[2].status).assertEqual(MessageStatus.ERROR);
      expect(collector.count(AgentEventType.RUN_COMPLETED)).assertEqual(1);
    });

    it('completesWhenEventListenerThrows', 0, async () => {
      const llm = new ScriptedLlm();
      llm.streamDeltas = true;
      llm.responses.push(textResponse('正常回答'));
      const registry = new ToolRegistry();
      const runner = new AgentRunner(llm, registry);
      const request = new AgentRunRequest(
        'session_1',
        new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        'sk-test',
        userHistory('hi'),
        registry.definitions(),
        'system',
        new FakeToolContext(),
        new StaticConfirmHandler(true),
        new ThrowingListener(),
        new CancelToken()
      );
      await runner.run(request);
      expect(llm.requests.length).assertEqual(1);
    });

    it('pausesWithoutExecutingWhenPauseOnConfirmation', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', true, ToolResult.success('ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(toolResponse([new ToolCall('call_1', 'echo', '{}')]));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      const request = new AgentRunRequest(
        'session_1',
        new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        'sk-test',
        userHistory('执行'),
        registry.definitions(),
        'system',
        new FakeToolContext(),
        new StaticConfirmHandler(true),
        collector,
        new CancelToken(),
        true
      );
      await runner.run(request);

      expect(tool.calls).assertEqual(0);
      expect(llm.requests.length).assertEqual(1);
      expect(collector.count(AgentEventType.RUN_PAUSED)).assertEqual(1);
      expect(collector.count(AgentEventType.TOOL_CONFIRMATION_REQUESTED)).assertEqual(0);
      expect(collector.count(AgentEventType.TOOL_COMPLETED)).assertEqual(0);
      expect(collector.count(AgentEventType.RUN_COMPLETED)).assertEqual(0);
    });

    it('resumesPendingToolCallsBeforeCallingModel', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', true, ToolResult.success('resumed-ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(textResponse('完成'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      const history: ChatMessage[] = userHistory('执行');
      const assistant = new ChatMessage(MessageRole.ASSISTANT, '');
      assistant.sessionId = 'session_1';
      assistant.toolCalls = [new ToolCall('call_1', 'echo', '{}')];
      history.push(assistant);
      const confirm = new StaticConfirmHandler(true);
      const request = new AgentRunRequest(
        'session_1',
        new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        'sk-test',
        history,
        registry.definitions(),
        'system',
        new FakeToolContext(),
        confirm,
        collector,
        new CancelToken(),
        false
      );
      await runner.run(request);

      expect(tool.calls).assertEqual(1);
      expect(confirm.calls).assertEqual(1);
      expect(llm.requests.length).assertEqual(1);
      const messages = llm.requests[0].messages;
      expect(messages.length).assertEqual(3);
      expect(messages[2].role).assertEqual(MessageRole.TOOL);
      expect(messages[2].toolCallId).assertEqual('call_1');
      expect(messages[2].content).assertEqual('resumed-ok');
      expect(collector.count(AgentEventType.TOOL_COMPLETED)).assertEqual(1);
      const done = collector.find(AgentEventType.RUN_COMPLETED);
      expect(done !== null ? done.finalAnswer : '').assertEqual('完成');
    });

    it('recordsDeniedPendingToolCallAndContinues', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', true, ToolResult.success('ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(textResponse('已取消操作'));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      const history: ChatMessage[] = userHistory('执行');
      const assistant = new ChatMessage(MessageRole.ASSISTANT, '');
      assistant.sessionId = 'session_1';
      assistant.toolCalls = [new ToolCall('call_1', 'echo', '{}')];
      history.push(assistant);
      const request = new AgentRunRequest(
        'session_1',
        new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        'sk-test',
        history,
        registry.definitions(),
        'system',
        new FakeToolContext(),
        new StaticConfirmHandler(false),
        collector,
        new CancelToken(),
        false
      );
      await runner.run(request);

      expect(tool.calls).assertEqual(0);
      const messages = llm.requests[0].messages;
      expect(messages[2].role).assertEqual(MessageRole.TOOL);
      expect(messages[2].content.indexOf('拒绝') >= 0).assertTrue();
      expect(collector.count(AgentEventType.RUN_COMPLETED)).assertEqual(1);
    });

    it('fillsCancelledToolResultsWhenCancelledDuringConfirmation', 0, async () => {
      const llm = new ScriptedLlm();
      const tool = new FakeTool('echo', true, ToolResult.success('ok'));
      const registry = new ToolRegistry();
      registry.register(tool);
      llm.responses.push(toolResponse([
        new ToolCall('call_1', 'echo', '{}'),
        new ToolCall('call_2', 'echo', '{}')
      ]));
      const collector = new EventCollector();
      const runner = new AgentRunner(llm, registry);
      await runner.run(buildRequest(new ModelConfig('', 'test', 'https://example.com/v1', 'm'),
        registry, userHistory('执行'), llm, new CancellingConfirmHandler(), collector));

      expect(tool.calls).assertEqual(0);
      expect(collector.count(AgentEventType.TOOL_COMPLETED)).assertEqual(2);
      expect(collector.count(AgentEventType.RUN_CANCELLED)).assertEqual(1);
      for (let i = 0; i < collector.events.length; i++) {
        const event = collector.events[i];
        if (event.type === AgentEventType.TOOL_COMPLETED && event.message !== null) {
          expect(event.message.content.indexOf('用户已取消') >= 0).assertTrue();
        }
      }
    });
  });
}
