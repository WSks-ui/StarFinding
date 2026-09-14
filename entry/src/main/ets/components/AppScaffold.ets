import { HdsTabs, HdsTabsController } from '@kit.UIDesignKit';
import {
  AppDestination,
  AppLayoutClass,
  AppMiniBarKind,
  AppMiniBarPresentation,
  AppWorkspaceLayout
} from '../models/AppWorkspaceModels';
import { AppLayoutService } from '../services/AppLayoutService';
import {
  HdsImmersiveMaterialSelection,
  HdsImmersiveMaterialService
} from '../services/HdsImmersiveMaterialService';

/**
 * API 23 工作台外壳。HdsTabs 只负责一级目的地和沉浸材质；目标、图层、地点等局部状态
 * 仍由各自工作区处理，不能再借用页签索引表达抽屉开关。
 */
@Component
export struct AppScaffold {
  @Prop destination: AppDestination = AppDestination.SKY;
  @Prop layout: AppWorkspaceLayout = AppLayoutService.resolve(600);
  @Prop miniBar: AppMiniBarPresentation = {
    kind: AppMiniBarKind.HIDDEN,
    title: '',
    detail: '',
    progressText: ''
  };

  @BuilderParam skyContent: () => void = this.EmptyBuilder;
  @BuilderParam planningContent: () => void = this.EmptyBuilder;
  @BuilderParam deviceContent: () => void = this.EmptyBuilder;
  @BuilderParam taskContent: () => void = this.EmptyBuilder;
  @BuilderParam resultsContent: () => void = this.EmptyBuilder;

  onDestinationChange: (destination: AppDestination) => void =
    (_destination: AppDestination): void => {};
  onMiniBarAction: () => void = (): void => {};

  private readonly controller: HdsTabsController = new HdsTabsController();
  private readonly immersiveMaterial: HdsImmersiveMaterialSelection = HdsImmersiveMaterialService.resolve();

  @Builder
  private EmptyBuilder() {}

  build() {
    if (this.isExpandedNavigation()) {
      this.ExpandedWorkspace()
    } else if (this.miniBar.kind === AppMiniBarKind.HIDDEN) {
      this.BottomWorkspaceTabs(false)
    } else {
      this.BottomWorkspaceTabs(true)
    }
  }

  @Builder
  private BottomWorkspaceTabs(showMiniBar: boolean) {
    HdsTabs({ controller: this.controller, index: AppLayoutService.indexOf(this.destination) }) {
      TabContent() {
        this.skyContent()
      }
      .tabBar(this.BottomSkyTab)

      TabContent() {
        this.planningContent()
      }
      .tabBar(this.BottomPlanningTab)

      TabContent() {
        this.deviceContent()
      }
      .tabBar(this.BottomDeviceTab)

      TabContent() {
        this.taskContent()
      }
      .tabBar(this.BottomTaskTab)

      TabContent() {
        this.resultsContent()
      }
      .tabBar(this.BottomResultsTab)
    }
    .barPosition(BarPosition.End)
    .vertical(false)
    .barOverlap(true)
    .barFloatingStyle(showMiniBar ? {
      barWidth: { smallWidth: 320, mediumWidth: 400, largeWidth: 460 },
      barSideMargin: 0,
      barBottomMargin: this.layout.tabBarBottomMargin,
      lightColor: $r('app.color.app_brand'),
      systemMaterialEffect: {
        materialType: this.immersiveMaterial.materialType,
        materialLevel: this.immersiveMaterial.materialLevel
      },
      thermoCtrl: true,
      miniBar: { miniBarBuilder: (): void => this.MiniBar() }
    } : {
      barWidth: { smallWidth: 320, mediumWidth: 400, largeWidth: 460 },
      barSideMargin: 0,
      barBottomMargin: this.layout.tabBarBottomMargin,
      lightColor: $r('app.color.app_brand'),
      systemMaterialEffect: {
        materialType: this.immersiveMaterial.materialType,
        materialLevel: this.immersiveMaterial.materialLevel
      },
      thermoCtrl: true
    })
    .onChange((index: number): void => {
      const destination: AppDestination = AppLayoutService.destinationFromIndex(index);
      if (destination !== this.destination) this.onDestinationChange(destination);
    })
    // 用按下即触发的 onSelected 同步工作区，避免 HdsTabs 等待切换动画结束后才更新页面。
    .onSelected((index: number): void => {
      const destination: AppDestination = AppLayoutService.destinationFromIndex(index);
      if (destination !== this.destination) this.onDestinationChange(destination);
    })
    .width('100%')
    .height('100%')
  }

  @Builder
  private BottomSkyTab() {
    this.BottomNavigationItem(AppDestination.SKY, $r('sys.symbol.star'), $r('app.string.nav_sky'))
  }

