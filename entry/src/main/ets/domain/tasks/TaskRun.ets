import { newId } from '../../common/Ids';
import { asRecord, readString } from '../../common/JsonUtil';

export enum TaskRunStatus {
  UPDATED = 'updated',
  NO_UPDATE = 'no_update',
  FAILED = 'failed'
}

/**
 * 摘要引用的来源条目。
 */
export class TaskRunSource {
  title: string;
  url: string;

  constructor(title: string = '', url: string = '') {
    this.title = title;
    this.url = url;
  }
}

/**
 * 关注任务单次抓取与摘要记录。
 */
export class TaskRun {
  id: string;
  taskId: string;
  startedAt: number;
  finishedAt: number;
  status: string;
  newCount: number;
  summary: string;
  sources: TaskRunSource[];
  error: string;

  constructor(taskId: string) {
    this.id = newId('run');
    this.taskId = taskId;
    this.startedAt = 0;
    this.finishedAt = 0;
    this.status = TaskRunStatus.NO_UPDATE;
    this.newCount = 0;
    this.summary = '';
    this.sources = [];
    this.error = '';
  }
}

/**
 * 序列化来源列表。
 * @param sources 来源列表。
 * @returns JSON 文本。
 */
export function serializeRunSources(sources: TaskRunSource[]): string {
  return JSON.stringify(sources);
}

/**
 * 解析来源列表。
 * @param text JSON 文本。
 * @returns 来源列表，解析失败返回空数组。
 */
export function parseRunSources(text: string): TaskRunSource[] {
  if (text.length === 0) {
    return [];
  }
  try {
    const parsed: Object = JSON.parse(text) as Object;
    if (!Array.isArray(parsed)) {
      return [];
    }
    const items = parsed as Object[];
    const result: TaskRunSource[] = [];
    for (let i = 0; i < items.length; i++) {
      const record = asRecord(items[i]);
      if (record === null) {
        continue;
      }
      const title = readString(record, 'title');
      const url = readString(record, 'url');
      if (title.length > 0 || url.length > 0) {
        result.push(new TaskRunSource(title, url));
      }
    }
    return result;
  } catch (err) {
    return [];
  }
}

