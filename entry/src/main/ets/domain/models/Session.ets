import { newId } from '../../common/Ids';

export const DEFAULT_SESSION_TITLE: string = '新对话';

/**
 * 一个智能体会话的元数据。
 */
export class Session {
  id: string;
  title: string;
  createdAt: number;
  updatedAt: number;

  constructor(title: string = DEFAULT_SESSION_TITLE) {
    this.id = newId('ses');
    this.title = title;
    const now = Date.now();
    this.createdAt = now;
    this.updatedAt = now;
  }
}
