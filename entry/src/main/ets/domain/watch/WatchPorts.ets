import { WatchItem, ParsedFeed } from './WatchModels';
import { TaskRun } from '../tasks/TaskRun';

/**
 * Feed / 网页抓取能力接口，便于执行器测试替换。
 */
export interface FeedGateway {
  /**
   * 抓取并解析 Feed。
   * @param url Feed 地址。
   * @returns 解析结果。
   */
  fetchFeed(url: string): Promise<ParsedFeed>;

  /**
   * 抓取网页并提取纯文本。
   * @param url 页面地址。
   * @returns 纯文本。
   */
  fetchPageText(url: string, maxChars?: number): Promise<string>;
}

/**
 * 搜索服务接口。
 */
export interface SearchGateway {
  /**
   * 是否已配置可用的搜索提供者与密钥。
   * @returns 已配置返回 true。
   */
  isConfigured(): Promise<boolean>;

  /**
   * 使用已保存配置执行搜索。
   * @param query 查询语句。
   * @param limit 返回条数上限。
   * @returns 统一后的条目列表。
   */
  search(query: string, limit: number): Promise<WatchItem[]>;

  /**
   * 使用指定提供者与密钥测试连接。
   * @param provider 提供者标识。
   * @param apiKey API Key。
   * @returns 结果描述。
   */
  testConnection(provider: string, apiKey: string): Promise<string>;
}

/**
 * 关注任务状态与历史持久化接口。
 */
export interface WatchStore {
  /**
   * 读取上次成功运行游标。
   * @param taskId 任务 ID。
   * @returns 游标时间戳，未运行过返回 -1。
   */
  getCursor(taskId: string): Promise<number>;

  /**
   * 更新游标。
   * @param taskId 任务 ID。
   * @param cursorAt 游标时间戳。
   * @param updatedAt 更新时间。
   */
  setCursor(taskId: string, cursorAt: number, updatedAt: number): Promise<void>;

  /**
   * 读取已见条目 key 列表。
   * @param taskId 任务 ID。
   * @returns 去重键列表。
   */
  listSeenKeys(taskId: string): Promise<string[]>;

  /**
   * 标记条目已见。
   * @param taskId 任务 ID。
   * @param items 条目列表。
   * @param seenAt 标记时间。
   */
  markSeen(taskId: string, items: WatchItem[], seenAt: number): Promise<void>;

  /**
   * 写入一次运行记录。
   * @param run 运行记录。
   */
  insertRun(run: TaskRun): Promise<void>;

  /**
   * 查询运行记录。
   * @param taskId 任务 ID。
   * @param limit 最多返回条数。
   * @returns 运行记录列表（最新在前）。
   */
  listRuns(taskId: string, limit: number): Promise<TaskRun[]>;

  /**
   * 清理过期已见条目与运行记录。
   * @param taskId 任务 ID。
   * @param seenBefore 早于该时间的已见条目被清理。
   * @param keepRuns 保留最近运行记录数量。
   */
  prune(taskId: string, seenBefore: number, keepRuns: number): Promise<void>;
}
