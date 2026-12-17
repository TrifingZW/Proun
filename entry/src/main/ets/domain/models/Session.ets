import { newId } from '../../common/Ids';

export const DEFAULT_SESSION_TITLE: string = '新对话';

export enum SessionKind {
  CHAT = 'chat',
  TASK = 'task'
}

/**
 * 一个智能体会话的元数据。
 */
export class Session {
  id: string;
  title: string;
  kind: string;
  createdAt: number;
  updatedAt: number;

  constructor(title: string = DEFAULT_SESSION_TITLE, kind: string = SessionKind.CHAT) {
    this.id = newId('ses');
    this.title = title;
    this.kind = kind;
    const now = Date.now();
    this.createdAt = now;
    this.updatedAt = now;
  }
}
