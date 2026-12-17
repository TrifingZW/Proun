/**
 * 本地笔记实体。
 */
export class Note {
  id: string;
  title: string;
  content: string;
  createdAt: number;
  updatedAt: number;

  constructor(id: string, title: string, content: string, createdAt: number, updatedAt: number) {
    this.id = id;
    this.title = title;
    this.content = content;
    this.createdAt = createdAt;
    this.updatedAt = updatedAt;
  }
}

/**
 * 笔记存储接口，供笔记工具注入使用。
 */
export interface NoteGateway {
  /**
   * 创建笔记。
   * @param title 标题。
   * @param content 正文。
   * @returns 新建的笔记。
   */
  create(title: string, content: string): Promise<Note>;

  /**
   * 列出最近更新的笔记。
   * @param limit 最多返回条数。
   * @returns 笔记列表。
   */
  list(limit: number): Promise<Note[]>;

  /**
   * 按关键词搜索标题与正文。
   * @param query 关键词。
   * @param limit 最多返回条数。
   * @returns 匹配的笔记列表。
   */
  search(query: string, limit: number): Promise<Note[]>;

  /**
   * 按 ID 读取笔记。
   * @param noteId 笔记 ID。
   * @returns 笔记或 null。
   */
  get(noteId: string): Promise<Note | null>;

  /**
   * 更新笔记标题与正文。
   * @param noteId 笔记 ID。
   * @param title 新标题。
   * @param content 新正文。
   * @returns 更新后的笔记，不存在返回 null。
   */
  update(noteId: string, title: string, content: string): Promise<Note | null>;

  /**
   * 删除笔记。
   * @param noteId 笔记 ID。
   * @returns 存在并删除返回 true。
   */
  remove(noteId: string): Promise<boolean>;
}
