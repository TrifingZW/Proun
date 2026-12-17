import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { CancelToken, errorMessage } from '../common/CancelToken';
import { ToolConfirmationHandler } from '../domain/agent/AgentRunner';
import { ChatMessage, ToolCall } from '../domain/models/ChatMessage';
import { Task, TaskKind } from '../domain/tasks/Task';
import { TaskRun } from '../domain/tasks/TaskRun';
import { AppServices } from './AppServices';

/**
 * 委托任务界面状态控制器：任务列表、详情记录、确认交互与前台同步。
 */
@ObservedV2
export class TaskController {
  @Trace tasks: Task[] = [];
  @Trace activeTaskId: string = '';
  @Trace activeTask: Task | null = null;
  @Trace activeMessages: ChatMessage[] = [];
  @Trace activeRuns: TaskRun[] = [];
  @Trace pendingConfirmation: ToolCall | null = null;
  @Trace busyTaskId: string = '';
  @Trace errorText: string = '';
  @Trace initialized: boolean = false;

  private services: AppServices | null = null;
  private context: common.UIAbilityContext | null = null;
  private confirmResolver: ((allowed: boolean) => void) | null = null;
  private notificationAsked: boolean = false;

  /**
   * 初始化任务状态，执行前台补跑并加载任务列表。
   * @param services 应用依赖容器。
   * @param context UIAbility 上下文。
   */
  async init(services: AppServices, context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.services = services;
    this.context = context;
    await this.refresh();
    this.initialized = true;
    this.handleForeground();
  }

  /**
   * 应用回到前台时补跑到期任务并刷新界面状态。
   */
  async handleForeground(): Promise<void> {
    if (!this.initialized || this.services === null) {
      return;
    }
    if (this.pendingConfirmation !== null || this.busyTaskId.length > 0) {
      await this.refresh();
      return;
    }
    try {
      await this.services.taskService.handleForeground();
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    }
    await this.refresh();
    if (this.tasks.length > 0) {
      await this.ensureNotificationPermission();
    }
  }

  /**
   * 从数据库刷新任务列表与当前详情。
   */
  async refresh(): Promise<void> {
    const services = this.services;
    if (services === null) {
      return;
    }
    try {
      this.tasks = await services.tasks.listTasks();
      if (this.activeTaskId.length > 0) {
        const active = await services.tasks.getTask(this.activeTaskId);
        if (active === null) {
          this.activeTaskId = '';
          this.activeTask = null;
          this.activeMessages = [];
          this.activeRuns = [];
        } else {
          this.activeTask = active;
          if (active.kind === TaskKind.WATCH) {
            this.activeMessages = [];
            this.activeRuns = await services.watch.listRuns(active.id, 60);
          } else {
            this.activeRuns = [];
            this.activeMessages = await services.sessions.listMessages(active.sessionId);
          }
        }
      }
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    }
  }

  /**
   * 打开任务详情并加载执行记录。
   * @param taskId 任务 ID。
   */
  async openTask(taskId: string): Promise<void> {
    const services = this.services;
    if (services === null) {
      return;
    }
    if (this.pendingConfirmation !== null && this.activeTaskId !== taskId) {
      this.errorText = '请先处理当前待确认操作';
      return;
    }
    try {
      const task = await services.tasks.getTask(taskId);
      if (task === null) {
        throw new Error('委托任务不存在');
      }
      this.activeTaskId = taskId;
      this.activeTask = task;
      if (task.kind === TaskKind.WATCH) {
        this.activeMessages = [];
        this.activeRuns = await services.watch.listRuns(task.id, 60);
      } else {
        this.activeRuns = [];
        this.activeMessages = await services.sessions.listMessages(task.sessionId);
      }
      this.errorText = '';
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    }
  }

  /**
   * 关闭任务详情。
   */
  closeTask(): void {
    if (this.pendingConfirmation !== null || this.busyTaskId.length > 0) {
      return;
    }
    this.activeTaskId = '';
    this.activeTask = null;
    this.activeMessages = [];
    this.activeRuns = [];
  }

  /**
   * 清除错误提示。
   */
  clearError(): void {
    this.errorText = '';
  }

  /**
   * 首次进入任务页时引导开启通知权限。
   */
  async ensureNotificationPermission(): Promise<void> {
    if (this.notificationAsked || this.context === null) {
      return;
    }
    this.notificationAsked = true;
    try {
      const enabled = await notificationManager.isNotificationEnabled();
      if (!enabled) {
        await notificationManager.requestEnableNotification(this.context);
      }
    } catch (err) {
    }
  }

