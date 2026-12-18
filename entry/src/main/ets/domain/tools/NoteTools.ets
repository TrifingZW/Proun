import { errorMessage } from '../../common/CancelToken';
import { readField, readString } from '../../common/JsonUtil';
import { formatDateTime } from '../../common/TimeFormat';
import { ToolResult } from '../models/ToolDefinition';
import { AgentTool, ToolRunContext } from './AgentTool';
import { Note } from './NoteGateway';
import { ToolMeta } from './ToolMeta';
import { objectSchema, propSchema } from './ToolSchema';

const NOTE_TITLE_MAX: number = 100;
const NOTE_CONTENT_MAX: number = 10000;
const NOTE_OUTPUT_MAX: number = 4000;

function truncateNoteText(text: string, maxLength: number): string {
  return text.length > maxLength ? `${text.substring(0, maxLength)}…` : text;
}

function formatNoteList(notes: Note[]): string {
  if (notes.length === 0) {
    return '没有找到笔记。';
  }
  let output = `共 ${notes.length} 条笔记：\n`;
  for (let i = 0; i < notes.length; i++) {
    const note = notes[i];
    const preview = truncateNoteText(note.content.replace(/\s+/g, ' ').trim(), 60);
    output += `- ID: ${note.id} | 标题：${note.title} | 更新：${formatDateTime(note.updatedAt)} | 摘要：${preview}\n`;
  }
  return output.length > NOTE_OUTPUT_MAX ? `${output.substring(0, NOTE_OUTPUT_MAX)}…` : output;
}

function deriveTitle(content: string): string {
  const firstLine = content.split('\n')[0].trim();
  if (firstLine.length === 0) {
    return '未命名笔记';
  }
  return firstLine.length > 20 ? `${firstLine.substring(0, 20)}…` : firstLine;
}

/**
 * 创建本地笔记。
 */
