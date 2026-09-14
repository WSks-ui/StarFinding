import { CelestialCatalog } from '../data';
import {
  CelestialObject,
  ObservationNightPeriod,
  ObservationNightSelection,
  ObservationPlanningConstraints,
  ObservationPlanningResult,
  ObserverState,
  OutingRecommendation,
  PlanningPageState,
  PlanningSnapshot,
  PlanningTargetSummary,
  VisibilityStatus,
  WeatherDataStatus,
  WeatherForecast
} from '../models';
import {
  ObserverLocationResult,
  ObserverLocationSequence,
  ObserverLocationService,
  ObserverLocationSource
} from './DeviceEnvironmentService';
import { ObservationPlanningService } from './ObservationPlanningService';
import { PlanningPeriodService } from './PlanningPeriodService';
import { PlanningSnapshotService } from './PlanningSnapshotService';
import { WeatherForecastService } from './WeatherForecastService';

const MAX_PLANNED_TARGETS: number = 8;

export interface PlanningCoordinatorState {
  planningDayOffset: number;
  plannedTargetIds: string[];
  activePlanningTargetId: string;
  activeTarget: CelestialObject;
  plannedTargetSummaries: PlanningTargetSummary[];
  planningResult?: ObservationPlanningResult;
  activePlanningResult?: ObservationPlanningResult;
  activePlanningSnapshot?: PlanningSnapshot;
  planningBusy: boolean;
  planningLocationBusy: boolean;
  planningLocationProvisional: boolean;
  planningLocationSource: string;
  manualLatitudeText: string;
  manualLongitudeText: string;
  weatherStatus: WeatherDataStatus;
  weatherMessage: string;
  weatherDetailsText: string;
  weatherSourceShortText: string;
  weatherRequiresConfirmation: boolean;
  observer?: ObserverState;
  locationText: string;
  locationAccuracy: number;
  planningLocationEditorOpen: boolean;
  period: ObservationNightPeriod;
  pageState: PlanningPageState;
}

export type PlanningStateListener = (state: PlanningCoordinatorState) => void;
export type PlanningMessageListener = (message: string) => void;
export type PlanningLocationListener = () => void;
export type PlanningSelectedTargetProvider = () => CelestialObject;

/**
 * 规划页唯一业务协调器。
 *
 * 目标清单、地点、天气缓存和异步请求代次全部在这里维护；页面只接收不可变快照，
 * 从而避免今晚/明晚、旧定位和旧天气请求分别修改多个 @State 后产生组合错配。
 */
export class PlanningCoordinator {
  private readonly selectedTargetProvider: PlanningSelectedTargetProvider;
  private readonly stateListener: PlanningStateListener;
  private readonly messageListener: PlanningMessageListener;
  private readonly locationListener: PlanningLocationListener;
  private readonly weatherService: WeatherForecastService = new WeatherForecastService();

  private planningDayOffset: number = 0;
  private plannedTargetIds: string[] = [];
  private activePlanningTargetId: string = '';
  private customPlanningTargets: CelestialObject[] = [];
  private plannedTargetSummaries: PlanningTargetSummary[] = [];
  private planningResult: ObservationPlanningResult | undefined = undefined;
  private activePlanningResult: ObservationPlanningResult | undefined = undefined;
  private activePlanningSnapshot: PlanningSnapshot | undefined = undefined;
  private planningBusy: boolean = false;
  private planningLocationBusy: boolean = false;
  private planningLocationProvisional: boolean = false;
  private planningLocationSource: string = '等待定位';
  private manualLatitudeText: string = '';
  private manualLongitudeText: string = '';
  private weatherStatus: WeatherDataStatus = WeatherDataStatus.NOT_REQUESTED;
  private weatherMessage: string = '天气未获取 · 仅按天文条件规划';
  private observer: ObserverState | undefined = undefined;
  private locationText: string = '等待定位';
  private locationAccuracy: number = 0;
  private planningLocationEditorOpen: boolean = false;
  private weatherForecast: WeatherForecast | undefined = undefined;
  private planningGeneration: number = 0;
  private weatherRequestGeneration: number = 0;
  private locationRequestGeneration: number = 0;

