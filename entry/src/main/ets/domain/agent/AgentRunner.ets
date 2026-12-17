import { CancelToken, CancelledError, errorMessage } from '../../common/CancelToken';
import { CallbackStreamListener, LlmClient, LlmRequest, LlmResponse } from '../../infra/llm/LlmClient';
import { AgentEvent, AgentEventType, AgentEventListener } from '../models/AgentEvent';
import { ChatMessage, MessageRole, MessageStatus, ToolCall } from '../models/ChatMessage';
import { ModelConfig } from '../models/ModelConfig';
import { ToolDefinition, ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRegistry, ToolRunContext } from '../tools/AgentTool';
import { parseToolArgumentsJson, validateToolArguments } from '../tools/ToolSchema';
import { trimHistoryToBudget } from './HistoryTrimmer';

const DEFAULT_MAX_CONTEXT_CHARS: number = 16000;

/**
 * 需要用户确认的工具调用处理器。
 */
export interface ToolConfirmationHandler {
  /**
   * 请求用户确认工具调用。
   * @param toolCall 待执行的工具调用。
   * @param cancelToken 取消令牌，取消时应返回拒绝。
   * @returns 是否允许执行。
   */
  confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean>;
}

/**
 * 一次智能体运行的输入与协作者。
 */
export class AgentRunRequest {
  sessionId: string;
  config: ModelConfig;
  apiKey: string;
  history: ChatMessage[];
  tools: ToolDefinition[];
  systemPrompt: string;
  toolContext: ToolRunContext;
  confirmHandler: ToolConfirmationHandler;
  listener: AgentEventListener;
  cancelToken: CancelToken;
  pauseOnConfirmation: boolean;

  constructor(sessionId: string, config: ModelConfig, apiKey: string, history: ChatMessage[],
    tools: ToolDefinition[], systemPrompt: string, toolContext: ToolRunContext,
    confirmHandler: ToolConfirmationHandler, listener: AgentEventListener, cancelToken: CancelToken,
    pauseOnConfirmation: boolean = false) {
    this.sessionId = sessionId;
    this.config = config;
    this.apiKey = apiKey;
    this.history = history;
    this.tools = tools;
    this.systemPrompt = systemPrompt;
    this.toolContext = toolContext;
    this.confirmHandler = confirmHandler;
    this.listener = listener;
    this.cancelToken = cancelToken;
    this.pauseOnConfirmation = pauseOnConfirmation;
  }
}

/**
 * 工具调用循环的单步结果。
 */
enum ToolLoopOutcome {
  CONTINUE = 'continue',
  CANCELLED = 'cancelled',
  PAUSED = 'paused'
}

/**
 * 记录本次模型流式输出已累积的文本，用于异常或取消时保留部分回复。
 */
class PartialTextHolder {
  text: string = '';
}

/**
 * 工具调用型智能体循环：模型推理 -> 调用工具 -> 观察结果 -> 继续推理。
 */
export class AgentRunner {
  private llm: LlmClient;
  private registry: ToolRegistry;
  private maxSteps: number;
  private maxContextChars: number;

  constructor(llm: LlmClient, registry: ToolRegistry, maxSteps: number = 8,
    maxContextChars: number = DEFAULT_MAX_CONTEXT_CHARS) {
    this.llm = llm;
    this.registry = registry;
    this.maxSteps = maxSteps;
    this.maxContextChars = maxContextChars;
  }

