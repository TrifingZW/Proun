# Proun

运行在鸿蒙手机上的行动智能体：通过 OpenAI 兼容模型进行工具调用（function calling），把用户意图转化为现实行动。不执行模型生成的代码/脚本，仅调用受控的原生工具。

界面采用构成主义视觉语言：纸色底面、墨黑结构、朱红锚点、直角硬边、错位硬影与几何徽记，配合统一的入场、切换、按压与运行指示动效；名称取自埃尔·利西茨基的“普朗（ПРОУН）”。

## 当前功能

- **模型配置**：OpenAI 兼容 Base URL、模型名称、API Key、温度、最大输出 Token、流式开关，支持连接测试与设为当前。
- **智能体对话**：流式输出、多轮工具调用、最大 8 步工具循环、历史字符预算裁剪（不拆散工具调用组）、停止生成、部分回复保留；最终回复、委托结果与每日摘要支持本地 Markdown 渲染（标题、列表/任务列表、表格、代码块、引用、链接、图片、分隔线与行内样式）。
- **内置工具**（按对话内容从工具目录动态选取每轮注入模型的工具，核心工具始终可用；任务/笔记的增删改、发送通知、读取剪贴板、打开链接等敏感操作执行前需用户确认）：
  - 核心（`core`）：`set_alarm`（系统代理提醒）、`call_phone`（打开通话界面）、`send_sms`（打开短信编辑界面）、`delegate_task`（创建委托任务）、`watch_topic`（创建每日关注）。
  - 任务管理（`tasks`）：`list_tasks`、`get_task_result`、`cancel_task`、`run_task_now`、`retry_task`、`delete_task`。
  - 时间与计算（`time`）：`get_current_time`、`calculate_datetime`、`calculate`、`convert_units`。
  - 设备与系统（`device`）：`get_device_status`、`get_battery_status`、`get_network_status`、`vibrate`、`set_keep_screen_on`、`copy_to_clipboard`、`read_clipboard`、`send_local_notification`、`cancel_local_notification`、`open_url`。
  - 本地笔记（`notes`）：`create_note`、`list_notes`、`search_notes`、`read_note`、`update_note`、`delete_note`（存储于本地 RDB `notes` 表）。
  - 网页与订阅（`web`）：`web_search`（Tavily / Brave）、`web_fetch`、`fetch_feed`（RSS / Atom / JSON Feed）。
- **委托任务**：在对话中用自然语言创建未来定时任务（单次 / 每日 / 每周）；到点由系统提醒/后台唤醒执行，复用智能体循环与工具确认；需确认或等待用户时暂停为“待确认”，点击通知打开任务详情继续；支持取消、立即执行、重试、删除与执行记录查看。
- **每日关注**：每天定时抓取 RSS / Atom / JSON Feed 或已配置的搜索服务（Tavily / Brave），增量去重后由模型生成当日摘要；无新内容静默不调用模型，有新内容时保存摘要历史并通知；支持在“设置”中配置搜索源、在任务详情查看多日摘要与来源。
- **会话管理**：新建、切换、重命名、删除、自动标题、上次会话恢复，消息与工具结果持久化到本地 RDB。

## 代码结构

```
entry/src/main/ets/
├── common/        JSON 读取、取消令牌、ID、时间格式化
├── domain/
│   ├── models/    ChatMessage、Session、ModelConfig、AgentEvent 等
│   ├── tasks/     委托任务模型、时间规则、运行记录与端口
│   ├── watch/     关注配置、抓取条目与关注执行端口
│   ├── agent/     AgentRunner 循环、PromptBuilder、HistoryTrimmer
│   └── tools/     AgentTool 接口、ToolRegistry、ToolCatalog/ToolPack 动态工具目录、参数校验与全部内置工具
├── infra/
│   ├── llm/       OpenAI 兼容客户端、SSE 解析、流式工具调用累积、协议映射
│   ├── storage/   RDB 仓储（会话/消息/配置/委托任务/关注状态与摘要历史/本地笔记）、Preferences、AssetStoreKit 密钥存储
│   ├── platform/  reminderAgentManager / 电话 / 短信 / 设备能力 / 权限网关
│   ├── tasks/     HarmonyTaskScheduler（系统提醒、WorkScheduler、本地通知）
│   └── web/       受控 HTTP 抓取、RSS/Atom/JSON Feed 解析、HTML 转文本、Tavily/Brave 搜索与搜索配置
├── service/       AppServices 依赖容器、AgentController、TaskController、TaskService、TaskExecutor、WatchExecutor
├── taskwake/      TaskWakeAbility（WorkScheduler 后台唤醒入口）
├── views/         对话、委托、会话、设置视图与动效系统
└── pages/Index.ets
```

## 后台委托说明

- 委托任务的精确时间提示使用系统提醒（`reminderAgentManager`）；后台自动执行使用 `WorkSchedulerExtensionAbility` 周期唤醒，系统可能延迟或合并执行，属于尽力而为。
- 点击系统提醒或本地通知会打开对应委托详情；应用回到前台时会补跑遗漏的到期任务。
- 后台执行遇到需要确认的工具（设闹钟 / 电话 / 短信）会暂停为“待确认”，不会自动批准副作用操作；用户在前台任务详情确认后从断点继续。
- 首次打开委托页或已有委托任务时会引导开启应用通知权限；拒绝通知不影响系统提醒与前景补跑。
- 每日关注任务不发布到期提醒，只在有新内容生成摘要后通知；连续失败 3 次才转为失败并通知。关注摘要不调用任何工具，抓取内容仅作为不可信资料交给模型总结。

## 权限

在 `entry/src/main/module.json5` 中声明：

- `ohos.permission.INTERNET`
- `ohos.permission.PUBLISH_AGENT_REMINDER`
- `ohos.permission.VIBRATE`
- `ohos.permission.GET_NETWORK_INFO`

## 构建与测试

```bash
# 构建 HAP（需配置 DEVECO_SDK_HOME 指向 DevEco Studio 的 sdk 目录）
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug

# 运行本地单元测试
hvigorw test --mode module -p product=default -p module=entry@default
```

## 平台限制说明

- 第三方应用无法直接操作系统时钟闹钟，`set_alarm` 使用系统代理提醒实现。
- 电话工具与短信工具只会拉起系统界面，最终拨出/发送必须由用户在系统界面确认。
- 工具调用要求所选模型支持 OpenAI `tools` 协议。
- 网页抓取仅支持非 JS 渲染的 http/https 内容，新闻关注优先使用 RSS/Atom/JSON Feed；主题搜索需要另行配置 Tavily 或 Brave 的 API Key。
- 通知需用户在系统弹窗中授予通知权限；读取系统剪贴板受系统隐私限制，可能被拒绝或返回空内容。
- API Key（模型与搜索服务）保存在本机 AssetStoreKit 中，不会写入数据库或日志。
