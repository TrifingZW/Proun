import { ChatMessage, ToolCall } from './ChatMessage';

/**
 * 单次智能体运行向 UI 暴露的事件类型。
 */
export enum AgentEventType {
  ASSISTANT_DELTA = 'assistant_delta',
  ASSISTANT_COMPLETED = 'assistant_completed',
  ASSISTANT_INTERRUPTED = 'assistant_interrupted',
  TOOL_CONFIRMATION_REQUESTED = 'tool_confirmation_requested',
  TOOL_STARTED = 'tool_started',
  TOOL_COMPLETED = 'tool_completed',
  RUN_PAUSED = 'run_paused',
  RUN_COMPLETED = 'run_completed',
  RUN_FAILED = 'run_failed',
  RUN_CANCELLED = 'run_cancelled'
}

/**
 * 智能体运行事件。
 */
export class AgentEvent {
  type: AgentEventType;
  message: ChatMessage | null = null;
  delta: string = '';
  toolCall: ToolCall | null = null;
  error: string = '';
  finalAnswer: string = '';

  constructor(type: AgentEventType) {
    this.type = type;
  }
}

/**
 * 智能体事件监听器。
 */
export interface AgentEventListener {
  onEvent(event: AgentEvent): void;
}