  constructor(selectedTargetProvider: PlanningSelectedTargetProvider,
    stateListener: PlanningStateListener, messageListener: PlanningMessageListener,
    locationListener: PlanningLocationListener) {
    this.selectedTargetProvider = selectedTargetProvider;
    this.stateListener = stateListener;
    this.messageListener = messageListener;
    this.locationListener = locationListener;
  }

  initialize(): void {
    this.ensureActiveTargetInternal();
    this.recalculatePlanning();
    this.publish();
  }

  getState(): PlanningCoordinatorState {
    const period: ObservationNightPeriod = this.period();
    return {
      planningDayOffset: this.planningDayOffset,
      plannedTargetIds: this.plannedTargetIds.slice(),
      activePlanningTargetId: this.activePlanningTargetId,
      activeTarget: this.activeTarget(),
      plannedTargetSummaries: this.plannedTargetSummaries.slice(),
      planningResult: this.planningResult,
      activePlanningResult: this.activePlanningResult,
      activePlanningSnapshot: this.activePlanningSnapshot,
      planningBusy: this.planningBusy,
      planningLocationBusy: this.planningLocationBusy,
      planningLocationProvisional: this.planningLocationProvisional,
      planningLocationSource: this.planningLocationSource,
      manualLatitudeText: this.manualLatitudeText,
      manualLongitudeText: this.manualLongitudeText,
      weatherStatus: this.weatherStatus,
      weatherMessage: this.weatherMessage,
      weatherDetailsText: this.weatherDetailsText(),
      weatherSourceShortText: this.weatherSourceShortText(),
      weatherRequiresConfirmation: this.requiresWeatherConfirmation(),
      observer: this.copyObserver(this.observer),
      locationText: this.locationText,
      locationAccuracy: this.locationAccuracy,
      planningLocationEditorOpen: this.planningLocationEditorOpen,
      period: period,
      pageState: this.pageState()
    };
  }

  period(): ObservationNightPeriod {
    return PlanningPeriodService.resolve(Date.now(), this.planningDayOffset);
  }

  activeTarget(): CelestialObject {
    const target: CelestialObject | undefined = this.targetById(this.activePlanningTargetId);
    return target === undefined ? this.selectedTargetProvider() : target;
  }

  ensureActiveTarget(): void {
    this.ensureActiveTargetInternal();
    this.publish();
  }

  addSelectedTarget(): void {
    const target: CelestialObject = this.selectedTargetProvider();
    this.activePlanningTargetId = target.id;
    this.addTargetInternal(target);
    this.recalculatePlanning();
    this.publish();
  }

  openSelectedTarget(): void {
    const target: CelestialObject = this.selectedTargetProvider();
    this.activePlanningTargetId = target.id;
    this.rememberTarget(target);
    this.refreshPlanningAndWeather();
  }

  addActiveTarget(): void {
    this.addTargetInternal(this.activeTarget());
    this.recalculatePlanning();
    this.publish();
  }

  removeTarget(targetId: string): void {
    const removedTarget: CelestialObject | undefined = this.targetById(targetId);
    const remaining: string[] = [];
    for (let index: number = 0; index < this.plannedTargetIds.length; index++) {
      if (this.plannedTargetIds[index] !== targetId) remaining.push(this.plannedTargetIds[index]);
    }
    this.plannedTargetIds = remaining;
    const customRemaining: CelestialObject[] = [];
    for (let index: number = 0; index < this.customPlanningTargets.length; index++) {
      if (this.customPlanningTargets[index].id !== targetId) {
        customRemaining.push(this.customPlanningTargets[index]);
      }
    }
    this.customPlanningTargets = customRemaining;
    if (this.activePlanningTargetId === targetId) {
      this.activePlanningTargetId = remaining.length > 0 ? remaining[0] : this.selectedTargetProvider().id;
    }
    if (removedTarget !== undefined) this.messageListener(`已从观测计划移除 ${removedTarget.nameZh}`);
    this.recalculatePlanning();
    this.publish();
  }

