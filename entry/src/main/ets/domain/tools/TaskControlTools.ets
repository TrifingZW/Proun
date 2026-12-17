import { errorMessage } from '../../common/CancelToken';
import { readString } from '../../common/JsonUtil';
import { ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRunContext } from './AgentTool';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema } from './ToolSchema';

function taskIdSchema(description: string): Record<string, Object> {
  const props: Record<string, Object> = {};
  props['taskId'] = propSchema('string', description);
  return objectSchema(props, ['taskId']);
}

/**
 * 列出当前委托与关注任务。
 */
export class ListTasksTool implements AgentTool {
  readonly name: string = 'list_tasks';
  readonly description: string = '列出当前所有委托任务与每日关注任务及其状态、触发规则与最近结果摘要。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('task', 'tasks', true, false,
    ['任务列表', '我的任务', '委托任务', '关注任务', '进行中的任务', '定时任务']);
  readonly parameters: Record<string, Object> = objectSchema({}, []);

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    try {
      return ToolResult.success(await context.tasks.listTasksSummary());
    } catch (err) {
      return ToolResult.failure(`读取任务列表失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 查询任务结果与每日摘要历史。
 */
export class GetTaskResultTool implements AgentTool {
  readonly name: string = 'get_task_result';
  readonly description: string = '根据任务 ID 查看任务状态、最近结果、错误或最近每日摘要记录。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('task', 'tasks', true, false,
    ['任务结果', '每日摘要', '任务详情', '关注结果', '摘要历史']);
  readonly parameters: Record<string, Object> = taskIdSchema('任务 ID，可从 list_tasks 获取。');

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const taskId = readString(args, 'taskId', '').trim();
    if (taskId.length === 0) {
      return ToolResult.failure('缺少 taskId');
    }
    try {
      return ToolResult.success(await context.tasks.getTaskResultSummary(taskId));
    } catch (err) {
      return ToolResult.failure(`读取任务结果失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 取消任务。
 */
export class CancelTaskTool implements AgentTool {
  readonly name: string = 'cancel_task';
  readonly description: string = '取消一个待触发、待确认或失败的任务（任务执行中无法取消）。';
  readonly requiresConfirmation: boolean = true;
  readonly meta: ToolMeta = new ToolMeta('task', 'tasks', false, false,
    ['取消', '停止', '取消任务', '停止任务', '不用提醒了', '取消委托', '取消关注']);
  readonly parameters: Record<string, Object> = taskIdSchema('要取消的任务 ID。');

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const taskId = readString(args, 'taskId', '').trim();
    if (taskId.length === 0) {
      return ToolResult.failure('缺少 taskId');
    }
    try {
      await context.tasks.cancelTask(taskId);
      return ToolResult.success(`已取消任务 ${taskId}。`);
    } catch (err) {
      return ToolResult.failure(`取消任务失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 立即执行任务。
 */
export class RunTaskNowTool implements AgentTool {
  readonly name: string = 'run_task_now';
  readonly description: string = '立即执行一个待触发或失败的任务；若任务需要工具确认会进入待确认状态。';
  readonly requiresConfirmation: boolean = true;
  readonly meta: ToolMeta = new ToolMeta('task', 'tasks', false, false,
    ['立即执行', '马上执行', '马上运行', '现在执行任务', '立刻处理任务']);
  readonly parameters: Record<string, Object> = taskIdSchema('要执行的任务 ID。');

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const taskId = readString(args, 'taskId', '').trim();
    if (taskId.length === 0) {
      return ToolResult.failure('缺少 taskId');
    }
    try {
      await context.tasks.runNow(taskId);
      return ToolResult.success(`已触发任务 ${taskId} 执行，可使用 get_task_result 查看结果。`);
    } catch (err) {
      return ToolResult.failure(`执行任务失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 重试失败任务。
 */
export class RetryTaskTool implements AgentTool {
  readonly name: string = 'retry_task';
  readonly description: string = '重试一个失败的任务。';
  readonly requiresConfirmation: boolean = true;
  readonly meta: ToolMeta = new ToolMeta('task', 'tasks', false, false, ['重试', '重试任务', '再试一次任务', '重新执行']);
  readonly parameters: Record<string, Object> = taskIdSchema('要重试的任务 ID。');

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const taskId = readString(args, 'taskId', '').trim();
    if (taskId.length === 0) {
      return ToolResult.failure('缺少 taskId');
    }
    try {
      await context.tasks.retryTask(taskId);
      return ToolResult.success(`已重试任务 ${taskId}。`);
    } catch (err) {
      return ToolResult.failure(`重试任务失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 删除终态或失败任务。
 */
export class DeleteTaskTool implements AgentTool {
  readonly name: string = 'delete_task';
  readonly description: string = '删除已完成、已取消或失败的任务及其执行记录，不可恢复。';
  readonly requiresConfirmation: boolean = true;
  readonly meta: ToolMeta = new ToolMeta('task', 'tasks', false, false,
    ['删除', '移除', '删除任务', '移除任务', '清理任务']);
  readonly parameters: Record<string, Object> = taskIdSchema('要删除的任务 ID。');

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const taskId = readString(args, 'taskId', '').trim();
    if (taskId.length === 0) {
      return ToolResult.failure('缺少 taskId');
    }
    try {
      await context.tasks.deleteTask(taskId);
      return ToolResult.success(`已删除任务 ${taskId}。`);
    } catch (err) {
      return ToolResult.failure(`删除任务失败：${errorMessage(err as Object)}`);
    }
  }
}
