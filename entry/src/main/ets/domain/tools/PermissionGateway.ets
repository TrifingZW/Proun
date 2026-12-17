/**
 * 运行时权限网关：统一检查与申请 user_grant 权限。
 */
export interface PermissionGateway {
  /**
   * 是否已授予权限。
   * @param permission 权限名。
   * @returns 已授予返回 true。
   */
  isGranted(permission: string): Promise<boolean>;

  /**
   * 确保权限已授予，必要时在前台向用户申请。
   * @param permission 权限名。
   * @returns 最终是否已授予。
   */
  ensure(permission: string): Promise<boolean>;
}