  selectTarget(targetId: string): void {
    if (this.targetById(targetId) === undefined) return;
    this.activePlanningTargetId = targetId;
    this.recalculatePlanning();
    this.publish();
  }

  selectDay(dayOffset: number): void {
    if (dayOffset === this.planningDayOffset || dayOffset < 0 || dayOffset > 1) return;
    // 先固定按钮对应的观测夜，再用同一 period 原子生成结果，不能从滞后的页面状态读取日期。
    this.planningDayOffset = dayOffset;
    const period: ObservationNightPeriod = PlanningPeriodService.resolve(Date.now(), dayOffset);
    this.recalculatePlanning(period);
    this.publish();
  }

  refreshPlanning(): void {
    this.recalculatePlanning();
    this.publish();
  }

  refreshPlanningAndWeather(): void {
    this.recalculatePlanning(this.period());
    this.publish();
    if (this.observer !== undefined && !this.planningBusy &&
      (this.weatherForecast === undefined || Date.now() - this.weatherForecast.fetchedAtMs > 30 * 60 * 1000)) {
      this.refreshWeatherForecast();
    }
  }

  toggleLocationEditor(): void {
    this.planningLocationEditorOpen = !this.planningLocationEditorOpen;
    this.publish();
  }

  setLocationEditorOpen(open: boolean): void {
    this.planningLocationEditorOpen = open;
    this.publish();
  }

  setManualLatitude(value: string): void {
    this.manualLatitudeText = value;
    this.publish();
  }

  setManualLongitude(value: string): void {
    this.manualLongitudeText = value;
    this.publish();
  }

  applyManualLocation(): void {
    const latitude: number = Number(this.manualLatitudeText.trim());
    const longitude: number = Number(this.manualLongitudeText.trim());
    if (!Number.isFinite(latitude) || latitude < -90 || latitude > 90 ||
      !Number.isFinite(longitude) || longitude < -180 || longitude > 180) {
      this.messageListener('手动地点无效：纬度需在 -90 到 90，经度需在 -180 到 180');
      return;
    }
    // 手动输入优先于所有在途系统定位和天气请求，旧回调只能因代次不一致而退出。
    this.locationRequestGeneration++;
    this.planningLocationBusy = false;
    this.weatherRequestGeneration++;
    this.planningBusy = false;
    this.observer = {
      latitudeDegrees: latitude,
      longitudeDegrees: longitude,
      elevationMeters: 0,
      timestampMs: Date.now()
    };
    this.locationAccuracy = 0;
    this.locationText = `${latitude.toFixed(2)}, ${longitude.toFixed(2)}`;
    this.planningLocationSource = '手动坐标';
    this.planningLocationProvisional = false;
    this.weatherForecast = undefined;
    this.weatherStatus = WeatherDataStatus.NOT_REQUESTED;
    this.weatherMessage = '地点已改变 · 天气预报待更新';
    this.planningLocationEditorOpen = false;
    this.messageListener('手动观测地点已应用；赤道仪位置仍需单独同步');
    this.recalculatePlanning();
    this.publishLocationChanged();
    this.refreshWeatherForecast();
  }