  /**
   * 执行一次完整运行，通过事件回调输出消息与状态变化。
   * @param request 运行请求。
   */
  async run(request: AgentRunRequest): Promise<void> {
    const history: ChatMessage[] = request.history.slice();
    const cancel = request.cancelToken;
    const partial = new PartialTextHolder();
    try {
      const pendingOutcome = await this.resolvePendingToolCalls(request, history, cancel);
      if (pendingOutcome === ToolLoopOutcome.PAUSED) {
        return;
      }
      if (pendingOutcome === ToolLoopOutcome.CANCELLED) {
        this.emitRunCancelled(request);
        return;
      }

      for (let step = 0; step < this.maxSteps; step++) {
        cancel.throwIfCancelled();
        const response = await this.callModel(request, history, request.tools, partial, cancel);
        partial.text = '';
        const assistant = this.createAssistantMessage(request.sessionId, response.content, response.toolCalls,
          MessageStatus.DONE);
        this.emitAssistantCompleted(request, assistant);
        history.push(assistant);
        if (response.toolCalls.length === 0) {
          this.emitRunCompleted(request, assistant.content);
          return;
        }
        const outcome = await this.executeToolCalls(request, history, response.toolCalls, cancel);
        if (outcome === ToolLoopOutcome.PAUSED) {
          return;
        }
        if (outcome === ToolLoopOutcome.CANCELLED) {
          this.emitRunCancelled(request);
          return;
        }
      }

      // 1) 达到最大步数后禁用工具，请求模型给出最终回答
      cancel.throwIfCancelled();
      const finalResponse = await this.callModel(request, history, [], partial, cancel);
      partial.text = '';
      const finalMessage = this.createAssistantMessage(request.sessionId, finalResponse.content, [],
        MessageStatus.DONE);
      this.emitAssistantCompleted(request, finalMessage);
      history.push(finalMessage);
      this.emitRunCompleted(request, finalMessage.content);
    } catch (err) {
      if (err instanceof CancelledError || cancel.cancelled) {
        this.emitInterruptedIfNeeded(request, partial.text);
        this.emitRunCancelled(request);
        return;
      }
      this.emitInterruptedIfNeeded(request, partial.text);
      const failed = new AgentEvent(AgentEventType.RUN_FAILED);
      failed.error = errorMessage(err as Object);
      this.emitEvent(request, failed);
    }
  }

  /**
   * 调用模型并转发文本增量。
   * @param request 运行请求。
   * @param history 当前上下文消息。
   * @param tools 本轮允许使用的工具。
   * @param partial 部分文本容器。
   * @param cancel 取消令牌。
   * @returns 模型响应。
   */
  private callModel(request: AgentRunRequest, history: ChatMessage[], tools: ToolDefinition[],
    partial: PartialTextHolder, cancel: CancelToken): Promise<LlmResponse> {
    partial.text = '';
    const listener = new CallbackStreamListener((delta: string) => {
      if (delta.length === 0) {
        return;
      }
      partial.text += delta;
      const event = new AgentEvent(AgentEventType.ASSISTANT_DELTA);
      event.delta = delta;
      this.emitEvent(request, event);
    });
    const trimmedHistory = trimHistoryToBudget(history, this.maxContextChars);
    const llmRequest = new LlmRequest(request.config, request.apiKey, request.systemPrompt, trimmedHistory, tools);
    return this.llm.generate(llmRequest, listener, cancel);
  }

  /**
   * 顺序执行一轮工具调用，并在取消时补齐剩余调用的取消观察结果。
   * @param request 运行请求。
   * @param history 上下文消息。
   * @param toolCalls 本轮工具调用列表。
   * @param cancel 取消令牌。
   * @returns 是否因取消而中止。
   */
  private async executeToolCalls(request: AgentRunRequest, history: ChatMessage[], toolCalls: ToolCall[],
    cancel: CancelToken): Promise<ToolLoopOutcome> {
    for (let i = 0; i < toolCalls.length; i++) {
      if (cancel.cancelled) {
        this.appendCancelledRange(request, history, toolCalls, i);
        return ToolLoopOutcome.CANCELLED;
      }
      const outcome = await this.executeSingleToolCall(request, history, toolCalls[i], cancel);
      if (outcome === ToolLoopOutcome.PAUSED) {
        return ToolLoopOutcome.PAUSED;
      }
      if (outcome === ToolLoopOutcome.CANCELLED) {
        this.appendCancelledRange(request, history, toolCalls, i);
        return ToolLoopOutcome.CANCELLED;
      }
    }
    return ToolLoopOutcome.CONTINUE;
  }

  /**
   * 处理历史中缺少工具结果的待续调用（等待确认暂停后的断点恢复）。
   * @param request 运行请求。
   * @param history 上下文消息。
   * @param cancel 取消令牌。
   * @returns 循环结果。
   */
  private async resolvePendingToolCalls(request: AgentRunRequest, history: ChatMessage[],
    cancel: CancelToken): Promise<ToolLoopOutcome> {
    const pending = this.findPendingToolCalls(history);
    if (pending.length === 0) {
      return ToolLoopOutcome.CONTINUE;
    }
    return this.executeToolCalls(request, history, pending, cancel);
  }

