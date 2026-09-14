import { ButtonType as AgentButtonType, FunctionComponent, FunctionController } from '@kit.AgentFrameworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import router from '@ohos.router';
import { STARFINDING_XIAOYI_AGENT_ID } from '../services/XiaoyiAgentConfiguration';

/**
 * 系统小艺的独立按需页面。
 *
 * Agent Framework Kit 依赖设备预装的系统 HSP。主星图页绝不能静态引用此组件，
 * 否则模拟器或暂未预装该 HSP 的设备会在应用启动期直接中止；只有能力探测通过且
 * 用户主动点击入口时，路由才会加载本页和真实的小艺 FunctionComponent。
 */
@Entry
@Component
struct XiaoyiAgent {
  private readonly functionController: FunctionController = new FunctionController();
  @State private queryText: string = '';
  @State private targetName: string = '';
  @State private componentAvailable: boolean = true;

  aboutToAppear(): void {
    const savedQuery: string | undefined = AppStorage.get<string>('xiaoyiAgentQueryText');
    const savedTargetName: string | undefined = AppStorage.get<string>('xiaoyiAgentTargetName');
    if (savedQuery !== undefined) {
      this.queryText = savedQuery;
    }
    if (savedTargetName !== undefined) {
      this.targetName = savedTargetName;
    }
  }

  build() {
    Column({ space: 16 }) {
      Row({ space: 12 }) {
        Button({ type: ButtonType.Circle }) {
          Text('‹').fontSize(28).fontColor($r('app.color.sky_text_primary'))
        }
        .width(48).height(48)
        .backgroundColor($r('app.color.app_surface_primary'))
        .onClick((): void => { router.back(); })

        Column({ space: 4 }) {
          Text($r('app.string.xiaoyi_agent_title'))
            .fontSize(24).fontWeight(FontWeight.Bold).fontColor($r('app.color.sky_text_primary'))
          if (this.targetName.length > 0) {
            Text(this.targetName).fontSize(14).fontColor($r('app.color.sky_text_secondary'))
          }
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Text($r('app.string.xiaoyi_agent_ready_detail'))
        .fontSize(14).lineHeight(22).fontColor($r('app.color.sky_text_secondary')).width('100%')

      if (this.componentAvailable && this.queryText.length > 0) {
        FunctionComponent({
          agentId: STARFINDING_XIAOYI_AGENT_ID,
          onError: (error: BusinessError): void => { this.handleAgentError(error); },
          controller: this.functionController,
          options: {
            queryText: this.queryText,
            buttonType: AgentButtonType.CAPSULE,
            isShowShadow: true
          }
        })
          .width('100%')
          .height(52)
      } else {
        Text($r('app.string.xiaoyi_agent_internal_error'))
          .fontSize(14).lineHeight(22).fontColor($r('app.color.app_warning')).width('100%')
      }

      Text($r('app.string.xiaoyi_agent_context_note'))
        .fontSize(12).lineHeight(19).fontColor($r('app.color.sky_text_tertiary')).width('100%')

      Blank().layoutWeight(1)
    }
    .width('100%').height('100%')
    .padding({ left: 24, right: 24, top: 32, bottom: 32 })
    .backgroundColor($r('app.color.sky_background'))
  }

  /** 系统组件失败时只收起入口并保留返回路径，不伪造智能体回答。 */
  private handleAgentError(error: BusinessError): void {
    this.componentAvailable = false;
  }
}