  async refreshLocation(): Promise<void> {
    if (this.planningLocationBusy) return;
    const requestGeneration: number = ++this.locationRequestGeneration;
    const previousObserver: ObserverState | undefined = this.copyObserver(this.observer);
    const previousLocationText: string = this.locationText;
    const previousLocationSource: string = this.planningLocationSource;
    const previousProvisional: boolean = this.planningLocationProvisional;
    this.planningLocationBusy = true;
    this.locationText = '正在定位';
    this.planningLocationSource = '正在精确定位';
    this.publish();
    try {
      const sequence: ObserverLocationSequence = await ObserverLocationService.begin();
      if (requestGeneration !== this.locationRequestGeneration) return;
      if (sequence.provisional !== undefined) {
        this.applySystemLocation(sequence.provisional);
        this.messageListener('已使用最近位置生成临时规划，正在后台提高精度');
        if (this.weatherForecast === undefined) this.refreshWeatherForecast();
      }
      const preciseResult: ObserverLocationResult = await sequence.precise;
      if (requestGeneration !== this.locationRequestGeneration) return;
      const previousLatitude: number | undefined =
        this.observer === undefined ? undefined : this.observer.latitudeDegrees;
      const previousLongitude: number | undefined =
        this.observer === undefined ? undefined : this.observer.longitudeDegrees;
      this.applySystemLocation(preciseResult);
      this.messageListener(`定位精度约 ±${preciseResult.accuracyMeters.toFixed(0)} 米`);
      const weatherLocationChanged: boolean = previousLatitude === undefined || previousLongitude === undefined ||
        Math.abs(previousLatitude - preciseResult.observer.latitudeDegrees) > 0.2 ||
        Math.abs(previousLongitude - preciseResult.observer.longitudeDegrees) > 0.2;
      if (weatherLocationChanged) {
        this.weatherRequestGeneration++;
        this.planningBusy = false;
        this.weatherForecast = undefined;
        this.weatherStatus = WeatherDataStatus.NOT_REQUESTED;
      }
      if (this.weatherForecast === undefined) this.refreshWeatherForecast();
    } catch (error) {
      if (requestGeneration !== this.locationRequestGeneration) return;
      if (previousObserver === undefined) {
        if (this.observer === undefined) {
          this.locationText = '定位不可用';
          this.planningLocationSource = '等待手动地点';
          this.planningLocationProvisional = false;
          this.messageListener(`定位失败：${error}`);
          this.publishLocationChanged();
        } else {
          this.messageListener(`高精度定位失败，继续使用最近位置：${error}`);
        }
      } else {
        this.observer = previousObserver;
        this.locationText = previousLocationText;
        this.planningLocationSource = previousLocationSource;
        this.planningLocationProvisional = previousProvisional;
        this.messageListener(`系统定位失败，已保留${previousLocationSource}：${error}`);
        this.recalculatePlanning();
        this.publishLocationChanged();
      }
    } finally {
      if (requestGeneration === this.locationRequestGeneration) {
        this.planningLocationBusy = false;
        this.publish();
      }
    }
  }

