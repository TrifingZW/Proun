import { CancelToken } from '../common/CancelToken';
import { ToolConfirmationHandler } from '../domain/agent/AgentRunner';
import { Task, TaskKind } from '../domain/tasks/Task';
import { TaskRunExecutor, TaskRunOutcome } from '../domain/tasks/TaskPorts';
import { TaskExecutor } from './TaskExecutor';
import { WatchExecutor } from './WatchExecutor';

/**
 * 按任务类型分发到委托执行器或每日关注执行器。
 */
export class TaskExecutionRouter implements TaskRunExecutor {
  private delegateExecutor: TaskExecutor;
  private watchExecutor: WatchExecutor;

  constructor(delegateExecutor: TaskExecutor, watchExecutor: WatchExecutor) {
    this.delegateExecutor = delegateExecutor;
    this.watchExecutor = watchExecutor;
  }

  execute(task: Task, resume: boolean, pauseOnConfirmation: boolean,
    confirmHandler: ToolConfirmationHandler | null, cancelToken: CancelToken): Promise<TaskRunOutcome> {
    if (task.kind === TaskKind.WATCH) {
      return this.watchExecutor.execute(task, resume, pauseOnConfirmation, confirmHandler, cancelToken);
    }
    return this.delegateExecutor.execute(task, resume, pauseOnConfirmation, confirmHandler, cancelToken);
  }
}
