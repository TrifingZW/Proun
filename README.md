<br />
<div align="center">
  <h1 align="center">Proun</h1>
</div>

# 关于

Proun 是一个运行在鸿蒙手机上的行动智能体。它通过 OpenAI 兼容模型进行工具调用（function calling），把用户意图转化为现实行动：可以管理委托任务与每日关注、记录本地笔记、读取设备状态、设置系统提醒，以及在用户确认后执行电话、短信等敏感操作。

Proun 不执行模型生成的代码或脚本。模型只能从当前轮注入的受控工具中选择并调用；系统能力、调度、存储与副作用边界都由应用本身掌握。

界面采用构成主义视觉语言：纸色底面、墨黑结构、朱红锚点、直角硬边、错位硬影与几何徽记，配合统一的入场、切换、按压与运行指示动效。名称取自埃尔·利西茨基的“普朗（ПРОУН）”。

## 哲学

Proun 把模型视为“计划者”而不是“执行环境”。模型负责理解意图、选择工具与组织结果；应用负责声明能力、校验参数、请求确认并真正执行。这样的边界让智能体能够行动，同时避免把系统权限暴露给不可信输出。

围绕这一边界，Proun 遵循以下取舍：

- **受控行动**：不执行模型生成的代码，所有副作用都经过显式工具与 JSON Schema 参数校验。
- **显式确认**：敏感或不可逆的操作在执行前需要用户确认；后台委托遇到确认时暂停等待，而不是自动批准。
- **确定性优先**：时间计算、任务调度、增量去重、游标推进、系统通知发布与数据存储由应用确定性执行，模型只决定是否调用相应工具以及如何组织结果。
- **本地优先**：会话、消息、任务、关注状态与笔记保存在本机 RDB，API Key 保存在 AssetStoreKit，不依赖额外后端。
- **克制表达**：界面以几何结构、有限色板与统一动效承载信息，不堆叠装饰。

## 特性

Proun 以受控工具与任务为中心组织能力。

- **模型配置**：支持保存、编辑、删除多套配置，以及 OpenAI 兼容 Base URL、模型名称、API Key、温度、最大输出 Token 与流式开关，支持连接测试与设为当前；API Key 单独保存在 AssetStoreKit，不写入数据库或日志。
- **智能体对话**：流式输出、多轮工具调用、最多 8 轮工具循环（委托任务 6 轮）、历史字符预算裁剪（默认 16000 字符，不拆散工具调用组）、停止生成与部分回复保留；最终回复、委托结果与每日摘要支持本地 Markdown 渲染（标题、列表/任务列表、表格、代码块、引用、链接、图片、分隔线与行内样式）。
- **受控工具**：所有工具实现统一接口并声明 JSON Schema，按对话上下文从工具目录动态选取每轮注入模型的子集（核心工具始终可用，每轮最多 16 个）；任务与关注的创建/变更、笔记增删改、闹钟、电话、短信、发送通知、读取剪贴板、打开链接等敏感操作执行前需要用户确认。内置工具包：
  - 核心（`core`）：`set_alarm`（系统代理提醒）、`call_phone`（打开通话界面）、`send_sms`（打开短信编辑界面）、`delegate_task`（创建委托任务）、`watch_topic`（创建每日关注）。
  - 任务管理（`tasks`）：`list_tasks`、`get_task_result`、`cancel_task`、`run_task_now`、`retry_task`、`delete_task`。
  - 时间与计算（`time`）：`get_current_time`、`calculate_datetime`、`calculate`、`convert_units`。
  - 设备与系统（`device`）：`get_device_status`、`get_battery_status`、`get_network_status`、`vibrate`、`set_keep_screen_on`、`copy_to_clipboard`、`read_clipboard`、`send_local_notification`、`cancel_local_notification`、`open_url`。
  - 本地笔记（`notes`）：`create_note`、`list_notes`、`search_notes`、`read_note`、`update_note`、`delete_note`，存储于本地 RDB `notes` 表。
  - 网页与订阅（`web`）：`web_search`（Tavily / Brave）、`web_fetch`、`fetch_feed`（RSS / Atom / JSON Feed）。
- **委托任务**：在对话中用自然语言创建未来定时任务（单次 / 每日 / 每周）；到点由系统提醒与后台唤醒执行，复用智能体循环与工具确认；需要确认或等待用户时暂停为“待确认”，点击通知或系统提醒打开任务详情继续；支持取消、立即执行、重试、删除与执行记录查看。
- **每日关注**：每天定时抓取 RSS / Atom / JSON Feed 或已配置的搜索服务（Tavily / Brave），增量去重后由模型生成当日摘要；无新内容时静默且不调用模型，有新内容时保存摘要历史并在后台唤醒时通知；支持在“设置”中配置搜索源，在任务详情查看多日摘要与来源。
- **会话管理**：支持新建、切换、重命名、删除、自动标题与上次会话恢复；消息、工具调用与结果持久化到本地 RDB。
- **界面与动效**：构成主义主题色板、几何徽记、直角硬边与错位硬影；统一的入场、切换、按压与运行指示动效。
- **验证体系**：`entry/src/test` 下提供基于 Hypium 的本地单元测试，覆盖智能体循环、SSE 与流式累积、历史裁剪、工具目录与参数校验、时间与任务调度、每日关注、网页解析、Markdown 解析等模块。

