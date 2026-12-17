import { formatDateTime } from '../common/TimeFormat';
import { ChatMessage, MessageRole, MessageStatus, ToolCall } from '../domain/models/ChatMessage';
import { Task, TaskKind, TaskRepeat, TaskStatus } from '../domain/tasks/Task';
import { TaskRun, TaskRunSource, TaskRunStatus } from '../domain/tasks/TaskRun';
import { describeTaskSchedule } from '../domain/tasks/TaskSchedule';
import { toolDisplayName } from '../domain/tools/AgentTool';
import { TaskController } from '../service/TaskController';
import { MarkdownView } from './MarkdownView';
import { MOTION_FAST, MOTION_NORMAL, MotionReveal, motion, RunningMark } from './Motion';
import { ProunEmblem } from './ProunEmblem';
import { UI_INK, UI_INK_SOFT, UI_LINE_SOFT, UI_MUTED, UI_ON_INK, UI_PAPER, UI_PAPER_LIGHT, UI_RED, UI_RED_DARK } from './UiTheme';

/**
 * 委托任务视图：列表、状态操作与任务详情（含确认卡片与执行记录）。
 */
@ComponentV2
export struct TasksView {
  @Require @Param controller: TaskController;
  @Local shown: boolean = false;

  aboutToAppear(): void {
    this.controller.ensureNotificationPermission();
    if (this.controller.initialized) {
      this.controller.refresh();
    }
  }

  /**
   * 状态中文标签。
   * @param status 任务状态。
   * @returns 标签文本。
   */
  private statusLabel(status: string): string {
    if (status === TaskStatus.SCHEDULED) {
      return '待触发';
    }
    if (status === TaskStatus.RUNNING) {
      return '执行中';
    }
    if (status === TaskStatus.WAITING_USER) {
      return '待确认';
    }
    if (status === TaskStatus.DONE) {
      return '已完成';
    }
    if (status === TaskStatus.FAILED) {
      return '失败';
    }
    return '已取消';
  }

  /**
   * 状态标签与阴影颜色。
   * @param status 任务状态。
   * @returns 颜色值。
   */
  private statusColor(status: string): string {
    if (status === TaskStatus.RUNNING || status === TaskStatus.WAITING_USER || status === TaskStatus.FAILED) {
      return UI_RED;
    }
    if (status === TaskStatus.CANCELLED) {
      return UI_MUTED;
    }
    return UI_INK;
  }

  /**
   * 生成任务触发时间摘要。
   * @param task 任务。
   * @returns 摘要文本。
   */
  private scheduleSummary(task: Task): string {
    const desc = describeTaskSchedule(task.rule, task.dueAt);
    if (task.status === TaskStatus.SCHEDULED && task.rule.repeat !== TaskRepeat.ONCE) {
      return `${desc} · 下次 ${formatDateTime(task.dueAt)}`;
    }
    return desc;
  }

  /**
   * 当前是否禁止触发新的任务操作。
   * @returns 有运行中操作或待确认时返回 true。
   */
  private actionLocked(): boolean {
    return this.controller.busyTaskId.length > 0 || this.controller.pendingConfirmation !== null;
  }

  /**
   * 展示工具调用参数摘要。
   * @param call 工具调用。
   * @returns 参数文本。
   */
  private describeCall(call: ToolCall): string {
    const raw = call.argumentsJson.trim();
    return raw.length > 0 ? raw : '{}';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        if (this.controller.errorText.length > 0) {
          this.ErrorBanner()
        }
        if (this.controller.activeTask !== null) {
          this.DetailView(this.controller.activeTask as Task)
        } else {
          this.ListView()
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UI_PAPER)
    .opacity(this.shown ? 1 : 0)
    .translate({ y: this.shown ? 0 : 10 })
    .animation(motion(MOTION_NORMAL))
    .onAppear(() => {
      this.shown = true;
    })
  }

