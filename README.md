# Proun

运行在鸿蒙手机上的行动智能体：通过 OpenAI 兼容模型进行工具调用（function calling），把用户意图转化为现实行动。不执行模型生成的代码/脚本，仅调用受控的原生工具。

界面采用构成主义视觉语言：纸色底面、墨黑结构、朱红锚点、直角硬边、错位硬影与几何徽记，配合统一的入场、切换、按压与运行指示动效；名称取自埃尔·利西茨基的“普朗（ПРОУН）”。

## 当前功能

- **模型配置**：OpenAI 兼容 Base URL、模型名称、API Key、温度、最大输出 Token、流式开关，支持连接测试与设为当前。
- **智能体对话**：流式输出、多轮工具调用、最大 8 步工具循环、历史字符预算裁剪（不拆散工具调用组）、停止生成、部分回复保留。
- **内置工具**（执行前均需用户确认）：
  - `set_alarm`：通过 `reminderAgentManager` 发布一次性或每日重复的闹钟提醒。
  - `call_phone`：通过 `call.makeCall` 打开系统通话界面等待用户确认拨出。
  - `send_sms`：通过 Want 打开系统短信编辑界面并携带短信内容，由用户手动点击发送。
- **会话管理**：新建、切换、重命名、删除、自动标题、上次会话恢复，消息与工具结果持久化到本地 RDB。

## 代码结构

```
entry/src/main/ets/
├── common/        JSON 读取、取消令牌、ID、时间格式化
├── domain/
│   ├── models/    ChatMessage、Session、ModelConfig、AgentEvent 等
│   ├── agent/     AgentRunner 循环、PromptBuilder、HistoryTrimmer
│   └── tools/     AgentTool 接口、ToolRegistry、参数校验与内置工具
├── infra/
│   ├── llm/       OpenAI 兼容客户端、SSE 解析、流式工具调用累积、协议映射
│   ├── storage/   RDB 仓储、Preferences、AssetStoreKit 密钥存储
│   └── platform/  reminderAgentManager / 电话 / 短信网关
├── service/       AppServices 依赖容器、AgentController 状态控制器
├── views/         对话、会话、设置视图
└── pages/Index.ets
```

## 权限

在 `entry/src/main/module.json5` 中声明：

- `ohos.permission.INTERNET`
- `ohos.permission.PUBLISH_AGENT_REMINDER`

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
- API Key 保存在本机 AssetStoreKit 中，不会写入数据库或日志。
