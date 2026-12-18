import { errorMessage } from '../../common/CancelToken';
import { readArray, readField, readString } from '../../common/JsonUtil';
import { isHttpUrl } from '../../common/WebUrl';
import { ToolResult } from '../models/ToolDefinition';
import { TaskRepeat, TaskRule } from '../tasks/Task';
import { computeInitialDue, validateTaskRule } from '../tasks/TaskSchedule';
import { WatchSpec } from '../watch/WatchModels';
import { AgentTool, ToolRunContext } from './AgentTool';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema, rangePropSchema } from './ToolSchema';

const MAX_FEEDS: number = 5;
const TOPIC_MAX_LENGTH: number = 200;
const QUERY_MAX_LENGTH: number = 200;

/**
 * 创建设置每日关注任务的内置工具。
 */
export class WatchTopicTool implements AgentTool {
  readonly name: string = 'watch_topic';
  readonly description: string = '创建一个每日自动执行的关注任务：每天在指定时间抓取 RSS/Atom/JSON Feed 或搜索' +
    '结果，去重后总结新增内容并保存每日摘要。当用户希望“每天关注某领域/新闻并总结给我”时调用；' +
    '只做一次性行动时不要调用。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('watch', 'core', false, false,
    ['每天', '关注', '新闻', '资讯', '订阅', '总结', 'rss', 'feed', 'watch']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const properties: Record<string, Object> = {};
    properties['topic'] = propSchema('string', '关注主题，例如“AI 行业新闻”，最多 200 个字符。');
    properties['feeds'] = propSchema('array',
      '可选，RSS/Atom/JSON Feed 地址列表（最多 5 个）。与 searchQuery 至少提供一个。');
    properties['searchQuery'] = propSchema('string',
      '可选，搜索关键词；使用用户已配置的搜索服务。与 feeds 至少提供一个。');
    properties['hour'] = rangePropSchema('integer', '每天触发的小时，24 小时制，取值 0-23。', 0, 23);
    properties['minute'] = rangePropSchema('integer', '每天触发的分钟，取值 0-59。', 0, 59);
    this.parameters = objectSchema(properties, ['topic', 'hour', 'minute']);
  }

  /**
   * 校验参数并创建每日关注任务。
   * @param args 模型生成的参数。
   * @param context 系统能力上下文。
   * @returns 创建结果。
   */
  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const topic = readString(args, 'topic', '').trim();
    if (topic.length === 0) {
      return ToolResult.failure('缺少关注主题 topic');
    }
    if (topic.length > TOPIC_MAX_LENGTH) {
      return ToolResult.failure(`关注主题过长，请控制在 ${TOPIC_MAX_LENGTH} 个字符以内`);
    }
    const hourValue = readField(args, 'hour');
    const minuteValue = readField(args, 'minute');
    if (typeof hourValue !== 'number' || !Number.isInteger(hourValue)) {
      return ToolResult.failure('参数 hour 必须是整数');
    }
    if (typeof minuteValue !== 'number' || !Number.isInteger(minuteValue)) {
      return ToolResult.failure('参数 minute 必须是整数');
    }

    const rawFeeds = readArray(args, 'feeds');
    const feeds: string[] = [];
    for (let i = 0; i < rawFeeds.length; i++) {
      const value = rawFeeds[i];
      if (typeof value !== 'string') {
        return ToolResult.failure('feeds 中的每一项都必须是字符串 URL');
      }
      const trimmed = value.trim();
      if (!isHttpUrl(trimmed)) {
        return ToolResult.failure(`Feed 地址不合法：${trimmed}`);
      }
      feeds.push(trimmed);
    }
    if (feeds.length > MAX_FEEDS) {
      return ToolResult.failure(`Feed 地址最多 ${MAX_FEEDS} 个`);
    }

    const searchQuery = readString(args, 'searchQuery', '').trim();
    if (searchQuery.length > QUERY_MAX_LENGTH) {
      return ToolResult.failure(`搜索关键词过长，请控制在 ${QUERY_MAX_LENGTH} 个字符以内`);
    }
    if (feeds.length === 0 && searchQuery.length === 0) {
      return ToolResult.failure('请至少提供 feeds 或 searchQuery 之一作为关注来源');
    }

    const rule = new TaskRule(TaskRepeat.DAILY, hourValue, minuteValue, -1, 0);
    const validationError = validateTaskRule(rule);
    if (validationError.length > 0) {
      return ToolResult.failure(`关注规则不合法：${validationError}`);
    }
    const due = computeInitialDue(rule, context.now());
    if (due.error.length > 0) {
      return ToolResult.failure(due.error);
    }

    const spec = new WatchSpec(topic, feeds, searchQuery);
    try {
      const message = await context.tasks.createWatchTask(topic, spec, rule);
      return ToolResult.success(message);
    } catch (err) {
      return ToolResult.failure(`创建关注任务失败：${errorMessage(err as Object)}`);
    }
  }
}
