# 项目现状 · 暂停说明（接手请先读这份）

> 本文档用于**如实交代项目停在哪里、已有什么、缺什么**，
> 让接手的人不用把坑重新踩一遍。写于项目暂停时。

---

## 一句话状态

**软件侧已完成并可自动验证；全部真机验收未做。项目因硬件与设备成本暂停。**

- 开发期：2026-07-11 → 2026-07-25（15 天，77 个提交）
- 软件测试：HarmonyOS 48 个用例 + 网关 9 个 + 云端 6 个，**全部通过**
- 真机验收：[`docs/real-device-acceptance.md`](docs/real-device-acceptance.md) 中 **14 项全部为「未验证」**
- 暂停原因：**赤道仪、相机、Linux 网关、备用设备等硬件成本超出个人预算**

请注意：这个项目**没有失败在技术上**。它停在"软件写完了，但买不起验证它的硬件"。

---

## 已完成（有测试或构建作为证据）

### 不需要任何硬件就能跑的部分

这部分**任何人都能立刻体验**，也是项目最有价值的地方：

| 能力 | 说明 |
| --- | --- |
| 普通星图 | 连续球面立体投影，可跨赤经 `0h` 与南北天极；单 Canvas 渲染；锚点缩放旋转、惯性、搜索飞行 |
| 离线星表 | 8921 颗 HYG 可见恒星、88 星座中心与连线、M1–M110 精确坐标、动态太阳/月球/主要行星 |
| 天体详情与规划 | 升落与中天时刻、暗夜窗口、月相、月距、天气评分（联网更完整） |
| AR 星图 | 后摄预览上的天穹叠加、姿态跟随、一星校准、天体点选 |
| 图层控制 | 星座线、赤道网格、黄道、地平线、深空目标、太阳系目标可独立开关 |
| 手势 | MediaPipe Hands Lite 的 MindSpore Lite 离线模型**已内置在仓库**（`entry/src/main/resources/rawfile/models/`） |

### 需要硬件才能验证、但代码已完成的部分

| 能力 | 实现程度 |
| --- | --- |
| OnStepX 控制 | TCP/LX200 客户端：连接、状态轮询、位置时间同步、两轴回零、GOTO、恒星/太阳/月球跟踪、停放 |
| 安全设计 | 自动 GOTO 仅在回零 + 时间位置同步 + 软限位检查完成后开放 |
| 急停 | 软件双发 `:Td#` + `:Q#`；文档明确写出**它不能替代物理急停** |
| 拍摄流程 | GOTO 前冻结目标与参数；取消代次阻止急停后的旧流程重新开启跟踪或触发快门 |
| 相机网关 | Linux FastAPI + libgphoto2（Canon EOS R7）、astrometry.net 板解析、配准堆栈、FFmpeg 延时 |
| 闭环修正 | 每帧后板解析，误差在 `0.04°..2°` 内才小幅 GOTO 修正；**错解只降级，不盲目移动设备** |
| 云端增强 | 受约束的图像增强服务，星点保护策略，**不能生成、删除或移动星体**；云端不可用时本地结果照常输出 |

### 工程规范（这部分比功能更难得）

- `docs/implementation-status.md` 明确区分「已实现并自动验证」与「不能由本机替代的真机验收」
- `docs/real-device-acceptance.md` 要求每项填写**日期、执行人、固件/HAP 哈希、原始日志路径**，并写明「**没有证据时保持未验证，不得用模拟结果代替**」
- 安全边界写在 README 正文里，而不是藏在代码注释里

---

## 未完成

### 1. 工作区有未提交的改动 ⚠️ **接手第一件事**

```powershell
git status
```

当前有 **30 个文件被修改（+2861 / −389）、9 个新文件未跟踪**，并且有 **1 个本地提交未推送到 GitHub**。

这批改动是暂停前正在做的事，**内容是有价值的**，但**未提交、未测试、未推送**：

| 未跟踪的新增文件 | 作用 |
| --- | --- |
| `entry/src/main/ets/pages/XiaoyiAgent.ets` | 接入华为**小艺**系统智能体的独立页面 |
| `entry/src/main/ets/services/XiaoyiAgentService.ets` | 能力探测与状态机 |
| `entry/src/main/ets/services/XiaoyiAgentConfiguration.ets` | 智能体 ID 配置（**只有 agentId，不含任何凭据**） |
| `entry/src/main/ets/components/ResultsWorkspace.ets` | 拍摄成果页 |
| `entry/src/main/ets/components/AppScaffold.ets` | 页面骨架 |
| `entry/src/main/ets/services/AppLayoutService.ets` | 布局服务 |
| `entry/src/main/ets/services/HdsImmersiveMaterialService.ets` | 沉浸式材质 |
| `entry/src/main/ets/models/AppWorkspaceModels.ets` | 工作区模型 |
| `entry/src/test/OnStepManualSlew.test.ets` | 手动点动（安全点动）测试 |