  async refreshWeatherForecast(): Promise<void> {
    if (this.observer === undefined || this.planningBusy) return;
    const requestGeneration: number = ++this.weatherRequestGeneration;
    const requestObserver: ObserverState = {
      latitudeDegrees: this.observer.latitudeDegrees,
      longitudeDegrees: this.observer.longitudeDegrees,
      elevationMeters: this.observer.elevationMeters,
      timestampMs: Date.now()
    };
    const previous: WeatherForecast | undefined = this.weatherForecast;
    this.planningBusy = true;
    this.weatherStatus = WeatherDataStatus.LOADING;
    this.weatherMessage = '正在更新预报 · 天文窗口仍可查看';
    this.publish();
    try {
      const forecast: WeatherForecast = await this.weatherService.fetch(requestObserver);
      if (requestGeneration !== this.weatherRequestGeneration || this.observer === undefined ||
        Math.abs(this.observer.latitudeDegrees - requestObserver.latitudeDegrees) > 0.0001 ||
        Math.abs(this.observer.longitudeDegrees - requestObserver.longitudeDegrees) > 0.0001) return;
      this.weatherForecast = forecast;
      this.weatherStatus = WeatherDataStatus.LIVE;
      this.weatherMessage = `预报更新于 ${this.formatClockTime(forecast.fetchedAtMs)}`;
    } catch (error) {
      if (requestGeneration !== this.weatherRequestGeneration) return;
      const cacheUsable: boolean = previous !== undefined && Date.now() - previous.fetchedAtMs <= 86400000 &&
        Math.abs(previous.latitudeDegrees - requestObserver.latitudeDegrees) <= 0.2 &&
        Math.abs(previous.longitudeDegrees - requestObserver.longitudeDegrees) <= 0.2;
      if (cacheUsable && previous !== undefined) {
        this.weatherForecast = {
          status: WeatherDataStatus.CACHED,
          sourceName: previous.sourceName,
          sourceUrl: previous.sourceUrl,
          fetchedAtMs: previous.fetchedAtMs,
          latitudeDegrees: previous.latitudeDegrees,
          longitudeDegrees: previous.longitudeDegrees,
          timezone: previous.timezone,
          utcOffsetSeconds: previous.utcOffsetSeconds,
          forecastDays: previous.forecastDays,
          hourly: previous.hourly.slice(),
          errorMessage: `${error}`
        };
        this.weatherStatus = WeatherDataStatus.CACHED;
        this.weatherMessage = `使用 ${this.weatherAgeText(previous.fetchedAtMs)}前的缓存预报`;
      } else {
        this.weatherForecast = undefined;
        this.weatherStatus = WeatherDataStatus.UNAVAILABLE;
        this.weatherMessage = '天气未获取 · 仅按天文条件规划';
      }
    } finally {
      if (requestGeneration === this.weatherRequestGeneration) {
        this.planningBusy = false;
        this.recalculatePlanning();
        this.publish();
      }
    }
  }

  private ensureActiveTargetInternal(): void {
    if (this.activePlanningTargetId.length > 0 &&
      this.targetById(this.activePlanningTargetId) !== undefined) return;
    const target: CelestialObject = this.selectedTargetProvider();
    this.activePlanningTargetId = target.id;
    this.rememberTarget(target);
  }

  private addTargetInternal(target: CelestialObject): void {
    if (this.plannedTargetIds.includes(target.id)) {
      this.messageListener(`${target.nameZh} 已在观测计划中`);
      return;
    }
    if (this.plannedTargetIds.length >= MAX_PLANNED_TARGETS) {
      this.messageListener(`观测计划最多保留 ${MAX_PLANNED_TARGETS} 个目标`);
      return;
    }
    this.rememberTarget(target);
    this.plannedTargetIds = this.plannedTargetIds.concat([target.id]);
    this.messageListener(`已把 ${target.nameZh} 加入观测计划`);
  }

  private rememberTarget(target: CelestialObject): void {
    if (CelestialCatalog.getById(target.id) !== undefined) return;
    for (let index: number = 0; index < this.customPlanningTargets.length; index++) {
      if (this.customPlanningTargets[index].id === target.id) return;
    }
    this.customPlanningTargets.push(target);
  }

  private targetById(targetId: string): CelestialObject | undefined {
    const catalogTarget: CelestialObject | undefined = CelestialCatalog.getById(targetId);
    if (catalogTarget !== undefined) return catalogTarget;
    for (let index: number = 0; index < this.customPlanningTargets.length; index++) {
      if (this.customPlanningTargets[index].id === targetId) return this.customPlanningTargets[index];
    }
    const selectedTarget: CelestialObject = this.selectedTargetProvider();
    return selectedTarget.id === targetId ? selectedTarget : undefined;
  }