  /**
   * 查找末尾 assistant 消息中尚无对应 tool 结果的工具调用。
   * @param history 上下文消息。
   * @returns 待执行的工具调用列表。
   */
  private findPendingToolCalls(history: ChatMessage[]): ToolCall[] {
    let index = history.length - 1;
    const doneIds: string[] = [];
    while (index >= 0 && history[index].role === MessageRole.TOOL) {
      doneIds.push(history[index].toolCallId);
      index--;
    }
    if (index < 0) {
      return [];
    }
    const last = history[index];
    if (last.role !== MessageRole.ASSISTANT || last.toolCalls.length === 0) {
      return [];
    }
    const pending: ToolCall[] = [];
    for (let i = 0; i < last.toolCalls.length; i++) {
      const call = last.toolCalls[i];
      let done = false;
      for (let j = 0; j < doneIds.length; j++) {
        if (doneIds[j] === call.id) {
          done = true;
          break;
        }
      }
      if (!done) {
        pending.push(call);
      }
    }
    return pending;
  }

  /**
   * 执行单个工具调用并在成功后写入观察结果。
   * @param request 运行请求。
   * @param history 上下文消息。
   * @param call 工具调用。
   * @param cancel 取消令牌。
   * @returns 单步结果。
   */
  private async executeSingleToolCall(request: AgentRunRequest, history: ChatMessage[], call: ToolCall,
    cancel: CancelToken): Promise<ToolLoopOutcome> {
    let result: ToolResult | null = null;
    const tool = this.registry.get(call.name);
    if (tool === null) {
      result = ToolResult.failure(`未知工具：${call.name}`);
    } else {
      let parsedArgs: Record<string, Object> | null = null;
      let parseError = '';
      try {
        parsedArgs = parseToolArgumentsJson(call.argumentsJson);
      } catch (err) {
        parseError = errorMessage(err as Object);
      }
      if (parsedArgs === null || parseError.length > 0) {
        result = ToolResult.failure(`工具参数不是有效的 JSON 对象：${parseError}`);
      } else {
        const validationError = validateToolArguments(tool.parameters, parsedArgs);
        if (validationError.length > 0) {
          result = ToolResult.failure(`参数校验失败：${validationError}`);
        } else if (tool.requiresConfirmation) {
          if (request.pauseOnConfirmation) {
            const pausedEvent = new AgentEvent(AgentEventType.RUN_PAUSED);
            pausedEvent.toolCall = call;
            this.emitEvent(request, pausedEvent);
            return ToolLoopOutcome.PAUSED;
          }
          const confirmEvent = new AgentEvent(AgentEventType.TOOL_CONFIRMATION_REQUESTED);
          confirmEvent.toolCall = call;
          this.emitEvent(request, confirmEvent);
          let allowed = false;
          let confirmError = '';
          try {
            allowed = await request.confirmHandler.confirm(call, cancel);
          } catch (err) {
            confirmError = errorMessage(err as Object);
          }
          if (cancel.cancelled) {
            return ToolLoopOutcome.CANCELLED;
          }
          if (confirmError.length > 0) {
            result = ToolResult.failure(`确认流程异常：${confirmError}`);
          } else if (!allowed) {
            result = ToolResult.failure('用户拒绝了此操作，工具未执行。');
          } else {
            result = await this.executeWithEvents(request, tool, parsedArgs, call);
          }
        } else {
          result = await this.executeWithEvents(request, tool, parsedArgs, call);
        }
      }
    }
    if (result === null) {
      result = ToolResult.failure('工具未产生结果');
    }
    this.appendToolResult(request, history, call, result);
    return ToolLoopOutcome.CONTINUE;
  }

