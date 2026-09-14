import { common } from '@kit.AbilityKit';
import { CelestialObject, CelestialType } from '../models';
import { STARFINDING_XIAOYI_AGENT_ID } from './XiaoyiAgentConfiguration';

const AGENT_FRAMEWORK_SYSCAP: string = 'SystemCapability.AI.Agent.AgentKit';

/** 小艺系统组件的真实可用性；页面只能据此显示状态，不能伪造对话或回答。 */
export enum XiaoyiAgentPhase {
  NOT_CONFIGURED = 'not_configured',
  CHECKING = 'checking',
  READY = 'ready',
  CONTEXT_UNAVAILABLE = 'context_unavailable',
  DEVICE_UNSUPPORTED = 'device_unsupported',
  PRIVACY_AGREEMENT_REQUIRED = 'privacy_agreement_required',
  HUAWEI_ID_REQUIRED = 'huawei_id_required',
  NETWORK_UNAVAILABLE = 'network_unavailable',
  AGENT_CONFIGURATION_INVALID = 'agent_configuration_invalid',
  AGENT_UNAVAILABLE_FOR_APP = 'agent_unavailable_for_app',
  INTERNAL_ERROR = 'internal_error'
}

/**
 * 小艺智能体集成的最小服务边界。
 *
 * 本服务只检查系统能力并构造一个可审计的预设问题；它不请求模型 API、不保存聊天内容，
 * 也不读取用户位置、硬件状态、照片、网络端点或任何访问凭据。
 */
export class XiaoyiAgentService {
  agentId(): string {
    return STARFINDING_XIAOYI_AGENT_ID.trim();
  }

  isConfigured(): boolean {
    return this.agentId().length > 0;
  }

  async inspect(context: common.UIAbilityContext | undefined): Promise<XiaoyiAgentPhase> {
    if (!this.isConfigured()) {
      return XiaoyiAgentPhase.NOT_CONFIGURED;
    }
    if (context === undefined) {
      return XiaoyiAgentPhase.CONTEXT_UNAVAILABLE;
    }
    if (!this.systemCapabilityDeclared()) {
      return XiaoyiAgentPhase.DEVICE_UNSUPPORTED;
    }
    /*
     * Agent Framework Kit 是设备预装 HSP。缺少该 HSP 的模拟器若在首页静态导入系统组件，
     * Ark Runtime 会在页面加载期中止。首页因此只读取系统能力；真正的 FunctionComponent
     * 放在按需路由页，只有支持设备且用户主动打开小艺时才加载。
     */
    return XiaoyiAgentPhase.READY;
  }

  private systemCapabilityDeclared(): boolean {
    try {
      return canIUse(AGENT_FRAMEWORK_SYSCAP);
    } catch (error) {
      return false;
    }
  }

  /**
   * queryText 只携带离线目录中的公共天体资料。不要加入坐标、位置、天气、设备、任务或照片，
   * 这样用户在系统小艺中继续追问时，初始上下文仍然清晰且不会扩大数据暴露范围。
   */
  buildTargetQuery(target: CelestialObject): string {
    const displayName: string = target.nameZh.trim().length > 0 ? target.nameZh : target.nameEn;
    const identity: string = target.designation.trim().length > 0 ?
      `${target.designation} / ${target.nameEn}` : target.nameEn;
    const constellation: string = target.constellation.trim().length > 0 ?
      `，位于${target.constellation}` : '';
    return `请介绍我在 StarFinding 中选择的天体：${displayName}（${identity}），` +
      `目录分类：${this.targetTypeText(target.type)}${constellation}。` +
      '请先解释它是什么、如何在夜空中寻找、适合怎样观测或拍摄；' +
      '只依据公开天文知识回答，不要编造实时天气、用户位置、设备状态或精确坐标。';
  }

  private targetTypeText(type: CelestialType): string {
    if (type === CelestialType.STAR) return '恒星';
    if (type === CelestialType.CONSTELLATION) return '星座';
    if (type === CelestialType.MESSIER) return 'Messier 深空天体';
    if (type === CelestialType.SUN) return '太阳';
    if (type === CelestialType.MOON) return '月球';
    return '行星';
  }
}