## 行为

1. **启动与依赖装配**：`EntryAbility` 加载 `pages/Index`，并捕获 Want 中的 `taskId`，使委托任务的系统提醒与本地通知可以直达对应任务详情。`AppServices.create` 打开本地 RDB 与 Preferences，装配仓储、OpenAI 兼容客户端、工具注册表与工具目录、任务调度器、任务执行器、关注执行器、任务服务与智能体运行器。页面重新显示时由 `TaskController` 触发 `TaskService.handleForeground`：将超过 3 分钟仍处于运行中的陈旧任务标记为失败，补跑最多 5 个到期任务，并刷新后台周期工作。
2. **对话与模型调用**：发送消息时先同步占用运行名额，并把用户消息加入会话与持久化队列，默认会话标题取首条消息前 20 个字符。工具选择查询由当前消息与最近上下文拼成，`ToolCatalog` 对工具包与工具关键词打分，始终保留核心工具并按分数选取其余工具，每轮最多注入 16 个。`PromptBuilder` 组合身份、原则、约束、时间规则、调度说明、回复风格、工具列表与设备本地时间，形成系统提示词。`OpenAiClient` 按配置选择流式或非流式请求：流式路径解析 SSE 并累积文本与工具调用，同时兼容服务端直接返回 JSON 的情况。停止生成会取消网络请求与待确认的工具调用，已产生的部分文本以中断消息保留。
3. **工具执行与确认**：模型响应包含工具调用时，逐个解析参数 JSON 并按工具声明的 Schema 校验。`requiresConfirmation` 工具在对话中请求用户确认；在委托任务的自动执行（后台唤醒、立即执行、重试）中则发出暂停事件并保留断点；未知工具、参数错误、用户拒绝或执行异常都会转换为失败观察值写回历史，保持消息序列合法。工具调用顺序执行，结果写回会话后继续下一轮模型请求；对话消息在产生时排队持久化，委托任务消息在运行结束后写入本地 RDB。达到最大步数后禁用工具并要求模型给出最终回答。取消时会为同批尚未执行的工具调用补齐取消结果，避免历史中留下未闭合的工具组。
4. **委托任务调度**：模型通过 `delegate_task` 创建单次、每日或每周任务；`TaskService` 计算首次到期时间，写入 `tasks` 表，为委托任务发布系统提醒（每日关注不发布到期提醒），并在存在计划任务时启用每 20 分钟一次的 WorkScheduler 周期工作。到期任务通过抢占令牌与运行状态避免重复执行；`TaskExecutor` 复用 `AgentRunner` 与任务专用工具集（仅闹钟、电话、短信），在任务会话中持久化触发消息、工具结果与回复。执行结果写回任务状态、最近结果与错误，重复任务随后计算并安排下一次触发；委托任务的会话消息构成任务详情页的执行记录，每日关注的每次抓取与摘要写入 `task_runs`。委托任务执行遇到需要确认的工具时暂停为“待确认”；后台唤醒产生的待确认还会发布通知，点击通知或系统提醒后通过 `taskId` 打开任务详情，用户确认后从会话断点继续。前台补跑每轮最多 5 个，后台唤醒每轮最多 2 个。首次进入委托页或已有委托任务时会引导开启通知权限；拒绝通知不影响系统提醒与前台补跑。
5. **每日关注**：模型通过 `watch_topic` 创建关注，当前仅支持每天触发，来源为最多 5 个 Feed 地址和/或一个搜索关键词，搜索来源需要在设置中配置 Tavily 或 Brave。`WatchExecutor` 按游标与 10 分钟重叠窗口抓取（首次回看 24 小时），按条目 key 去重并只保留时间窗口内未读条目；条目摘要过短时最多补充 5 篇网页正文。无新内容时记录 `no_update` 且不调用模型；有新内容时最多取 15 条作为不可信资料交给模型单次总结（不注入工具），成功后写入摘要与来源、标记已见条目并推进游标，失败时不推进游标。连续失败 3 次后任务转为失败；后台唤醒时发出通知。
6. **持久化与密钥**：本地 RDB `proun.db` 包含 `sessions`、`messages`、`model_configs`、`tasks`、`task_watch_state`、`task_seen_items`、`task_runs` 与 `notes` 表，旧库通过检查并补充缺失列兼容已有结构。Preferences 保存当前模型配置、活跃会话与搜索源设置；模型与搜索服务的 API Key 存入本机 AssetStoreKit。会话支持新建、切换、重命名、删除、自动标题与上次会话恢复，消息、工具调用与结果均按会话持久化。