  /**
   * 发出工具开始事件并执行工具，捕获异常转为失败结果。
   * @param request 运行请求。
   * @param tool 工具实现。
   * @param args 已校验的参数。
   * @param call 工具调用信息。
   * @returns 工具结果。
   */
  private async executeWithEvents(request: AgentRunRequest, tool: AgentTool, args: Record<string, Object>,
    call: ToolCall): Promise<ToolResult> {
    const started = new AgentEvent(AgentEventType.TOOL_STARTED);
    started.toolCall = call;
    this.emitEvent(request, started);
    try {
      return await tool.execute(args, request.toolContext);
    } catch (err) {
      return ToolResult.failure(`工具执行异常：${errorMessage(err as Object)}`);
    }
  }

  /**
   * 为指定范围及之后的工具调用补充取消观察结果，保持会话历史合法。
   * @param request 运行请求。
   * @param history 上下文消息。
   * @param toolCalls 本轮工具调用列表。
   * @param fromIndex 起始下标。
   */
  private appendCancelledRange(request: AgentRunRequest, history: ChatMessage[], toolCalls: ToolCall[],
    fromIndex: number): void {
    for (let j = fromIndex; j < toolCalls.length; j++) {
      this.appendToolResult(request, history, toolCalls[j], ToolResult.failure('用户已取消，该工具未执行。'));
    }
  }

  /**
   * 将工具结果写入上下文并发出完成事件。
   * @param request 运行请求。
   * @param history 上下文消息。
   * @param call 工具调用信息。
   * @param result 工具结果。
   */
  private appendToolResult(request: AgentRunRequest, history: ChatMessage[], call: ToolCall,
    result: ToolResult): void {
    const message = new ChatMessage(MessageRole.TOOL, result.content);
    message.sessionId = request.sessionId;
    message.toolCallId = call.id;
    message.toolName = call.name;
    message.status = result.ok ? MessageStatus.DONE : MessageStatus.ERROR;
    history.push(message);
    const event = new AgentEvent(AgentEventType.TOOL_COMPLETED);
    event.message = message;
    event.toolCall = call;
    this.emitEvent(request, event);
  }

  /**
   * 构造助手消息。
   * @param sessionId 会话 ID。
   * @param content 文本内容。
   * @param toolCalls 工具调用列表。
   * @param status 消息状态。
   * @returns 助手消息。
   */
  private createAssistantMessage(sessionId: string, content: string, toolCalls: ToolCall[],
    status: MessageStatus): ChatMessage {
    const message = new ChatMessage(MessageRole.ASSISTANT, content);
    message.sessionId = sessionId;
    message.toolCalls = toolCalls;
    message.status = status;
    return message;
  }

  /**
   * 发出助手消息完成事件。
   * @param request 运行请求。
   * @param message 助手消息。
   */
  private emitAssistantCompleted(request: AgentRunRequest, message: ChatMessage): void {
    const event = new AgentEvent(AgentEventType.ASSISTANT_COMPLETED);
    event.message = message;
    this.emitEvent(request, event);
  }

  /**
   * 存在部分文本时发出中断消息事件。
   * @param request 运行请求。
   * @param partialText 部分文本。
   */
  private emitInterruptedIfNeeded(request: AgentRunRequest, partialText: string): void {
    if (partialText.trim().length === 0) {
      return;
    }
    const message = this.createAssistantMessage(request.sessionId, partialText, [], MessageStatus.INTERRUPTED);
    const event = new AgentEvent(AgentEventType.ASSISTANT_INTERRUPTED);
    event.message = message;
    this.emitEvent(request, event);
  }

  /**
   * 发出运行完成事件。
   * @param request 运行请求。
   * @param finalAnswer 最终回答。
   */
  private emitRunCompleted(request: AgentRunRequest, finalAnswer: string): void {
    const event = new AgentEvent(AgentEventType.RUN_COMPLETED);
    event.finalAnswer = finalAnswer;
    this.emitEvent(request, event);
  }

  /**
   * 发出运行取消事件。
   * @param request 运行请求。
   */
  private emitRunCancelled(request: AgentRunRequest): void {
    this.emitEvent(request, new AgentEvent(AgentEventType.RUN_CANCELLED));
  }

  /**
   * 安全发出事件，避免监听器异常破坏智能体循环与会话历史一致性。
   * @param request 运行请求。
   * @param event 事件。
   */
  private emitEvent(request: AgentRunRequest, event: AgentEvent): void {
    try {
      request.listener.onEvent(event);
    } catch (err) {
    }
  }
}