  @Builder
  ErrorBanner() {
    Row({ space: 8 }) {
      Column() {
        Text('!')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(UI_ON_INK)
      }
      .width(28)
      .height(28)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(UI_RED)
      .border({ width: 1, color: UI_INK })

      Text(this.controller.errorText)
        .fontSize(12)
        .lineHeight(17)
        .fontColor(UI_RED_DARK)
        .layoutWeight(1)

      Button('关闭')
        .type(ButtonType.Normal)
        .borderRadius(0)
        .height(28)
        .fontSize(11)
        .fontColor(UI_INK)
        .backgroundColor(UI_PAPER)
        .border({ width: 1, color: UI_INK })
        .onClick(() => {
          this.controller.clearError();
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  ListView() {
    Column() {
      Row({ space: 12 }) {
        Text('02')
          .fontSize(42)
          .fontWeight(FontWeight.Bold)
          .fontColor(UI_RED)
          .lineHeight(44)

        Column({ space: 2 }) {
          Text('委托')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_INK)
          Text('DELEGATED TASKS / 定时执行')
            .fontSize(9)
            .letterSpacing(1.3)
            .fontColor(UI_MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.controller.busyTaskId.length > 0) {
          Row({ space: 6 }) {
            RunningMark({ markSize: 10 })
            Text('执行中')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(1)
              .fontColor(UI_RED)
          }
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .padding({ left: 14, right: 18, top: 14, bottom: 12 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(2)
        .color(UI_INK)

      if (this.controller.tasks.length === 0) {
        Column() {
          MotionReveal() {
            this.EmptyState()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 12 }) {
          ForEach(this.controller.tasks, (task: Task) => {
            ListItem() {
              MotionReveal() {
                this.TaskCard(task)
              }
            }
          }, (task: Task) => task.id)
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: 18 })
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  EmptyState() {
    Column({ space: 12 }) {
      ProunEmblem({ emblemSize: 88, onDark: false })
      Text('暂无委托任务')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(UI_INK)
      Text('在对话中说出未来的安排，例如：\n“每天 8 点帮我关注 AI 新闻并总结”\nProun 会在这里持续跟进。')
        .fontSize(12)
        .lineHeight(19)
        .fontColor(UI_MUTED)
        .textAlign(TextAlign.Center)
    }
    .width('86%')
    .padding({ top: 22, bottom: 22, left: 16, right: 16 })
    .backgroundColor(UI_PAPER_LIGHT)
    .border({ width: 2, color: UI_INK })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  TaskCard(task: Task) {
    Column() {
      Column() {
        Row({ space: 8 }) {
          Text(this.statusLabel(task.status))
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1)
            .fontColor(UI_ON_INK)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .backgroundColor(this.statusColor(task.status))
          if (task.kind === TaskKind.WATCH) {
            Text('关注')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .letterSpacing(1)
              .fontColor(UI_INK)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(UI_PAPER)
              .border({ width: 1, color: UI_INK })
          }
          Blank()
          Text(`运行 ${task.runCount} 次`)
            .fontSize(10)
            .fontColor(UI_MUTED)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(1)
          .color(UI_INK)

        Column({ space: 6 }) {
          Text(task.goal)
            .fontSize(15)
            .lineHeight(21)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_INK)
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.scheduleSummary(task))
            .fontSize(11)
            .letterSpacing(0.4)
            .fontColor(UI_MUTED)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (task.lastError.length > 0) {
            Text(task.lastError)
              .fontSize(11)
              .lineHeight(16)
              .fontColor(UI_RED_DARK)
              .width('100%')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          } else if (task.lastResult.length > 0) {
            Text(task.lastResult)
              .fontSize(11)
              .lineHeight(16)
              .fontColor(UI_INK_SOFT)
              .width('100%')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .width('100%')
        .padding(12)
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          this.controller.openTask(task.id);
        })

        this.CardActions(task)
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
      .shadow({
        radius: 1,
        color: this.statusColor(task.status) === UI_RED ? UI_RED : UI_INK,
        offsetX: 4,
        offsetY: 4
      })
    }
    .width('100%')
    .padding({ right: 4, bottom: 4 })
  }

  @Builder
  CardActions(task: Task) {
    if (task.status !== TaskStatus.RUNNING) {
      Column() {
        Divider()
          .strokeWidth(1)
          .color(UI_LINE_SOFT)

        Row({ space: 8 }) {
          if (task.status === TaskStatus.SCHEDULED || task.status === TaskStatus.WAITING_USER) {
            Button('取消')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(30)
              .padding({ left: 10, right: 10 })
              .fontSize(11)
              .fontColor(UI_INK)
              .backgroundColor(UI_PAPER_LIGHT)
              .border({ width: 1, color: UI_INK })
              .enabled(!this.actionLocked())
              .opacity(this.actionLocked() ? 0.4 : 1)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.controller.cancelTask(task.id);
              })
          }
          Blank()
          if (task.status === TaskStatus.SCHEDULED) {
            Button('立即执行')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(30)
              .padding({ left: 10, right: 10 })
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_ON_INK)
              .backgroundColor(UI_INK)
              .border({ width: 1, color: UI_INK })
              .enabled(!this.actionLocked())
              .opacity(this.actionLocked() ? 0.4 : 1)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.controller.runTaskNow(task.id);
              })
          } else if (task.status === TaskStatus.WAITING_USER) {
            Button('继续处理')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(30)
              .padding({ left: 10, right: 10 })
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_ON_INK)
              .backgroundColor(UI_RED)
              .border({ width: 1, color: UI_INK })
              .enabled(!this.actionLocked())
              .opacity(this.actionLocked() ? 0.4 : 1)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.controller.openTask(task.id);
              })
          } else if (task.status === TaskStatus.FAILED) {
            Button('重试')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(30)
              .padding({ left: 10, right: 10 })
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_ON_INK)
              .backgroundColor(UI_RED)
              .border({ width: 1, color: UI_INK })
              .enabled(!this.actionLocked())
              .opacity(this.actionLocked() ? 0.4 : 1)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.controller.retryTask(task.id);
              })
          } else if (task.status === TaskStatus.DONE) {
            Button('查看')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(30)
              .padding({ left: 10, right: 10 })
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(UI_ON_INK)
              .backgroundColor(UI_INK)
              .border({ width: 1, color: UI_INK })
              .onClick(() => {
                this.controller.openTask(task.id);
              })
          }
          if (task.status === TaskStatus.DONE || task.status === TaskStatus.CANCELLED ||
            task.status === TaskStatus.FAILED) {
            Button('删除')
              .type(ButtonType.Normal)
              .borderRadius(0)
              .height(30)
              .padding({ left: 10, right: 10 })
              .fontSize(11)
              .fontColor(UI_RED)
              .backgroundColor(UI_PAPER_LIGHT)
              .border({ width: 1, color: UI_RED })
              .enabled(!this.actionLocked())
              .opacity(this.actionLocked() ? 0.4 : 1)
              .animation(motion(MOTION_FAST))
              .onClick(() => {
                this.controller.deleteTask(task.id);
              })
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 10 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
    }
  }

  @Builder
  DetailView(task: Task) {
    Column() {
      Row({ space: 10 }) {
        Button('‹ 返回')
          .type(ButtonType.Normal)
          .borderRadius(0)
          .height(36)
          .padding({ left: 10, right: 10 })
          .fontSize(12)
          .fontColor(UI_INK)
          .backgroundColor(UI_PAPER_LIGHT)
          .border({ width: 2, color: UI_INK })
          .enabled(!this.actionLocked())
          .opacity(this.actionLocked() ? 0.4 : 1)
          .onClick(() => {
            this.controller.closeTask();
          })

        Column({ space: 2 }) {
          Text(task.kind === TaskKind.WATCH ? '关注详情' : '委托详情')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_INK)
          Text(task.kind === TaskKind.WATCH ? 'WATCH / DAILY DIGESTS' : 'TASK / EXECUTION DETAIL')
            .fontSize(9)
            .letterSpacing(1.3)
            .fontColor(UI_MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text(this.statusLabel(task.status))
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(1)
          .fontColor(UI_ON_INK)
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .backgroundColor(this.statusColor(task.status))
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 12, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(2)
        .color(UI_INK)

      Scroll() {
        Column({ space: 14 }) {
          this.GoalCard(task)

          if (task.kind === TaskKind.WATCH) {
            this.DigestSection()
          } else {
            if (this.controller.pendingConfirmation !== null) {
              this.ConfirmCard(this.controller.pendingConfirmation as ToolCall)
            }

            Row({ space: 8 }) {
              Column()
                .width(8)
                .height(8)
                .backgroundColor(UI_RED)
              Text('EXECUTION LOG / 执行记录')
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .letterSpacing(1.3)
                .fontColor(UI_INK)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.controller.activeMessages.length === 0) {
              Text('尚无执行记录。')
                .fontSize(12)
                .fontColor(UI_MUTED)
                .width('100%')
            } else {
              ForEach(this.controller.activeMessages, (message: ChatMessage) => {
                MotionReveal() {
                  this.TranscriptMessage(message)
                }
              }, (message: ChatMessage) => message.id)
            }
          }
        }
        .width('100%')
        .padding({ left: 14, right: 18, top: 14, bottom: 18 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      Divider()
        .strokeWidth(2)
        .color(UI_INK)

      this.DetailActions(task)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  GoalCard(task: Task) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(this.scheduleSummary(task))
          .fontSize(11)
          .letterSpacing(0.4)
          .fontColor(UI_INK_SOFT)
          .layoutWeight(1)
        Text(`创建 ${formatDateTime(task.createdAt)}`)
          .fontSize(10)
          .fontColor(UI_MUTED)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(task.goal)
        .fontSize(16)
        .lineHeight(23)
        .fontWeight(FontWeight.Bold)
        .fontColor(UI_INK)
        .width('100%')

      Row({ space: 12 }) {
        Text(`运行 ${task.runCount} 次`)
          .fontSize(10)
          .fontColor(UI_MUTED)
        if (task.lastRunAt > 0) {
          Text(`最近触发 ${formatDateTime(task.lastRunAt)}`)
            .fontSize(10)
            .fontColor(UI_MUTED)
        }
      }
      .width('100%')

      if (task.lastError.length > 0) {
        Column({ space: 4 }) {
          Text('ERROR / 最近错误')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.2)
            .fontColor(UI_RED)
          Text(task.lastError)
            .fontSize(12)
            .lineHeight(18)
            .fontColor(UI_RED_DARK)
            .width('100%')
        }
        .width('100%')
        .padding(10)
        .backgroundColor(UI_PAPER)
        .border({ width: 1, color: UI_RED })
        .alignItems(HorizontalAlign.Start)
      } else if (task.lastResult.length > 0) {
        Column({ space: 4 }) {
          Text('RESULT / 最近结果')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.2)
            .fontColor(UI_MUTED)
          MarkdownView({ source: task.lastResult, compact: true })
        }
        .width('100%')
        .padding(10)
        .backgroundColor(UI_PAPER)
        .border({ width: 1, color: UI_INK })
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(UI_PAPER_LIGHT)
    .border({ width: 2, color: UI_INK })
    .shadow({ radius: 1, color: this.statusColor(task.status) === UI_RED ? UI_RED : UI_INK, offsetX: 4, offsetY: 4 })
  }

  @Builder
  DigestSection() {
    Row({ space: 8 }) {
      Column()
        .width(8)
        .height(8)
        .backgroundColor(UI_RED)
      Text('DAILY DIGESTS / 每日摘要')
        .fontSize(10)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(1.3)
        .fontColor(UI_INK)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)

    if (this.controller.activeRuns.length === 0) {
      Text('尚无每日摘要记录。')
        .fontSize(12)
        .fontColor(UI_MUTED)
        .width('100%')
    } else {
      ForEach(this.controller.activeRuns, (run: TaskRun) => {
        MotionReveal() {
          this.RunCard(run)
        }
      }, (run: TaskRun) => run.id)
    }
  }

  @Builder
  RunCard(run: TaskRun) {
    Column() {
      Row({ space: 8 }) {
        Text(formatDateTime(run.startedAt))
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(0.4)
          .fontColor(run.status === TaskRunStatus.FAILED ? UI_ON_INK : UI_INK)
          .layoutWeight(1)
        Text(this.runStatusLabel(run))
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(0.8)
          .fontColor(UI_ON_INK)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor(run.status === TaskRunStatus.FAILED ? UI_RED : UI_INK)
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .backgroundColor(run.status === TaskRunStatus.FAILED ? UI_RED : UI_PAPER)
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(1)
        .color(UI_INK)

      if (run.status === TaskRunStatus.FAILED) {
        Text(run.error.length > 0 ? run.error : '执行失败')
          .fontSize(12)
          .lineHeight(18)
          .fontColor(UI_RED_DARK)
          .width('100%')
          .padding(10)
      } else {
        Column() {
          MarkdownView({ source: run.summary, compact: true })
        }
        .width('100%')
        .padding(10)

        if (run.sources.length > 0) {
          Column({ space: 3 }) {
            ForEach(run.sources, (source: TaskRunSource, index: number) => {
              Text(`[${index + 1}] ${source.title.length > 0 ? source.title : source.url}${source.url.length > 0 ? `\n${source.url}` : ''}`)
                .fontSize(10)
                .lineHeight(15)
                .fontColor(UI_MUTED)
                .width('100%')
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }, (source: TaskRunSource, index: number) => `${run.id}_${index}`)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 0, bottom: 10 })
          .alignItems(HorizontalAlign.Start)
        }
      }
    }
    .width('100%')
    .backgroundColor(UI_PAPER_LIGHT)
    .border({ width: 2, color: run.status === TaskRunStatus.FAILED ? UI_RED : UI_INK })
  }

  /**
   * 运行记录状态标签。
   * @param run 运行记录。
   * @returns 标签文本。
   */
  private runStatusLabel(run: TaskRun): string {
    if (run.status === TaskRunStatus.UPDATED) {
      return `新增 ${run.newCount} 条`;
    }
    if (run.status === TaskRunStatus.FAILED) {
      return '失败';
    }
    return '无新内容';
  }

  @Builder
  ConfirmCard(call: ToolCall) {
    Column() {
      Row({ space: 8 }) {
        Column()
          .width(8)
          .height(8)
          .backgroundColor(UI_ON_INK)
        Text('ACTION / 需要确认')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(1.5)
          .fontColor(UI_ON_INK)
        Blank()
        Text(toolDisplayName(call.name))
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(UI_ON_INK)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .backgroundColor(UI_INK)
      .alignItems(VerticalAlign.Center)

      Column({ space: 10 }) {
        Text(this.describeCall(call))
          .fontSize(12)
          .lineHeight(18)
          .fontColor(UI_INK)
          .width('100%')
          .maxLines(5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding(10)
          .backgroundColor(UI_PAPER)
          .border({ width: 1, color: UI_INK })

        Row({ space: 10 }) {
          Button('拒绝')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .backgroundColor(UI_PAPER_LIGHT)
            .fontColor(UI_INK)
            .border({ width: 2, color: UI_INK })
            .onClick(() => {
              this.controller.confirmPending(false);
            })
          Button('允许执行')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .backgroundColor(UI_RED)
            .fontColor(UI_ON_INK)
            .border({ width: 2, color: UI_INK })
            .onClick(() => {
              this.controller.confirmPending(true);
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
    }
    .width('100%')
  }

  @Builder
  TranscriptMessage(message: ChatMessage) {
    if (message.role === MessageRole.USER) {
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Column()
            .width(6)
            .height(6)
            .backgroundColor(UI_RED)
          Text('TRIGGER / 任务触发')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.2)
            .fontColor(UI_MUTED)
        }
        .alignItems(VerticalAlign.Center)

        Text(message.content)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(UI_INK_SOFT)
          .width('100%')
      }
      .width('100%')
      .padding(10)
      .backgroundColor(UI_PAPER)
      .border({ width: 1, color: UI_INK })
    } else if (message.role === MessageRole.TOOL) {
      Column() {
        Row({ space: 8 }) {
          Column()
            .width(6)
            .height(6)
            .backgroundColor(UI_ON_INK)
          Text(message.status === MessageStatus.ERROR ? 'ERROR / 工具失败' : 'OBSERVE / 工具结果')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.2)
            .fontColor(UI_ON_INK)
          Blank()
          Text(toolDisplayName(message.toolName))
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .backgroundColor(message.status === MessageStatus.ERROR ? UI_RED : UI_INK)
        .alignItems(VerticalAlign.Center)

        Text(message.content)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(UI_INK)
          .width('100%')
          .padding(10)
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: message.status === MessageStatus.ERROR ? UI_RED : UI_INK })
    } else {
      Column() {
        Row({ space: 6 }) {
          Column()
            .width(6)
            .height(6)
            .backgroundColor(UI_RED)
          Text('PROUN')
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .letterSpacing(1.5)
            .fontColor(UI_INK)
          Blank()
          if (message.status === MessageStatus.INTERRUPTED) {
            Text('已中断')
              .fontSize(9)
              .fontColor(UI_RED)
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .backgroundColor(UI_PAPER)
        .alignItems(VerticalAlign.Center)

        Divider()
          .strokeWidth(1)
          .color(UI_INK)

        Column({ space: 6 }) {
          if (message.toolCalls.length > 0) {
            ForEach(message.toolCalls, (call: ToolCall) => {
              Column({ space: 4 }) {
                Row({ space: 6 }) {
                  Text('TOOL')
                    .fontSize(9)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(UI_ON_INK)
                    .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                    .backgroundColor(UI_RED)
                  Text(toolDisplayName(call.name))
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(UI_INK)
                }
                .alignItems(VerticalAlign.Center)

                Text(this.describeCall(call))
                  .fontSize(10)
                  .fontColor(UI_INK_SOFT)
                  .width('100%')
                  .maxLines(4)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding(8)
              .backgroundColor(UI_PAPER)
              .border({ width: 1, color: UI_INK })
            }, (call: ToolCall) => call.id)
          }
          if (message.content.length > 0) {
            MarkdownView({ source: message.content, compact: true })
          }
        }
        .width('100%')
        .padding(10)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .backgroundColor(UI_PAPER_LIGHT)
      .border({ width: 2, color: UI_INK })
    }
  }

  @Builder
  DetailActions(task: Task) {
    Row({ space: 8 }) {
      if (task.status === TaskStatus.RUNNING) {
        RunningMark({ markSize: 10 })
        Text(this.controller.pendingConfirmation !== null ? '等待你确认操作…' : '任务执行中…')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .letterSpacing(0.6)
          .fontColor(UI_INK)
      } else {
        if (task.status === TaskStatus.SCHEDULED || task.status === TaskStatus.WAITING_USER) {
          Button('取消委托')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(UI_RED)
            .backgroundColor(UI_PAPER_LIGHT)
            .border({ width: 2, color: UI_RED })
            .enabled(!this.actionLocked())
            .opacity(this.actionLocked() ? 0.4 : 1)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.controller.cancelTask(task.id);
            })
        }
        if (task.status === TaskStatus.SCHEDULED) {
          Button('立即执行')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
            .backgroundColor(UI_INK)
            .border({ width: 2, color: UI_INK })
            .enabled(!this.actionLocked())
            .opacity(this.actionLocked() ? 0.4 : 1)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.controller.runTaskNow(task.id);
            })
        } else if (task.status === TaskStatus.WAITING_USER) {
          Button('继续处理')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
            .backgroundColor(UI_RED)
            .border({ width: 2, color: UI_INK })
            .enabled(!this.actionLocked())
            .opacity(this.actionLocked() ? 0.4 : 1)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.controller.resumeTask(task.id);
            })
        } else if (task.status === TaskStatus.FAILED) {
          Button('重试')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_ON_INK)
            .backgroundColor(UI_RED)
            .border({ width: 2, color: UI_INK })
            .enabled(!this.actionLocked())
            .opacity(this.actionLocked() ? 0.4 : 1)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.controller.retryTask(task.id);
            })
        }
        if (task.status === TaskStatus.DONE || task.status === TaskStatus.CANCELLED ||
          task.status === TaskStatus.FAILED) {
          Button('删除')
            .type(ButtonType.Normal)
            .borderRadius(0)
            .layoutWeight(1)
            .height(40)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(UI_RED)
            .backgroundColor(UI_PAPER_LIGHT)
            .border({ width: 2, color: UI_RED })
            .enabled(!this.actionLocked())
            .opacity(this.actionLocked() ? 0.4 : 1)
            .animation(motion(MOTION_FAST))
            .onClick(() => {
              this.controller.deleteTask(task.id);
            })
        }
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }
}