被修改的大文件包括 `Index.ets`（+503/−232）、`PlanningDrawer.ets`、`DeviceWorkspace.ets`、
`OnStepLX200Client.ets`、`DeviceConnectionCoordinator.ets`（手动点动应该是加在这里）。

**建议接手时先做**：跑一遍测试确认这批改动的状态，然后决定提交或回退。
**不要**在不了解的情况下 `git checkout .` —— 那会丢掉两周工作里最后的一段。

### 2. 全部 14 项真机验收

完整清单见 [`docs/real-device-acceptance.md`](docs/real-device-acceptance.md)。其中几项是硬门槛：

- Pad 签名安装、权限授予、横屏布局
- 普通星图在目标设备上的 55–60 FPS 性能
- EOS R7 的 USB 枚举、1/10/30 秒 RAW+JPEG、CR3 保留
- MaxESP4 烧录、AUX3/AUX4 常闭开关实际电平、回零方向、真实软限位
- 真实夜空 JPEG 的 astrometry.net 解算率与帧间修正方向
- **独立物理急停回路**（软件 `:Q#` 绝不能替代）

### 3. 已知降级

- 本机网关用的是显式 `mock` 相机与 `mock` 板解析，且**本机没有 FFmpeg**，仅用于接口联调
- 未配置签名时只生成 `entry-default-unsigned.hap`，不能装真机
- 手势的真实前摄成功率（每类 20 次、总成功率 ≥90%）未验收

---

## 接手需要什么（按投入分三档）

### 档位 A：零硬件 —— 现在就能跑

只需要 **DevEco Studio + HarmonyOS SDK API 22**。能体验到普通星图、AR 预览、天体详情、
观测规划、手势——**项目约一半的价值在这一档就能看到**。

```powershell
$env:DEVECO_HOME='<DevEco Studio 安装目录>'
$env:DEVECO_SDK_HOME=Join-Path $env:DEVECO_HOME 'sdk'
$env:JAVA_HOME=Join-Path $env:DEVECO_HOME 'jbr'
& (Join-Path $env:DEVECO_HOME 'tools\hvigor\bin\hvigorw.bat') --mode module -p module=entry@default assembleHap --no-daemon
```

### 档位 B：一台 Linux 电脑 —— 能验证网关链路

任意能装 `libgphoto2` / `astrometry.net` / `python` 的机器（旧笔记本或树莓派即可）。
可以验证：网关部署、任务记录、堆栈与延时制片流程（相机可用 mock 或借一台支持 gphoto2 的机型）。
参考 [`gateway/README.md`](gateway/README.md)。

### 档位 C：完整链路 —— 这一档才是当初暂停的地方

需要凑齐四样东西：

1. **DIY 谐波赤道仪**（OnStepX + MaxESP4 硬件）—— 这是最大的成本项
2. **Canon EOS R7**（或其他 gphoto2 支持的机型，代码里相机型号可换）
3. **Linux 网关机器**
4. **物理急停回路**（继电器/接触器 + 硬件 EN，不能用软件替代）

这四样不齐，就不该把对应项目填成"已验证"——项目文档反复强调这一点，
也希望接手的人保持这个规矩。

---

## 如果你只做一件事

**把档位 A 跑起来，确认星图部分真的好用，然后决定要不要继续。**

星图、离线星表、观测规划这一半完全不依赖硬件，是可以独立成立的产品；
赤道仪控制与拍摄那一半依赖硬件，可以把接口留着、把实现标注为未验证。

两条路都成立，**不要因为后半段放弃而把前半段一起埋掉**——那才是真正的浪费。

---

## 最该保留的三条原则（原作者写在文档里的）

1. **不得用模拟结果代替真机验收。** 模拟网关跑通 ≠ 设备验收通过。
2. **安全边界不妥协。** 软件急停不能替代物理急停；GOTO 必须等回零、同步、软限位全部完成。
3. **不给用户看假东西。** 没有真实数据时，界面宁可显示"等待"也不生成占位内容。

这三条比任何功能都值钱。改代码时请一并保住。
