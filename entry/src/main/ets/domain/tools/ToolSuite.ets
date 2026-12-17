import { AgentTool, ToolRegistry } from './AgentTool';
import { CallPhoneTool } from './CallPhoneTool';
import { DelegateTaskTool } from './DelegateTaskTool';
import {
  CancelLocalNotificationTool,
  CopyToClipboardTool,
  GetBatteryStatusTool,
  GetDeviceStatusTool,
  GetNetworkStatusTool,
  OpenUrlTool,
  ReadClipboardTool,
  SendLocalNotificationTool,
  SetKeepScreenOnTool,
  VibrateTool
} from './DeviceTools';
import {
  CreateNoteTool,
  DeleteNoteTool,
  ListNotesTool,
  ReadNoteTool,
  SearchNotesTool,
  UpdateNoteTool
} from './NoteTools';
import { SendSmsTool } from './SendSmsTool';
import { SetAlarmTool } from './SetAlarmTool';
import {
  CancelTaskTool,
  DeleteTaskTool,
  GetTaskResultTool,
  ListTasksTool,
  RetryTaskTool,
  RunTaskNowTool
} from './TaskControlTools';
import { CalculateDatetimeTool, CalculateTool, ConvertUnitsTool, GetCurrentTimeTool } from './TimeTools';
import { ToolCatalog } from './ToolCatalog';
import { ToolPack } from './ToolPack';
import { WatchTopicTool } from './WatchTopicTool';
import { FetchFeedTool, WebFetchTool, WebSearchTool } from './WebTools';

/**
 * 工具套件：集中构造全部工具实例、对话工具目录与任务运行工具注册表。
 */
export class ToolSuite {
  readonly allTools: AgentTool[];
  readonly catalog: ToolCatalog;
  readonly taskTools: ToolRegistry;

  constructor() {
    const alarmTool = new SetAlarmTool();
    const phoneTool = new CallPhoneTool();
    const smsTool = new SendSmsTool();
    const delegateTool = new DelegateTaskTool();
    const watchTool = new WatchTopicTool();
    const taskControlTools: AgentTool[] = [
      new ListTasksTool(),
      new GetTaskResultTool(),
      new CancelTaskTool(),
      new RunTaskNowTool(),
      new RetryTaskTool(),
      new DeleteTaskTool()
    ];
    const timeTools: AgentTool[] = [
      new GetCurrentTimeTool(),
      new CalculateDatetimeTool(),
      new CalculateTool(),
      new ConvertUnitsTool()
    ];
    const deviceTools: AgentTool[] = [
      new GetDeviceStatusTool(),
      new GetBatteryStatusTool(),
      new GetNetworkStatusTool(),
      new VibrateTool(),
      new SetKeepScreenOnTool(),
      new CopyToClipboardTool(),
      new ReadClipboardTool(),
      new SendLocalNotificationTool(),
      new CancelLocalNotificationTool(),
      new OpenUrlTool()
    ];
    const noteTools: AgentTool[] = [
      new CreateNoteTool(),
      new ListNotesTool(),
      new SearchNotesTool(),
      new ReadNoteTool(),
      new UpdateNoteTool(),
      new DeleteNoteTool()
    ];
    const webTools: AgentTool[] = [
      new WebSearchTool(),
      new WebFetchTool(),
      new FetchFeedTool()
    ];

    const allTools: AgentTool[] = [alarmTool, phoneTool, smsTool, delegateTool, watchTool];
    this.appendTools(allTools, taskControlTools);
    this.appendTools(allTools, timeTools);
    this.appendTools(allTools, deviceTools);
    this.appendTools(allTools, noteTools);
    this.appendTools(allTools, webTools);
    this.allTools = allTools;

    this.catalog = new ToolCatalog([
      new ToolPack('core', '核心', '系统提醒、电话、短信、委托任务与每日关注。', true,
        ['闹钟', '电话', '短信', '委托', '关注', '提醒'],
        [alarmTool, phoneTool, smsTool, delegateTool, watchTool]),
      new ToolPack('tasks', '任务管理', '查询、取消、立即执行、重试与删除委托和关注任务。', true,
        ['任务', '委托', '关注', '取消', '删除', '重试', '立即执行', '运行', '状态', '结果', '任务列表', '任务结果', '摘要'],
        taskControlTools),
      new ToolPack('time', '时间与计算', '当前时间、日期计算、算术计算与单位换算。', true,
        ['时间', '日期', '几点', '几号', '星期', '计算', '算一下', '换算', '单位', '多少', '日历'],
        timeTools),
      new ToolPack('device', '设备与系统', '设备状态、电量、网络、振动、剪贴板、通知、屏幕常亮与打开链接。', true,
        ['设备', '手机', '电量', '电池', '充电', '网络', 'wifi', '剪贴板', '复制', '粘贴', '震动', '振动',
          '通知', '屏幕', '常亮', '存储', '打开链接', '打开网址', '浏览器', '系统'],
        deviceTools),
      new ToolPack('notes', '本地笔记', '创建、查看、搜索、编辑与删除本地笔记。', true,
        ['笔记', '记一下', '备忘', '记录', '保存下来', 'note'],
        noteTools),
      new ToolPack('web', '网页与订阅', '搜索网页/新闻、抓取网页正文与读取 RSS/Atom/JSON Feed。', true,
        ['搜索', '搜一下', '查一下', '网上', '网页', '网站', '新闻', '资讯', '冲浪', 'rss', 'feed', '订阅',
          '抓取', 'fetch', 'search', 'web', '拉取', '热点', '热门', '热搜', '榜单', '排行', '链接', 'url'],
        webTools)
    ]);

    // 1) 任务运行可复用系统工具与信息获取工具，但不得创建或管理任务
    const taskTools = new ToolRegistry();
    taskTools.register(alarmTool);
    taskTools.register(phoneTool);
    taskTools.register(smsTool);
    this.registerAll(taskTools, timeTools);
    this.registerAll(taskTools, deviceTools);
    this.registerAll(taskTools, noteTools);
    this.registerAll(taskTools, webTools);
    this.taskTools = taskTools;
  }

  private appendTools(target: AgentTool[], source: AgentTool[]): void {
    for (let i = 0; i < source.length; i++) {
      target.push(source[i]);
    }
  }

  private registerAll(registry: ToolRegistry, tools: AgentTool[]): void {
    for (let i = 0; i < tools.length; i++) {
      registry.register(tools[i]);
    }
  }
}