  @Builder
  private BottomPlanningTab() {
    this.BottomNavigationItem(AppDestination.PLANNING, $r('sys.symbol.calendar'),
      $r('app.string.nav_planning'))
  }

  @Builder
  private BottomDeviceTab() {
    this.BottomNavigationItem(AppDestination.DEVICE, $r('sys.symbol.device_2'),
      $r('app.string.nav_device'))
  }

  @Builder
  private BottomTaskTab() {
    this.BottomNavigationItem(AppDestination.TASK, $r('sys.symbol.list_bullet_square'),
      $r('app.string.nav_task'))
  }

  @Builder
  private BottomResultsTab() {
    this.BottomNavigationItem(AppDestination.RESULTS, $r('sys.symbol.adjustment'),
      $r('app.string.nav_results'))
  }

  /**
   * BottomTabBarStyle 在部分手机的 HdsTabs 实现中只保留文字，传入的 Symbol 资源不会被解析。
   * 这里改为显式 SymbolGlyph：它仍是系统矢量图标，能与 Pad 竖向胶囊保持同一套图形语言。
   */
  @Builder
  private BottomNavigationItem(destination: AppDestination, symbol: Resource, label: ResourceStr) {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 2 }) {
        SymbolGlyph(symbol)
          .fontSize(21)
          .fontColor([destination === this.destination ?
            $r('app.color.app_brand') : $r('app.color.app_text_secondary')])
          .fontWeight(destination === this.destination ? FontWeight.Bold : FontWeight.Medium)
        Text(label)
          .fontSize(11)
          .fontWeight(destination === this.destination ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(destination === this.destination ?
            $r('app.color.app_brand') : $r('app.color.app_text_secondary'))
          .maxLines(1)
      }
      .width(64)
      .height(52)
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)

      if (destination === this.destination) {
        Rect()
          .width(18)
          .height(3)
          .radius(2)
          .fill($r('app.color.app_brand'))
          .position({ x: 23, y: 47 })
      }
    }
    .width(64)
    .height(56)
    .backgroundColor(Color.Transparent)
  }

  /**
   * Pad 横屏不能把承载页面内容的 HdsTabs 直接竖向化，否则内容区会被系统布局成全高侧栏。
   * 这里先让当前工作区占满画面，再叠加一个固定尺寸的 HdsTabs；沉浸材质因此只作用于胶囊本身。
   */
  @Builder
  private ExpandedWorkspace() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.ActiveWorkspaceContent()

      Row() {
        this.ExpandedNavigationCapsule()
      }
      .width(96)
      .height('100%')
      .padding({ left: 16 })
      .alignItems(VerticalAlign.Center)

      if (this.miniBar.kind !== AppMiniBarKind.HIDDEN) {
        Row() {
          this.MiniBar()
        }
        .width(284)
        .padding({ left: 12, right: 12 })
        .backgroundColor($r('app.color.sky_surface_soft'))
        .border({ width: 1, color: $r('app.color.sky_border') })
        .borderRadius(24)
        .position({ x: this.expandedContentLeadingInset(), y: 24 })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private ActiveWorkspaceContent() {
    if (this.destination === AppDestination.PLANNING) {
      Row() {
        this.planningContent()
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.expandedContentLeadingInset() })
    } else if (this.destination === AppDestination.DEVICE) {
      Row() {
        this.deviceContent()
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.expandedContentLeadingInset() })
    } else if (this.destination === AppDestination.TASK) {
      Row() {
        this.taskContent()
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.expandedContentLeadingInset() })
    } else if (this.destination === AppDestination.RESULTS) {
      Row() {
        this.resultsContent()
      }
      .width('100%')
      .height('100%')
      .padding({ left: this.expandedContentLeadingInset() })
    } else {
      this.skyContent()
    }
  }

  @Builder
  private ExpandedNavigationCapsule() {
    HdsTabs({ controller: this.controller, index: AppLayoutService.indexOf(this.destination) }) {
      TabContent() {}
        .tabBar(this.ExpandedSkyTab)
      TabContent() {}
        .tabBar(this.ExpandedPlanningTab)
      TabContent() {}
        .tabBar(this.ExpandedDeviceTab)
      TabContent() {}
        .tabBar(this.ExpandedTaskTab)
      TabContent() {}
        .tabBar(this.ExpandedResultsTab)
    }
    .vertical(true)
    .barPosition(BarPosition.Start)
    .barWidth(58)
    .barOverlap(true)
    .scrollable(false)
    // 竖向胶囊的 TabContent 为空，页面由外层 ActiveWorkspaceContent 呈现；保留内部翻页动画只会延迟路由。
    .animationDuration(0)
    .barFloatingStyle({
      barWidth: {
        smallWidth: 58,
        mediumWidth: 58,
        largeWidth: 58
      },
      barSideMargin: 0,
      barBottomMargin: 0,
      lightColor: $r('app.color.app_brand')
    })
    // HDS 的 onChange 在切换动画结束后才触发。用 onSelected 让页面状态在按下胶囊时立即更新。
    .onSelected((index: number): void => {
      const destination: AppDestination = AppLayoutService.destinationFromIndex(index);
      if (destination !== this.destination) this.onDestinationChange(destination);
    })
    .width(58)
    .height(420)
    .backgroundColor(Color.Transparent)
    .border({ width: 1, color: $r('app.color.sky_border') })
    .borderRadius(29)
    .clip(true)
  }

  @Builder
  private ExpandedSkyTab() {
    this.ExpandedNavigationItem(AppDestination.SKY, $r('sys.symbol.star'), $r('app.string.nav_sky'))
  }

  @Builder
  private ExpandedPlanningTab() {
    this.ExpandedNavigationItem(AppDestination.PLANNING, $r('sys.symbol.calendar'),
      $r('app.string.nav_planning'))
  }

  @Builder
  private ExpandedDeviceTab() {
    this.ExpandedNavigationItem(AppDestination.DEVICE, $r('sys.symbol.device_2'),
      $r('app.string.nav_device'))
  }

  @Builder
  private ExpandedTaskTab() {
    this.ExpandedNavigationItem(AppDestination.TASK, $r('sys.symbol.list_bullet_square'),
      $r('app.string.nav_task'))
  }

  @Builder
  private ExpandedResultsTab() {
    this.ExpandedNavigationItem(AppDestination.RESULTS, $r('sys.symbol.adjustment'),
      $r('app.string.nav_results'))
  }

  /**
   * 竖向 HdsTabs 的 BottomTabBarStyle 默认字号仅 10fp，并会把 Symbol 当作普通图像压缩。
   * Pad 胶囊改用 SymbolGlyph 保留矢量清晰度，同时用短光轨和底托明确当前工作区。
   */
  @Builder
  private ExpandedNavigationItem(destination: AppDestination, symbol: Resource, label: ResourceStr) {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 4 }) {
        SymbolGlyph(symbol)
          .fontSize(28)
          .fontColor([destination === this.destination ?
            $r('app.color.app_brand') : $r('app.color.app_text_primary')])
          .fontWeight(destination === this.destination ? FontWeight.Bold : FontWeight.Medium)
        Text(label)
          .fontSize(14)
          .fontWeight(destination === this.destination ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(destination === this.destination ?
            $r('app.color.app_brand') : $r('app.color.app_text_secondary'))
          .maxLines(1)
      }
      .width(56)
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)

      if (destination === this.destination) {
        Rect()
          .width(22)
          .height(3)
          .radius(2)
          .fill($r('app.color.app_brand'))
          .position({ x: 21, y: 64 })
      }
    }
    // 64vp 页签与系统实际 TabBar 同轴；外层胶囊收紧后两侧只保留系统材质所需的最小边距。
    .width(64)
    .height(70)
    // 选中态由青色 Symbol、文字和短光轨表达；不再叠加圆形底托，避免与外层胶囊形成突兀的双环。
    .backgroundColor(Color.Transparent)
  }

  /** 展开布局使用独立悬浮胶囊；中小窗口继续由底部 HdsTabs 承载内容和导航。 */
  private isExpandedNavigation(): boolean {
    return this.layout.layoutClass === AppLayoutClass.EXPANDED;
  }

  /** 非星图工作区使用实质留白；星图保持全屏，仅让浮层控件自行避让胶囊。 */
  private expandedContentLeadingInset(): number {
    return this.layout.tabBarWidth + 16;
  }

  @Builder
  private MiniBar() {
    Row({ space: 9 }) {
      Circle()
        .width(8)
        .height(8)
        .fill(this.miniBar.kind === AppMiniBarKind.ACTIVE_SESSION ?
          $r('app.color.app_success') : $r('app.color.app_brand'))
      Column({ space: 1 }) {
        Text(this.miniBar.title)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.app_text_primary'))
          .maxLines(1)
        Text(this.miniBar.detail)
          .fontSize(10)
          .fontColor($r('app.color.app_text_secondary'))
          .maxLines(1)
      }
      .layoutWeight(1)
      Text(this.miniBar.progressText)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.app_brand'))
        .maxLines(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.app_text_secondary')])
    }
    .height(48)
    .padding({ left: 12, right: 12 })
    .onClick(this.onMiniBarAction)
  }
}
