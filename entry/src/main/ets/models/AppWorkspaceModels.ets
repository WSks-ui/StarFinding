/**
 * 应用一级工作区。数值顺序同时对应 API 23 HdsTabs 的页签索引，页面跳转只能通过
 * AppLayoutService 转换，避免再次把星图抽屉状态混入一级导航。
 */
export enum AppDestination {
  SKY = 0,
  PLANNING = 1,
  DEVICE = 2,
  TASK = 3,
  RESULTS = 4
}

/** 普通星图是稳定主路径；AR 仅在用户明确进入实验功能后才初始化。 */
export enum SkyExperienceMode {
  NORMAL = 'normal',
  AR_EXPERIMENTAL = 'ar_experimental'
}

export enum AppLayoutClass {
  COMPACT = 'compact',
  MEDIUM = 'medium',
  EXPANDED = 'expanded'
}

export enum AppMiniBarKind {
  HIDDEN = 'hidden',
  ACTIVE_SESSION = 'active_session',
  DIGITAL_TWIN = 'digital_twin'
}

/** 悬浮迷你栏只承载可立即处理的真实会话或演练状态，不能成为第二条常驻导航。 */
export interface AppMiniBarPresentation {
  kind: AppMiniBarKind;
  title: ResourceStr;
  detail: ResourceStr;
  progressText: ResourceStr;
}

export interface AppWorkspaceLayout {
  layoutClass: AppLayoutClass;
  pageMargin: number;
  headerHeight: number;
  tabBarWidth: number;
  tabBarBottomMargin: number;
  contentBottomInset: number;
}
