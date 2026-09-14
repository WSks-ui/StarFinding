import { CaptureProduct, TaskSession } from '../models';
import { MotionTokens } from '../utils/MotionTokens';

/**
 * 成果页只消费已持久化的会话和网关返回的文件记录。没有下载地址或文件名时不生成预览、
 * 分辨率或处理次数等占位信息，避免比赛演示中把“等待文件”误呈现为真实成品。
 */
@Component
export struct ResultsWorkspace {
  @Prop compact: boolean = false;
  @Prop pageMargin: number = 24;
  @Prop activeSession: TaskSession | undefined = undefined;
  @Prop history: TaskSession[] = [];
  @Prop aiEndpoint: string = '';
  @Prop aiToken: string = '';
  @Prop aiStatus: string = '';
  @Prop aiConfigured: boolean = false;

  @State private selectedSessionId: string = '';
  @State private selectedProductIndex: number = -1;
  @State private advancedOpen: boolean = false;

  onEndpointChange: (value: string) => void = (_value: string): void => {};
  onTokenChange: (value: string) => void = (_value: string): void => {};
  onApplyConfiguration: () => void = (): void => {};

  build() {
    Column() {
      Scroll() {
        Column({ space: 16 }) {
          this.Header()
          if (this.availableSessions().length === 0) {
            this.EmptyState()
          } else {
            this.SessionSelector()
            this.ProductWorkspace()
            this.Provenance()
          }
          this.AdvancedSettings()
        }
        .width('100%')
        .padding({ left: this.pageMargin, right: this.pageMargin, top: 40, bottom: 132 })
      }
      .layoutWeight(1)
      .width('100%')
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.app_background_primary'))
  }

  @Builder
  private Header() {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text($r('app.string.results_title'))
          .fontSize($r('app.float.font_page_title')).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.app_text_primary')).width('100%')
        Text($r('app.string.results_subtitle'))
          .fontSize($r('app.float.font_caption')).fontColor($r('app.color.app_text_secondary')).width('100%')
      }
      .layoutWeight(1)
      Button() {
        SymbolGlyph($r('sys.symbol.adjustment'))
          .fontSize(20).fontColor([$r('app.color.app_text_primary')])
      }
      .width($r('app.float.touch_target')).height($r('app.float.touch_target'))
      .backgroundColor($r('app.color.app_surface_primary')).borderRadius(24)
      .accessibilityText($r('app.string.results_advanced'))
      .onClick(() => { this.advancedOpen = !this.advancedOpen; })
    }
    .width('100%')
  }

  @Builder
  private EmptyState() {
    Column({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.scope'))
        .fontSize(36).fontColor([$r('app.color.app_brand')])
      Text($r('app.string.results_empty_title'))
        .fontSize(20).fontWeight(FontWeight.Bold).fontColor($r('app.color.app_text_primary'))
      Text($r('app.string.results_empty_detail'))
        .fontSize(13).lineHeight(20).textAlign(TextAlign.Center)
        .fontColor($r('app.color.app_text_secondary')).maxLines(3)
    }
    .width('100%').padding(24)
    .backgroundColor($r('app.color.app_surface_primary')).borderRadius($r('app.float.corner_card'))
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private SessionSelector() {
    Column({ space: 8 }) {
      Text($r('app.string.results_session'))
        .fontSize($r('app.float.font_section_title')).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.app_text_primary')).width('100%')
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.availableSessions(), (session: TaskSession) => {
            this.SessionChip(session)
          }, (session: TaskSession): string => session.id)
        }
        .justifyContent(FlexAlign.Start)
        // 单个会话也占满滚动容器，避免 Scroll 将窄内容视觉居中；多个会话仍可横向延展滚动。
        .width('100%')
        .padding({ right: 2 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private SessionChip(session: TaskSession) {
    Button() {
      Column({ space: 2 }) {
        Text(session.target.name)
          .fontSize(13).fontWeight(FontWeight.Bold)
          .fontColor(this.isCurrentSession(session) ? $r('app.color.app_on_brand') :
            $r('app.color.app_text_primary'))
          .maxLines(1)
        // 资源对象不能插入模板字符串；分别渲染数量与单位，才能在真机正确显示“0 项”。
        Row({ space: 3 }) {
          Text(`${session.products.length}`)
            .fontSize(10).fontColor(this.isCurrentSession(session) ? $r('app.color.app_on_brand') :
              $r('app.color.app_text_secondary'))
          Text($r('app.string.results_product_unit'))
            .fontSize(10).fontColor(this.isCurrentSession(session) ? $r('app.color.app_on_brand') :
              $r('app.color.app_text_secondary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
    }
    .height(56).padding({ left: 14, right: 14 })
    .backgroundColor(this.isCurrentSession(session) ? $r('app.color.app_brand') :
      $r('app.color.app_surface_primary'))
    .borderRadius($r('app.float.corner_card'))
    .onClick(() => {
      this.selectedSessionId = session.id;
      this.selectedProductIndex = -1;
    })
  }

  @Builder
  private ProductWorkspace() {
    if (this.currentSessionHasProducts()) {
      Column({ space: 12 }) {
        Text($r('app.string.results_products'))
          .fontSize($r('app.float.font_section_title')).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.app_text_primary')).width('100%')
        Flex({ direction: this.compact ? FlexDirection.Column : FlexDirection.Row, wrap: FlexWrap.NoWrap }) {
          this.ProductList(this.currentSessionProducts())
          this.ProductPreview(this.currentSessionProducts())
        }
        .width('100%')
      }
      .width('100%').padding(16)
      .backgroundColor($r('app.color.app_surface_primary')).borderRadius($r('app.float.corner_card'))
    } else {
      Column({ space: 5 }) {
        Text($r('app.string.results_products'))
          .fontSize($r('app.float.font_section_title')).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.app_text_primary')).width('100%')
        Text($r('app.string.results_session_without_products'))
          .fontSize(13).fontColor($r('app.color.app_text_secondary')).width('100%')
      }
      .width('100%').padding(16)
      .backgroundColor($r('app.color.app_surface_primary')).borderRadius($r('app.float.corner_card'))
    }
  }

  @Builder
  private ProductList(products: CaptureProduct[]) {
    Column({ space: 7 }) {
      ForEach(products, (product: CaptureProduct, index: number) => {
        this.ProductRow(product, index)
      }, (product: CaptureProduct, index: number): string => `${product.fileName}-${index}`)
    }
    .width(this.compact ? '100%' : '38%')
  }

  @Builder
  private ProductRow(product: CaptureProduct, index: number) {
    Button() {
      Row({ space: 9 }) {
        Circle().width(8).height(8).fill(this.productColor(product.kind))
        Column({ space: 2 }) {
          Text(this.productKind(product.kind))
            .fontSize(11).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.app_text_primary')).width('100%')
          Text(product.fileName)
            .fontSize(10).fontColor($r('app.color.app_text_secondary')).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (product.downloadUrl.length > 0) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(14).fontColor([$r('app.color.app_success')])
        }
      }
      .width('100%')
    }
    .height(58).padding({ left: 11, right: 11 })
    .backgroundColor(this.isCurrentProduct(index) ? $r('app.color.app_surface_secondary') : 'transparent')
    .border({ width: this.isCurrentProduct(index) ? 1 : 0, color: $r('app.color.app_brand') })
    .borderRadius($r('app.float.corner_small'))
    .accessibilityText(`${this.productKind(product.kind)} ${product.fileName}`)
    .onClick(() => { this.selectedProductIndex = index; })
  }

  @Builder
  private ProductPreview(products: CaptureProduct[]) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.hasCurrentPreview(products)) {
        Image(this.currentProductUrl(products))
          .width('100%').height('100%').objectFit(ImageFit.Contain)
          .backgroundColor($r('app.color.sky_background'))
      } else {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.scope'))
            .fontSize(30).fontColor([$r('app.color.app_text_tertiary')])
          Text(this.currentProduct(products) === undefined ? $r('app.string.results_select_product') :
            $r('app.string.results_no_preview'))
            .fontSize(12).fontColor($r('app.color.app_text_secondary')).textAlign(TextAlign.Center)
          if (this.currentProduct(products) !== undefined) {
            Text(this.currentProductFileName(products))
              .fontSize(10).fontColor($r('app.color.app_text_tertiary')).maxLines(2).textAlign(TextAlign.Center)
          }
        }
        .padding(16).alignItems(HorizontalAlign.Center)
      }
    }
    .layoutWeight(this.compact ? 0 : 1)
    .width(this.compact ? '100%' : 'auto')
    .height(this.compact ? 210 : 280)
    .margin({ top: this.compact ? 12 : 0, left: this.compact ? 0 : 16 })
    .backgroundColor($r('app.color.app_background_secondary')).borderRadius($r('app.float.corner_small')).clip(true)
  }

  @Builder
  private Provenance() {
    if (this.currentSession() !== undefined) {
      Column({ space: 8 }) {
        Text($r('app.string.results_provenance'))
          .fontSize($r('app.float.font_section_title')).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.app_text_primary')).width('100%')
        this.ProvenanceLine($r('app.string.results_target'), this.currentTargetText())
        this.ProvenanceLine($r('app.string.results_frames'), this.currentFramesText())
        this.ProvenanceLine($r('app.string.results_plate_solve'), this.currentPlateSolveText())
        this.ProvenanceLine($r('app.string.results_drift_correction'), this.currentCorrectionText())
        this.ProvenanceLine($r('app.string.results_updated_at'), this.currentUpdatedAtText())
      }
      .width('100%').padding(16)
      .backgroundColor($r('app.color.app_surface_primary')).borderRadius($r('app.float.corner_card'))
    }
  }

  @Builder
  private ProvenanceLine(label: ResourceStr, value: ResourceStr) {
    Row({ space: 12 }) {
      Text(label).fontSize(12).fontColor($r('app.color.app_text_secondary'))
      Blank()
      Text(value).fontSize(12).fontWeight(FontWeight.Medium).fontColor($r('app.color.app_text_primary'))
        .maxLines(2).textAlign(TextAlign.End)
    }
    .width('100%')
  }

  @Builder
  private AdvancedSettings() {
    Column({ space: 10 }) {
      Row() {
        Text($r('app.string.results_advanced'))
          .fontSize(14).fontWeight(FontWeight.Bold).fontColor($r('app.color.app_text_primary'))
        Blank()
        SymbolGlyph(this.advancedOpen ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(16).fontColor([$r('app.color.app_text_secondary')])
      }
      .width('100%').height($r('app.float.touch_target')).onClick(() => { this.advancedOpen = !this.advancedOpen; })
      if (this.advancedOpen) {
        Text($r('app.string.results_ai_note'))
          .fontSize(11).lineHeight(17).fontColor($r('app.color.app_text_secondary')).width('100%')
        TextInput({ placeholder: $r('app.string.results_ai_endpoint'), text: this.aiEndpoint })
          .width('100%').height($r('app.float.touch_target')).fontSize(13)
          .fontColor($r('app.color.app_text_primary')).backgroundColor($r('app.color.app_background_secondary'))
          .borderRadius($r('app.float.corner_small')).onChange(this.onEndpointChange)
        TextInput({ placeholder: $r('app.string.results_ai_token'), text: this.aiToken })
          .width('100%').height($r('app.float.touch_target')).fontSize(13).type(InputType.Password)
          .fontColor($r('app.color.app_text_primary')).backgroundColor($r('app.color.app_background_secondary'))
          .borderRadius($r('app.float.corner_small')).onChange(this.onTokenChange)
        Row({ space: 10 }) {
          Text(this.aiStatus.length > 0 ? this.aiStatus : $r('app.string.results_ai_not_configured'))
            .layoutWeight(1).fontSize(11)
            .fontColor(this.aiConfigured ? $r('app.color.app_success') : $r('app.color.app_text_secondary'))
          Button($r('app.string.results_ai_apply'))
            .height(40).padding({ left: 14, right: 14 }).fontSize(12)
            .fontColor($r('app.color.app_on_brand')).backgroundColor($r('app.color.app_brand')).borderRadius(20)
            .onClick(this.onApplyConfiguration)
        }
        .width('100%')
      }
    }
    .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 8 })
    .backgroundColor($r('app.color.app_surface_primary')).borderRadius($r('app.float.corner_card'))
    .transition(MotionTokens.capsule())
  }

  private availableSessions(): TaskSession[] {
    const result: TaskSession[] = [];
    if (this.activeSession !== undefined) result.push(this.activeSession);
    for (let index: number = 0; index < this.history.length; index++) {
      if (this.activeSession === undefined || this.history[index].id !== this.activeSession.id) {
        result.push(this.history[index]);
      }
    }
    return result;
  }

  private currentSessionId(): string {
    if (this.selectedSessionId.length > 0) return this.selectedSessionId;
    if (this.activeSession !== undefined) return this.activeSession.id;
    return this.history.length > 0 ? this.history[0].id : '';
  }

  private currentSession(): TaskSession | undefined {
    const id: string = this.currentSessionId();
    const sessions: TaskSession[] = this.availableSessions();
    for (let index: number = 0; index < sessions.length; index++) {
      if (sessions[index].id === id) return sessions[index];
    }
    return undefined;
  }

  private isCurrentSession(session: TaskSession): boolean {
    return session.id === this.currentSessionId();
  }

  private currentSessionHasProducts(): boolean {
    const session: TaskSession | undefined = this.currentSession();
    return session !== undefined && session.products.length > 0;
  }

  private currentSessionProducts(): CaptureProduct[] {
    const session: TaskSession | undefined = this.currentSession();
    return session === undefined ? [] : session.products;
  }

  private currentProductIndex(): number {
    const session: TaskSession | undefined = this.currentSession();
    if (session === undefined || session.products.length === 0) return -1;
    if (this.selectedProductIndex >= 0 && this.selectedProductIndex < session.products.length) {
      return this.selectedProductIndex;
    }
    return 0;
  }

  private isCurrentProduct(index: number): boolean {
    return index === this.currentProductIndex();
  }

  private currentProduct(products: CaptureProduct[]): CaptureProduct | undefined {
    const index: number = this.currentProductIndex();
    return index >= 0 && index < products.length ? products[index] : undefined;
  }

  private hasCurrentPreview(products: CaptureProduct[]): boolean {
    const product: CaptureProduct | undefined = this.currentProduct(products);
    return product !== undefined && this.canPreview(product);
  }

  private currentProductUrl(products: CaptureProduct[]): string {
    const product: CaptureProduct | undefined = this.currentProduct(products);
    return product === undefined ? '' : product.downloadUrl;
  }

  private currentProductFileName(products: CaptureProduct[]): string {
    const product: CaptureProduct | undefined = this.currentProduct(products);
    return product === undefined ? '' : product.fileName;
  }

  private currentTargetText(): string {
    const session: TaskSession | undefined = this.currentSession();
    return session === undefined ? '' : `${session.target.name} · ${session.target.designation}`;
  }

  private currentFramesText(): string {
    const session: TaskSession | undefined = this.currentSession();
    return session === undefined ? '' : `${session.completedFrames} / ${session.plan.frameCount}`;
  }

  private currentPlateSolveText(): string {
    const session: TaskSession | undefined = this.currentSession();
    return session === undefined ? '' : `${session.plateSolveCount}`;
  }

  private currentCorrectionText(): string {
    const session: TaskSession | undefined = this.currentSession();
    return session === undefined ? '' : `${session.correctionCount}`;
  }

  private currentUpdatedAtText(): string {
    const session: TaskSession | undefined = this.currentSession();
    return session === undefined ? '--' : this.timeText(session.updatedAtMs);
  }

  private productKind(kind: string): ResourceStr {
    if (kind === 'raw') return $r('app.string.results_product_raw');
    if (kind === 'jpeg') return $r('app.string.results_product_jpeg');
    if (kind === 'stack') return $r('app.string.results_product_stack');
    if (kind === 'ai') return $r('app.string.results_product_ai');
    if (kind === 'timelapse') return $r('app.string.results_product_timelapse');
    return $r('app.string.results_product_file');
  }

  private productColor(kind: string): ResourceColor {
    if (kind === 'raw') return $r('app.color.app_warning');
    if (kind === 'stack') return $r('app.color.app_brand');
    if (kind === 'ai') return $r('app.color.app_success');
    if (kind === 'timelapse') return $r('app.color.app_error');
    return $r('app.color.app_text_tertiary');
  }

  private canPreview(product: CaptureProduct): boolean {
    return product.downloadUrl.length > 0 && (product.kind === 'jpeg' ||
      product.kind === 'stack' || product.kind === 'ai');
  }

  private timeText(timestampMs: number): string {
    if (timestampMs <= 0) return '--';
    const date: Date = new Date(timestampMs);
    return `${date.getFullYear()}-${this.pad2(date.getMonth() + 1)}-${this.pad2(date.getDate())} ` +
      `${this.pad2(date.getHours())}:${this.pad2(date.getMinutes())}`;
  }

  private pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}