  private recalculatePlanning(period?: ObservationNightPeriod): void {
    this.ensureActiveTargetInternal();
    if (this.observer === undefined) {
      this.planningResult = undefined;
      this.activePlanningResult = undefined;
      this.activePlanningSnapshot = undefined;
      this.refreshTargetSummaries();
      return;
    }
    const constraints: ObservationPlanningConstraints = ObservationPlanningService.defaultConstraints();
    constraints.horizonHours = 24;
    const resolvedPeriod: ObservationNightPeriod = period === undefined ? this.period() : period;
    const selectedTarget: CelestialObject = this.selectedTargetProvider();
    try {
      this.planningResult = ObservationPlanningService.plan(
        selectedTarget, this.observer, resolvedPeriod.startAtMs, this.weatherForecast, constraints);
      const planningTarget: CelestialObject = this.activeTarget();
      this.activePlanningResult = planningTarget.id === selectedTarget.id ? this.planningResult :
        ObservationPlanningService.plan(
          planningTarget, this.observer, resolvedPeriod.startAtMs, this.weatherForecast, constraints);
      if (this.activePlanningResult.startAtMs !== resolvedPeriod.startAtMs ||
        this.activePlanningResult.endAtMs !== resolvedPeriod.endAtMs) {
        throw new Error('规划结果与当前观测夜不一致');
      }
      this.planningGeneration++;
      this.activePlanningSnapshot = PlanningSnapshotService.create(
        this.planningGeneration,
        resolvedPeriod.selection === ObservationNightSelection.TONIGHT ? 0 : 1,
        resolvedPeriod, planningTarget.id, this.observer, this.planningLocationSource,
        this.planningLocationProvisional, this.activePlanningResult);
      this.refreshTargetSummaries(resolvedPeriod.startAtMs, constraints);
    } catch (error) {
      this.planningResult = undefined;
      this.activePlanningResult = undefined;
      this.activePlanningSnapshot = undefined;
      this.messageListener(`观测规划失败：${error}`);
    }
  }

  private refreshTargetSummaries(startAtMs?: number,
    constraints?: ObservationPlanningConstraints): void {
    const summaries: PlanningTargetSummary[] = [];
    for (let index: number = 0; index < this.plannedTargetIds.length; index++) {
      const target: CelestialObject | undefined = this.targetById(this.plannedTargetIds[index]);
      if (target === undefined) continue;
      const summary: PlanningTargetSummary = {
        targetId: target.id,
        targetName: target.nameZh,
        designation: target.designation,
        included: true,
        recommendation: OutingRecommendation.UNAVAILABLE,
        unavailableReason: '设置地点后计算',
        recommendedCaptureUnavailableReason: '设置地点后计算'
      };
      if (this.observer === undefined || startAtMs === undefined || constraints === undefined) {
        summaries.push(summary);
        continue;
      }
      const result: ObservationPlanningResult = ObservationPlanningService.plan(
        target, this.observer, startAtMs, this.weatherForecast, constraints);
      summary.recommendation = result.recommendation;
      summary.unavailableReason = '本夜无可用窗口';
      summary.recommendedCaptureUnavailableReason = result.recommendedCaptureUnavailableReason;
      if (result.bestWindow !== undefined) {
        summary.bestWindowStartAtMs = result.bestWindow.startAtMs;
        summary.bestWindowEndAtMs = result.bestWindow.endAtMs;
        summary.astronomyScore = result.bestWindow.astronomyScore;
        if (result.overallScore !== undefined) summary.overallScore = result.overallScore;
        summary.unavailableReason = '';
      } else if (result.riseTransitSet.status === VisibilityStatus.COORDINATE_UNAVAILABLE) {
        summary.unavailableReason = '目录坐标待补充';
      }
      if (result.recommendedCaptureWindow !== undefined) {
        summary.recommendedCaptureStartAtMs = result.recommendedCaptureWindow.startAtMs;
        summary.recommendedCaptureEndAtMs = result.recommendedCaptureWindow.endAtMs;
        summary.recommendedCapturePeakAtMs = result.recommendedCaptureWindow.peakAtMs;
        summary.recommendedCaptureDurationMinutes = result.recommendedCaptureWindow.durationMinutes;
        summary.recommendedCaptureAstronomyOnly = result.recommendedCaptureWindow.astronomyOnly;
      }
      summaries.push(summary);
    }
    this.plannedTargetSummaries = summaries;
  }