  /**
   * 立即执行任务。
   * @param taskId 任务 ID。
   */
  async runTaskNow(taskId: string): Promise<void> {
    const services = this.services;
    if (services === null) {
      return;
    }
    if (!this.prepareAction(taskId)) {
      return;
    }
    try {
      await services.taskService.runNow(taskId);
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    } finally {
      this.busyTaskId = '';
      await this.refresh();
    }
  }

  /**
   * 重试失败任务。
   * @param taskId 任务 ID。
   */
  async retryTask(taskId: string): Promise<void> {
    const services = this.services;
    if (services === null) {
      return;
    }
    if (!this.prepareAction(taskId)) {
      return;
    }
    try {
      await services.taskService.retryTask(taskId);
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    } finally {
      this.busyTaskId = '';
      await this.refresh();
    }
  }

  /**
   * 取消任务。
   * @param taskId 任务 ID。
   */
  async cancelTask(taskId: string): Promise<void> {
    const services = this.services;
    if (services === null) {
      return;
    }
    if (!this.prepareAction(taskId)) {
      return;
    }
    try {
      await services.taskService.cancelTask(taskId);
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    } finally {
      this.busyTaskId = '';
      await this.refresh();
    }
  }

  /**
   * 删除已结束/失败任务。
   * @param taskId 任务 ID。
   */
  async deleteTask(taskId: string): Promise<void> {
    const services = this.services;
    if (services === null) {
      return;
    }
    if (!this.prepareAction(taskId)) {
      return;
    }
    try {
      await services.taskService.deleteTask(taskId);
      if (this.activeTaskId === taskId) {
        this.activeTaskId = '';
        this.activeTask = null;
        this.activeMessages = [];
        this.activeRuns = [];
      }
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    } finally {
      this.busyTaskId = '';
      await this.refresh();
    }
  }

  /**
   * 恢复等待确认的任务，运行中出现确认请求时展示确认卡片。
   * @param taskId 任务 ID。
   */
  async resumeTask(taskId: string): Promise<void> {
    const services = this.services;
    if (services === null) {
      return;
    }
    if (!this.prepareAction(taskId)) {
      return;
    }
    try {
      await services.taskService.resumeTask(taskId, new TaskConfirmHandler(this));
    } catch (err) {
      this.errorText = errorMessage(err as Object);
    } finally {
      this.pendingConfirmation = null;
      this.confirmResolver = null;
      this.busyTaskId = '';
      await this.refresh();
    }
  }

  /**
   * 响应本次恢复运行中的工具确认请求。
   * @param allowed 是否允许执行。
   */
  confirmPending(allowed: boolean): void {
    const resolver = this.confirmResolver;
    this.confirmResolver = null;
    this.pendingConfirmation = null;
    if (resolver !== null) {
      resolver(allowed);
    }
  }

  /**
   * 请求用户确认工具调用，取消时自动拒绝。
   * @param toolCall 工具调用。
   * @param token 取消令牌。
   * @returns 是否允许执行。
   */
  requestConfirmation(toolCall: ToolCall, token: CancelToken): Promise<boolean> {
    return new Promise<boolean>((resolve: (allowed: boolean) => void) => {
      this.pendingConfirmation = toolCall;
      this.confirmResolver = (allowed: boolean) => {
        this.confirmResolver = null;
        this.pendingConfirmation = null;
        resolve(allowed);
      };
      token.onCancel(() => {
        const resolver = this.confirmResolver;
        this.confirmResolver = null;
        this.pendingConfirmation = null;
        if (resolver !== null) {
          resolver(false);
        }
      });
    });
  }

  /**
   * 检查并标记任务操作占用。
   * @param taskId 任务 ID。
   * @returns 可以执行操作返回 true。
   */
  private prepareAction(taskId: string): boolean {
    if (this.pendingConfirmation !== null) {
      this.errorText = '请先处理待确认操作';
      return false;
    }
    if (this.busyTaskId.length > 0) {
      this.errorText = '任务正在执行，请稍候';
      return false;
    }
    this.errorText = '';
    this.busyTaskId = taskId;
    return true;
  }
}

/**
 * 将恢复执行中的工具确认请求转发给 TaskController。
 */
class TaskConfirmHandler implements ToolConfirmationHandler {
  private controller: TaskController;

  constructor(controller: TaskController) {
    this.controller = controller;
  }

  confirm(toolCall: ToolCall, cancelToken: CancelToken): Promise<boolean> {
    return this.controller.requestConfirmation(toolCall, cancelToken);
  }
}