export class CreateNoteTool implements AgentTool {
  readonly name: string = 'create_note';
  readonly description: string = '创建一条本地笔记。适合记录想法、清单、会议要点或用户要求保存的内容。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notes', 'notes', false, false,
    ['记一下', '笔记', '记录', '备忘', '保存下来', '写个笔记', 'note']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['title'] = propSchema('string', '可选，笔记标题，最多 100 字符；不传时根据内容自动生成。');
    props['content'] = propSchema('string', '笔记正文，最多 10000 字符。');
    this.parameters = objectSchema(props, ['content']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const store = context.notes;
    if (store === undefined) {
      return ToolResult.failure('笔记存储不可用');
    }
    const content = readString(args, 'content', '').trim();
    if (content.length === 0) {
      return ToolResult.failure('缺少笔记内容');
    }
    if (content.length > NOTE_CONTENT_MAX) {
      return ToolResult.failure(`笔记内容过长，最多 ${NOTE_CONTENT_MAX} 字符`);
    }
    let title = readString(args, 'title', '').trim();
    if (title.length === 0) {
      title = deriveTitle(content);
    }
    if (title.length > NOTE_TITLE_MAX) {
      return ToolResult.failure(`笔记标题过长，最多 ${NOTE_TITLE_MAX} 字符`);
    }
    try {
      const note = await store.create(title, content);
      return ToolResult.success(`已创建笔记（ID：${note.id}，标题：${note.title}）。`);
    } catch (err) {
      return ToolResult.failure(`创建笔记失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 列出最近笔记。
 */
export class ListNotesTool implements AgentTool {
  readonly name: string = 'list_notes';
  readonly description: string = '列出最近的本地笔记（ID、标题、更新时间与摘要）。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notes', 'notes', true, false, ['查看笔记', '所有笔记', '笔记列表', '最近笔记']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['limit'] = propSchema('integer', '可选，最多返回条数，1 到 50，默认 20。');
    this.parameters = objectSchema(props, []);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const store = context.notes;
    if (store === undefined) {
      return ToolResult.failure('笔记存储不可用');
    }
    let limit = 20;
    const limitValue = readField(args, 'limit');
    if (limitValue !== null) {
      if (typeof limitValue !== 'number' || !Number.isInteger(limitValue) || limitValue < 1 || limitValue > 50) {
        return ToolResult.failure('limit 必须是 1 到 50 的整数');
      }
      limit = limitValue;
    }
    try {
      return ToolResult.success(formatNoteList(await store.list(limit)));
    } catch (err) {
      return ToolResult.failure(`读取笔记失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 搜索本地笔记。
 */
export class SearchNotesTool implements AgentTool {
  readonly name: string = 'search_notes';
  readonly description: string = '按关键词搜索本地笔记的标题和正文。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notes', 'notes', true, false, ['搜索笔记', '查找笔记', '找笔记', '笔记里找']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['query'] = propSchema('string', '搜索关键词。');
    props['limit'] = propSchema('integer', '可选，最多返回条数，1 到 30，默认 10。');
    this.parameters = objectSchema(props, ['query']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const store = context.notes;
    if (store === undefined) {
      return ToolResult.failure('笔记存储不可用');
    }
    const query = readString(args, 'query', '').trim();
    if (query.length === 0) {
      return ToolResult.failure('缺少搜索关键词');
    }
    let limit = 10;
    const limitValue = readField(args, 'limit');
    if (limitValue !== null) {
      if (typeof limitValue !== 'number' || !Number.isInteger(limitValue) || limitValue < 1 || limitValue > 30) {
        return ToolResult.failure('limit 必须是 1 到 30 的整数');
      }
      limit = limitValue;
    }
    try {
      const notes = await store.search(query, limit);
      if (notes.length === 0) {
        return ToolResult.success(`没有找到包含“${query}”的笔记。`);
      }
      return ToolResult.success(formatNoteList(notes));
    } catch (err) {
      return ToolResult.failure(`搜索笔记失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 读取单条笔记正文。
 */
export class ReadNoteTool implements AgentTool {
  readonly name: string = 'read_note';
  readonly description: string = '根据笔记 ID 读取完整标题与正文。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notes', 'notes', true, false, ['读笔记', '打开笔记', '笔记内容']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['noteId'] = propSchema('string', '笔记 ID，可从 list_notes 或 search_notes 获取。');
    this.parameters = objectSchema(props, ['noteId']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const store = context.notes;
    if (store === undefined) {
      return ToolResult.failure('笔记存储不可用');
    }
    const noteId = readString(args, 'noteId', '').trim();
    if (noteId.length === 0) {
      return ToolResult.failure('缺少 noteId');
    }
    try {
      const note = await store.get(noteId);
      if (note === null) {
        return ToolResult.failure(`笔记不存在：${noteId}`);
      }
      const content = truncateNoteText(note.content, NOTE_OUTPUT_MAX);
      return ToolResult.success(`标题：${note.title}\nID：${note.id}\n更新时间：${formatDateTime(note.updatedAt)}\n\n${content}`);
    } catch (err) {
      return ToolResult.failure(`读取笔记失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 更新笔记标题或正文。
 */
export class UpdateNoteTool implements AgentTool {
  readonly name: string = 'update_note';
  readonly description: string = '根据笔记 ID 更新笔记标题或正文；未提供的字段保持原值。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notes', 'notes', false, false, ['修改笔记', '更新笔记', '编辑笔记', '改一下笔记']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['noteId'] = propSchema('string', '要更新的笔记 ID。');
    props['title'] = propSchema('string', '可选，新标题，最多 100 字符。');
    props['content'] = propSchema('string', '可选，新正文，最多 10000 字符。');
    this.parameters = objectSchema(props, ['noteId']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const store = context.notes;
    if (store === undefined) {
      return ToolResult.failure('笔记存储不可用');
    }
    const noteId = readString(args, 'noteId', '').trim();
    if (noteId.length === 0) {
      return ToolResult.failure('缺少 noteId');
    }
    const titleValue = readField(args, 'title');
    const contentValue = readField(args, 'content');
    if (titleValue === null && contentValue === null) {
      return ToolResult.failure('请至少提供 title 或 content 之一');
    }
    if (titleValue !== null && typeof titleValue !== 'string') {
      return ToolResult.failure('title 必须是字符串');
    }
    if (contentValue !== null && typeof contentValue !== 'string') {
      return ToolResult.failure('content 必须是字符串');
    }
    try {
      const existing = await store.get(noteId);
      if (existing === null) {
        return ToolResult.failure(`笔记不存在：${noteId}`);
      }
      let title = existing.title;
      if (titleValue !== null) {
        title = (titleValue as string).trim();
        if (title.length === 0) {
          return ToolResult.failure('标题不能为空');
        }
        if (title.length > NOTE_TITLE_MAX) {
          return ToolResult.failure(`笔记标题过长，最多 ${NOTE_TITLE_MAX} 字符`);
        }
      }
      let content = existing.content;
      if (contentValue !== null) {
        content = contentValue as string;
        if (content.length > NOTE_CONTENT_MAX) {
          return ToolResult.failure(`笔记内容过长，最多 ${NOTE_CONTENT_MAX} 字符`);
        }
      }
      const updated = await store.update(noteId, title, content);
      if (updated === null) {
        return ToolResult.failure(`笔记不存在：${noteId}`);
      }
      return ToolResult.success(`已更新笔记（ID：${noteId}，标题：${updated.title}）。`);
    } catch (err) {
      return ToolResult.failure(`更新笔记失败：${errorMessage(err as Object)}`);
    }
  }
}

/**
 * 删除笔记。
 */
export class DeleteNoteTool implements AgentTool {
  readonly name: string = 'delete_note';
  readonly description: string = '根据笔记 ID 删除笔记。';
  readonly requiresConfirmation: boolean = false;
  readonly meta: ToolMeta = new ToolMeta('notes', 'notes', false, false, ['删除笔记', '移除笔记', '删掉笔记']);
  readonly parameters: Record<string, Object>;

  constructor() {
    const props: Record<string, Object> = {};
    props['noteId'] = propSchema('string', '要删除的笔记 ID。');
    this.parameters = objectSchema(props, ['noteId']);
  }

  async execute(args: Record<string, Object>, context: ToolRunContext): Promise<ToolResult> {
    const store = context.notes;
    if (store === undefined) {
      return ToolResult.failure('笔记存储不可用');
    }
    const noteId = readString(args, 'noteId', '').trim();
    if (noteId.length === 0) {
      return ToolResult.failure('缺少 noteId');
    }
    try {
      const removed = await store.remove(noteId);
      if (!removed) {
        return ToolResult.failure(`笔记不存在：${noteId}`);
      }
      return ToolResult.success(`已删除笔记 ${noteId}。`);
    } catch (err) {
      return ToolResult.failure(`删除笔记失败：${errorMessage(err as Object)}`);
    }
  }
}