  private applySystemLocation(result: ObserverLocationResult): void {
    this.observer = result.observer;
    this.locationAccuracy = result.accuracyMeters;
    this.locationText =
      `${result.observer.latitudeDegrees.toFixed(2)}, ${result.observer.longitudeDegrees.toFixed(2)}`;
    this.manualLatitudeText = result.observer.latitudeDegrees.toFixed(5);
    this.manualLongitudeText = result.observer.longitudeDegrees.toFixed(5);
    this.planningLocationSource = result.source === ObserverLocationSource.LAST_KNOWN ?
      '最近位置（精度校正中）' : '系统定位';
    this.planningLocationProvisional = result.provisional;
    this.planningLocationEditorOpen = false;
    this.recalculatePlanning();
    this.publishLocationChanged();
  }

  private pageState(): PlanningPageState {
    if (this.observer === undefined) return PlanningPageState.NEEDS_LOCATION;
    if (this.planningBusy || this.weatherStatus === WeatherDataStatus.LOADING) {
      return PlanningPageState.WEATHER_LOADING;
    }
    if (this.weatherStatus === WeatherDataStatus.LIVE || this.weatherStatus === WeatherDataStatus.CACHED) {
      return PlanningPageState.READY;
    }
    if (this.weatherStatus === WeatherDataStatus.UNAVAILABLE) return PlanningPageState.WEATHER_UNAVAILABLE;
    return PlanningPageState.ASTRONOMY_ONLY;
  }

  private requiresWeatherConfirmation(): boolean {
    if (this.weatherForecast === undefined) return false;
    return this.weatherStatus === WeatherDataStatus.CACHED ||
      Date.now() - this.weatherForecast.fetchedAtMs > 3 * 60 * 60 * 1000;
  }

  private weatherDetailsText(): string {
    if (this.weatherForecast === undefined) return '';
    const freshness: string = this.requiresWeatherConfirmation() ? '预报待确认' : '逐小时预报';
    return `${this.weatherForecast.sourceName} · ${this.weatherForecast.timezone} · ` +
      `${this.weatherForecast.forecastDays} 天${freshness}`;
  }

  private weatherSourceShortText(): string {
    if (this.weatherStatus === WeatherDataStatus.LOADING) return '预报更新中';
    if (this.weatherForecast !== undefined && !this.requiresWeatherConfirmation()) return '在线预报';
    if (this.weatherForecast !== undefined) return '预报待更新';
    return '仅天文条件';
  }

  private weatherAgeText(fetchedAtMs: number): string {
    const ageMinutes: number = Math.max(1, Math.floor((Date.now() - fetchedAtMs) / 60000));
    if (ageMinutes < 60) return `${ageMinutes} 分钟`;
    return `${Math.floor(ageMinutes / 60)} 小时`;
  }

  private formatClockTime(timestampMs: number): string {
    const date: Date = new Date(timestampMs);
    return `${this.pad2(date.getHours())}:${this.pad2(date.getMinutes())}`;
  }

  private pad2(value: number): string {
    return value < 10 ? `0${value}` : value.toString();
  }

  private copyObserver(observer: ObserverState | undefined): ObserverState | undefined {
    if (observer === undefined) return undefined;
    return {
      latitudeDegrees: observer.latitudeDegrees,
      longitudeDegrees: observer.longitudeDegrees,
      elevationMeters: observer.elevationMeters,
      timestampMs: observer.timestampMs
    };
  }

  private publishLocationChanged(): void {
    this.publish();
    this.locationListener();
  }

  private publish(): void {
    this.stateListener(this.getState());
  }
}