## 布局

```text
Proun/
├─ AppScope/                 应用级配置与图标资源
├─ entry/                    主模块
│  └─ src/
│     ├─ main/ets/           业务源码（见下）
│     ├─ main/resources/     字符串、颜色、页面配置与媒体资源
│     ├─ test/               本地单元测试（Hypium）
│     └─ ohosTest/           设备测试
├─ build-profile.json5       产品与模块构建配置
├─ oh-package.json5          依赖声明
├─ hvigorfile.ts             Hvigor 构建入口
└─ code-linter.json5         静态检查配置
```

`entry/src/main/ets/` 内部按职责划分：

- `entryability/`：`EntryAbility`，加载主页面并处理拉起参数。
- `taskwake/`：`TaskWakeAbility`，`WorkSchedulerExtensionAbility` 后台唤醒入口。
- `common/`：常量、取消令牌、ID、JSON 读取、启动意图、Markdown 解析、时间格式化与 URL 校验等基础能力。
- `domain/`：
  - `models/`：`ChatMessage`、`Session`、`ModelConfig`、`AgentEvent`、`ToolDefinition` 等领域模型。
  - `agent/`：`AgentRunner` 智能体循环、`PromptBuilder` 系统提示词构建与 `HistoryTrimmer` 历史裁剪。
  - `tools/`：`AgentTool` 接口与注册表、`ToolCatalog` / `ToolPack` / `ToolMeta` / `ToolSchema` 动态工具目录与参数校验、能力网关接口及全部内置工具。
  - `tasks/`：委托任务模型、时间规则、运行记录、任务网关与端口、模型运行时。
  - `watch/`：关注配置、抓取条目与关注端口。
  - `prompts/`：Agent、连接测试、委托任务与每日关注的提示词模块。
- `infra/`：
  - `llm/`：OpenAI 兼容客户端、SSE 解析、流式工具调用累积、协议映射与请求体构造。
  - `storage/`：RDB 数据库与各仓储（会话、模型配置、任务、关注、笔记）、Preferences 与 AssetStoreKit 密钥存储。
  - `platform/`：设备能力、权限网关与系统能力网关的鸿蒙实现。
  - `tasks/`：`HarmonyTaskScheduler`，封装系统提醒、WorkScheduler 与本地通知。
  - `web/`：受控 HTTP 抓取、RSS/Atom/JSON Feed 解析、HTML 转文本、Tavily/Brave 搜索与搜索配置存储。
- `service/`：`AppServices` 依赖容器、`AgentController`、`TaskController`、`TaskService`、`TaskExecutor`、`WatchExecutor`、`TaskExecutionRouter` 与 `TaskModelResolver`。
- `views/` 与 `pages/`：对话、委托、会话、设置视图，`MarkdownView`、`Motion` 动效、`ProunEmblem` 徽记、`UiTheme` 色板与 `pages/Index.ets`。

构建产物与本地环境文件（`build/`、`.hvigor/`、`oh_modules/`、`local.properties`、`.idea/` 等）属于生成物或机器配置，不纳入版本管理，可由标准构建重新产生。

## 权限

在 `entry/src/main/module.json5` 中声明：

- `ohos.permission.INTERNET`
- `ohos.permission.PUBLISH_AGENT_REMINDER`
- `ohos.permission.VIBRATE`
- `ohos.permission.GET_NETWORK_INFO`

通知权限由系统弹窗向用户申请；剪贴板读取等隐私能力受系统运行时策略约束。

## 构建与测试

```bash
# 构建 HAP（需配置 DEVECO_SDK_HOME 指向 DevEco Studio 的 sdk 目录）
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug

# 运行本地单元测试
hvigorw test --mode module -p product=default -p module=entry@default
```

## 限制

Proun 仍在成长阶段，当前能力只代表已经实现并验证过的范围。

- **模型与协议**：工具调用要求所选模型支持 OpenAI `tools` 协议；非 OpenAI 兼容接口或不同的工具调用格式无法使用。模型只能调用当前轮注入的工具，动态选择基于关键词匹配而非语义检索，必要时需要在对话中给出明确上下文；不支持执行模型生成的代码或脚本。
- **系统能力与权限**：第三方应用无法直接操作系统时钟闹钟，`set_alarm` 使用系统代理提醒实现；电话工具与短信工具只会拉起系统界面，最终拨出或发送必须由用户在系统界面确认；通知需要用户在系统弹窗中授权；读取系统剪贴板受隐私限制，可能被拒绝或返回空内容；部分设备能力依赖 HarmonyOS Kit 与具体设备实现，缺失时工具返回失败。
- **后台与调度**：精确时间提示依赖 `reminderAgentManager`，后台自动执行依赖 `WorkSchedulerExtensionAbility` 周期唤醒，系统可能延迟或合并执行，属于尽力而为；委托任务执行遇到需要确认的工具会暂停为“待确认”，不会自动批准副作用操作；任务通过抢占令牌与陈旧运行重置兜底，但不保证毫秒级准时。
- **每日关注**：仅支持每天触发，最多 5 个 Feed 地址与一个搜索关键词；主题搜索需要另行配置 Tavily 或 Brave 的 API Key；无新内容时静默；连续失败 3 次才转为失败（后台唤醒时通知）；摘要由模型生成，可能遗漏或误读来源内容。
- **网页与搜索**：抓取仅支持非 JS 渲染的 http/https 内容，不支持浏览器渲染、登录态或交互操作；受控 HTTP 客户端限制连接与读取超时为 10 秒、单次响应文本不超过 1,000,000 字符；新闻关注优先使用 RSS/Atom/JSON Feed。关注摘要不调用任何工具，抓取内容仅作为不可信资料交给模型总结。
- **数据与密钥**：会话、任务、关注状态、摘要历史与笔记只保存在本机，不提供云同步或跨设备迁移；API Key（模型与搜索服务）保存在本机 AssetStoreKit 中，不会写入数据库或日志，但设备安全仍依赖系统锁屏与密钥库保护；卸载应用会按系统行为移除本地数据。
- **平台与版本**：当前仅声明 HarmonyOS 手机（`deviceTypes` 为 `phone`），工程目标为 `targetSdkVersion 26.0.1`、`compatibleSdkVersion 6.1.1(24)`；不同系统版本的提醒、后台调度、剪贴板与通知行为可能存在差异。
- **验证范围**：本地单元测试主要覆盖领域逻辑、工具与模拟网关，真实设备上的后台唤醒、系统提醒、权限弹窗与系统界面跳转仍需实机验证；当前测试结论只代表已覆盖范围。

## 来源与致谢

Proun 的能力边界来自 OpenAI 兼容的 Chat Completions 工具调用协议与 HarmonyOS 系统能力。它把这些能力组织成一个不执行生成代码、只调用受控工具的本机行动智能体。

在智能体循环与工具抽象的简洁性上，Proun 参考了 [smolagents](https://github.com/huggingface/smolagents) 等轻量智能体项目的设计思路：显式工具声明、有限步循环、工具结果直接回填上下文。Proun 按鸿蒙应用的分层与运行约束独立实现这些能力，不复制其运行时源码。

Proun 的名称与视觉语言取自埃尔·利西茨基的“普朗（ПРОУН）”系列及其构成主义实践。网页搜索集成支持 [Tavily](https://tavily.com/) 与 [Brave Search](https://brave.com/search/api/) 的公开 API；模型调用兼容 OpenAI Chat Completions 协议；本地测试使用 HarmonyOS 的 Hypium 测试框架。

Proun 采用 MIT 许可。上述项目、协议与服务的名称归各自所有者所有；当前仓库不包含它们的源码；若未来引入或修改第三方源码，相关文件将继续保留原许可与版权声明，并单独列出第三方声明。

> [!IMPORTANT]
>
> 感谢 HarmonyOS、OpenAI 兼容生态、Tavily、Brave、smolagents 与所有开源社区的维护者和贡献者，也感谢所有提出问题、提交代码、分享经验的人。开源社区的每一份馈赠，都让这个项目得以继续。

## 参与贡献

欢迎参与改进。功能建议、问题反馈与代码改动都可以通过 Issue 或 Pull Request 提出；提交前请确认改动符合项目现有分层与编码风格，并为新功能补充对应测试。

1. 复刻（Fork）本仓库
2. 创建功能分支（`git checkout -b feature/your-feature`）
3. 提交改动（`git commit -m 'Add your feature'`）
4. 推送分支（`git push origin feature/your-feature`）
5. 发起 Pull Request

如果只是想提出建议，也可以直接创建带 `enhancement` 标签的 Issue。

### 贡献者

<a href="https://github.com/TrifingZW/Proun/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=TrifingZW/Proun" alt="贡献者" />
</a>

## 许可

本项目采用 MIT 许可。仓库根目录的 [`LICENSE.md`](LICENSE.md) 为许可文本，版权归 TrifingZW 所有。

## 联系

维护者：TrifingZW

- 邮箱：<TrifingZW@gmail.com>
- 仓库：[https://github.com/TrifingZW/Proun](https://github.com/TrifingZW/Proun)
- 问题反馈：优先使用仓库的 Issues
