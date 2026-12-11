# 验证说明

既往正式版 [v0.3.2](#stable-032-public-release)、[v0.3.1](#stable-031-public-release) 和 [v0.3.0](#stable-030-public-release) 的结果保留在各自版本的记录中。

<a id="stable-033-public-release"></a>
## v0.3.3 正式发布与公开路径回验

2026-12-11 02:22:51（UTC），[正式 Release](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.3) 已公开并设为 Latest。用户根据[实机验收](#stable-033-x86-canary)批准发布，并决定按冻结候选发布、接受[已知限制](releases/v0.3.3.md#已知限制)。[PR #64](https://github.com/alieismy/vps-tuning/pull/64) 合并提交和固定附注 tag 均指向 `06e486940a2ddd55ef9e7a39ed75698e104f331c`。该提交的文件树与 CI 通过的最终 PR 提交 `c1998c8` 一致，27 项发布文件与准确候选 `8b3a86f` 逐字节相同。[合并提交工程 CI](https://github.com/alieismy/vps-tuning/actions/runs/48697381412) 和 [tag 工程 CI](https://github.com/alieismy/vps-tuning/actions/runs/48697455775) 均成功。

已从固定 Release 的 27 个公开下载 URL 匿名下载，内容与 tag 文件逐字节一致，大小和 GitHub 记录的 SHA-256 均匹配。25 项运行文件均匹配清单，`install.sh` 和 `SHA256SUMS` 均匹配[冻结摘要](releases/v0.3.3.md#固定制品)。发布后远端 29 个 tag 引用与发布前取回的本地引用一致；仓库共 28 个 Release，v0.3.2 的安装器和清单摘要仍与固定来源 pin 相同。本次发布前未保存既有 Release 资产元数据快照，因此不声称逐项前后比对。

同一 tag 的[公开安装及迁移回验](https://github.com/alieismy/vps-tuning/actions/runs/48697696388)首次运行即通过全部 6 个 amd64 客体场景，`dispatch-contract` 成功，其余作业按定向模式跳过。6 份原件共 5359857 字节均已下载并含 `COMPLETED`；27 份客体阶段归档均返回 0 并可完整读取。各场景都记录了与冻结文件一致的公开安装器和清单摘要，以及 `controller=0.3.3 release=v0.3.3`；来源 pin 与 `tests/migration-sources.json` 一致。原件保存在本地 `.tmp/local/stable033-public-20261211/run-48697696388/`。

| 公开目标路径 | 来源 | 核验结果 |
|---|---|---|
| Debian 13 checkpoint | 0.3.1、无接管的 0.3.2-rc.1、无接管的 0.3.2 | 3 组均成功并写入完成标记。 |
| Ubuntu 24.04 退出后新装 | 0.3.2-rc.1、0.3.2 | 2 组均由固定旧版恢复并重启后，从公开资产新装目标；来源与目标的同启动及跨启动恢复检查通过。 |
| Debian 13 已接管来源退出后重新授权 | 已接管的 0.3.2 | 直接 checkpoint 以“先用固定 0.3.2 恢复退出”拒绝，未执行来源回滚；随后的固定来源退出、重新授权新装和恢复记录通过。 |

合并提交的[例行平台矩阵](https://github.com/alieismy/vps-tuning/actions/runs/48697381439) attempt 1 为 30 个场景成功、1 个失败，3 个限特定触发条件的作业按设计跳过。失败场景为 Ubuntu 26.04/ARM 固定 `0.3.0-rc.2` 来源退出新装：来源 apply 与 verify 通过后，第一次重启的串口显示等待 `/dev/disk/by-label/BOOT` 超时，`boot.mount` 与 `local-fs.target` 依赖失败并进入 emergency，SSH 600 秒内未就绪。该特征与[既有 ARM 冷启动记录](#stable-032-coldboot-followup)一致，成因同样未定位。同一场景在运行代码与测试完全相同的[准确候选矩阵](#stable-033-candidate)中通过。该矩阵不属于本版发布门禁；本记录提交时未重跑，失败原件（含保留的客体磁盘）留在该运行中。以上为隔离客体验证；实机灰度见[单台业务验收](#stable-033-x86-canary)。

<a id="stable-033-x86-canary"></a>
## 0.3.3 候选在单台 Debian 13/x86_64 业务主机的迁移（2026-12-10）

本次授权覆盖选定业务主机的备份、checkpoint 迁移和两次重启。主机采用 `debian13-adaptive`，由已灰度的 `0.3.2` 升级至冻结的 `0.3.3`（准确候选 `8b3a86f`，离线 bundle 经 `--source-dir` 安装，摘要见[发布说明](releases/v0.3.3.md#固定制品)）。冻结意图为 1000 Mbps、RTT 200 ms、自动缓冲、禁用项目 swap、严格检查 `x-ui.service`，未执行外部 sysctl 接管；来源 state 的接管字段唯一为 null。

| 阶段（UTC） | 实际结果 |
|---|---|
| 17:37 恢复准备 | 线上 SQLite 一致性备份通过完整性检查。恢复归档含 3X-UI 数据库、生成配置、服务定义、v0.3.2 安装器与 25 项运行文件、state、队列原件和 5 个受管文件等 38 个文件，解包后逐个与在线原件字节比对一致；归档 SHA-256 `9c29f82197d0dd071b484f6300425c4529aed7b6a933a9dac4571dd3165076e3`。恢复包保存在宿主 root 私有目录，同盘归档未做整机灾备演练。全局 0.3.2 严格 verify 零警告；独立目标入口为 `controller=0.3.3 release=v0.3.3`。 |
| 17:37–17:38 旧版退出和第一次重启 | PREPARED 绑定来源 state 摘要、`0.3.2`→`0.3.3`、profile 和冻结意图。固定 v0.3.2 工具退出后 qdisc 与原始快照语义一致，到达 ROLLED_BACK_REBOOT_REQUIRED；重启耗时约 29 秒。 |
| 17:39–17:40 目标 apply 和第二次重启 | 新启动下 continue 预检并 apply，唯一警告为既有的内存预算 socket 上限提示，到达 TARGET_APPLIED_REBOOT_REQUIRED；第二次重启约 32 秒。三个 boot ID 互异。 |
| 17:40 技术验收 | 再次 continue 后 checkpoint 于 17:40:03 到达 COMPLETE，活动登记已释放。全局入口切到 `controller=0.3.3 release=v0.3.3`，切换前后 state 摘要相同，25 项安装文件匹配清单；全局严格 verify 零警告。SSH、x-ui、fq 服务 active，Xray 进程存在；17 项值为 fq/bbr 及 29 MiB 自动缓冲上限。 |
| 重启后业务回执 | 用户在客户端确认连接、少量传输、断开重连和面板访问四项均正常。 |
| 17:40:42–18:11:03 系统观察 | 约每 5 分钟一次的 7 次只读采样全部通过：启动标识、state 摘要、17 项内核参数、fq/mq 队列、5 个受管文件摘要及 x-ui 主进程身份均稳定，SSH 与 x-ui 无重启，fq 服务 active，Xray 进程存在，本次启动无内核 OOM 记录。18:11 再次严格 verify，退出 0、零警告；升级前恢复包摘要复核一致。用户确认这半小时正常使用，未发现异常。上述 verify 均设 `PROXY_SERVICE_UNITS=x-ui.service`；18:34 另加 `REQUIRE_PROXY_SERVICE=1` 复核，退出 0、零警告，Xray 为 x-ui 主进程的直接子进程。 |

<a id="stable-033-candidate"></a>
## 0.3.3 正式候选验证（2026-12-10）

用户于 2026-12-10 决定以正式版 `v0.3.3` 直接发布代码评审修复（不经 RC），并授权提交、合并、发布、测试 VPS 实机路径和业务主机灰度。准确候选为 `8b3a86f`（评审修复 `466fcac` 之上的版本准备提交），冻结摘要见[发布说明](releases/v0.3.3.md#固定制品)：SHA256SUMS `70b9b1433a3fcc508aa9b2b03d570b2dd29087f5415e0ab14f5809f4ca474381`，install.sh `d71ef0c9dd8db0b3448020640121436954bc8ca923f4cdf146c079d8affd2db1`。新增 `0.3.2` 固定来源 pin 与公开 v0.3.2 Release 资产摘要、本地 tag 对象逐一相同。

**工程 CI。** 准确提交的 [push 48598637530](https://github.com/alieismy/vps-tuning/actions/runs/48598637530) 与 [PR 48598761899](https://github.com/alieismy/vps-tuning/actions/runs/48598761899) 均成功：各 448 项 unittest 通过（51 项非 root 跳过），Linux root 专项 182 项通过、0 跳过（22/24/25/70/41），原生 HTB 与 ShellCheck 成功。日志中的 `KeyboardInterrupt` 为 INT/TERM 中断测试的预期结果。

**隔离平台矩阵。** 同一提交的 [workflow_dispatch 48599587948](https://github.com/alieismy/vps-tuning/actions/runs/48599587948) attempt 1 为 31/31 场景成功、0 失败、0 取消：9 项普通生命周期、11 项 checkpoint 迁移、7 项 Ubuntu 固定来源退出新装、2 项接管生命周期、2 项已接管来源退出后重新授权新装；`dispatch-contract` 成功，`public-release`、`frozen-stable020-exit` 按条件跳过。31 份原件共 5864487 字节均已下载，全部含 `COMPLETED`；122 份重启前及最终 guest 归档全部 `returncode=0`，所有普通成员可完整读取。新增三条 `0.3.2` 来源（Debian checkpoint、Ubuntu 24.04 退出新装、已接管来源重新授权）的 source pin 与公开 v0.3.2 相同；已接管场景在 checkpoint 写入前以“先用固定 0.3.2 恢复退出”拒绝。原件保存在本地 `.tmp/local/stable033-candidate-20261210/run-48599587948/`。原有期限、资源和断言未改。

**本地。** Windows 本地 `tests/static-check.sh` 退出 0（448 项 unittest，32 项平台性跳过），控制器检查通过；其中 eBPF 元数据报错为既有预期负例。

**测试 VPS 实机路径（Ubuntu 24.04/amd64，2 vCPU、约 1.9 GiB，内核 7.0.0-1021-aws）。** 用户指定的测试 VPS 原无 DVT 状态。2026-12-10 16:53–16:58（UTC）使用未改动的 `tests/ubuntu-release-upgrade-guest.sh` 合同，以容量受限的 systemd 临时单元逐阶段执行，实际重启 4 次、5 个 boot ID 连续互异：

| 阶段 | 结果 |
|---|---|
| 来源安装与 apply | 从公开 v0.3.2 Release 下载 27 项资产，install.sh 与 SHA256SUMS 符合固定 pin；`ubuntu2404-adaptive`、2000 Mbps/RTT 100/显式缓冲、无 swap，verify 通过（仅提示内核不在验证基线） |
| 重启后来源退出 | 固定 v0.3.2 严格 verify 与 rollback 通过，受管文件清理，同启动 17 项值与队列恢复 |
| 重启后新装目标 | 从准确候选 bundle（`--source-dir`，摘要同上）安装 0.3.3，按来源意图 apply 与 verify 通过，state 为 schema 4 且接管字段唯一为 null |
| 重启后目标退出 | 0.3.3 严格 verify 与 rollback 通过，同启动 17 项值与队列恢复 |
| 重启后最终核对 | 受管路径、state 与 swap 均已清理，16 项值和队列根与目标前基线一致；`net.ipv4.tcp_rmem` 上限为 14884576，基线为 14884608，合同的跨启动全等断言因此失败，未写完成标记 |

`tcp_rmem` 差异的处理：主机所有 sysctl 配置文件均未设置该键，DVT 已无状态；随后两次无 DVT 的对照重启分别读到 14884608、14884608，与前一次启动的 14884576 不同。两值均为 32 的整数倍、相差 32，与内核启动时按空闲页计算默认上限一致（推断，置信度中）。该现象与[迁移指南](migration.md#ubuntu-v031-exit-fresh)已记录的 Ubuntu 26.04 启动默认值变化同类；客体合同只对 26.04 宽免，未因本次结果修改断言。结论：除该内核默认值外，退出和新装路径的其余检查全部通过；该项按同启动依据处理，不计为合同通过；用户于 2026-12-10 决定按已知限制接受并发布，断言不变。证据保存在测试 VPS 的 `/root/dvt-evidence`、`/root/dvt-real-logs` 和归档 `/root/dvt-real-evidence-20261210.tar.gz`（SHA-256 `dfa3c90352105b4d332c4370f5369b445222f74149dd6e3ab2c86e603146d799`）。

<a id="stable-032-public-release"></a>
## v0.3.2 正式发布与公开路径回验

2026-12-10 13:46:16（新加坡时间），[正式 Release](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.2) 已公开并设为 Latest。[PR #62](https://github.com/alieismy/vps-tuning/pull/62) 合并提交和固定附注 tag 均指向 `bd5dea701031156041b5eca637e7c193fb30bf2f`；该提交与最终 PR 的文件树一致。[合并提交工程 CI](https://github.com/alieismy/vps-tuning/actions/runs/48479924047) 和 [tag 工程 CI](https://github.com/alieismy/vps-tuning/actions/runs/48481137942) 均成功。

已从固定 Release 的 27 个公开下载 URL 匿名下载，对照资产名称、大小、GitHub SHA-256、tag 文件和实机灰度制品逐项核验。25 项运行文件均匹配清单，`install.sh` 和 `SHA256SUMS` 均匹配[冻结摘要](releases/v0.3.2.md#固定制品)。发布前后的 26 个既有 Release 及其资产元数据、既有 tag 引用均匹配。

同一 tag 的[公开安装及迁移回验](https://github.com/alieismy/vps-tuning/actions/runs/48482085626)首次运行即通过全部 6 个 amd64 客体场景。每份原始 ZIP 的归属提交、大小、SHA-256、CRC 和完成标记均已核验；27 份客体阶段归档均返回 0 并可完整读取。6 个场景的公开安装器和清单均与冻结文件逐字节一致，安装后版本均为 `controller=0.3.2 release=v0.3.2`。

| 公开目标路径 | 来源 | 核验结果 |
|---|---|---|
| Debian 13 checkpoint | 0.3.0、0.3.1、无接管的 0.3.2-rc.1 | 3 组均验证新旧入口的只读 update；前后状态、全局入口、队列和 17 项运行值匹配。checkpoint 到达 COMPLETE，来源和目标的 17 项原值匹配。 |
| Ubuntu 24.04 退出后新装 | 0.3.1、无接管的 0.3.2-rc.1 | 2 组均由固定旧版恢复并重启后，从公开资产新装和应用目标。四次重启的启动标识链连续，来源和目标各自的恢复基线通过。 |
| Debian 13 已接管 RC 退出后重新授权 | 已接管的 0.3.2-rc.1 | 直接 checkpoint 被拒绝且旧原件保留。固定 RC 退出恢复后使用公开目标重新生成并确认接管计划，拒绝旧摘要；独立恢复和四次重启的记录通过。 |

合并提交的[例行平台矩阵](https://github.com/alieismy/vps-tuning/actions/runs/48479923999)另有 28 个场景成功，3 个限特定触发条件的作业按设计跳过。本轮未启动 ARM 冷启动专项。以上为隔离客体验证；实机灰度的机器、客户端与观察窗口见[单台业务验收](#stable-032-x86-canary)。

<a id="stable-032-x86-canary"></a>
## 0.3.2 候选在单台 Debian 13/x86_64 VPS 的迁移（2026-12-10）

本次授权覆盖选定的 AWS 测试主机迁移和两次重启。主机采用 `debian13-adaptive`，由 `0.3.1` 升级至冻结的 `0.3.2`。目标的 27 项制品见[冻结摘要](releases/v0.3.2.md)。本次输入为 1000 Mbps、RTT 200 ms、自动缓冲、禁用项目 swap、严格检查 `x-ui.service`，未执行外部 sysctl 接管。

| 阶段（新加坡时间） | 实际结果 |
|---|---|
| 11:29 恢复准备 | 原版严格 verify 通过。线上 SQLite 备份通过完整性检查；归档含 3X-UI 数据库、生成配置、服务定义、旧版安装器、调优运行文件、state、队列原件和受管文件等 38 个文件，均已回读并比对 SHA-256。恢复包保存在宿主 root 私有目录，同盘归档未做整机灾备演练。 |
| 11:29–11:30 旧版退出和第一次重启 | 核对 PREPARED 的来源、目标、profile 摘要和配置意图。固定旧版退出后，17 项运行值恢复、5 个旧受管路径退出。第一次重启后核对新 boot ID、SSH、x-ui 和 17 项原值，再运行目标预检与 apply。 |
| 11:30–11:31 第二次重启和技术验收 | 新版达到 VERIFIED 后第二次重启，两个重启前后的三个 boot ID 互异。固定迁移器严格 verify 通过，checkpoint 到达 COMPLETE，活动登记已释放。全局入口切到 `controller=0.3.2 release=v0.3.2`，25 项安装文件摘要匹配，切换前后 state 摘要相同。全局目录中的 profile 严格 verify 退出 0，SSH、x-ui、fq 服务正常，Xray 存在监听。 |
| 重启后业务回执 | 用户在指定节点确认连接、少量传输、断开重连和面板访问四项均正常。 |
| 11:32:04–12:02:04 系统观察 | 相隔 5 分钟的 7 次采样全部通过。启动标识、状态文件、17 项内核参数、队列、5 个受管文件及 3X-UI 主进程身份均稳定。SSH、3X-UI 和 fq 服务无异常重启，Xray 进程存在，无内核 OOM 记录。12:02:31 再次严格 verify，退出 0、零警告；升级前恢复包摘要复核通过。用户确认这半小时正常使用，未发现异常。 |

<a id="stable-032-exclusive-waits"></a>
## ARM 冷启动独占等待取证（2026-12-09）

[诊断 48256290751](https://github.com/alieismy/vps-tuning/actions/runs/48256290751) 使用 `5fc4c88`、原资源及 1500/600 秒期限。首次观察到同一 PID/starttime 后按 5、30、40、50、60、70 秒分配六个 guest 快照。首个有效主线程栈的一次读取前后写入一对串口标记。GDB 在同一次暂停中记录串口文件长度、每条 vCPU 最多 64 帧的调用者、等待标志和 QEMU 全局 TB 计数。命中维护帧时读取可用局部变量和单页 TB 链表，最多 256 项并记录是否截断。guest 最长观测 240 秒，host 最多三次 attach，每次仍受原 8 秒预算限制。

| 样本 | 首次启动结果 | root sysusers / udev-trigger 耗时 | 对齐的主线程栈与 host 状态 |
|---|---|---|---|
| 12 | 生命周期通过 | 0.97 / 6.40 秒 | 首次观察后未达到 5 秒，无 attach。 |
| 13 | 生命周期通过 | 3.44 / 14.48 秒 | PID 582，82.24–82.80 秒；暂停时文件长 55317 字节，即结束标记首字节偏移。 |
| 14 | 生命周期通过 | 3.74 / 19.62 秒 | PID 581，152.71–153.88 秒；暂停时文件长 55521 字节，即结束标记首字节偏移。 |

13、14 两次主线程栈都读到 `exit_to_user_mode_loop → el0_svc → el0t_64_sync`。GDB 暂停观测落在开始标记已写出、结束标记尚未写出的串口区间内。该区间包含执行读取命令的开销，无法精确到内核拷贝栈的指令。两次样本均正常 detach，vCPU 回溯到线程入口，`pending_cpus=0`、两核 `running=1` / `has_waiter=0`，没有命中 `start_exclusive`。TB 物理失效计数分别为 300804 与 468735，每个值来自不同 QEMU 进程，不能相减或用作某次等待的工作量。

三份完整原件 `16262330279`、`16261832863`、`16262469267` 已核对 GitHub 大小、SHA-256 和全部 ZIP CRC，均有 `COMPLETED`；完整日志 SHA-256 为 `cc413d7b67d83b55c7298be3c7112a0a986166d312a41936c25c83fd9247ddf5`。本地原件、串口、GDB 和逐项收据见 `.tmp/local/stable032-candidate-20261209/run-48256290751-attempt-1/`。工程 push `48256290637` 和 PR `48256297513` 各通过 181 项 root 测试、0 跳过，原生 HTB 与 ShellCheck 成功。

通过保留磁盘只读补映射了先前样本 8 的 saved PC。启动分区 `System.map-7.0.0-43-generic` 与该 boot 部分 kallsyms 的 9423 个共有全局代码符号均匹配同一加载偏移，三个 vCPU1 样本的 `0xffffda74e154cfc8` 均对应 `clear_page+0x0`，与样本 10 的独立映射一致。磁盘内核中该符号起始为 BTI，函数含 MOPS、DC ZVA 及普通存储路径，保存 PC 不足以确定实际执行了哪条指令。可复算映射和内核镜像摘要保存在 `.tmp/local/arm-exclusive-20261209/`。

第二批针对等待本身触发采样。[诊断 48261531545](https://github.com/alieismy/vps-tuning/actions/runs/48261531545) 在 `b950abe` 的诊断 wrapper 中开启 QEMU 线程命名，按 `CPU 0/TCG`、`CPU 1/TCG` 读取目标单元期间的线程状态、wchan、starttime 和调度运行计数。每约 0.2 秒观察一次，一条 vCPU 被观测在 futex 等待、同伴的运行计数逐次增长达 1 秒时，可提前触发原有的一次独立 attach。采样间隔超过 0.6 秒时重新计时。45 秒单元触发和每个虚拟机的三次总额仍适用。

| 样本 | root sysusers / udev-trigger 耗时 | 线程观测 | guest 标记触发的实际暂停 |
|---|---|---|---|
| 15 | 2.98 / 14.24 秒 | 69 次识别到两条 vCPU | `udev-trigger` 主线程栈于 58.93–59.77 秒读到中断返回链。GDB 时两核在翻译生成和 TB 查找路径，累计 TB 失效 95165。 |
| 16 | 3.27 / 17.64 秒 | 87 次识别到两条 vCPU | `udev-trigger` 主线程栈于 90.85–91.82 秒读到系统调用返回链。GDB 时两核在地址翻译和寄存器访问检查路径，累计 TB 失效 227928。 |

两组线程监测均为 0 读取错误、最长连续匹配窗口 0 秒。两次 GDB 各读到完整 vCPU 调用栈，串口文件长度分别停在结束标记首字节偏移 54973、55673。`pending_cpus=0`、两核 `running=1` / `has_waiter=0`。两次均完成原生命周期。原件 `16265400596` / `16264007886` 的 GitHub 大小、SHA-256 与全部 CRC 已核验，完整日志 SHA-256 为 `06e29ec38271dccddadc236e3f8f04012aabef40dba3d09d1fea7cd8d7694b22`。两项工程 push `48261531537`、PR `48261540195` 各 181 项 root 测试、0 跳过，原生 HTB 和 ShellCheck 成功。

本轮五次冷启动均未重现就绪失败，四份真实的 guest/host 配对读数均来自成功启动。同一次读取已能用串口字节顺序对齐，等待标志及全局计数可读。实际失败时谁调用 `start_exclusive`、哪条 vCPU 阻碍它继续、涉及多少页或 TB、是否导致设备到期，仍缺运行证据。历史失败磁盘保留 guest 日志，未留当时的 QEMU 进程内存，不能离线恢复这些字段。原门禁维持，未选定运行补丁。

<a id="stable-032-coldboot-windows"></a>
## 0.3.2 ARM 实际迟滞窗口采样（2026-12-09，本轮收尾、根因未闭合）

用户再次授权继续采样后，仅将临时 workflow 改为三个独立 cold boot（5/6/7），观察器、原运行器和资源均保持。准确提交 `2bd57b63a7602752d2db32a9599a9cfaf6455d25` 的[诊断 48232554866](https://github.com/alieismy/vps-tuning/actions/runs/48232554866) attempt 1 三项均成功；这是插桩诊断，不计作新的正式平台矩阵。

| 样本 | Artifact | 完整 ZIP 字节 | SHA-256 | 实际 host attach / guest snapshot |
|---|---:|---:|---|---|
| 5 | 16250709176 | 1483305 | `73bf72b91b2a9b5e0777a1d7b99670b4bf8f5a927378dd9b05dd9864a0261089` | 2 / 0 |
| 6 | 16252457987 | 1488691 | `ed6a4acadbc44ad841d89109924de20e308c37d5db669a35ef2d17a929917f7d` | 3 / 0 |
| 7 | 16251917466 | 1493331 | `7c36df87d5e1addf04c3ee62d6d5a78bdea98a2eb1e27c89a63358a3ee847e90` | 3 / 0 |

三份原件均核对 GitHub 大小/摘要、全部 ZIP CRC 与 `COMPLETED`，没有失败磁盘。完整日志 SHA-256 为 `c79f9c98490b4c7213ae40b9efbafd315f3082472b2ba3bd753545080d6d2f27`，CRC 通过。原件、`diagnostic-run-integrity-audit.json`、`host-stack-audit-5-6-7.json` 和 `journal-host-window-correlation.json` 保存在 `.tmp/local/stable032-candidate-20261209/run-48232554866-attempt-1/`。

8 次 GDB 全部返回 0、PC 读取成功且明确 detach；后快照 `TracerPid=0`、无遗留停止态。三组 GDB 调用 wall 合计分别为 0.679710/0.999893/0.995347 秒，此值包含启动和读取等开销，不等同精确纯暂停时间。实际 vCPU 栈位于 TCG 翻译/优化、TB 查找/已翻译代码和软件 MMU 页表/TLB 路径，未采到 vCPU futex/mutex 睡眠。少秒窗口中两条 vCPU 持续获得运行时间，runqueue 等待仅约 5.5–12.1ms，cgroup quota 为 max、throttle 计数 0、swap 未使用且 memory PSI 无增长。这只约束采样窗口，不能扩大为整个冷启动无资源压力；正常执行路径出现于栈中也不能证明它是历史失败热点，单个 seqlock 帧不证明争用。

按 journal realtime/monotonic 关系投影，8 次宿主采样均落在 udev-trigger 单元未完成窗口，样本 7 首次还与 modprobe/sysusers 未完成窗口重叠。这是跨时钟对齐，不是直接的 guest 栈证据，也不能把任一 vCPU 的 saved `env.pc` 归给特定进程。udev-trigger 的 Starting→Finished 记录间隔分别约 13.966/16.283/19.531 秒；guest 首次看到目标已晚到，随后再等待 10 秒并以 2 秒间隔轮询，仍全部错过有效内核栈窗口。样本 7 的一次 cmdline 读取竞争不证明栈权限失败，实际没有执行 stack 读取。

据这一明确采样缺口，提交 `59a493faeffeb3c4870e661b055e1a82828df783` 仅把 guest 诊断触发等待从首次观察后 10 秒提前到 5 秒，并追加两个独立 cold boot（8/9）；原 1500/600 秒平台期限、生命周期断言、240 秒观察上限及 6/3 样本预算均未改变。更新后的 4.99/5.00 秒边界、PID 复用等 fixture、Bash 语法和 ShellCheck 通过。两项工程 push `48236259193` / PR `48236265205` 均成功，各 181 项 Linux root 专项、0 跳过，原生 HTB/ShellCheck 成功，完整日志 CRC 已验；其 SHA-256 分别为 `f1532b91d9a7e030e9e67297c6c39ceb0263f1666597b995a2a2bf5e32ecaf87`、`8670e7fd19b04ec0b530ae23924b9a336cde3c949754794b85a44cf0433035ee`。前一提交的两工程同样各 181/0 跳过通过，收据绑定各自准确 HEAD。

修正触发后的[诊断 48236259174](https://github.com/alieismy/vps-tuning/actions/runs/48236259174) 两项均成功，两个完整 artifact 均已核对 GitHub 大小、SHA-256 和全部 ZIP CRC：样本 8 的 `16254276055` 为 1683120 字节、摘要 `db3073873046ce63a26c35825a6ed672c36f672909932ed813a52e7f18870cb6`；样本 9 的 `16252928748` 为 3063482 字节、摘要 `331c86d888b3ec61d8a21e2bde8904a60348e6ff2af634a63fd173d58a186956`。两份均有 COMPLETED、无失败磁盘；完整日志摘要为 `e0cf2c15d5bfb5e91d495d3f4d454e89f129424a16cbbfe701aad673198fe2b5`，CRC 通过。证据与收据位于对应 run 目录。

样本 8 首次取得有效 `udev-trigger` 内核栈：PID 582、start_ticks 12523，PROCESS 区间 uptime 144.51–146.54 秒；stat 为 R、wchan=0、syscall=running，stack 为 `exit_to_user_mode_loop → el0_interrupt → el0t_64_irq` 返回路径，各读取均 rc=0且身份复核一致。这是顺序读取中的运行态/中断返回观察，不证明其全生命周期没有内核等待。第二轮 tmpfiles 在读取 stack/syscall 前退出，ENOENT 不计作有效栈。样本 9 的 PID 580 在 170.31–172.11 秒读取：进程 stack rc=0但为空，稍后同一线程 stack 非空、位于 `exit_to_user_mode_loop → el0_svc → el0t_64_sync`；不能把空栈等同用户态。两组 kallsyms 都因 2 秒原读取预算返回 124，仅有部分映射，不能报成完整符号表。两组 root sysusers 仅约 3.000/2.752 秒完成，未复现历史约 71 秒迟滞，也没有有效 sysusers 内核栈。

样本 8 的前两次 QEMU 栈呈现新的同步等待线索：vCPU0 为 `qemu_cond_wait_impl → start_exclusive`，同时 vCPU1 在 `notdirty_write` 引起的 TB 移除/失效路径；第三次 vCPU0 已回到已翻译代码执行。4.388 秒前后窗口中两条线程分别运行约 1.108/3.681 秒，runqueue 等待约 4.826/3.415ms；不把差额全算作锁等待。三次调用合计 wall 0.951330 秒、均 rc=0/detach、后快照无遗留停止态；未见该短窗口 quota/throttle/memory PSI 异常。准确源包中 `notdirty_write` 处理 guest RAM 代码页失效，不是磁盘写等待；源码解释和离散样本仍不足以证明异常热点、永久锁死或历史启动失败因果。

进一步按准确源包核对，确认 `tb_record` 和 `tb_remove` 都将第二页索引误写成第一页地址。此缺陷与官方 [3b279f73 修复](https://github.com/qemu/qemu/commit/3b279f73fa37bec8d3ba04a15f5153d6491cffaf) 的两行差异完全对应，当前固定 Ubuntu 源包的相关补丁未修正这两处。但第二页登记和移除都被跳过，不能据移除一处推断“第二页链表持续积累”；现有 GDB 也没有跨页 TB 地址、目标写入页或列表长度。另有关键反证：准确 `target/arm/tcg/translate-a64.c:14032–14039` 在翻译开始时，将 max_insns 限制为当前页剩余的 4 字节指令数，Ubuntu 补丁未改变该边界。因此不能假定跨页 TB 缺陷适用于本场景的 AArch64 翻译路径；它不再作为本轮优先根因候选，也不应用该补丁。源码与官方记录保存在 `.tmp/local/arm-coldboot-window-20261209/qemu-source/`。

实际同窗尚有明确缺口：样本 8 三次独立 attach 先用尽预算，guest marker 被 ATTACH_LIMIT 跳过，距最后 attach 结束约 3.579 秒；样本 9 虽有 guest marker 触发的 attach，但发生在全局字段读取阶段，早于目标 PROCESS 起点。提交 `b96f454b77561adad9cb501a936ac10356c90362` 因此仅将独立触发限制为 1 次、在全局 3 次中预留 2 次 guest 样本，将 marker 移至首个有效目标 stack 读取前，并记录逐文件开始/结束 uptime；PID 身份复核、attach 异常停止和原门禁均保留。11 项 host fixture（含真实失败串口回放及迟到 guest 预算保留）、guest fixture、Bash 语法和 ShellCheck 已通过。该准确提交的工程 push `48240213762` / PR `48240221277` 各 181 项 root 专项、0 跳过通过，原生 HTB/ShellCheck 成功，完整日志 CRC 通过，摘要分别为 `7f87a1db710c476edd9d95bc57edb865c81edd123be402dc59a75131081c467d` / `aac09c3a1758fd6dbeb8027bc553151d85cf84c1e0b92f0c92ddc8a05b2768a3`。27 项运行发行文件已再次与准确候选 bundle 逐字节核对相同，原 runner/builder 与 `6c5f244` 相同。新两个独立 cold boot 的[诊断 48240213783](https://github.com/alieismy/vps-tuning/actions/runs/48240213783) attempt 1 均成功，完整原件再次由主代理独立核对大小、SHA-256、全部 ZIP CRC、COMPLETED 和无失败磁盘：

| 样本 | Artifact | ZIP 字节 | SHA-256 |
|---|---:|---:|---|
| 10 | 16255551463 | 3290393 | `0ef0789b36d847bee81acea8a7afbf8042473b9183bee5b467f904eab16a5654` |
| 11 | 16254254334 | 3286917 | `b75a6ab47224eab20348ba2b8fff943f615d9759ba863873f798970b3d55469a` |

完整日志摘要 `ef4c87ae9fa6417e3e6d803183c9d8aae9be987a388664189b4ff66452d694c5`、CRC 通过；原件、解析日志和收据位于对应 run 目录。两组各取得 1 次独立及 2 次 guest-marker attach，所有 attach 返回 0；预算预留机制实际生效。两组均有 3 次 guest snapshot，只有前两次产生 marker，第三次目标消失不误报成成功栈采样。读取错误均保留原始记录，不改变平台结果。

样本 10 首次 `/proc/581/stack` 读取区间为 uptime 69.94–70.88 秒，rc=0但仅有 `[<0>] 0x0`；后续线程栈 71.22–71.47 秒有 IRQ 返回路径。样本 11 对应区间为 61.19–61.99 秒，rc=0但只有未解析地址；后续线程栈 62.28–62.64 秒出现 `__arm64_sys_close` 与原始地址。两组 syscall 为 running；第二轮目标在 stack/syscall 读取前退出，ENOENT 不计作有效栈。成功读取、可解释完整栈、与 host 精确同窗是不同证据等级，不能互相替代。

同窗审计将 journal entry realtime/monotonic 投影和串口 marker 邻近锚点分别保留。两个首次进程 stack 读取区间在这两种点估计下均与 attach 有条件交叠，但 host UTC 与 guest 时钟未独立校准，串口传递延迟也未知；marker 处约 209/120ms 的偏差不能由附近 journal 时钟跳变解释，不能宣称毫秒精确同窗。两组有意义的线程符号栈读取均晚于对应 attach，第二组读取又遇到目标退出，所以本轮仍未取得“失败迟滞窗口内、可解释完整内核等待链与 QEMU 的精确同窗”证据。逐文件起止、两种时钟估计与局限均保留在 `host-guest-stack-audit-10.json` / `host-guest-stack-audit-11.json`。

样本 10 的独立 host 样本再次捕获 start_exclusive 等待与另一 vCPU 的 page_collection_lock/notdirty_write 同现；完整 runtime kallsyms 将保存 PC 分别映射至 `tlb_flush_mmu_tlbonly+0x180` / `clear_page+0x0`，与清页、代码页译码失效和同步工作相容，但不是实时 guest 指令或 PID 归属证明。后续 guest-marker 样本已回到 TB 查找。样本 11 为 TB 查找和已翻译代码执行，未采到该等待。最新两组 sysusers 约 4.684/3.199 秒、udev-trigger 约 20.178/16.528 秒，仍未重现历史数十秒 sysusers 迟滞。样本 10 宿主整体 CPU PSI some 在约 10 秒窗口增长约 2.378 秒，不能笼统说宿主无压力；QEMU 两条 vCPU 的 runqueue 等待仅增加约 12.9/17.6ms，尚不支持它们遭遇数秒调度等待。两组 GDB 合计 wall 各约 0.997/0.996 秒，均正常 detach、无遗留停止态；诊断扰动继续保留。

本轮七个独立启动均按原生命周期完成，取得 20 次实际 host attach 和目标进程/线程读取；这不覆盖或撤销历史失败，也不是未插桩正式验收。可复核的最小进展是：补齐真实取证、修复预算与标记位置缺口、缩小模拟器同步路径候选并记录反证。下一证据缺口是实际失败窗口的完整等待链、start_exclusive 调用者/等待关系及对应 TB 工作量；未做推测性产品或 QEMU 运行修复，未放宽任何原超时/断言，未修改 VPS 宿主、合并或发布。公开 RC tag/Release/27 项资产及默认分支已再次与本轮开始快照核对不变，v0.3.1 仍为 Latest。

<a id="stable-032-coldboot-stacks"></a>
## 0.3.2 ARM 冷启动定点栈取证（2026-12-09）

本轮诊断提交 `b2ba3f09c567e3e7330cb64fedd8eb83408befff` 仅增加临时 workflow、wrapper、guest observer 和 host observer 四份文件。27 项运行发行文件、原平台运行器、QEMU builder/SETM patch 和生命周期 guest 脚本与 `9a1d228` 基线逐 Git blob 相同；保持 TCG、2 vCPU/1536 MiB、1500 秒首次就绪、600 秒重启/阶段期限及原断言，不操作 VPS 宿主。

[有界诊断 48224694671](https://github.com/alieismy/vps-tuning/actions/runs/48224694671) 首次执行三个独立冷启动，不设置自动重试。仅在工作 overlay 注入首次启动观察器和 `initcall_debug`，记录文件权限/摘要与 base 前后摘要。modprobe、tmpfiles 或 udevadm trigger 存活达到 10 秒时，最多采六轮 `/proc` 状态、内核栈、syscall 和线程栈；串口标记触发同窗最多三次 QEMU GDB 只读采样。guest 观察上限为 uptime 240 秒，宿主观察 600 秒，单次 GDB 由 8 秒 timeout 及独立外层预算限制。诊断出错单独记录，原生命周期失败继续失败。GDB attach 会暂停 QEMU；观察器 CPU、采样延迟与暂停时间均作为扰动证据，不能将插桩结果直接当作正式平台验收。

首轮终态为两项成功、一项失败，未重试。前两个作业通过原生命周期，但目标早期服务均在 10 秒内完成，`triggered=0 samples=0`、宿主 attach 次数 0，不能据成功次数宣称根因排除。第三个作业仍按原 1500 秒首次就绪门禁失败，SSH 归档返回 255；artifact `16249356291` 为 935665153 字节，已核对全部小成员及 overlay 的 ZIP CRC，并复用摘要/大小/CRC 相同的独立 base 副本只读取证，随后复用旧已验 ZIP 中相同 base 的原始压缩 payload，结合新 ZIP 其余字节，准确重建全部 935665153 字节；完整 SHA-256 与 GitHub 的 `6fb536f4a9aa6656b01cb1d6d463849ce24d2bb1842902b1939b3211352083bc` 相同，71 个成员 CRC 全部通过，主代理独立复核通过。收据明确记录压缩范围与来源，未把部分下载当完整原件；离线解析后的 base/overlay 摘要仍与提取时相同。读取到 8388608 字节 journal，SHA-256 `353354e24e1db622e0354e3fc9965f6641288d28e3fca13a56a868814b1c9251`，解析 4167 条与 header 相同，解析警告为空。

按 source monotonic 校正后，此次 pstore 为 `54.172→60.119s`、initcall 39.315 毫秒，dev-early 为 `59.439→67.410s`；长延迟移至 udev-trigger `58.388→144.703s` 与 sysusers `85.843→157.305s`，udevd 在 `157.405s` 才启动，晚于约 `156s` 的设备等待到期。这证明历史 pstore 长耗时不能单独解释全部同型失败，但没有失败窗口执行栈，仍不能确定内部热点或因果机制。

本次同时揭示诊断盲点：guest observer 的 PID starttime 为 `60.67s`，到 `151.61s` 才完成初始化并开始扫描；此时旧目标均已结束，sysusers 尚未纳入。扫描前已等待子进程累计 30.88 秒 guest CPU，但没有它们的执行栈，不能把延迟全部归给某个外部命令。host 观察 600 秒正常结束，markers/attach 均为 0；整单元最终报告 46.293 秒 guest CPU。因此已失败样本不能归因于 GDB 暂停，也不能声称采样链路实际通过。

根据该明确覆盖缺口，仅修正临时诊断：用 Bash EUID、移除同步 getconf 和启动前 subshell；按同一 PID+starttime 的首次观察后持续 10 秒触发，明确不等同真实进程年龄；补采 sysusers。宿主另按首启 root 阶段串口单元 Starting 后 10 host 秒未完成触发独立样本，保留全局最多三次 attach、单次原预算；明确标记 `serial-unit-age`，不冒充与 guest 栈同时采集。固定失败串口回放及 host 十项检查、更新后的 guest fixture/语法/ShellCheck 通过。追加实验限定一个 cold boot（编号 4），只检验修正后的取证路径，原平台门禁和运行制品保持。

前两份完整原件分别为 artifact `16246689083`（1420722 字节，SHA-256 `0713b82750a904840f0c12e23b5dbca0563a4a3cfe7e6740d1a579787cfbbed1`）和 `16246614204`（1421060 字节，SHA-256 `b222b55a1b380e5cfdd88ff7a830f9ef9daa267b3da7a0aeb41a8b91afb39217`），均与 GitHub 摘要一致、整包 ZIP CRC 通过，顶层 `COMPLETED` 存在；注入错误为空、base 前后相同。两次 guest 观察窗口分别为 212.53/211.96 秒，自身与已等待子进程 CPU 合计 11.39/11.78 秒；systemd 整个观察单元报告 11.940/12.165 秒 CPU。这些是 guest 归属计时，不能转换成宿主物理 CPU 利用率。各有一次进程退出导致的 `/proc/PID/comm` 枚举竞争，未触发栈读取，不能据此声称真实栈读取路径已经通过。原件、状态与开销分析保存在 `.tmp/local/stable032-candidate-20261209/run-48224694671-attempt-1/`。

诊断提交的工程 [push 48224694613](https://github.com/alieismy/vps-tuning/actions/runs/48224694613) / [PR 48224700819](https://github.com/alieismy/vps-tuning/actions/runs/48224700819) 均成功，各 181 项 Linux root 专项、0 跳过（22/24/25/69/41），HTB 和 ShellCheck 通过。完整日志 ZIP CRC 通过，SHA-256 分别为 `242e555907b46c1d893befc18379eaa33b1087a85540fd423c5e74bf36648fee`、`149016025c790a3e56d33aece7152d3ceebfdaf0c7998c3a1a40fbc600f7c091`。本地 guest self-test、Bash 语法、ShellCheck 与 host observer 九项模拟检查通过；真实触发采样是否成功须由诊断原件另行确认。

修正提交 `09cb232a23b199171318be4f84fa153ef28109f7` 的 [push 48229303288](https://github.com/alieismy/vps-tuning/actions/runs/48229303288) / [PR 48229311516](https://github.com/alieismy/vps-tuning/actions/runs/48229311516) attempt 1 均成功，各 181 项 Linux root 专项、0 跳过、HTB 与 ShellCheck 通过；完整日志 SHA-256 分别为 `11f32ebb2a45457427853721e4ad52851596164155714a321360b0b000a31127`、`d8c1e378cd156df8bdeebd9c4ec12eef402031a2625144974363ab74fdbf0ace`，ZIP CRC 均通过。

修正后的[单场景诊断 48229303245](https://github.com/alieismy/vps-tuning/actions/runs/48229303245) 首次执行成功。完整 artifact `16250425857` 为 1425219 字节，SHA-256 `7f3d385f3cc35b2d3f0e3cd7ee24657db01e686d17073605854939b6dcc339ca` 与 GitHub 相同、整包 CRC 通过；两次真实重启、三个不同 boot ID，三份普通 guest tar/额外 journal 及 observer tar 返回码均为 0，所有 tar 普通成员完整读取。完整工作流日志 SHA-256 `c299760b625e7004f5207f60a5cf1122c659fb5b740cdc96520d7147962079d2`，CRC 通过。注入错误为空、base 前后摘要相同，串口未出现所检查的 device timeout、dependency failure 或 emergency 标记。

本次 observer 的进程 starttime 为 `25.34s`，`26.02s` 已记录自身状态并进入观测，初始化前置已无已等待子进程 CPU；`26.57/26.66s` 实际观察到 udev-trigger/tmpfiles。目标分别于约 `30.416/27.944s` 完成，sysusers 为 `27.966→27.978s`，都未满足 10 秒观测条件。最终 `triggered=0 samples=0 read_errors=0`，host attach 也为 0；单元报告 12.692 秒 guest CPU / 215.645 秒 wall。此成功样本确认新观察器提前进入扫描，但没有验证迟滞窗口中的真实 stack/syscall 读取或 GDB attach；宿主独立触发目前只有固定失败串口回放与模拟验证。原件和 `revised-lifecycle-audit.json` 保存在 `.tmp/local/stable032-candidate-20261209/run-48229303245-attempt-1/`。

本轮结论：新增失败再次证明 root 早期单元迟滞可使 udevd 晚于设备期限启动，且 pstore 长初始化不是所有同型失败的必要条件；实际迟滞窗口的内核栈与同窗 QEMU 样本仍未取得，不能确认内部根因或给出有因果证据的运行修复。仅修正诊断入口，不改变产品运行制品，不将四次插桩执行计作新的正式平台矩阵。已执行完约定的首轮三次与修正后一次诊断，不再盲目重复。四份临时诊断文件保留在候选分支供接续取证，未纳入 27 项发行资产；后续须实际捕获迟滞窗口，再决定最小修复及无插桩原门禁复验。本轮只读核验公开 RC 的 tag 对象、Release 正文/状态及 27 项资产 ID/大小/摘要未变，Latest 仍为 `v0.3.1`；未操作 VPS 宿主、合并默认分支或正式发布。

<a id="stable-032-coldboot-followup"></a>
## 0.3.2 收尾 CI 与 ARM 冷启动取证（2026-12-09）

### 收尾提交的两项工程 CI

文档收尾提交 `17e916e7b01536179cad789d9c63a73d2082198e` 的 [push 48216842798](https://github.com/alieismy/vps-tuning/actions/runs/48216842798) 和 [PR 48216850162](https://github.com/alieismy/vps-tuning/actions/runs/48216850162) attempt 1 均成功，各实际执行 181 项 Linux root 专项测试、0 跳过（22/24/25/69/41），原生 HTB 与 ShellCheck 成功。两份完整日志 ZIP 的 CRC 通过，SHA-256 分别为 `4b1d43518cc137f4a45d1283be13e9e697253fb93d9ea390cc90bce9d274e487`、`046eeec32c0df98699ee711f7193c28873c67871c1d3210063f31d703fed9654`。原件及 `engineering-audit.json` 分别保存在 `.tmp/local/stable032-candidate-20261209/run-48216842798-attempt-1/` 和 `run-48216850162-attempt-1/`。该提交全部非文档 blob 及 27 项发行文件与已验 `6c5f244` 相同，平台结果仍绑定原准确执行，不新增平台通过记录。

### 保留磁盘的离线启动链

本轮对首轮失败 artifact `16241082917` 的独立磁盘副本作只读解析，未启动 guest、未挂载或改写原件。读取 root 分区中的 8388608 字节 `system.journal`，SHA-256 `5c4ce8a1dbb46d69ad3c4ff8164eca491ec2bb69f694a6fba421221b0c99f64a`；解析 1051 条，与 journal header 的条数相同，解析器警告日志为空。base/overlay 解析后摘要仍分别为 `cf3b8472b84e7de37cdc2d2e9a9bf82b3edf0ab97113a1422eff048f26688e2f`、`e0d59f26fe5aef6c2b0da13ba1f6b1e4d9308781a6678a0f48626c7a6364f543`。原始 journal、完整 JSON、实际 unit 文件、可复算分析脚本与 `offline-analysis-audit.json` 保存在 `.tmp/local/arm-coldboot-rootcause-20261209/`。工具安装仅在本地隔离 Python 环境完成，不涉及 VPS。

日志中缓冲的 kernel transport 消息按 `source_monotonic_timestamp` 排序，其他消息使用 journal entry monotonic；不能将 journald 接收历史消息的时刻误作单元启动时刻。本次关键路径为：

| 事件 | guest 单调时钟，秒 | 已确认含义 |
|---|---:|---|
| `modprobe@efi_pstore` 开始 | 75.541 | 与后续早期服务并发，无已证实的 tmpfiles 显式依赖。 |
| `tmpfiles-setup-dev-early` 开始／完成 | 79.214 / 173.410 | 耗时约 94.195 秒；实际 unit 的 Before/After 关系阻止 sysusers 和 udevd 提前启动。 |
| BOOT/UEFI/ttyAMA0 等待到期 | 167.384–167.904 | root udevd 尚未启动，随后进入 emergency。 |
| pstore 首条 compression／Registered 日志 | 173.035 / 173.179 | 主要延迟在这两条打印之前。 |
| `modprobe@efi_pstore` 完成 | 173.321 | 单元报告 88.738 秒 CPU / 97.782 秒 wall；guest CPU 归属计时不等于宿主物理 CPU 忙碌时间。 |
| sysusers 开始／完成 | 173.511 / 176.895 | 位于 dev-early 之后。 |
| root udevd 开始／READY | 178.937 / 183.873 | 自身约 4.936 秒；本次不能归因为 udevd 自身启动约一分钟。 |

实际 unit 没有证明 `efi_pstore → tmpfiles` 的依赖关系。上游 [Linux v7.0 pstore 实现](https://github.com/torvalds/linux/blob/v7.0/fs/pstore/platform.c)在分配压缩 workspace 后打印 compression，再枚举持久记录并打印 Registered；这只提供与 Ubuntu 补丁内核有区别的实现参照，不证明失败热点就是 EFI 变量枚举。此前失败样本的长延迟也曾落在 sysusers/udevd 或 tmp.mount，两份新成功样本的缓冲日志不能用于推算毫秒级 pstore 耗时。因此已定位的是本次阻塞链，内部根因仍待区分初始化、模块加载前序或共享 TCG/调度延迟；不据相关性禁用 pstore、改变 CPU 或追加运行修复。

诊断提交 `74c0d40` 增加仅当前候选分支触发的[单场景实验 48218674813](https://github.com/alieismy/vps-tuning/actions/runs/48218674813)：复用原入口，仅在工作 overlay 的 GRUB 内核参数追加 `initcall_debug`，记录前后配置、摘要和权限，并额外保存 journal JSON。原镜像、QEMU 构建、CPU/内存、1500/600 秒期限、45 分钟作业上限和生命周期断言保持；实验只用于定位，不计入正常平台验收。正式运行文件与公开 tag/资产不变，未操作 VPS 宿主或发布正式版。

该诊断 attempt 1 已成功；artifact `16245264406` 为 1439385 字节，SHA-256 `cda91641a850e96f1a66b7f81dcbfcfd281c7bae79b5627001584ec3244f8b41`，整包摘要与 GitHub 一致、ZIP CRC 通过。原生命周期 `COMPLETED`，两次真实重启、三个不同 boot ID；三份 guest tar 和额外 journal 均返回 0，tar 全部普通成员完整读取。日志 ZIP SHA-256 `5e909d3e7776bbfe6b3021a22404b16a40b14542d530aa7034f6a4286672663a`，CRC 通过；原件及 `probe-audit.json` 在 `.tmp/local/stable032-candidate-20261209/run-48218674813-attempt-1/`。

三次启动的实际内核命令行均含 `initcall_debug`；`efivars_pstore_init` 分别报告 15879、67017、25614 微秒，均返回 0。首次 root dev-early 为 `63.473→65.617s`，udevd 为 `68.447→71.248s`；插桩前后 base 摘要一致，配置读回、权限和 NBD 断开记录通过。该次没有复现失败，短 initcall 只证明这三个成功样本的初始化正常，不能排除失败时初始化内部、模块加载前序或共享执行瓶颈。失败时没有保留这几个进程的内核栈，磁盘与已有 journal 不能追溯还原该段执行位置，因此内部根因仍未闭合，未做推测性运行修复，也不重复等价重跑。下一条有区分力的证据应是在同类迟滞出现时，定点取得 modprobe、tmpfiles、udevadm 的内核栈及同窗 QEMU 执行样本，而非再累计成功次数。

诊断提交自身的 push `48218674711` / PR `48218681335` 也各通过 181 项 Linux root 专项、0 跳过、HTB 与 ShellCheck；完整日志 CRC 已验，SHA-256 分别为 `066fd4d543ba85a222731c8167fa3dc8bf17080fb423aa3f65f037d34fe9965c`、`8ac6bc81bf648f67fb530d9b3ce48e41a438ecc7123048eb16f097bdf86ff02a`。实验完成后已从交付树移除两份临时入口；历史提交、原始成功和失败证据保留，候选 27 项发行文件仍与已验 bundle 逐字节一致。本轮只读对账亦确认公开 RC tag 对象、Release 正文及 27 项资产记录不变，`v0.3.1` 仍为 Latest。

<a id="stable-032-candidate"></a>
## 0.3.2 正式候选验证（2026-12-09）

本轮按用户授权准备准确正式候选，未发布正式版、未修改 VPS 宿主；[升级契约与灰度方案](stable032-migration-and-canary.md)区分 checkpoint 和固定来源退出后重新授权两条路径。RC 的完整成功继续只绑定 RC，不能作为新版本制品已验的替代。

新增 RC 目标预检反例先以返回 4 失败，再在受限兼容实现后通过；唯一 null 可只读通过，普通模式仍拒绝跨版本，缺失/对象/重复字段/未知原件仍拒绝。旧未知未来版本 fixture 从现已批准的 `0.3.2` 移至 `0.3.3`，保留拒绝断言。更新预检本地 17 项通过；迁移工具本地 24 项中 18 项通过、6 项 Linux root 场景在 Windows 跳过，固定旧消费者 3 项通过；平台入口、失败取证及新 guest 守卫已执行局部验证。原有超时和断言未放宽。

候选 SHA256SUMS 为 `1ed1b8597d75657fc38dac56c2447e266fbb8eaf7a618f1918cfc8ba67e0a6c8`，installer 为 `7c141fdcef543a763ad9ee525bafbacfbf12ac15b72055f77a1af73737fdc34c`；生成一致性、25 项运行文件摘要与安装器 pin 核对通过。完整离线 `vps-tuning-0.3.2-candidate.zip` 为 785467 字节，SHA-256 `f67c790a81b2af49f11e4a820ff8273e85e9fa61698816b17134311bd9916f50`；27 项文件均与准确提交 `6c5f244cfaea8d7452c4ff749576fcb56c708408` 的 Git blob 相同，ZIP CRC 通过。现有 25 场景保持，新增 3 场景覆盖 RC 无接管迁移、Ubuntu RC 退出新装和 RC 已接管退出后重新确认接管。

准确提交 `6c5f244` 的工程 [push 48210110737](https://github.com/alieismy/vps-tuning/actions/runs/48210110737) 与 [PR 48210120093](https://github.com/alieismy/vps-tuning/actions/runs/48210120093) 均成功，各有 181 项 Linux root 专项测试、0 跳过（五个模块为 22/24/25/69/41），原生 HTB 与 ShellCheck 成功。两份完整日志 ZIP CRC 通过，SHA-256 分别为 `eaca98e7130b46a872217a30cf42b866c9efad427bfe525594e5a0091e8b8dda`、`bf38f9af9c4e750de0482eb23210779de10bb50004b59ec610fd3c4c68afec3a`。Windows 本地及非 root 跳过与这些 Linux root 实际通过分别记录。

同一准确提交的[完整平台运行 48210110677](https://github.com/alieismy/vps-tuning/actions/runs/48210110677) attempt 1 为 28/28 成功、0 失败、0 取消：9 项普通生命周期、10 项 checkpoint 迁移、6 项 Ubuntu 固定来源退出新装、2 项接管生命周期、1 项 RC 接管退出后重新授权新装。`dispatch-contract`、`public-release`、`frozen-stable020-exit` 三个定向模式按原条件跳过，不计入 28 项通过。

28 份完整原件共 5133212 字节，均逐项核对准确 run/HEAD、大小、GitHub SHA-256、ZIP CRC 和顶层 `COMPLETED`；108 份重启前及最终 guest 归档全部 `returncode=0`，tar 非空且所有普通成员完整读取，无失败磁盘制品。完整工作流日志 ZIP CRC 通过，没有 `##[error]` 标记，SHA-256 `ffc39304cfd69a86cb8ac3d3f9c234741cf0e6aea73dfcc495b52a2887224ecf`。三条新增 RC 来源固定清单/安装器 pin 与公开 RC 相符；Debian RC null checkpoint 到 `COMPLETE`，网络意图与 17 项原值一致；两个退出后新装场景分别完成四次真实重启，RC 接管场景另确认新授权、原件不被 checkpoint 消费和源/目标完整回滚。既有 `0.3.1` 的 Debian 与 Ubuntu 原件也确认准确来源/目标版本及成功标记。

Ubuntu 26.04/ARM 普通场景原件 `16241096416`（228989 字节，SHA-256 `847855c6a9579828b70ad1ea301b15e88abb8633aa3682703e4950d6caf62fe8`）通过两次真实重启、三个连续 boot ID；旧来源场景原件 `16240408812`（278129 字节，SHA-256 `b111908737384cec64e0113154565148343fa376d78a00781336938c16798651`）通过四次真实重启、五个连续 boot ID。两者串口没有所检查的 device timeout、dependency failure 或 emergency 标记，保持 TCG、`max,pauth=off`、2 vCPU/1536 MiB，以及原 1500 秒初启、600 秒重启/阶段期限。完整原件与总审计收据在本地 `.tmp/local/stable032-candidate-20261209/run-48210110677-attempt-1/`；这些成功不覆盖下述首轮失败。

仅对指定 VPS 做只读盘点，形成当前 `0.3.1`/debian13-adaptive、1000 Mbps/RTT 200、auto 缓冲、无 swap、`x-ui.service`、两次重启的[灰度方案](stable032-migration-and-canary.md#5-真实业务灰度执行前的具体方案)。严格来源 verify、控制台与业务备份、客户端业务及 30 分钟观察仍未执行，须在宿主操作获准后按方案推进。本轮未修改 VPS 宿主、未发布正式版；公开 RC tag 对象/目标、Release 正文和 27 项资产 ID/大小/摘要均与原发布回执一致，Latest 仍为 `v0.3.1`。

首个候选 `6d6da9a` 的工程 push `48209273167`/PR `48209305313` 在 441 项 unittest（51 项非 root 跳过）及总控检查通过后，由旧状态静态 fixture 失败阻断。该 fixture 仅将当前状态版本改为旧 rc.2，却保留旧版本没有的接管扩展；修正后先验证混入扩展必须拒绝，再删除该字段验证真实合法旧状态可只读接受。错误输出中的 eBPF 元数据报错属于预期负例，独立复现已排除，不改解析器或拒绝断言。

同提交平台 `48209273263` 的新增 RC 无接管 checkpoint 和 Ubuntu RC 退出新装已通过；新增 RC 已接管退出新装在两次重启后的队列比较失败。保留 artifact `16240256470`（555989113 字节，GitHub SHA-256 `7abb6700ba5a4b15ec1be10bd706d6092ec94861e0667093771d6bf90cf480ec`）及失败磁盘；已取得并校验 CRC 的 guest 归档证明 17 项值相同、原件恢复成功，但 fixture 初始接口仍为 fq_codel，重启按持久默认变为 fq。修正仅在 fixture 准备时建立并严格确认默认 fq/0: 队列，再采集基线；未删除队列比较、未改生产恢复逻辑或期限。两项测试修正后的准确提交仍须完整门禁，首次失败不计为通过。

上述失败原件随后已完整下载并独立核验全部 555989113 字节的 SHA-256 和 ZIP CRC。`failed-guest/base.qcow2` 与 `disk.qcow2` 均保留，磁盘头确认后者以相对 `base.qcow2` 为 backing file；保存回执 `errors=[]`、`relative_backing_ready=true`。这只证明原件完整与离线磁盘链可携带，不冒充执行过 `qemu-img check` 或再次启动恢复。失败原件及诊断记录均保存在本地 `.tmp/local/stable032-candidate-20261209/run-48209273263-attempt-1/`，不占用真实 VPS。

首轮同一平台运行 attempt 1 最终为 26 成功、2 失败、0 取消及 3 定向模式跳过；除前述 fixture 失败，Ubuntu 26.04/ARM 普通场景另有一次真实启动失败（job `147981048103`），不能被后续通过覆盖：首次 `cloud-ready` 等待触发原 1500 秒门禁，项目 payload 尚未传入或执行，最终 SSH 归档返回 255。串口显示内核已识别 vda 分区并切根，但 BOOT/UEFI/ttyAMA0 device 等待超时，随后 local-fs 依赖失败、进入 emergency；晚于这些事件的 cloud-config schema 和 root-ro warning 在两份新成功样本中也存在，不构成差异根因。失败 artifact `16241082917` 为 935237665 字节，GitHub SHA-256 `f834574521bf6ac0a057cd0ba4d51855462297cbaccbe8d80fe3301a922a924b`，包含失败磁盘链及启动诊断；25 份小诊断已核验逐成员 ZIP CRC 和本地大小/摘要。

此 ARM 失败的完整 935237665 字节原件也已保存到本地，整包 SHA-256 与 GitHub 一致、所有 ZIP 成员 CRC 通过。两层 qcow2 头确认 base 无 backing、overlay 使用相对 `base.qcow2`，保全回执 `errors=[]`、`relative_backing_ready=true`；完整原件与 `failed-arm-artifact-receipt.json` 位于上述首轮证据目录。HTTP 取证下载的一次整体时限失败及只补取缺失尾段的过程独立记录，没有影响或延长 guest 门禁。两类首次失败的原始结论均保留。

该失败与此前记录的 ARM TCG 冷启动迟滞同型，唯一内部根因仍未闭合。失败与两个新成功样本的镜像摘要、CPU/内存、TCG、QEMU 固定源码/SETM 补丁及 configure 参数一致；三次构建的 ELF 摘要不同，不能声称二进制、工具链、临时 seed 或宿主调度条件完全一致。公开 RC、首轮及修正后提交的首次启动实现相同，首轮与修正后的 27 项运行制品和完整 runner 也相同；当前证据不支持把此失败归因于本轮调优代码或直接认定基础设施根因。新通过结果只证明对应准确执行通过原门禁，不证明历史启动问题已修复或不存在偶发失败。未因此修改启动参数、超时、资源或断言；失败原件保留供后续离线 journal 分析。本轮静态诊断未读取失败磁盘 journal，也未执行新的插桩或等价重跑。

<a id="release-032-postmerge-matrix"></a>
## 0.3.2-rc.1 合并后完整平台矩阵核验（2026-12-09）

默认分支合并提交 `6fcc2115018dddb9ebb61c5885f68f5eff2452ba` 的[平台运行 `48121367643`](https://github.com/alieismy/vps-tuning/actions/runs/48121367643)已完成，attempt 1 首轮 25/25 成功，0 失败、0 取消，所有已执行步骤成功。该提交同时是已公开 `v0.3.2-rc.1` tag 的准确目标；本轮直接核验这次运行，不借用发布前冻结点的通过结果。

| 场景组 | 成功数 |
|---|---:|
| guest 新装生命周期 | 9 |
| migration 固定来源迁移 | 9 |
| ubuntu-release-upgrade 固定旧版退出后新装 | 5 |
| sysctl-takeover 接管生命周期 | 2 |

`dispatch-contract`、`public-release`、`frozen-stable020-exit` 三个定向模式按本次 push 事件和原条件跳过，不计入 25 项通过场景。25 份完整 artifact 共 4529685 字节，逐项核对准确 run/HEAD、名称覆盖、大小、GitHub SHA-256、ZIP CRC 和顶层成功标记。共 94 份重启前/最终 guest 归档状态均为 `returncode=0`；对应 tar 非空且所有普通文件完整读取。完整工作流日志 ZIP 的 SHA-256 为 `0536ed93862d22a2fad291b188551d64a8ad3df68fc26d189f805ab284a25a9b`，全条目 CRC 通过，没有 `##[error]` 标记。没有失败步骤或 `failed-guest`/qcow2 失败制品，因此本轮没有需要定位的新失败；历史失败证据仍独立保留，不归入本轮成功统计。

| Ubuntu 26.04 ARM 场景 | 完整原件 | 重启和启动证据 |
|---|---|---|
| adaptive 普通生命周期 | `16197593250`，235776 字节；SHA-256 `f927c335159332a137f57ffeaed917ec1ac0358e2d3a1f3ef75b10467cb4903d` | 两次真实重启、三个唯一且连续的 boot ID；两份重启前及最终归档均返回 0。 |
| 固定 `0.3.0-rc.2` 退出后新装 | `16198193393`，289680 字节；SHA-256 `4d8c68768ff08c471a00253ad81db55248d22f90b9ab41dd1102fa9431bb2b2d` | 四次真实重启、五个唯一且连续的 boot ID；四份重启前及最终归档均返回 0。 |

两个 ARM 场景均按既定 TCG、`max,pauth=off`、2 vCPU/1536 MiB 执行；串口未出现设备等待超时、依赖失败或 emergency 标记。本轮未重跑场景、未修改运行代码、超时、资源或断言。完整原件、逐场景收据及 `postmerge-audit.json` 保存在本地 `.tmp/local/release-032-rc1-20261208/run-48121367643-attempt-1/`。

同时只读对账已公开发行物：annotated tag 对象及目标、Release `474106303` 正文，以及 27 项资产的 ID、大小和摘要均与原发布回执一致；仍为 Pre-release，Latest 仍为 `v0.3.1`。合并后完整平台门禁据此闭合，无新增延期事项；不扩展为生产业务、性能或所有宿主负载下的保证。

<a id="release-032-public-release"></a>
## 0.3.2-rc.1 公开预发布回执（2026-12-08）

[PR #59](https://github.com/alieismy/vps-tuning/pull/59) 已合并到默认分支 `master`，合并提交及 annotated tag `v0.3.2-rc.1` 的目标均为 `6fcc2115018dddb9ebb61c5885f68f5eff2452ba`。合并树与最终文档提交 `fa013bfea02802f5e3f595bb2c3af989e016922e` 完全相同；相对完整平台验收冻结 `2c3c03d` 仅三份证据文档变化，全部非文档源码、测试、工作流与运行资产逐 Git blob 相同。最终文档提交的工程 [push](https://github.com/alieismy/vps-tuning/actions/runs/48119818938) 和 [PR](https://github.com/alieismy/vps-tuning/actions/runs/48119838211) 均成功，各 178 项 Linux root 专项测试零跳过。

[GitHub Release](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.2-rc.1) ID `474106303` 已公开为 Pre-release，`draft=false`；发布明确使用 `make_latest=false`。27 项资产先按 GitHub digest 核验草稿，再逐项匿名下载并核对大小、SHA-256 和准确 tag 原始字节，全部通过。`/releases/latest` 仍返回 `v0.3.1`。清单 SHA-256 为 `37d22fde8aba8169bd5d4b1c69a3224730f2d47349ac7f6c54397c05e1b29f67`，安装器为 `b4f268c5cec89147b1cecf554c30e631447103cbae44d35d690d0271fd843c73`；历史 tag、Release 和资产未改动。

[固定公开路径隔离回验](https://github.com/alieismy/vps-tuning/actions/runs/48121586316)首次成功，准确 checkout 为上述 tag；使用既有 Debian 13 amd64 legacy、固定 `0.3.0` 来源入口。公开 installer 和 manifest 与 tag 字节一致，guest 中 25 条文件摘要全通过；新旧 controller 的显式只读 update 前后 state/wrapper、current、qdisc 和 17 项 sysctl 四组快照逐字节一致。迁移 checkpoint 为 COMPLETE，目标状态为 VERIFIED、版本 `0.3.2-rc.1`；三次真实 guest 重启及目标回滚通过。三个重启前归档和最终归档返回码均为 0，完整 artifact `16196290816` 为 183252 字节，SHA-256 `d062d96b0609b7b3bbdf8be0cb02dfeccb9da5ece8b930579d9e8f7474f3fde2`，大小、摘要、ZIP CRC 和成功标记均核验通过。

准确 tag 的[工程检查](https://github.com/alieismy/vps-tuning/actions/runs/48121423869)已成功，原始日志独立确认 178 项 Linux root 专项测试零跳过，模块 22/21/25/69/41 全部通过，原生 HTB 与 ShellCheck 成功。日志 ZIP 的 SHA-256 为 `61f79f44ad42609e4bc1f18ed27c4fd7f8acb818df1e17ce9edc814cee6961cf`，全条目 CRC 通过。合并提交的[master 工程](https://github.com/alieismy/vps-tuning/actions/runs/48121367629)也成功；自动触发的[master 平台重复运行](https://github.com/alieismy/vps-tuning/actions/runs/48121367643)在本回执写入时尚未结束，不计作通过，不替代同字节冻结点已审计的 25/25 结果。公开发行不等于生产业务或性能验收。

<a id="release-032-final-candidate"></a>
## 0.3.2-rc.1 最终候选门禁闭合（2026-12-08）

代码冻结提交 `2c3c03defbadf07f051961e6bc9ec2122a8dc096` 的[工程 push](https://github.com/alieismy/vps-tuning/actions/runs/48106867296)和[工程 PR](https://github.com/alieismy/vps-tuning/actions/runs/48106890709)均成功，各自原始日志确认 178 项 Linux root 专项测试、零跳过（22/21/25/69/41）。固定 ShellCheck、生成一致性、安装器及原生 HTB 门禁同时通过。

[最终平台矩阵](https://github.com/alieismy/vps-tuning/actions/runs/48106867092)首轮 25/25 成功，另 3 个定向模式作业按原条件跳过，无失败或取消。25 份完整 artifact 的大小、SHA-256、ZIP CRC、顶层成功标记、最终归档返回 0 及可读取 guest tar 均已核验。最后一个 Debian 13 amd64 作业主要耗时在依赖安装（约 31 分钟），其 guest 生命周期约 81 秒通过；未延长任何门禁。

| Ubuntu 26.04 ARM 场景 | 完整原件 | 独立语义核验 |
|---|---|---|
| adaptive 普通生命周期 | `16192203102`，234939 字节，SHA-256 `aa7634788fe9cce6041c81be245ada96fcbb646f173ed5bc316286a7c5175cc5` | 安装、apply、幂等、重配置、verify 和 rollback 全通过；两次真实重启、三个连续 boot ID；重启前及最终归档均返回 0，串口未见设备超时或 emergency。 |
| 固定 `0.3.0-rc.2` 恢复退出后新装 | `16189542797`，277594 字节，SHA-256 `bb414750f46acd04be6d5b77ba8515c101ab70f0ffecf70a64232e67861359c3` | 全部 source/target 阶段及原恢复断言通过；四次真实重启、五个连续 boot ID；四份重启前归档和最终归档均返回 0。 |

最终制品在指定 VPS 的隔离 attempt 6 同时通过：37 项输入逐字节核对，正常接管、三次真实 guest 重启、重配置 SIGKILL 137、竞争配置拒绝、recover/verify/rollback，以及 17 项原运行值、队列和非受管值恢复核验。归档为 212275 字节，SHA-256 `e12df248a27be04436fcd919e9e21d3d858ac885eba8cbbe47b88fbc27b5ae66`。临时 swap 已移除，原 QEMU 已退出，宿主服务状态和主 PID 前后一致。中间 attempt 5 仅绑定 `aace557a`，不替代此结果。

最终 SHA256SUMS 为 `37d22fde8aba8169bd5d4b1c69a3224730f2d47349ac7f6c54397c05e1b29f67`，installer 为 `b4f268c5cec89147b1cecf554c30e631447103cbae44d35d690d0271fd843c73`，共 27 项发行资产。临时 perf/GDB workflow 与脚本已移除。后续发布记录仅修改文档，须核对运行资产及全部非文档源码与该冻结提交一致；历史失败、诊断插桩成功和取消不归入本次首轮 25/25。SETM 源码缺陷已修正，但现有采样没有证明历史全部启动迟滞的唯一根因，不能从本次通过扩大为所有宿主负载下的保证。

本节是发布前候选验收记录；合并、tag、公开资产下载与固定 tag 安装回验分别记录，不由此预写为已完成。

<a id="release-032-retry-boundaries"></a>
## 发布前重试与加载路径边界核验（2026-12-08）

在 `e7a458a` 清理临时诊断入口后，核实 PR #59 的新增反馈。实际故障注入复现最终 SSH 归档返回 255 时仍写成功标记；现将非零状态作为可传播错误，原生命周期已有失败时仍保留原错误，成功生命周期的归档失败则保留磁盘并失败。新反例先失败后通过，21 项平台测试通过（本地真实 qcow2 一项跳过）；双文件 jq 断言改为同时要求两份单位列表正确，25 项恢复测试通过（本地 Linux 专项一项跳过）。

四项运行边界已先复现后修复：父状态 DEGRADED、接管子状态 PREPARED 时拒绝覆盖后来变化的运行基线；已登记空 swap 删除后的目录同步失败重试仍须同步；已恢复文件的快捷清理须确认 fq 服务已停止，明确接受已卸载且 inactive 的合法结果、拒绝未知查询错误；Ubuntu 24.04 原装基线的另一个后加载文件名不再因 canonical 路径相同被跳过。新增运行反例 4 项和既有快捷恢复回归 2 项通过；完整配置冲突扫描类 9 项通过（Windows 跳过 2 项原生符号链接测试，待 Linux CI）。

10 个 profile 与安装器重新生成、冻结；SHA256SUMS 为 `aace557a514e312075ada2386e29869179db1f7f687fb8b97d4459325b243a5f`，installer 为 `8c1a01331ad9d9ec6f39229c7e39d0c77bbda6a95c263ff57aaa208c19042fd7`，生成一致性与 diff 检查通过。新制品的完整工程、平台及指定 VPS 恢复仍待执行。下方清单 `9f3ac5d` 的成功只证明其自身字节，不能代替新制品。原 ARM 无插桩复验继续保存启动证据，暂不据此合并或发布。

`e002005` 工程 run `48104951627` 检出集成回归：扫描所有 canonical 别名使普通同源冲突重复报告，原静态门禁 `canonical sysctl alias was reported more than once` 失败。未修改该断言；修复收窄为仅在固定 procps 基线合法豁免后清除其 seen 标记，普通冲突继续按原规则去重。10 项 scanner 测试通过（Windows 两项原生符号链接跳过），新增对照明确要求普通 canonical 别名只报告一次；原静态 fixture 原样重执行通过。重新生成后的最终清单为 `37d22fde8aba8169bd5d4b1c69a3224730f2d47349ac7f6c54397c05e1b29f67`，installer 为 `b4f268c5cec89147b1cecf554c30e631447103cbae44d35d690d0271fd843c73`。`aace557a` 的执行结果保留原绑定，不作为此最终制品通过。

<a id="release-032-setm-validation"></a>
## Ubuntu ARM 模拟器 SETM 缺陷与兼容回归候选（2026-12-08）

`9fa2e93` 平台 run `48070622034` 最终 24/25：固定旧版 Ubuntu 26.04 ARM 场景通过，但普通新装仍在初始 1500 秒超时，未执行项目 apply。新原件 `16174845743` 的小日志通过 ZIP CRC 读取，确认实际 `max,pauth=off`、2 vCPU/1536 MiB；CRNG 在 0 秒初始化，但 root sysusers 在 BOOT/UEFI 期限之后才完成，udevd 随后才开始。PAuth 修正有启动开销依据，尚不足以单独关闭启动门禁。完整新失败原件摘要核验仍在下载，未冒充已完成。

进一步核对 CI 实装 `1:8.2.2+ds-0ubuntu1.20` 的 Ubuntu 官方源码：orig SHA-256 `5e692dd20950a819ff6550cd3974e00319a93f47c0a15f808c58df1a9e4d2478`，debian patch tar `482280f654165f8738c7d259bffb184309735bd48a39af5cfff132f3510752e3`，均匹配固定 .dsc。137 个发行补丁未修改 ARM helper，实际 SETM 仍传入完整 setsize。上游 [稳定修复 0c826be9](https://github.com/qemu/qemu/commit/0c826be9969433abb6045240d17eb031c755bf24) 将其改为 stagesetsize，避免中断后不对齐重入导致无符号下溢。已确认源包缺陷，尚未证明它是本次启动失败的全部原因。

新的限定构建入口保留同一 Ubuntu 源包及全部发行补丁，只加入该一行上游修复；源码、patch、二进制摘要和构建日志随原 artifact 保存。只供两个 Ubuntu 26.04 ARM CI 场景使用，不安装至宿主，不改变客体镜像、CPU/内存、启动或生命周期期限与断言。首次原生 ARM 构建在 run `48078682078` 完成编译（约 132 秒），全部来源、137 补丁和一行改动回执通过；构建后的 `-nic help` 因 ARM 无默认 machine 返回 1，未启动 guest。已加 `-machine none` 修正这个独立能力探针，仍要求命令成功及 user 后端存在。修正入口的完整生命周期待新 CI；原件 `16176851746` 保留该失败过程。

`40a10c4` 工程 push `48075377395` 完整通过；PR 工程 `48075395012` 的原生 HTB 样本因 receiver-duration/window 超差失败，未改阈值。平台发现 Ubuntu 24.04 的六个既有路径被新别名扫描拒绝；官方 procps 源包确认原装 `10-bufferbloat.conf` 使用前导 `-`。已按[兼容修正规则](external-sysctl-takeover-design.md#24-无接管路径的-ubuntu-2404-兼容回归修正)保留该固定、包记录匹配的只读默认值；真实 fixture 先红后绿，engine 66 项通过（Windows 8 项跳过），最后入口调整后 report 7 项通过（1 项跳过）。未知或改动配置仍拒绝。

后续 `2a11055` 的两个 ARM 构建通过，实际 QEMU 在启动前报告 `failed to find romfile "efi-virtio.rom"`。源码确认 build/qemu-bundle 在 relocatable 开关之前重定向数据目录。现将真实 ELF 复制到独立 bin 目录运行，保留系统数据目录，新增不执行 guest CPU/OS 的 `-S` 加 QMP 设备实现探针，要求实际 CPU/EFI/virtio NIC 组合成功并正常退出；完整 guest 门禁不变。

最终运行资产在指定 VPS 的独立 attempt 4 已通过：正常接管和两次重启、重配置 SIGKILL（137）、竞争配置拒绝、recover/verify/rollback 与第三次重启，17 项原值全部恢复。成功原件 212860 字节，SHA-256 `390feaf56a26d6b3efe393128001972a1af28be23df218467c4479af71c6de69`；37 项输入逐字节绑定清单 `9f3ac5d9825067a351e02dda7240dc5df906353f3f30e6489b4e0993ad57de48`，临时 swap 已移除，宿主原服务状态和 PID 不变。该结果不代替 Ubuntu ARM CI。

PAuth 候选失败原件 `16174845743` 已在指定主机完整保全：935164695 字节，SHA-256 `8874def03c1fa0a31cd64091f50791d19a32279c3de00b46a44a4fb01602024b` 与 GitHub 一致，base/overlay 均通过 qemu-img check；先前 Windows 慢速下载部分保留但不计完整证据。被最终提交替代的中间 CI 已取消，已有失败和成功原件保留，取消不计通过。

`643fe13` 的工程 push `48082671299` 与 PR `48082684655` 全部通过，各运行 171 项 Linux root 专项测试，零跳过。平台 `48082671344` 的 Ubuntu 26.04 ARM 普通生命周期通过初始准备、apply、两次真实重启和 rollback；原件 `16179497034` 为 234868 字节，SHA-256 `20cf9096373acdfeb9e0e02ee334ff1f8be1fb20e4417fcb3a86e45539269511`，三个 boot ID、17 项恢复值和成功标记已核对。

同批固定旧版 ARM 路径仍在初始 1500 秒就绪超时，未执行项目 payload。失败原件 `16180099184` 为 935229478 字节，SHA-256 `7176cd2a512698ae4b0b758b3cc40d38f2f02e864736296f8a929e5a2527d7c9`，完整归档及 base/overlay 已保全并通过 qemu-img check。两者来源、137 补丁和 SETM 修后 helper 摘要相同；实际 ELF 摘要不同，未声称二进制逐字节相同。失败在约 57 秒切根后多个基础服务未完成，147 秒左右即达到 BOOT/UEFI 期限；不能把 SETM 修复或单个普通场景成功写成启动根因闭合。

此批另有六个 AMD 作业长时间停在依赖安装；已读日志的 Debian 12 作业从 Ubuntu EC2 镜像下载 54.2 MB 用了约 31 分钟，尚未启动 guest。ARM 失败证据完成保全后取消剩余作业；批次为 18 个成功、1 个失败、6 个取消，另 3 个非矩阵作业跳过，取消不计通过。

新失败盘离线 journal 进一步确认 journald、modules-load 和 tmp.mount 在根 udevd 开始前已经超时；tmp.mount 的服务核算为 34.003 秒 CPU / 42.994 秒墙钟。大量日志延迟补收，不能把 journal 接收时间当实际切根或服务启动时间。该证据支持追踪根早期执行开销，尚不能确定发生在 exec 准备、目标进程或 QEMU 哪个路径。

补全此前未结束的 A76 加 RNG 诊断：使用原失败 raw 盘的新副本、2 vCPU/1536 MiB、原 1500 秒上限，root udevd 在 186.890 秒 ready，但 BOOT/UEFI 仍在约 244 秒触发原设备期限并进入 emergency。故未采用该 CPU 候选。失败后保存 journal、请求 sync/poweroff，关闭未结束的诊断 QEMU，临时 swap 移除且宿主服务身份未变。证据归档 50419 字节，SHA-256 `1ebd17a4a12be151f716825310df3651c6442334938bcc0a77ecbdad33253e79`；它是失败诊断，不是生命周期通过。VPS 的 TCG 默认代码缓存约 117 MiB，而原生 ARM CI 的默认容量由其宿主内存决定；不能从 VPS 的 4 次 TB flush 推定 CI 同因。

临时原生 ARM 诊断 run `48093448073` 的构建及 QMP 读取成功，但 perf 6.8.12 的 `cpu-clock` 返回 `PMU Hardware doesn't support sampling/overflow-interrupts`，记录退出 255、数据文件为空，未取得 CPU 样本。早期证据原件 `16180844547` 为 739974 字节，SHA-256 `b30450aabb3d4e78f8faf59da2753b2e972baf814ec3c64b10b7b78625cf963f`，已核对摘要与 ZIP CRC。原 guest 入口随后完成旧来源恢复、新目标安装及回滚，四次真实 guest 重启、退出码 0；最终原件 `16185350196` 为 1022458 字节，SHA-256 `932114b8f2c5b5b75adcae0b0225be5f4f792b6f6046e7287541355acc91f968`，摘要与 ZIP CRC 通过。此时仍有 perfmap/QMP 插桩，因此生命周期成功与采样失败分别记录，不计完整矩阵门禁。

后续 run `48095043790` 在原生 ARM 上取得 29 次 GDB 栈快照，全部退出 0，累计 attach 约 8.668 秒；早期原件 `16184173000` 为 281033807 字节，SHA-256 `b50a44a4596a105943ca3ac59c821a212aa51eddb0cff2a8b3edd49bc4211b4c`，完整归档在指定测试主机保存，摘要与 ZIP CRC 通过。该次冷启动成功并进入 source-apply，未复现失败。58 个 vCPU 停点包含等待、翻译、TB 查找、MMU/TLB 与 perfmap 写入，没有证据将其解释为 SETM 热循环；低频停点也不能换算 CPU 占比。QMP 记录约 1 GiB 缓存、4 次 TB flush；成功样本中的 flush 次数不能证明失败原因，也不支持直接扩大缓存。宿主快照未见内存紧缺或 cgroup CPU 节流。

两次带插桩启动均成功后，仅对 `643fe13` 原平台 run `48082671344` 的失败/取消作业执行一次有界、无插桩复验（attempt 2），复用其 18 个已成功场景。客体输入、CPU/内存、1500 秒初启、600 秒重启及阶段期限和断言不变；原失败及取消证据保留。若相同失败再次出现，不继续等价重跑；发布只依据原门禁终态及逐场景原件核验。

兼容修正后的 SHA256SUMS 为 `9f3ac5d9825067a351e02dda7240dc5df906353f3f30e6489b4e0993ad57de48`，installer 为 `9ef633666c2406d3ae4511d56a92a3868ae5eaaf2a72cea5e89a56947974ddd1`。工程已通过，平台门禁仍未关闭，未合并、tag 或发布。

<a id="release-032-final-recovery-validation"></a>
## 0.3.2-rc.1 恢复边界修复与重新冻结（2026-12-08）

启动修正 `9fa2e93` 的工程 push/PR 检查已通过；该提交的平台矩阵仍在运行。随后核实 PR 反馈，修复 PREPARED 基线变化时的写回、未登记 swap inode 的错误归属、已登记空 swap 的清理、快捷恢复的服务完成确认、旧 VERIFIED 恢复后同步失败的重试，以及 restore 临时文件已经消失时的目录同步。拒绝清理后不得继续 forced purge。父目录默认 ACL 在计划阶段拒绝；常规 preflight、接管与旧状态退出检查均识别命中受管键的 slash/glob 声明，非受管定义继续保留。

交互确认遇到 EOF 不接受残留的 y/yes，取消接管选择保留原 preflight 失败码。取证搬移失败时恢复原 backing 链；COMPLETED 仅在最终归档与关机成功后写入。否定断言改为显式失败，未放宽原条件。实机拒绝探针允许预期的 RECONFIGURING→DEGRADED 与更新时间变化，逐字段禁止其他状态变化；系统文件和运行值仍须保持。

本地验证：engine 61 项通过（Windows 跳过 7 项 Linux 能力检查），migration 21 项通过（Windows 跳过 6），lifecycle 36 项全通过后追加 forced-purge 反例先红后绿，最终共 37 项；controller 22 项、平台取证 20 项均通过。profile recovery 25 项通过（Windows 跳过 1）。新增 Linux ACL 用例、最终统一源码与完整生命周期由新 CI 验证，不能用 Windows 结果替代。

新的 SHA256SUMS 摘要为 `b938562426978ec81e1b7ff3793f7a24311f77f4843c3195ea1cc1b26c58a702`，install.sh 为 `03d6cbd2f1fd1df7e20d504c4d4d5204e2d3387ace32952f1579dc2d7a28fed5`。下方 `2749483` 的运行证据仍属于历史冻结点；新字节的完整工程、25 场景、指定 VPS 隔离恢复补测均待完成，当前不构成合并或发布通过。

<a id="release-032-arm-boot-validation"></a>

## Ubuntu 26.04 ARM 启动修正候选（2026-12-08）

从下方失败 artifact `16164306238` 的保留磁盘只读导出 journal：初始 switch-root 于 92.33 秒完成，sysusers 在 94.17–124.25 秒运行，root udevd 在 127.78 秒启动、186.98 秒输出首条命名规则日志、194.38 秒 ready；BOOT/UEFI/串口设备已经在约 184 秒达到系统原期限并使启动进入 emergency。项目 bundle 尚未执行。磁盘和文件系统检查通过；不能把 runner 的 1500 秒等待误认为系统设备自身的 90 秒期限。

指定测试 VPS 上使用独立磁盘副本、早期串口和进程采样作对照，未修改失败原件。单线程 TCG 复现 BOOT/UEFI 超时；具名 A72/A76 CPU 的 initrd 较慢，A76 加 virtio-rng 的观察只到 pre-pivot 就人为停止，因此不足以排除其根阶段启动能力。保留 max、只关闭 SVE/SME 时，udevd 的 125.94–143.70 秒与原 max 对照 126.21–140.98 秒接近，未采用。相同冻结副本仅改 `max,pauth=off` 时，udevd 为 91.49–101.40 秒，BOOT/UEFI 在 132.32/134.49 秒挂载，随后 ssh active、failed unit 为 0。副本 cloud-ready 标记未观察到，故该诊断不能替代原生命周期入口。

候选只对 Ubuntu 26.04 / arm64 / TCG 关闭 PAuth 模拟能力；Ubuntu 24.04 仍用 impdef，其他平台及 KVM 不变。QEMU 的 impdef 仍执行 PAC helper，只替换其哈希；关闭能力后兼容 HINT PAC 指令不调用 helper。该对照支持减少软件认证开销、留出设备就绪余量，但不证明此前每次迟滞都来自单一 helper。保留 max 的其他特性、2 vCPU/1536 MiB、原镜像及全部 1500/600 秒期限、设备期限和断言；此功能矩阵不验证 PAuth 硬件能力或返回地址保护效果。

本地 19 项平台运行器回归零跳过通过，包括真实 qcow2 搬移、启动/重启超时仍失败、成功清理不变，以及 CPU 配置和资源边界；新增用例先在旧配置失败，再在候选配置通过。诊断证据归档 153375 字节，SHA-256 `03c216b3202cfeb8444a056f6e7aa5bfa3aa486bb8b40033939beda66d37e347`，保留于本地忽略目录及指定测试主机。所有诊断 QEMU 已停止、临时 3 GiB swap 已移除，宿主现有服务主 PID 未变。准确候选的工程 CI、原生 ARM 新装与固定旧来源完整生命周期仍待验证；未合并或发布。

<a id="release-032-review-validation"></a>

## 0.3.2-rc.1 发布前核验与修复（2026-12-08）

用户授权合并默认分支 master 并发布本候选；按 Pre-release 处理，保留 v0.3.1 为 Latest。取证修复提交 `e82d2bb` 的[平台矩阵 48019722546](https://github.com/alieismy/vps-tuning/actions/runs/48019722546) 首轮 25/25 通过，包含此前未闭合的 Ubuntu 26.04/arm64/adaptive。

发布准备提交 `4931aae` 启用固定 tag 在线安装，25 项运行资产和清单仍与上述成功提交一致。[工程 push CI](https://github.com/alieismy/vps-tuning/actions/runs/48020931120) 与 [PR CI](https://github.com/alieismy/vps-tuning/actions/runs/48022125735) 通过；[平台矩阵 48020931072](https://github.com/alieismy/vps-tuning/actions/runs/48020931072) 首轮 24/25，Debian 12 ARM 在 apply 阶段触发原 600 秒门槛，唯一一次定向复验后 25/25。没有改变断言或期限；前一成功运行的同阶段约 591 秒，支持执行时长波动的判断，但不证明波动根因已定位。

该失败的 guest 归档返回 0，normal/kill-owner HTB 状态已恢复，expiry 仍为 ACTIVE，未计成功。约 480 MiB 的完整 artifact 已在指定测试主机保留并核对 GitHub 大小与摘要；overlay/base 的 qemu-img check 均通过，相对 backing 就绪、保留回执无错误。最终 26 份不同 ID 原件含失败及复验，成功选集 25 份均有 COMPLETED，准确提交、大小、摘要、原始 guest tar 和上传标识保存在 `.tmp/local/release-032-rc1-20261208/` 的逐项回执中。原失败及历史 BOOT/UEFI 记录不回写为通过。

合并前 [PR #59](https://github.com/alieismy/vps-tuning/pull/59) 新增评审指出恢复同步、确认摘要和测试断言缺口。经源码及失败回归核实，纳入本候选发布前修复：同步失败后的幂等恢复确认、精确转移尺寸边界、特殊 sysctl 文件拒绝、显式服务核验模式绑定、swap/受管文件持久清理，以及隔离测试断言、故障注入交接和磁盘搬移完整性。修复改变了运行资产，故上方成功矩阵不能直接作为修复后制品的通过证明；最终制品已重新生成并冻结，工程和平台结果如下。当前尚未创建 tag 或公开 Release。

最终运行资产冻结于 `2749483e067179bd03c014fb29a76559c6e1512e`。随后 `2861270cd1d61d8205f192c596aebbaaa03f4845` 只修正非 root 测试 fixture 对 root chown 的模拟条件，root Linux 仍执行真实 chown，生产代码、平台入口、超时和断言不变。[最终工程 push](https://github.com/alieismy/vps-tuning/actions/runs/48042861009) 与 [PR 工程检查](https://github.com/alieismy/vps-tuning/actions/runs/48042870961) 均通过：普通套件 401 项运行、47 项按权限等条件跳过；另在 root Linux 运行 22 项 TCP 恢复、21 项迁移、25 项 profile 恢复、54 项接管引擎和 30 项接管生命周期，全部通过且无跳过。安装器、生成一致性、静态检查、原生隔离 HTB 和 ShellCheck 同轮通过。

最终运行资产的[平台矩阵 48042400534](https://github.com/alieismy/vps-tuning/actions/runs/48042400534) attempt 1 为 23/25。Ubuntu 26.04 ARM 新装路径完成 apply 与回滚，固定 `0.3.0-rc.2` 来源路径完成旧版恢复退出后，均在第二次重启触发原 600 秒就绪门禁，串口出现 BOOT/UEFI 标签设备等待失败；旧版来源路径尚未进入新目标 apply，不能算新版本迁移通过。25 份原始 artifact 已核对准确提交、GitHub 大小与 SHA-256；两份失败 ZIP 分别为 946272204 和 950361956 字节，保存在指定测试主机，各自 base/overlay 的 `qemu-img check` 均通过。完整磁盘、串口、重启前 guest tar 和启动诊断继续保留。

attempt 2 仅复验上述两项，最终为 **24/25，工作流仍失败**：新装生命周期通过；固定旧版退出后新装场景在初始启动、尚未传入或执行任何项目 apply 时触发原 1500 秒就绪期限。串口显示内核已识别 vda1/vda13/vda15，切换到根文件系统后 systemd-udevd 启动迟迟未完成，随后 ttyAMA0、BOOT、UEFI 设备等待超时并进入 emergency mode。这支持将本次故障边界定位到镜像/QEMU TCG 的系统启动层，但不证明具体根因，不能作为放行理由。未继续相同条件重跑，也未放宽超时、断言或平台范围。

复验失败 artifact `16164306238` 共 935234619 字节，SHA-256 `2bd5a82d99829b98642527ddc5120923b3bacb9016091458a08b9b20460c5201`，原 ZIP 和完整磁盘已在指定测试主机保存；base/overlay 的 qemu-img 检查均通过。两轮共 27 份不同 ID 原件完成完整性核对，最新选集 24 份有成功 COMPLETED，剩余一份保留失败状态。该启动门禁阻塞 PR #59 合并与本候选公开发布；既有 v0.3.1 Latest 和历史资产不变。

<a id="release-032-final-reconfigure-validation"></a>

## 0.3.2-rc.1 最终制品的 VPS 隔离恢复补测（2026-12-08）

使用用户指定测试 VPS，在 Debian 13/amd64、1 vCPU/1024 MiB 的 QEMU TCG guest 内组合现有 `tests/platform-vm.py --sysctl-takeover` 和 `tests/external-sysctl-reconfigure-guest.sh` 入口。36 项仓库输入与受测 Git blob 逐字节一致，另有一个临时组合脚本；上传后全部 37 项摘要再次核对。最终 SHA256SUMS 摘要仍为 `b2eda7d8eae7460cc079fbeed7f8031779c4dfe781294ec15bc605cf593d3170`。初始就绪 1500 秒、各阶段及重启就绪 600 秒保持不变。

首次组合补测在故障注入前被隔离授权标记检查拒绝，原因是新入口遗漏了旧本地入口的准备步骤；没有执行强杀。失败归档、完整磁盘及退出码 1 保留，宿主临时 swap 已移除。补齐显式隔离标记后，第二次从新 guest 执行原保护检查，正常接管、两次重启及回滚完成；随后真实 SIGKILL 返回 137，竞争配置下 recover 返回 6，运行值、非受管值、qdisc、文件、身份及服务对比不变；后续回读两份 state.json 确认仅 RECONFIGURING→DEGRADED 和 last_update 改变，其他状态字段及恢复责任一致，移除测试竞争文件后 recover/verify/rollback 成功。即时回滚的 17 项 sysctl、非受管值及 qdisc 与原基线相等，额外一次实际重启后 fixture 的恢复与清理检查通过。两层成功标记齐全，整个运行器退出码 0。

成功诊断归档 212175 字节，SHA-256 `a07c7febc3d4e3e5ae1a22cabaeabc696d4ab0e916de09292a1e5c580f254700`；本地回读核对了固定输入、两个不同恢复 boot ID、17 项恢复值和 SIGKILL 退出码。原件及回执位于 `.tmp/local/release-032-rc1-20261208/reconfigure-attempt-2-diagnostics.zip` 和 `reconfigure-audit.json`。宿主 3 GiB 临时 swap 已移除，测试前后现有服务的状态与主 PID 一致；QEMU 依赖保留用于后续隔离测试。没有对宿主执行 DVT apply 或重启，也不据此宣称生产代理业务或 ARM 启动问题已通过。

<a id="platform-032-vps-validation"></a>

## 0.3.2-rc.1 指定 VPS 的完整 ARM guest 场景（2026-12-08）

用户本轮明确授权使用指定真实测试 VPS，并在只读预检发现内存不足后批准 3 GiB 临时 swap、接受测试期间原服务可能变慢。主机地址、root 登录和密钥引用仅记录在私人记忆，不进入仓库。本轮没有把调优程序应用到宿主，没有重启宿主、提交、推送或发布。

**结果：原入口的 Ubuntu 26.04/arm64/adaptive 完整生命周期通过，退出码 0。** 当前宿主为 Debian 13/x86_64、2 vCPU、约 939 MiB RAM；使用 QEMU 10.0.13 的 TCG 跨架构模拟，guest 保持 2 vCPU、1536 MiB、`max,pauth-impdef=on` 和固定 ARM 镜像。它是真实 ARM Linux guest 执行，不是原生 ARM 宿主证据。初启 1500 秒、重启就绪 600 秒、phase 600 秒和原断言均不变，外层沿用 CI 的 45 分钟上限。

执行基线为分支 `codex/sysctl-032-ci`、HEAD `56ce05bed9a5abb7d073acee57196cd233498744` 加[取证修复](#platform-032-boot-evidence)；运行器 SHA-256 为 `7f3fb4f736bd72e1a53bcfb469a4e81bc201c14805c244139e96659108f2db29`。35 个准确源码文件在上传后及测试结束时均核对内容摘要，Linux 文件模式绑定 Git index；运行资产、安装器和候选版本未改。成功源包 SHA-256 为 `2d9f4e0d5952b4eeb61dbc24ab66823f411c93a72aa78fad2d6167a396d050e1`。

| 尝试 | 结果与证据 | 处理 |
|---|---|---|
| 1 | QEMU 在 guest 启动前因缺少 `efi-virtio.rom` 退出；失败磁盘和 base 已进入 evidence，relative backing 成功，`qemu-img check` 通过，base 摘要匹配固定镜像 | 补齐宿主最小安装遗漏的 `ipxe-qemu`；保留原件，新目录执行 |
| 2 | 初启及 apply/verify/2000→10000→2000 重配置通过，随后 HTB 恢复路径权限门禁拒绝；Windows 源码 tar 使用 `0666` 而 Git 记录为 `0644`。guest tar 返回码 0，失败磁盘保留且结构检查通过 | 修正本次测试封装的文件模式，在启动前校验；不放宽权限断言，不修改产品代码；保留原件 |
| 3 | 初启、完整 apply（含原生 HTB 正常/kill-owner/expiry）、第一次重启、after-reboot、rollback、第二次重启和 after-rollback-reboot 全部通过；约 2481 秒达到 COMPLETED | 正常停止 guest，保留原工作目录磁盘，安全撤销临时 swap |

成功原件已下载并核对 SHA-256：`df3d2c3db8a8a9bf7de30c878de089b1b2417e3d3203f20f55105ad55dc81e75`。离线核对得到三个不同 boot ID，状态版本均为 `0.3.2-rc.1`、架构均为 `aarch64`，端口状态序列为 2000/10000/2000/2000；17 项即时 rollback 值与初始值相等，最终启动后的恢复符合既有 Ubuntu 26.04 契约，其中 tcp_rmem 绑定同次启动、systemd-sysctl 前的内核读回值。串口有三次 Linux 启动记录，未出现 `Timed out waiting for device`。两份重启前归档和最终 guest 归档返回码均为 0，启动诊断和阶段日志完整保留。

本轮同时验证了真实失败时磁盘保留和正常完成时不导出失败磁盘的分支。真实失败覆盖 QEMU 提前退出和 guest phase 失败；初启/重启就绪超时的故障注入证据仍见[本地验证](#platform-032-boot-evidence)，不冒充本轮真实超时复现。原 GitHub BOOT/UEFI 失败的深层原因未由本次成功证明解决，历史 24/25 和两次失败记录不回写为成功；准确新入口的原生 ARM CI 与发布门禁仍独立待验证。

本地原件、摘要、源包、Git 文件模式清单及离线核对回执位于 `.tmp/local/ubuntu-arm-boot-20261208/`，成功摘要回执为 `attempt3-evidence-logs.tar.audit.json`。远端三次原件及磁盘保留在对应独立测试目录，合计约 2.8 GiB；失败原件不覆盖。结束时无 QEMU guest 进程，临时 swap 文件已删除、宿主 swap 回到 0，原 cloudflared/x-ui/Xray 进程 PID 与预检一致，检查窗口内无 OOM 日志。仅清理本轮两条失败 transient unit 状态，日志和磁盘仍保留；QEMU/固件依赖保留供后续测试使用。上述主机状态检查不等于客户端代理业务验收。

<a id="platform-032-boot-evidence"></a>

## 0.3.2-rc.1 启动失败取证修复（2026-12-08，本地验证）

在 `codex/sysctl-032-ci`、HEAD `56ce05bed9a5abb7d073acee57196cd233498744` 的干净工作树上修改平台运行器和定向回归；本轮未提交、推送、发布或连接真实 VPS。下方历史 24/25 结果保持原效力，Ubuntu 26.04/arm64/adaptive 的启动问题仍未闭合。

原运行器保留 `serial.log`、阶段日志、镜像和 hypervisor 元数据，但最后一次 guest tar 依赖 SSH，且归档超时可能覆盖原始异常。QEMU 停止后，磁盘仍位于 `.tmp/platform-vm/`；现有 artifact 只上传其 `evidence/` 子目录，因此失败磁盘未随 CI 证据保留。

本轮增加以下取证行为，初启 1500 秒、重启就绪 600 秒、guest phase 600 秒及原断言均不变：

- 每次重启前保存 `before-reboot-N.tar`，并只读采集 fstab、lsblk/blkid、标签链接、失败 unit、挂载/udev 服务状态和当前 boot journal 至 `before-reboot-N-boot.log`。这只是重启前快照，不冒充下一次失败启动的 journal。
- 每份 tar 配套 SSH stderr 和 JSON 返回码/异常回执；非零或超时归档不能视为有效 tar。就绪超时另记命令、原期限和最后一次 SSH 错误。末尾取证失败不再覆盖已发生的生命周期异常；成功生命周期之后的末尾归档超时仍按原行为失败。
- 失败时先沿用 `terminate → wait(20s) → 必要时 kill/wait → close serial`，再把 `disk.qcow2` 和已校验的 `base.qcow2` 移入 `evidence/failed-guest/`。仅用 `qemu-img rebase -u` 将 backing 路径改为同目录的 `base.qcow2`，不改 guest 文件系统内容。`preservation.json` 与 `rebase.log` 记录结果；即使 rebase 失败也保留可取得的原始文件，不用取证失败替代原门禁失败。
- 正常完成时仍执行原 VM 停止流程，磁盘留在原工作目录，不增加磁盘 artifact。现有 workflow 的 `if: always()` 和 14 天 artifact 保留配置未改；失败磁盘现落在既有上传目录内。上传体积会增加，实际 CI 上传和下载尚未验证。宿主被强制终止、磁盘空间/文件系统错误仍可能阻止取证。

验证：`python -B -m unittest discover -s tests -p 'test_platform_vm*.py' -v` 共 17 项零跳过通过，其中 11 项既有模式契约、5 项经真实 `main/finally` 路径的故障注入，以及 1 项真实 qcow2 搬移测试。修复前定向用例复现原异常被覆盖、缺少重启前归档和失败磁盘；修复后验证初启与第二次重启超时仍失败、原期限不变、强制终止分支和正常清理保持、rebase 失败仍保留磁盘。真实磁盘测试使用本地已有 QEMU 工具，分别写入 base 和 overlay，搬移整个证据目录后通过 `qemu-img check/compare`，并核对 base 摘要不变。Python 语法及 diff 空白检查通过。

完整目标场景未执行：当前宿主为 Windows x64，无可用 WSL；虽然忽略目录内已有 Windows QEMU 工具，但缺少 `cloud-localds` 和入口固定使用的 `/usr/share/qemu-efi-aarch64/QEMU_EFI.fd`，不能原样运行 Linux/原生 ARM CI 场景。本轮没有为绕开此阻塞改造宿主、下载镜像或触发远端 CI。具备原运行环境后，仍使用原入口：

```bash
# 若已有同名工作目录，先确认其中 QEMU 已停止，再完整移到新的证据目录。
# 目标使用唯一时间戳；mv -T 避免意外合并目录，原日志/磁盘一并保留。
if test -e .tmp/platform-vm; then
  archive=".tmp/platform-vm-saved-$(date -u +%Y%m%dT%H%M%SZ)"
  test ! -e "$archive" && test ! -L "$archive" || exit 1
  mv -T -- .tmp/platform-vm "$archive"
fi
python3 tests/platform-vm.py --platform ubuntu2604 --arch arm64 --resource-profile adaptive
```

离线检查先核对 `preservation.json`：仅当 `relative_backing_ready=true` 且两份磁盘齐全时，直接以只读工具打开 `failed-guest/disk.qcow2`，两份文件须保持同目录。若 rebase 失败，保留原件，在副本上重新绑定同一份 base 后再检查；不得通过修复文件系统来改写原证据。磁盘包含隔离 guest 的临时主机密钥；宿主的 SSH 客户端私钥、seed 和 user-data 不额外上传。磁盘保留不能保证未持久化 journal 可恢复，也不证明 BOOT/UEFI 故障已定位或修复。

<a id="external-sysctl-032-ci"></a>

## 0.3.2-rc.1 准确提交工程与平台验证（2026-12-07）

用户授权提交、推送并跟进完整 Linux 工程 CI 与 25 个隔离生命周期，不创建 tag、发布或连接真实 VPS。测试准备提交为 `03aa540e9689fe2626a36c8be7e4fb1f909309c1`，推送分支 `codex/sysctl-032-ci`，包含此前本地实现 `9dbcdf1`；没有合并默认分支。运行清单仍为 `854a2a165add42232c5fa9f953cd54d6bbf6ca009567633b6e73511f6e6d33de`，安装器为 `b5666cb00549e0375633a9b2e8f90aab4823e6aea7084f17000f85e188503837`。25 项运行资产、清单、安装器及测试入口的 Git blob 已与本地冻结内容逐字节核对。

**工程门禁通过。** [Linux CI 47744356321](https://github.com/alieismy/vps-tuning/actions/runs/47744356321) attempt 1 成功。完整发现执行 360 项（19.416 秒），非 root 条件跳过 42 项；按测试顺序和模块核对，分别为接管核心 35 项、迁移 6 项、TCP 恢复 1 项，全部由后续零跳过 root 模块补齐。root TCP 恢复 22、迁移 21、profile 恢复/ACL 19、接管核心 47、接管生命周期 24 项全部通过，共 133 项模块执行，包含与普通发现重叠的测试，不作为额外独立用例数量累加。六个固定来源 tag 已准备，旧消费者的三个测试（其中一个遍历六来源）实际执行通过，没有缺 tag 的跳过。安装器、10 个生成脚本、既有实验静态入口、PTY、原生 tc/netns 隔离流量及完整/INT/TERM 恢复、ShellCheck 0.11.0 均通过；日志中的预期负例和信号中断按对应断言核对。

**平台最终 24/25 通过，唯一一次定向复验仍失败；发布门禁未闭合。** [平台 run 47744356295](https://github.com/alieismy/vps-tuning/actions/runs/47744356295) 绑定同一准确提交，矩阵与入口见[25 场景准备](#external-sysctl-032-matrix-preparation)。首轮 24 成功、1 失败，第二轮只复验失败场景；其余 24 项的执行时间和步骤均保持首轮记录。三个专用模式的预期 skip 不属于这 25 项。

| 组别 | 场景数 | 已核对结果 |
|---|---:|---|
| 普通新装 | 9 | 8 成功；Ubuntu 26.04/arm64/adaptive 首次启动失败，原样复验在 rollback 后第二次重启再次失败，未闭合 |
| Debian 来源迁移 | 9 | 首轮全部成功，包括新增 0.3.1 legacy 来源；目标 null 扩展、意图、17 原值与 COMPLETE checkpoint 核对通过 |
| Ubuntu 旧版退出后新装 | 5 | 首轮全部成功，包括 Ubuntu 24.04/amd64 的 0.3.1 来源，以及 Ubuntu 26.04/arm64 的 rc.2 来源；四次重启链、原值及恢复快照通过 |
| Debian 13 有限接管 | 2 | 首轮全部成功；amd64/legacy 真实 1 GiB 项目 swap 与 arm64/adaptive 无 swap，原件/计划、重复 apply、500→600→500、两次重启与 rollback 清理通过 |

首轮失败 job `146382633810` 的准确链路为：内核已经识别 `vda1/vda13/vda15`，但 real-root 启动中 `/dev/disk/by-label/BOOT` 和 `UEFI` 设备等待超时，导致 `/boot`、`/boot/efi` 与 `local-fs.target` 依赖失败并进入 emergency，最终触发 1500 秒 guest readiness 超时。不是 UEFI 固件未进入 Linux，也没有进入任何 guest phase 或安装执行目标候选。失败 artifact `16028981383` 大小为 16,767 bytes，SHA-256 为 `2f6f89b25442701f2329b830aa3e29614697119549a8b6874942febce68e5d44`，原始串口、job 日志及 0 字节 guest tar 均保留，不计为通过。

历史 `v0.3.1` 主线成功原件与本轮成功的 Ubuntu 26.04 ARM 迁移原件，均与失败项具有相同的镜像和 hypervisor 配置；实际启动与挂载成功反驳了该配置必然失败的判断。成功对照同样出现 cloud-config schema 和 root-ro 只读软链警告，不能单独用这些警告解释本次失败。udev 启动与设备截止时序是有证据支持的假设，但缺少失败现场的 fstab、udev 事件和 journal 关键链，深层原因尚未证明。这些证据支持了唯一一次原样定向复验，没有据此认定环境故障已经修复。

attempt 2 的 job `146408195713` 没有改变 HEAD、镜像、QEMU 参数、CPU/RAM、超时或断言。本次初启成功，apply 阶段、第一次重启、after-reboot 阶段的 verify/重复 apply/即时 rollback 均退出 0；准确 guest 中的 17 项即时恢复比较、状态/受管文件和项目 swap 清理断言已执行通过。随后第二次重启再次发生 BOOT/UEFI 标签设备超时及 local-fs/emergency，另有 `ttyAMA0` 设备等待超时，最终触发 600 秒重启就绪门禁。没有执行 `after-rollback-reboot` 的最终恢复验证，不能把即时 rollback 成功升级为完整生命周期通过。第二份失败 artifact `16032270965` 为 60,544 bytes，SHA-256 为 `4b5c5c3b55576de73885632655a6d6ed384646cc99ee143cb286b8917f6c6663`。已停止同条件重试，未修改运行代码、放宽期限或跳过断言。

取证缺口已明确：runner 在最后通过 SSH 抓取 guest archive；两次失败时 SSH 都不可达，`guest-evidence.tar` 均为空。第二次虽保留 `apply.log`、`after-reboot.log` 和完整串口，但没有成功导出阶段状态快照、fstab、udev/journal 关键链或失败磁盘。因此本轮只能确认共同的设备发现/启动依赖失败链，不能判定深层原因，也不能排除所有测试编排与系统启动交互。下一步最小工作应为重启前导出阶段证据、保存可诊断的失败磁盘或独立通道启动记录，再针对 UEFI/BOOT 标签发现与 systemd/udev 关键链做有界定位；这不是继续原样重跑，也不是调整调优参数的依据。

完整日志、两次 attempt 的 API 元数据、26 份不同 ID 的原始 ZIP、下载摘要回执和逐组审计保存在忽略目录 `.tmp/local/ci-032-20261207/`。已逐项核对 API 大小/digest、实际 ZIP 字节、准确 checkout 及 artifact ID；24 份成功原件完成状态、配置意图、原值、重启与恢复核验，两份失败按各自阶段保留，不按同名覆盖。接管计划及原样/变换字节、状态和运行快照可离线复算；文件清理、最终文件属性等未另存最终副本的项目由准确源码的成功 guest 断言与阶段日志证明，不声称独立重新观察了现场。完整目标清单的绑定来自已核对的 Git tree、runner 封装与安装器校验，归档内另有 profile 摘要；来源 pin 记录不能冒充来源全部下载资产原件。

本节记录仍不是公开发布或真实 VPS 验收。在线安装器继续保持本地候选限制；线上固定下载路径、发布后资产回验和真实业务门禁均未执行。既有最终制品重配置中断恢复证据按[本地修复验证](#external-sysctl-032-review-fixes)保留独立效力。

<a id="external-sysctl-032-matrix-preparation"></a>

## 0.3.2-rc.1 的 25 场景入口准备（2026-12-07，生命周期待 CI）

用户批准按 25 个场景补齐入口、矩阵、必要断言和本地检查，包含 Ubuntu `0.3.1` 固定旧版恢复退出后新装。本轮基于本地提交 `9dbcdf1738e74173c306e6ccd7be0f4767de13ae`；仅修改测试、workflow 和验证记录。运行清单仍为 `854a2a165add42232c5fa9f953cd54d6bbf6ca009567633b6e73511f6e6d33de`，25 项运行资产及安装器均未改动。下表是待执行门禁，不是 25 项通过回执。

| 组别 | 准确组合 | 数量与当前状态 |
|---|---|---|
| 普通新装 | Debian 12/13、Ubuntu 24.04/26.04 各 amd64/arm64 adaptive；另 Debian 13/amd64 legacy 1C1G | 9；入口已核对，生命周期待 CI |
| Debian 来源迁移 | Debian 13/amd64/legacy：`0.2.0-rc.4`、`0.2.0-rc.5`、`0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1`、`0.3.1`；Debian 12/amd64/legacy：`0.2.0-rc.5`；Debian 13/amd64/adaptive 无 swap：`0.2.0-rc.4`、`0.3.0` | 9；入口已核对，生命周期待 CI |
| Ubuntu 旧版退出后新装 | Ubuntu 24.04/amd64/adaptive：`0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1`、`0.3.1`；Ubuntu 26.04/arm64/adaptive：`0.3.0-rc.2` | 5；入口已核对，生命周期待 CI；不提供 Ubuntu checkpoint |
| 有限外部 sysctl 接管 | Debian 13/amd64/legacy 1C1G，显式 `ENABLE_SWAP=1 SWAP_MB=1024`；Debian 13/arm64/adaptive，显式 `ENABLE_SWAP=0` | 2；入口已核对，准确制品正常接管生命周期待 CI |

执行入口为 [平台 workflow](../.github/workflows/platform-lifecycle.yml) 和 [VM runner](../tests/platform-vm.py)。ARM 组合沿用原生 ARM runner；public-release 和 frozen-stable020-exit 两个专用模式保持独立，不计入 25 场景。没有扩展为来源×平台×资源全排列，也没有新增旧 schema 3、跨 OS/profile 或冻结 `0.2.0` 直接迁移承诺。

本轮新增或强化的门禁：

- 普通新装及 Ubuntu 新装目标在 apply、重启后均要求 schema 4、准确当前版本、`external_sysctl_takeover` 字段存在且严格为 null；旧来源状态不强加新字段。
- 接管 guest 核对实际 OS/架构/profile，逐阶段核对持久状态与 runner 回执；amd64 要求真实活动的 1 GiB 项目 swap、文件属性/device/inode 与 fstab 登记一致，ARM 要求无项目或其他活动 swap。保留原件及发行版基线完整性、非受管哨兵、重复 apply、500→600→500 重配置、两次真实重启和 rollback 后清理断言。
- [工程 CI](../.github/workflows/shellcheck.yml) 在完整静态入口前根据既有 [来源 pins](../tests/migration-sources.json) 准备六个固定 tag，获取或解析失败即停止；旧消费者测试继续校验准确清单/资产，不接受缺 tag 导致的静默跳过。原有 root 恢复检查另加入接管核心和生命周期模块。

本地检查结果：

| 检查 | 证据与限制 |
|---|---|
| workflow 矩阵与固定来源 | 从实际 YAML 展开并校验 25 个命令，数量为 9/9/5/2，无重复，均通过实际 runner 参数解析；六个本地来源 tag 的 installer/manifest 与既有 pins 匹配；两个 workflow 共 18 个 shell 命令块通过 Bash 语法检查。固定 tag 准备代码仅编译检查，本轮未联网 fetch 或触发 CI；未运行 actionlint。 |
| 接管入口回归 | 最终测试文件 11 项通过，零跳过（2.114 秒），包含两种允许组合、14 种拒绝组合、模式互斥、每阶段实际命令、回执严格类型/字段校验、Ubuntu 0.3.1 来源与既有 dispatch；执行 guest 纯参数段 8 个子场景及实际 jq 状态表达式 18 个子场景。 |
| 新装与 Ubuntu 状态断言 | 提取实际 guest 表达式验证 21 个子场景：四个目标断言各含合法 null、字段缺失、对象、错误版本和错误 schema；另确认真实 0.3.1 来源缺少新字段仍合法。这是断言反例验证，不是 guest 生命周期执行。 |
| ShellCheck 与脚本语法 | 修改的三个 guest 使用 ShellCheck 0.11.0、Bash `-n` 检查通过；runner 与回归模块编译检查通过。 |
| 完整本地静态入口 | 原样执行 `bash tests/static-check.sh`，完整退出 0：360 项 unittest（872.920 秒，24 项 Windows 平台条件跳过），controller 与 10 个生成脚本的全部既有语法/fixture 检查通过。本轮没有移除 discovery 或删减入口；完整运行启动后又将拒绝组合测试的预期集合改为独立常量，最终文件以单独 11 项零跳过复验补齐，不将两个时点写成同一次测试。此结果不替代 Linux/root/PTY/原生 tc 门禁。 |
| 既有实验工具入口 | `bash experiments/htb-aggregate/tests/static-check.sh` 完整退出 0；无新增公网流量或性能试验。 |

完整证据保留在忽略目录 `.tmp/local/matrix-032-20261207/`，断言反例另见 `.tmp/local/sysctl-testplan-032/guest-state-assertions.json`。旧的最终制品重配置中断恢复证据继续见[修复验证](#external-sysctl-032-review-fixes)，本轮没有重复启动客体，也没有将旧 `9dd3...` 正常接管或 `d8bf...` 来源迁移结果改记为 `854a...`。

准备结果须在推送前报告；本轮未提交、推送、创建 tag、发布或连接真实 VPS。完整 Linux/root/原生 ARM 工程结果和上述 25 场景仍待 CI，不能标记为通过。安装器继续保持本地候选限制；在线安装器、固定公开路径和发布后资产回验属于后续发布准备，不包含在本轮测试入口授权中。

<a id="external-sysctl-032-review-fixes"></a>

## 0.3.2-rc.1 评审修复验证（2026-12-06，本轮本地门禁完成）

用户批准修复 CR-01—CR-04 和 schema 3 只读预检 Minor，继续保留 schema 4；不连接真实 VPS、不提交推送或发布。最终运行清单冻结为 `854a2a165add42232c5fa9f953cd54d6bbf6ca009567633b6e73511f6e6d33de`，本节证据与下方较早 `9dd3...` 的正常/故障生命周期分开绑定。

修复包括重配置文件恢复前及参数加载前的外部来源复核、已登记旧/目标文件字节核验、重配置备份和恢复文件同步、提交结果未知时保留备份、接管后源包/diversion/alternatives 归属复查、legacy 空状态入口拒绝新接管原件，以及 schema 3 只读来源限定为 `0.1.0-rc.1`—`rc.11`。具体契约见[设计 §7.4](external-sysctl-takeover-design.md#74-评审修复补充重配置恢复与旧恢复入口)。

| 验证 | 当前结果 |
|---|---|
| CR-03 维护权漂移 | 新增 3 项、21 个子场景：修复前全部失败，修复后通过；verify/repeat/restore 拒绝时源、state、备份和 pending 均未写入。Windows 核心共 47 项，43 项通过、4 项原生条件跳过；最终制品包 Linux/root 47 项通过（17.299 秒、零跳过）。包登记与查询故障为受控注入，未实际修改客体包数据库。 |
| schema 3 与既有 update-preflight | Windows 全模块 16 项通过（113.898 秒）；最终包 Linux/root 新增版本边界单项通过（128.325 秒）。包含明确旧版本只读正例、普通模式拒绝及不匹配/未知版本负例；不是新增写入或迁移许可。 |
| CR-01/02/04 与既有恢复回归 | Windows 完整 lifecycle 模块 24 项通过（272.777 秒、零跳过）；最终包 Linux/root 24 项通过（400.106 秒、零跳过）。新增 6 项覆盖写前拒绝、旧/精确目标/未知字节、已发布状态但提交返回错误时保全并恢复、同步顺序，以及 legacy 新材料拒绝和真正旧状态正例。Bash 组合测试中的内核、队列和部分外部操作仍采用显式替身，原生执行不把替身升级为真实系统故障。 |
| 最终制品原生重配置中断 | 本地 Debian 13 / amd64 / 1 vCPU / 1 GiB 隔离客体完整通过：新接管 apply/verify → RECONFIGURING 持久提交后真实 SIGKILL（137）→ 新增竞争定义后 recover 拒绝（6）→ 按摘要核对并移除自建测试故障 → recover/verify（恢复 500 Mbps）→ rollback → 真实重启及清理检查。拒绝前后 runtime/unmanaged/qdisc/files/identities/service 六组快照逐字节一致，包括 17 项运行值、配置及备份的 inode/mtime/ctime 和服务实例；允许的变化仅为 DEGRADED 及失败诊断记录。接管对象和原件责任未丢失。回滚即时恢复原 17 项运行值、非受管哨兵与 qdisc；重启后原文件和发行版基线字节、属性不变，持久 fq/bbr/15 正确，无受管状态、文件、项目 swap 或测试 shim。 |
| 针对性复审 | 源码、回归断言和最终原生证据复审通过，可关闭 CR-01—CR-04 与 schema 3 Minor；未发现本轮限定范围内剩余 Major。主代理交叉核对共同 guard、恢复写入顺序，并独立读取客体归档比较拒绝/恢复/回滚/最终快照与准确清单、启动标识。schema 4 无新增字段，不扩大已批准接管或迁移边界。 |
| 生成与静态入口 | render `--check`、最终生成 profile/总控/修改的静态入口/新 guest 的定向 ShellCheck 均退出 0。原 `static-check.sh` 除已单独运行的 unittest discovery 外，全部既有检查退出 0（10 个生成脚本）；临时副本仅移除 discovery 并按调用工作目录定位仓库，转换摘要保留。Linux/root 准确 25 项资产、render 及临时 prefix 安装器检查全部通过。没有据此声称完整 unittest discovery 本轮再次运行。 |

本轮主机日志与冻结回执在忽略目录 `.tmp/local/sysctl-fixes-032/`；新客体证据在 `.tmp/local/sysctl-takeover-032/vm/sysctl-fixes-032/`，包括 `final-summary.json`、`reconfigure-recovery.COMPLETED`、原生门禁日志、boot ID 变化回执与 `guest-evidence.tar`。归档 SHA-256 为 `503f1357c99877c3515fad68138f569fd5e27e4aa70d2d898f4d0e44841e5c43`；新 guest SHA-256 为 `96829c7579b19837688b89958ab4b0b7c5bd5d72cb89acc8c3399da80dd68344`。客体重启就绪较慢，串口证明确实持续启动，未重复请求重启、未放宽超时/断言，最终在原观察边界内通过；之后 QMP 优雅关机且主机确认 QEMU 进程已不存在，磁盘保留。

旧缺陷复现保留在 `.tmp/local/sysctl-review-032/`，旧 `9dd3...` 制品与证据单独保全。本轮故障链使用 ENABLE_SWAP=0，未做物理宿主掉电或真实 swap 内核故障；不扩大为完整平台/来源排列、真实 DMIT 镜像、真实 VPS、业务、性能、Linux CI 或发布验收。公开版本和 Git HEAD 未变化。

<a id="external-sysctl-032-local"></a>

## 0.3.2-rc.1 有限接管本地验证（2026-12-05—06，本轮本地门禁完成）

控制输入为[详细设计修订 2](external-sysctl-takeover-design.md)，用户批准本地实现及版本 `0.3.2-rc.1`，保留 schema 4 的版本限定扩展。本轮不连接真实 VPS，不提交、推送或发布；文件、三个键及确认边界见[候选说明](releases/v0.3.2-rc.1.md)。

当前运行资产冻结清单 SHA-256 为 `9dd3e7a26faf3ab84ff233e0f92c17a7a69c542970643d26abc22dc530f99fc6`。完整原始日志、历史失败与修复回执保存在忽略目录 `.tmp/local/sysctl-takeover-032/`；隔离客体证据在其 `vm/evidence/`。下列分层结果不能拼写成“同一次全量命令首次通过”。

| 检查 | 已取得的结果与证据边界 |
|---|---|
| Windows 全量入口与最终改动复验 | `tests/static-check.sh` 在前一冻结 `2fd52...` 完整退出 0：326 项 unittest、24 项平台条件跳过，controller 和 10 个生成脚本检查通过。随后仅修正 jq 数据流校验和对应测试目录隔离；jq 修复阶段 `dfec...` 的 15 项 update-preflight 用例全部通过（102.345 秒），原静态入口除已独立处理的 unittest discovery 外的全部检查再次退出 0。日志为 `static-frozen.log`、`jq-stream-fixed-update.log`、`static-post-unit.log`。 |
| Linux/root 全量与修复验证 | 本地 Debian 13 / amd64 / 1 vCPU / 1 GiB / QEMU TCG 客体，`2fd52...` 全量 326 项运行 1182.463 秒：1 项失败、6 项缺少本地固定 tag 的跳过。失败精确为 jq 1.7 的 `--stream --slurp` 额外空批次导致合法 null 扩展被拒绝；原日志保留。改为 `--stream -n` 加 `inputs` 后，原生最小/完整/空对象前缀正例及普通/转义重复成员负例均得到唯一且正确的结果。最终 15 项兼容复验全部通过（729.134 秒）；原静态入口全部剩余检查亦退出 0，日志 `linux-recovery-gates.log`，临时副本只移除已独立处理的 discovery 行并保留转换摘要。 |
| 原生接管核心 | 上述 Linux 全量中 31 项接管核心用例通过，覆盖真实 root 文件属性、单链接、符号链接、非 root 所有者、xattr、非零有效组及严格 umask、文件/目录同步和临时文件事务；随后增加包查询的反斜杠字面转义及一个用例：最终核心在 Windows 32 项通过、4 项原生条件跳过，最终 Linux/root 32 项复验全部通过（9.526 秒、零跳过），对应 `linux-final-boundary-gates.log`。Windows 对 Linux 元数据与同步的替身仅提供逻辑证据。 |
| ShellCheck 0.11.0 | CI 来源清单加新 guest 共 35 个脚本、10 个提取的 FQ helper 完成检查；发现新 guest 中两条独立 `! systemctl` 断言会跳过 errexit，已改为显式失败退出。修复后 guest、加入重配置后的 guest、故障脚本及最终修改的 profile 均定向退出 0；新 guest 已纳入 CI 清单。没有运行 GitHub CI。 |
| schema 4 与固定旧消费者 | 实际提取本地六个固定 tag 的 profile 原始字节，逐个匹配同 tag 清单后运行旧 validator/rollback：旧正例通过，新候选 null/对象均在写入前拒绝且状态不变。来源为 `v0.2.0-rc.4`、`rc.5`、`v0.3.0-rc.2`、`v0.3.0`、`v0.3.1-rc.1`、`v0.3.1`；另有固定 HTB/TCP 恢复消费者拒绝测试。这是实际资产函数级证据，不是六个旧版完整主机生命周期。 |
| 发行版窄例外定向测试 | Windows 核心 42 项通过（4 项原生条件跳过），控制器 18 项全部通过；随后有界复审发现晚加载符号别名可被 realpath 去重掩盖，已将有效别名限定为 `/usr/lib` 与 `/lib` 同名路径，新增两项定向回归通过（当前核心总数 44 项）；包含包/摘要/属性/排序/计划封装反例、恢复写前拒绝、合法包注释更新、确认后新增基线不能追认；state 无新增基线字段。最终冻结 `9dd3...` 原生核心 44 项与控制器 18 项全部通过，无跳过（`linux-baseline-final-gates.log`）；包括真实 late symlink 拒绝及 `/lib` 同名别名接受，25 项资产摘要、render 与 Bash 语法检查同时通过。 |
| 正常接管生命周期 | 最终 `9dd3...` 在原生 Debian 13 / amd64 / 1C1GiB 上完整通过：用户原样 DMIT 样本、普通预检拒绝、显式计划及一次确认、apply/verify/重复 apply、第一次真实重启、T15 重配置 500→600→500、rollback、第二次真实重启。核对原件字节、接管对象及备份不漂移，17 项即时原运行值恢复，panic/IPv6 哨兵不被整文件重载，最终无 DVT 状态、残留受管文件或项目 swap；发行版基线字节与 uid/gid/mode/nlink/type 全程不变。`sysctl-takeover.COMPLETED`、`normal-progress.json`、`apply.log`、`after-reboot.log` 与重启回执为证据。 |
| 进程中断及突然关闭恢复 | 最终 `9dd3...` 真实 SIGINT/TERM 自动回滚、SIGKILL 后持久 pending 对账和手动回滚通过；新增竞争定义与部分 pending 均在资源写入前拒绝并保留现场。源恢复 rename 注入失败时 DVT 文件保留；成功重试观察到先恢复原件，再删除 DVT 文件。`fault-signals.log` 为证据。在同步的 TRANSFER_PENDING 断点强制结束准确核对身份的本地 QEMU 后，已确认新 boot ID、持久 state 摘要一致，并成功回滚恢复原件、17 项原运行值、qdisc 和非受管哨兵；发行版字节及属性保持不变，状态与 pending 均清理。`fault-power-resume.log`、`faults-signals.COMPLETED`、`faults-power.COMPLETED` 及 `final-vm-summary.json` 为证据。不把进程中断或虚拟机进程终止等同物理宿主掉电。 |
| 0.3.1 来源迁移 | 固定来源安装器、清单及 25 项运行资产按仓库 pins 校验。前一冻结 `d8bf...` 的实际迁移已完整通过：0.3.1 apply/重启/verify → prepare → 旧版恢复 → 真实重启 → 目标 apply → 第二次重启 → null 扩展 verify → 目标 rollback → 再次重启 clean；两次未重启 continue 均拒绝，`migration031.COMPLETED` 为完成回执。初次 prepare 被 Windows 打包产生的目标脚本 0666 模式拒绝；仅修正摘要匹配测试文件模式后重试通过。该证据绑定 d8bf，后续窄例外与主控摘要显示修复不在这次实际迁移中；最终候选另做原生接管与恢复。来源边、恢复前预测和 checkpoint 的局部回归已进入既有 unittest。 |

新增可复用正常生命周期入口如下，仅适用于可丢弃客体：

```bash
python3 tests/platform-vm.py --platform debian13 --arch amd64 \
  --resource-profile legacy --sysctl-takeover
```

本轮在 Windows 使用忽略目录中的本地 QEMU 适配执行同一 guest；SSH 仅绑定 localhost。完成后通过 QMP 优雅关机，磁盘及证据保留。该测试镜像不是 DMIT 的真实厂商镜像，样本来源为用户回执。正常流程包含实际 swap 创建和清理；进程/突然关闭故障脚本使用 `ENABLE_SWAP=0`，不能据此宣称真实 swap 故障验收。Bash fixture 另覆盖 swap 创建登记窗口、SWAP_RETAINED、RESTORED 后失败、cleanup-ready 缺备份及未知材料保全。

失败历史未丢弃：早期候选 fixture 缺必填扩展、工作中清单与生成物失配、fstab 原子替换失败遗留临时文件、guest 清理断言、jq 1.7 数据流差异、包查询路径反斜杠转义，以及原生发行版 `50-default.conf` 导致严格版接管拒绝，分别保留原日志；发行版例外经用户批准、先补设计条件再实现。修复只扩大或恢复断言能力，没有放宽准入或恢复门禁。

**未验证边界：** 不把 T01–T17 全部标记为通过。P1–P8 的关键逻辑断点有分层故障注入，但未在每个持久写入微点逐一执行真实信号或断电；没有物理宿主掉电、全部文件系统组合、真实 swap 内核故障或并发压力矩阵。其他平台/架构的新接管未开放，既有九组新装及全来源迁移发布矩阵尚未对本候选重跑。真实 DMIT 文件属性/持续生成者、真实 VPS、代理业务、性能、Linux CI 和公开发布均未验收；原版本证据不替代新候选。

<a id="stable-031-candidate"></a>

## v0.3.1 正式候选验证（2026-12-02）

用户已授权正式v0.3.1发布、真实代表主机灰度及中英文README更新。目标以不可变v0.3.1-rc.1的修复为基线，仅推进版本和公开RC1来源迁移；旧tag/Release/资产不改写。固定候选与来源范围见 [v0.3.1说明](releases/v0.3.1.md)。

- **准确工程验证：通过。** 固定运行提交 `f4d4d97dfc4410bde100811e8ac69e4fb9947a68` 的 [Linux CI](https://github.com/alieismy/vps-tuning/actions/runs/46831779083) attempt1 成功：常规 Python251项（7项非root条件skip），sudo TCP恢复22/22、迁移19/19、含原生ACL的profile恢复19/19零skip；安装器、原生HTB及ShellCheck0.11.0通过。Windows完整入口251项（20项平台条件skip）及实验入口通过，不能替代Linux/root证据。双语命令块一致、82个Bash块语法及348个本地引用检查通过；27项冻结资产与提交逐字节相同。
- **隔离门禁：21项通过（20首轮＋1复验）。** [平台run46831779197](https://github.com/alieismy/vps-tuning/actions/runs/46831779197)覆盖9新装、8Debian迁移、4Ubuntu退出新装；21份成功原件核对准确版本、profile、配置意图、重启与恢复。首轮Ubuntu26.04 ARM64的rc.2退出后重启发生BOOT/UEFI设备等待超时并进入emergency，目标尚未apply；udev启动滞后，但缺少该次fstab直接摘要和udev事件轨迹，具体根因未证明。相同镜像/QEMU/源流程的既有成功支持一次非确定性设备发现假设复验：仅该job重跑一次后通过，5次启动均挂载两分区、4次重启与全部恢复断言通过；没有改运行代码、期限或豁免断言。全部22份artifact（含失败原件）及对应job日志均核对API大小/摘要/checkout，按20份attempt1及1份attempt2建立索引；首轮失败不抹去、不记为首次全通过。
- **边界。** schema4、17项受管sysctl、BBR+fq、BDP和非持久HTB不变；既有内核swap异常、断电和真实多接口故障注入边界不因版本推进消失，不新增公网性能campaign。

<a id="stable-031-real-host"></a>

## v0.3.1 代表主机灰度（2026-12-02）

用户明确选择此前完成0.3.0验收的Debian13/amd64、2vCPU、约939MiB、debian13-adaptive、无swap代表主机，并授权本轮迁移与必要重启。准确冻结27项资产与运行提交 `f4d4d97dfc4410bde100811e8ac69e4fb9947a68` 逐字节一致。

- **写前资格与保全：通过。** 来源0.3.0/schema4/VERIFIED，25项安装运行资产、5份受管文件和17项生效值匹配；没有swap和未完成迁移。准确来源严格verify通过；树外root-only来源bundle、state、原qdisc、fstab和受管文件恢复归档已下载，逐项核对摘要、属主和模式。厂商sysctl文件原本不存在，按缺席保留。
- **执行排序与证据边界。** Linux/root/ACL、9组新装及8组Debian迁移准确原件全部通过后，选定Debian灰度与Ubuntu26.04 ARM旧版设备发现失败的唯一一次隔离复验并行。该失败在旧版退出后、目标apply前，不能记为0.3.1通过；完整发布仍等待全部21组闭合。Debian13 0.3.0 adaptive来源另核对了相同1000/200/auto/无swap意图、17原值、qdisc和迁移历史，未以其他平台替代该来源。
- **来源退出及第一次重启：通过。** PREPARED固定公开来源与目标profile、工具、恢复清单及来源state；checkpoint归档已下载校验。旧版rollback退出0，即时和新启动后各16项现场检查通过：17原始值、完整mq及两个fq_codel叶、受管文件及状态树清理一致，fstab不变。第一轮SSH重连成功，systemd running。
- **目标应用及第二次重启：通过。** 同一checkpoint按冻结意图preflight/apply，目标0.3.1/schema4/VERIFIED；保持1000Mbps、RTT200ms、BDP1/1、auto-clamped30769152 bytes和无swap。第二次重启后严格x-ui服务verify通过，checkpoint达到COMPLETE并释放active登记。三份非空唯一boot ID证明两次实机重启，两个重连均为systemd running；完整阶段历史、恢复清单和源/目标摘要绑定已另行归档校验。
- **技术终点与入口：通过。** 15:59:43（Asia/Singapore）完成最终25项检查：17项实际配置、原值保存、mq两fq叶、5受管文件摘要、x-ui/Xray实际NOFILE65536、无内核OOM或异常服务重启。用同一固定bundle切换全局dvt入口至0.3.1，25项安装资产和manifest逐项匹配，state字节不变，没有重复apply。
- **客户端业务：用户报告通过。** 用户本轮确认新建连接、少量传输、断开后重连及必要面板操作均正常；与代理采集的技术结果分开记录。
- **正常使用观察及最终回执：通过。** 16:00:13–16:30:16（Asia/Singapore）实际1802.728秒，7份系统样本全部通过：boot/state、17项配置、完整qdisc和受管文件无漂移，x-ui/Xray及NOFILE正常，无内核OOM、异常服务重启或新增swap。终点再次用已安装全局dvt严格verify退出0，state字节不变，并通过25项现场检查。用户明确确认全程正常、无新增异常；技术采样与用户业务报告分别成立。完整来源、PREPARED、COMPLETE及终点归档留存；原SSH密钥/hash/ACL未变，临时身份副本已移除。该有限窗口不证明长期稳定或性能收益。

<a id="stable-031-public-release"></a>

## v0.3.1 固定发布与公开回验

2026-12-02 17:02（Asia/Singapore），[v0.3.1](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.1) 已公开为非Draft、非Pre-release的正式版并设为Latest。annotated tag固定于 `e079ad22c5d9866ae0d70c1a358ca3b6a5bd3801`；27项资产仍为真实灰度使用的同一冻结运行字节。

- **发布身份与准确CI：通过。** 发布提交的 [push CI 46844299342](https://github.com/alieismy/vps-tuning/actions/runs/46844299342)、[PR CI 46844307686](https://github.com/alieismy/vps-tuning/actions/runs/46844307686) 以及 [tag CI 46845570775](https://github.com/alieismy/vps-tuning/actions/runs/46845570775) 均首次成功。tag的实际checkout为e079ad22；251项常规测试（7项非root条件跳过）、root TCP22/迁移19/profile恢复19（含原生ACL，零跳过）、安装器、原生HTB complete/int/term和ShellCheck0.11.0原始日志已核对。
- **公开制品：27/27通过。** Git对象、冻结灰度材料、上传前字节、草稿及公开API名称/大小/SHA-256逐项匹配；全部27项从无认证固定URL下载并核对实际字节。原24个Release的身份/正文/资产元数据及全部旧tag引用不变；只新增v0.3.1及其annotated tag引用。公开资产不含私有主机材料或本地归档。
- **公开路径隔离回验：首次通过，原始归档已核验。** 准确tag/e079ad22的 [run46847114066](https://github.com/alieismy/vps-tuning/actions/runs/46847114066) attempt1仅执行public-release与参数互斥检查，其他4项矩阵按设计跳过。Debian13/amd64、KVM/1C1024MiB/legacy客体完成公开安装，installer/manifest匹配固定发布字节；来源0.3.0与目标0.3.1分别显式只读update，前后state、默认wrapper、current、qdisc及17项sysctl不变。迁移达到COMPLETE，17项原值、完整网络意图和1024MiB项目swap保持；目标rollback即时恢复及state清理通过。runner执行3次重启，保存3个非空唯一boot ID，未另存最终verify的boot ID。四阶段日志、完成标记、准确checkout、镜像与来源pins已核对；原ZIP93146字节、SHA-256 `836cb93782175f07f5e24316d811bca0ba0b261f304a028e0284ec238c9c3021` 与GitHub元数据一致。本组补齐公开分发与0.3.0来源路径，其他承诺来源沿用各自固定来源及同一目标字节的隔离证据，不扩为全来源公开重跑。
- **默认分支集成。** [PR #57](https://github.com/alieismy/vps-tuning/pull/57) 已合并为 `38aa84e81b7e809d436cdb2486e1441e601a903d`，完整Git树与发布提交相同。[master主CI 46845523563](https://github.com/alieismy/vps-tuning/actions/runs/46845523563) 首次成功且准确checkout与上述完整测试日志已核对；[master平台矩阵46845523489](https://github.com/alieismy/vps-tuning/actions/runs/46845523489) attempt1的9组新装、8组Debian迁移和4组Ubuntu退出新装全部成功，另3项按条件跳过，未重跑。21份新run原始ZIP的API大小/摘要/head、准确来源/镜像/目标资产、状态与配置意图、恢复和启动证据及21份job日志均已核验；27项运行字节与发布及灰度一致。Debian归档保留3个唯一boot ID，最终verify ID未另存；Ubuntu26.04跨启动tcp_rmem沿用既有同boot内核探针对照，其余16项跨启动与17项即时恢复分别成立。本轮首次全通过不抹去候选运行的原始失败，也不证明其具体根因。
- **评审和证据边界。** PR #57最后一次实际CodeRabbit分析指向fc60b855，发现的历史0.3.0操作链接已固定到docs-v0.3.0.2；后续e079ad22检查为NEUTRAL/限流、未执行分析，不计为机器人评审通过，最终文档增量已独立核对。公开Release正文、tag和资产保持发布时固定内容；本节在master接续记录发布后验证，不改写固定发行物。私有回执保存于 `.tmp/local/stable031-20261202/`；真实VPS观察与长期、故障注入、性能边界仍按前述记录成立。

<a id="stable-030-public-release"></a>

## v0.3.0 正式发布与公开路径验收（2026-12-01）

用户已明确接受[R1–R3处置](releases/v0.3.0-release-readiness.md#剩余风险与建议处置)，并授权在`136a296a7786cfcea88d173f0e71737fa94359f2`创建v0.3.0 tag、发布27项固定制品和设为Latest。只执行这次发布及既定公开路径回验，不合并默认分支或继续操作真实VPS。

- **发布身份与工程门禁：通过。** [正式Release](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.0)为非Draft、非Pre-release且为Latest；annotated tag精确指向批准提交。发布前[准确提交CI 46615029893](https://github.com/alieismy/vps-tuning/actions/runs/46615029893)及[tag CI 46617684206](https://github.com/alieismy/vps-tuning/actions/runs/46617684206)均attempt1成功，静态/PTY、222项主回归（216通过、6项非root跳过）、root恢复22项/迁移14项、原生tc/HTB及ShellCheck执行通过。原生24/24样本eligible但分析仍为INSUFFICIENT_EVIDENCE，不构成吞吐或业务收益结论。
- **公开制品：27/27通过。** 上传前逐项匹配批准Git对象及冻结资产；草稿内核对27项名称、大小和GitHub SHA-256，公开后从无认证固定URL下载全部27项并比对字节摘要。运行字节仍为189c84c冻结对象；旧20个公开Release、333项资产及全部旧tag引用不变。Release未上传私有回执、主机材料或本地bundle压缩包。
- **公开路径隔离回验：首次通过且原始归档已核验。** [运行46618790610](https://github.com/alieismy/vps-tuning/actions/runs/46618790610) attempt1固定在v0.3.0/136a296，只有public-release和参数互斥检查执行，原全矩阵及冻结0.2.0专项按设计跳过。Debian13/amd64、KVM/1C1024MiB/legacy客体完成公开安装，固定installer/manifest匹配发布字节；来源rc.5及目标0.3.0分别显式`update --target v0.3.0`，检查前后state、默认入口、current、qdisc及17项sysctl完全不变。固定来源迁移达到COMPLETE，配置意图、1GiB项目swap及17项原值保留，目标自身rollback/state清理和17项即时恢复通过。四阶段日志和完成标记完整；runner实际执行三次重启，保存三个非空唯一boot ID，未另存最终verify ID，不声称四个持久启动标识。原始ZIP大小93611字节、SHA-256 `5105e94872f0ea272b12f3fbe028d2963eb015913a5d83ea4620c982cb613cb8`与GitHub元数据一致，准确checkout、镜像和来源pins已复核。此一组补齐公开分发与0.2→0.3显式跨线链，其他承诺来源仍沿用此前各自固定来源及相同目标字节的隔离证据，不作全来源公开重跑承诺。
- **证据与边界。** `.tmp/local/stable030-public-release-20261201/`保存授权状态、公开历史快照、tag/Release身份、27项无认证下载及摘要、准确CI日志和隔离回验材料；原有33行未提交备忘保持原文且不纳入提交。G1–G5证据及本次风险接受保持有效；本次固定发布、公开下载和隔离回验完成，G6闭合。无新增延期事项；真实内核swap/多接口故障注入与历史HTB根因继续按已接受限制保留。

<a id="stable-030-candidate"></a>

## 0.3.0 候选准备阶段历史记录（2026-12-01）

用户已批准以公开0.3.0-rc.2为基线，将首次正式目标调整为0.3.0。候选准备阶段授权方案同步、迁移兼容、制品准备及现有开发分支提交推送与Linux/隔离验证，当时不操作真实VPS或公开发布；后续获授权的代表主机只读盘点及限定0.2.0退出后新装准备另见[独立记录](#frozen-020-exit-fresh-validation)，具体方案随后获用户批准并完成[实机技术验收](#stable-030-real-host)，业务与观察结果单独记录。基线HEAD为 `bdf1355f0ef0e1d9a364e7099d2532b19df1aa69`，运行制品提交为 `189c84c4498c3f1735d54f888729a13828d01050`，已完成准确Linux与16组隔离验证并冻结候选；尚未创建tag。固定制品与剩余实机清单见[候选说明](releases/v0.3.0.md)。

- **本地验证：通过适用检查，保留平台跳过。** `tests/static-check.sh`完整退出0：生成一致性、222项主回归（204通过、18项因Windows环境条件跳过）、控制器及十份profile的语法/静态/恢复反例通过。实验静态入口退出0；ShellCheck 0.11.0按当前CI清单检查33个脚本与10份生成helper通过。新增只读升级预检定向回归10/10通过。27项候选资产、25项manifest、安装器pin、目录bundle及压缩包逐文件一致；工作流明确9新装+5个Debian迁移+2个Ubuntu退出后新装。文档本地链接和Bash示例语法通过。首轮定向测试的fixture缺失STATE_PROFILE与负例诊断断言已修正，未放宽运行版本/所有权门禁；全量入口在修正后首次通过。跳过项及原生tc/root/PTY不计为本地通过，须由Linux门禁补齐。
- **准确Linux主CI：首次通过。** 运行资产提交 `189c84c4498c3f1735d54f888729a13828d01050` 的[主CI 46582713288](https://github.com/alieismy/vps-tuning/actions/runs/46582713288) attempt 1成功。222项主回归中216通过、6项非root跳过由后续root恢复22项和迁移14项补齐；安装、rc.18、原生tc/ShellCheck实际执行。六个低速样本issues为空，正常/INT/TERM采集、账本和恢复检查通过；正式样本24/24 eligible，但分析为INSUFFICIENT_EVIDENCE，不构成性能或业务验收。历史单次HTB窗口失败本轮未复现，根因仍未确认，阈值未变。
- **九组新装：首次9/9通过且归档核验完成。** [平台运行46582713223](https://github.com/alieismy/vps-tuning/actions/runs/46582713223)中的九组guest均成功；准确提交、原始ZIP摘要、固定镜像、完整阶段日志/完成标记、两次真实重启、四份阶段state及重配置输入已经复核。九组17项即时恢复完整；七组跨启动17项一致，两组Ubuntu26.04使用其他16项与同次启动只读探针对照tcp_rmem，完整qdisc节点/选项恢复通过。amd64 adaptive为KVM/4C4G，ARM64为TCG/2C1536MiB，不冒充ARM64的4C4G实测。受管文件/项目swap清理由实际成功的guest断言证明，没有额外保存每个最终文件的独立stat快照。
- **固定来源路径：首次7/7通过且归档核验完成。** 同一[平台运行46582713223](https://github.com/alieismy/vps-tuning/actions/runs/46582713223) attempt 1的五组Debian迁移及Ubuntu24.04 amd64/26.04 ARM64退出后新装全部成功，连同九新装为16/16；public-release按设计跳过。七份原始ZIP摘要/大小、准确提交/镜像、固定来源pins、完整job日志的checkout SHA与所有阶段标记已复核。Debian checkpoint均COMPLETE，state/恢复清单和目标资产摘要、冻结网络/swap意图、17项原值通过；三次runner重启与三个已持久非空boot ID分别记录，不把未保存的最终verify ID当作第四个证据。目标rollback成功、state清理及17项即时比较由成功阶段证明，没有新增独立的全量swapon/fstab/qdisc清理快照。两个Ubuntu客体分别保存五个非空唯一boot ID，支持四次重启；旧版/目标各自即时17项与root队列恢复、清理断言通过。24.04跨启动17项一致，26.04其余16项一致且tcp_rmem分别与来源退出后、目标退出后的同boot只读探针精确相等；目标原值等于本次fresh apply前新基线，网络意图保持2000Mbps/RTT100/explicit16MiB/无swap。Ubuntu路径不计为自动checkpoint迁移。本轮两个工作流均首次成功，未重跑、未修改阈值或用例以获取通过。
- **迁移范围。** Debian rc.4/rc.5/rc.2同profile→0.3.0 checkpoint；Ubuntu rc.2为旧版恢复退出后新装，不属于自动checkpoint迁移。rc.6仅保留代码兼容。0.2.0/未公开rc.1、跨OS/profile不在直接迁入范围。
- **实机与发布：未执行。** 一台代表主机的准确候选技术/业务验收、至少30分钟实际正常使用、正式风险处理决定和G6公开闭环仍待；旧0.2.0实机结果不能覆盖此候选。无新增公网性能campaign或逐台迁移要求。
- **证据保留。** `.tmp/local/stable030-candidate-20261201/` 保存本轮开始前备忘、状态记录、检查日志及候选回执；现有未提交内容保持原文。原公开tag/Release及冻结资产未修改。

<a id="frozen-020-exit-fresh-validation"></a>

## 冻结0.2.0限定退出后新装0.3.0（2026-12-01）

用户已批准继续使用选定代表主机，补齐限定的旧版退出后新装契约、一组隔离验证及现有开发分支提交推送。27项0.3.0运行资产仍固定为189c84c的原字节；0.2.0自动checkpoint直迁继续拒绝。范围仅为Debian13/amd64、debian13-adaptive、2CPU/约1GiB、无swap、单默认路由接口且恢复证据完整。控制合同见[实施契约](stable-migration-design.md#frozen-020-exit-fresh)，维护步骤见[迁移指南](migration.md#frozen-020-exit-fresh)。上述准备之后，用户批准具体维护方案，已完成[实际维护与两次重启的技术验收](#stable-030-real-host)；业务/观察及公开发布保持独立。

- **来源只读资格：已确认。** 选定主机实际运行0.2.0；24项安装资产匹配原冻结清单，5项受管文件摘要匹配，17项原始sysctl齐全、当前配置与17项内核读回一致。原mq根/两fq_codel叶快照与state摘要绑定、覆盖当前唯一默认接口；当前两叶为fq。无活动swap、项目swap路径及fstab项目项；没有活动迁移登记或重配置。x-ui/Xray运行，实际NOFILE soft/hard均65536。state、boot ID、17项sysctl及qdisc采集前后未变；保存的VERIFIED属于已有状态，本轮未执行DVT verify、迁移、安装或重启。
- **恢复与业务前提：用户报告具备。** 用户确认云恢复点、独立控制台及业务备份已具备，当前客户端正常。本轮未独立验证快照可恢复性、控制台登录、业务备份内容或客户端传输，不把用户确认记为自动运行验收。
- **固定来源材料：已准备。** 从固定Git提交提取26项完整来源资产，核对安装器/清单固定摘要和清单内24项内容；它是未公开0.2.0来源包，没有Release URL。目标27项与原冻结回执一致；未回写旧版恢复/安装缺陷。
- **新增隔离验证：完整通过且原归档已复核。** [定向运行46600322635](https://github.com/alieismy/vps-tuning/actions/runs/46600322635) attempt1成功，准确测试提交为 `7d0a176e7bcadc15ea894a0df593901293df33c2`。原ZIP的GitHub摘要、大小、准确提交、固定来源pins和Debian13镜像均核对通过；KVM/2C1024MiB、测试user网络固定IPv4。五个非空唯一boot ID支持四次实际重启；来源与目标各自即时和跨启动17项原值精确恢复，原生veth显式mq100根/两fq_codel叶的完整队列、parent、handle和选项恢复通过，受管期间两叶均为fq。目标新原值等于退出重启后本次fresh apply前基线，network完整意图保持1000Mbps/RTT200/auto-clamped31686656字节/无swap；该字节值只属于测试客体，不回写实机。旧版普通rollback、受管state/目录/文件及swap/fstab清理、独立目标preflight/apply、第二次重启核验后才切全局入口、目标普通rollback及再次重启恢复均通过，五阶段日志和两层COMPLETED齐全。原16组复用原准确证据，没有重跑；该追加一组不证明云NIC或mq0原生、真实代理业务、长期稳定或性能。
- **失败过程与检查边界。** [首轮46598780708](https://github.com/alieismy/vps-tuning/actions/runs/46598780708)在source安装前的测试路由unit失败，未保存足够journal确认具体语句；随后仅将该测试user网络固定IPv4并补全失败诊断，IPv6 RA不写成已证明根因。[第二轮46599535860](https://github.com/alieismy/vps-tuning/actions/runs/46599535860)的来源安装/重启/普通恢复已通过，比较器因定向tc JSON省略dev而KeyError；只在snapshot绑定明确查询接口，显式冲突仍拒绝，完整比较器原文不变。真实失败JSON恢复对照及错误接口/队列/叶类型反例均已回归；前两份失败归档完整保留，没有放宽sysctl/qdisc恢复断言。
- **准确Linux CI与本地检查。** [主CI46600295429](https://github.com/alieismy/vps-tuning/actions/runs/46600295429)在相同7d0a176提交的attempt2成功。attempt1仅因固定iperf3下载HTTP618退出、未进入原生tc；原URL本地重新下载后摘要与既有pin一致，按暂态下载故障假设仅原样重试一次，未修改版本/摘要/阈值。最终静态、222项主回归（216通过/6非root跳过）、root恢复22项/迁移14项、原生tc与ShellCheck均通过。早前997b1b4及608adf6主CI也成功，不能替代准确末次提交。新增入口的Bash/Python/ShellCheck、无效参数写前拒绝、工作流互斥及文档本地链接/代码块检查通过。两次自动全矩阵运行46598747145/46599505269在本轮只需新增一组的范围下取消，不计为通过。收尾只更新文档，测试与27项运行字节不变，Linux/VM证据绑定上述准确提交。
- **证据位置与门禁。** `.tmp/local/stable030-host-inventory-20261201/` 保存只读盘点；`.tmp/local/stable020-exit-030-20261201/` 保存固定来源bundle、准备状态和后续CI证据。原私钥及ACL未改，受限临时SSH副本和空目录已删除。G4仅推进至只读资格盘点，准确目标实机技术/业务、G5至少30分钟真实正常使用及G6发布仍未完成。

<a id="stable-030-real-host"></a>

## 0.3.0 代表主机实机技术验收（2026-12-01）

用户确认具体维护方案后，按授权完成选定Debian13/amd64、2CPU/约939MiB、无swap代表主机的“固定0.2.0普通退出→第一次重启→冻结0.3.0全新应用→第二次重启→严格服务核验→切换全局入口”。技术验收于16:26:56（Asia/Singapore）完成；这是本次准确0.3.0运行证据，不是沿用旧版结果，也没有生成checkpoint COMPLETE。未操作其他VPS、创建tag/Release或进行公网测速。

- **写前保全与固定身份。** 现场状态与已确认盘点一致，来源24项安装资产、5项受管文件、17项原值及原qdisc摘要核对通过。独立root-only目录保全verify前后state、原qdisc、5项受管文件及fstab，归档下载到本地后核对8项文件的摘要/属主/权限。`/etc/sysctl.conf`原本不存在且provider transfer为NOT_REQUIRED，记录缺席状态；没有创建或改写该文件。固定旧版严格verify成功，来源26项和目标27项完整包在上传前及主机上核对，目标运行资产仍为189c84c冻结字节。
- **旧版退出与跨启动恢复。** 普通rollback退出0，未启用purge或swap；即时及第一次重启后17项原值全部精确匹配，5项受管文件和state目录清理，fstab保持原摘要。真实云网卡的mq0原快照/两个fq_codel队列恢复通过：即时mq根变为可寻址major1、叶句柄由内核分配，按既有mq规范化比较队列集合及全部选项；target/interval即时读回比快照各小1微秒，符合原有±1微秒量化容差，其余选项一致。重启后再次通过完整比较，未放宽生产恢复条件。
- **目标全新应用与两次重启。** 独立prefix的固定目标preflight/apply均退出0，新state达到0.3.0/schema4/VERIFIED；其17项original_sysctls及绑定qdisc采用第一次重启后的全新基线。保存1000Mbps、RTT200ms、固定1/1系数、auto-clamped30769152字节和无swap意图，与来源相同。apply前后及两次重启共三个非空唯一boot ID，两个重启均重新建立SSH并达到systemd running；此处只声称实际执行的两次重启。
- **严格技术验收与入口。** 第二次重启后使用固定目标和`PROXY_SERVICE_UNITS=x-ui.service REQUIRE_PROXY_SERVICE=1`严格verify退出0。17项读回等于受管配置，默认接口的mq两fq叶及fq unit正常，x-ui/Xray实际进程均运行且NOFILE soft/hard均65536；当次启动未发现内核OOM，x-ui NRestarts为0。同一完整bundle随后切换全局入口至0.3.0，25项已安装运行文件和manifest核对通过，安装前后state摘要不变，没有重复apply。资源感知缓冲提示为预期auto-clamped说明，不作为性能测量结论。
- **采集修正与证据边界。** 首次跨启动外部采样仅读取主线程children，未列出Xray；后续同一服务cgroup只读诊断确认Xray实际运行，采集改为覆盖服务cgroup的全部进程后通过，首份失败采样与诊断保留，不据该首份样本认定业务停机。没有重启业务或改变产品代码来消除该采集问题。此主机尚未执行目标自身回滚或故障注入；该范围的证据仍来自准确隔离验证，不能称为生产恢复演练。
- **证据与剩余门禁。** 私有`.tmp/local/stable030-host-maintenance-20261201/`保存授权状态、树外恢复归档、各阶段命令输出/退出码、五阶段断言、三次启动身份和完整远端证据包；不提交主机标识、凭据或业务数据。临时SSH密钥副本及空目录已删除，原文件与ACL未改，恢复材料继续保留。G4技术部分通过；用户随后确认固定节点连接/传输/重连及必要面板操作的业务检查通过，这是用户报告，未由代理独立操作客户端。G5正常使用窗口为16:34:24–17:04:27（Asia/Singapore），实际持续1802.78秒；七份服务端采样全部通过，state/受管文件/17项参数/qdisc未漂移、无swap/内核OOM/服务异常重启，x-ui/Xray及NOFILE保持正常，终点23项核验通过。用户确认整个窗口持续使用正常、无异常。G4/G5据此完成，客户端结果属于用户报告，未由代理独立操作；有限窗口不证明长期稳定或性能提升。G6风险处置、独立发布决定及公开路径回验仍未完成。

<a id="rc2-030-release-validation"></a>

## 0.3.0-rc.2 预发行验证（2026-11-30）

`v0.3.0-rc.2` 已于2026-11-30 17:27:53（Asia/Singapore）公开为 [Pre-release](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.0-rc.2)，未设 Latest，未操作真实 VPS。运行制品提交为 `5d5cfbb05143eda3c334805367a3dd00f25facd2`；tag指向冻结提交 `6826c8e407601ef49bd2d7eefa7bccd84e20be6e`，两者27项运行资产逐字节一致。版本范围、固定摘要和迁移限制见[发布说明](releases/v0.3.0-rc.2.md)。

- **本地门禁。** 原 `tests/static-check.sh` 完整退出0，219项测试中201通过、18项因Windows条件跳过；实验静态入口通过，ShellCheck 0.11.0检查32个脚本和10份生成helper通过。生成一致性、25项manifest、安装器固定摘要、文档链接及工作流结构均通过；未把平台跳过计作成功。
- **Linux主CI。** [运行资产46385120371 / attempt 2](https://github.com/alieismy/vps-tuning/actions/runs/46385120371/attempts/2)、[冻结提交46386960085](https://github.com/alieismy/vps-tuning/actions/runs/46386960085)和[准确tag 46389530196](https://github.com/alieismy/vps-tuning/actions/runs/46389530196)全部成功，后两次均首次通过。每次219项主回归中213通过、6项非root跳过由后续root恢复22项和迁移13项补齐；安装、rc.18、原生HTB正常/INT/TERM、账本与恢复、ShellCheck均实际执行。原生CLI完整运行24/24正式样本eligible，但本例netns不可观察default_qdisc，分析仍为INSUFFICIENT_EVIDENCE，不构成性能或业务验收。
- **首次失败与一次复现检查。** 运行资产CI的attempt 1在原生低速窗口失败：第5个2Mbps样本sender为5.001296秒、receiver为5.253173秒，超过既有0.25秒容差，测量被正确拒绝。相关实现、用例和工作流与此前通过的bcfc1a2完全相同；保留完整失败日志后，仅对该失败作业作一次不改条件重跑。attempt 2六个低速样本issues为空，原失败位置receiver为5.049444秒；冻结提交与tag CI也未再现。原因尚未确认，没有修改阈值或宣称已修复；同类失败再次出现须定向诊断，不能连续重跑放行。
- **九新装与四迁移。** [平台运行46385120367](https://github.com/alieismy/vps-tuning/actions/runs/46385120367)首次13/13成功，无重跑，普通push按设计跳过发布后public-release作业。全部13份归档的GitHub摘要、准确提交、固定镜像、阶段日志与完成标记、真实客体重启、17项sysctl及qdisc恢复均已复核。四迁移还核对来源state摘要、恢复清单不漂移、冻结配置意图、目标profile/迁移器摘要与COMPLETE；adaptive无swap迁移的9个检查点通过。Ubuntu26.04的tcp_rmem恢复仍采用已记录的同次启动探针对照，未放宽为任意默认值。
- **公开制品。** 草稿阶段及公开后均核对27项上传资产的名称、大小和GitHub SHA-256。公开后无认证下载全部27项，与tag导出的文件逐字节一致，25项manifest及installer固定摘要链通过；旧仓库名的installer/manifest地址均经两次重定向得到HTTP200且字节一致。既有19个Release、306项资产及37条tag引用保持不变；新Release为prerelease、非draft、非Latest。
- **公开在线回验。** [单组Debian13运行46390850425](https://github.com/alieismy/vps-tuning/actions/runs/46390850425)从准确tag手动触发，首次通过；仅public-release执行，普通guest/migration按设计跳过。归档摘要、固定镜像和rc.5来源pins通过；客体无认证下载的installer/manifest与tag字节一致，全部25项安装文件校验通过。独立prefix安装后，新旧两个controller的显式update均通过，前后source state、默认wrapper/current、qdisc和17项sysctl不变。真实rc.5→rc.2迁移达到COMPLETE，冻结意图/恢复清单/目标资产摘要通过，5000Mbps、RTT100、explicit 16MiB缓冲及1024MiB项目swap意图保持；三次真实客体重启及目标自身回滚断言通过。此证据覆盖本次公开路径及该组合，不替代真实VPS业务验收。

本轮证据位于 `.tmp/local/rc2-release-20261130/`：`candidate-receipt.json`、三次成功CI及首轮失败日志、`platform-result.json`、`artifact-verification.json`、`public-release-verification.json`、`public-download/verification.json`、`public-vm-result.json`、`public-vm-verification.json`及14份隔离归档。文档收尾不改变tag或27项运行资产。真实VPS、客户端业务、稳定使用观察与首次正式版G4/G5/G6保持独立；下方历史证据不由新版本回写。

## 工程自查后的开发修订（2026-11-30）

后续改动自检在 `bcfc1a21e9b26bbc1f8c8e4a5e7996c5ab3012b6` 补齐悬空固定 swap 链接的写前拒绝，新增 Linux 原生回归。[本次主 CI](https://github.com/alieismy/vps-tuning/actions/runs/46376993122)全部成功：219 项主回归中 213 通过、6 项非 root 跳过由后续 root 恢复 22 项及迁移 13 项补齐，新增原生链接用例已实际执行；安装、rc.18、原生 tc/netns/iperf3 与 ShellCheck 成功。[本次隔离运行](https://github.com/alieismy/vps-tuning/actions/runs/46376993026)首次 13/13 成功，九组新装和四组迁移及全部归档复核通过，无重跑或断言调整。详细反例、文档补正及证据边界见[自检补正](engineering-audit-2026-11-30.md#改动自检与补正2026-11-30)。文档收尾保持 27 项运行资产不变；下列 `65ad1fa` / `12fa907` 结果保留首次修复的历史效力。

开发提交 `65ad1fa798609b77e08d9ab127ebe047308448ba` 修复了 swap 所有权/失败恢复、swap 查询错误传播、多接口 qdisc 快照和安装器目录发布竞争，证据及验证边界见[工程自查记录](engineering-audit-2026-11-30.md)。十份生成 profile 与安装器字节已变化，11-26 的 Linux CI/VM 记录只证明当时的准确资产，不能继承为本轮通过。

本次[Linux 主 CI](https://github.com/alieismy/vps-tuning/actions/runs/46370790619)已在该准确提交成功：218 项主回归中 212 通过、6 项因非 root 条件跳过，随后 root 恢复 22 项及迁移 13 项无跳过通过，补齐前述 root 用例；完整静态、安装、rc.18、原生 tc/netns/iperf3 与 ShellCheck 成功。[平台隔离运行](https://github.com/alieismy/vps-tuning/actions/runs/46370790513)首次运行 13/13 成功，九组新装及四组迁移均完成，未重跑或放宽断言。13 份归档的 GitHub 摘要、准确提交、镜像、状态、重启门禁、原值恢复与固定迁移资产已经复核；一组 legacy 新装与三组 legacy 迁移补齐真实 swap 正常生命周期。详细证据及尚未覆盖的真实内核故障注入见自查记录。该提交保持开发修订效力，不允许同版本覆盖已有安装，不构成公开发布或真实 VPS 验收。

只读 Git 对象比较确认，相关缺陷函数也存在于本地公开 rc.5 tag 和 0.2.0 发布准备 ref。未调查现网是否触发，未改公开/冻结资产或真实主机。下方已完成的历史测试事实保持原义，正式发布前须处置这些已知缺陷及其唯一版本/验证要求；G4/G5 业务与 G6 发布缺口不会因本轮本地修复关闭。

<a id="ubuntu2604-development"></a>

## Ubuntu 26.04 后继开发候选（2026-11-26）

用户批准的 `0.3.0-rc.1` 新装适配已完成工程与隔离功能验证，未公开发布，不扩大下方已冻结0.2.0的支持或验收范围。运行制品提交为 `21cd9998af809eb8281e4f92beebb0d613358737`，测试修订提交为 `0d6baa850ec3dc3734bc770e765e60c391adf2ed`（27项安装制品不变），范围与安装限制见[开发候选说明](releases/v0.3.0-rc.1.md)。

- 本地生成一致性、Bash语法、ShellCheck、10个profile静态检查通过；207项测试中17项按Windows环境跳过。平台选择9项通过，迁移契约13项中5项需Linux/root；文档链接、diff格式与新增内容隐私检查通过。
- [Linux主CI](https://github.com/alieismy/vps-tuning/actions/runs/45795150805)在测试修订提交上通过：207项测试中6项按条件跳过，另外以root运行恢复22项与迁移13项、安装生命周期、原生tc隔离流量与固定ShellCheck检查。
- [平台生命周期](https://github.com/alieismy/vps-tuning/actions/runs/45795150884)最终13组成功：Debian12/13、Ubuntu24.04/26.04的amd64与ARM64共8组adaptive新装，加Debian13 amd64 legacy新装1组；Debian固定来源rc.4/rc.5迁移4组（含rc.4 adaptive/无swap）。新装覆盖安装、apply、幂等、重配置、两次真实客体重启、verify与回滚；迁移继续核对来源固定资产、意图和17项恢复原值。

| Ubuntu26.04客体 | 虚拟机资源与执行方式 | 输入与实际缓冲 | 结果 |
| --- | --- | --- | --- |
| amd64 | KVM，4vCPU、4096MiB | 2000Mbps、200ms，auto 67108864 bytes（64MiB） | 完整新装生命周期通过 |
| ARM64 | TCG，2vCPU、1536MiB，`max,pauth-impdef=on` | 2000Mbps、200ms，auto-clamped 47218688 bytes | 完整新装生命周期通过；不是4C4G ARM硬件或性能验收 |

两组均完成10000Mbps重配置及恢复2000Mbps，实际运行Linux7.0.0-43、systemd259.9；stat/readlink/install/chmod/chown/sha256sum为uutils0.10.0，cp/mv为GNU9.7，未替换镜像默认工具。最低384MiB仍只是资源输入门槛，本轮不证明Ubuntu26.04在该内存能完成实际生命周期；2000Mbps输入也不构成2Gbps吞吐验收。

**失败记录与接续。** 首轮两个Ubuntu26.04客体的即时回滚均17项精确一致，但跨启动的内核tcp_rmem默认上限变化32字节，使旧断言失败。测试修订增加只读启动探针，以同次启动默认值精确核对该项，其他16项跨启动比较、17项即时回滚和全部文件/队列恢复断言保留，详见候选说明。修订轮12组直接通过，Ubuntu26.04 ARM64在探针完成后的第二次启动等待BOOT/UEFI设备超时，进入emergency mode；同一提交仅重跑失败任务一次后成功，其他12组沿用同一提交的成功结果。没有修改代码、延长期限或放宽断言；该启动超时未在此次重跑复现，不能据此证明TCG是唯一原因或真实云启动稳定性。

**归档与边界。** 13份最终归档逐项核对GitHub SHA-256、提交、镜像pin、COMPLETED标志、版本、boot ID、网络意图、17项原值和队列恢复；迁移还核对checkpoint COMPLETE及固定来源摘要，adaptive迁移9个无swap检查点全部通过。原失败日志、候选27项回执与最终证据保存在 `.tmp/local/ubuntu2604-adaptive/`。0.2.0冻结bundle的26项摘要全部不变。未连接或变更真实VPS，未创建tag/Release；Ubuntu跨OS迁移、0.2.0受管状态迁入0.3.0、新平台真实云业务/性能均未覆盖，0.2.0原业务与发布门禁保持原记录。

<a id="current-fleet-baseline"></a>

## 当前部署基线（2026-11-24）

用户于 2026-11-24 确认：`vps-doc/providers` 中除 Oracle、AWS 外的 VPS 均已重新安装 `v0.2.0-rc.4`，包含执行 apply 和重启后 verify。按当前手册清点为 VMRack 四台、VMISS 两台、YunYoo、EUGameHost、DMIT 各一台，共九台；链式代理指南引用已有主机，不另计实例。该结论为用户确认的运行基线，本轮未取得逐台新部署的 state、脚本摘要、boot ID 或严格代理/客户端验收归档。旧部署的 rc.2 恢复来源、原值和 checkpoint 不自动适用于重装后的部署。

| 主机组 | 手册资源及套餐输入 | 当前证据 |
| --- | --- | --- |
| VMRack 四台 | 1C1G/500 Mbps、1C2G/500 Mbps、1C1G/5000 Mbps、2C2G/500 Mbps | rc.4 apply 与重启后 verify：用户确认；具体 profile/qdisc 待只读盘点 |
| VMISS 两台 | 1C2G/200 Mbps、1C1G/200 Mbps | 同上；手册为双栈业务 |
| YunYoo | 1C1G/200 Mbps | 同上；手册为单栈 IPv4 业务 |
| EUGameHost | 1C1G/1000 Mbps | 同上；手册为单栈 IPv4 业务 |
| DMIT | 1 vCPU、1 GB RAM、20 GB 存储、1000 Mbps；用户本轮补充 | 同上；手册允许双栈或仅 IPv4 出站，实际选择待盘点 |

手册共同目标为 Debian 13/amd64、原生 systemd 的 3X-UI/Xray；手册声明不替代本机 OS、架构、业务版本和拓扑读回。Oracle、AWS 未纳入2026-11-24的上述九台基线，不据此推断其安装版本，也不因此取消产品已有 Ubuntu/ARM64 平台支持。用户后续单独指定的AWS Lightsail已完成下方记录的正式候选技术验收，不改写原九台基线。rc.5 仍为当前公开预发行版；现网版本与发布版本分别记录。

<a id="stable-release-gates"></a>

## 首次正式版验收基线（2026-12-01 目标同步）

用户已批准首次正式目标从旧冻结0.2.0调整为0.3.0，按[修订方案](stable-release-plan.md)以公开rc.2为基线准备。2026-11-24撤销T1–T10逐台实机门槛的决定继续有效；下方历史候选、实机和发布记录保留原版本效力。生产操作和公开发布仍分别授权。

| 门禁 | 范围与通过条件 | 当前状态及缺口 |
| --- | --- | --- |
| G1 支持与契约 | Debian12/13、Ubuntu24.04/26.04、x86_64/aarch64、原生systemd、实际BBR/fq及可恢复拓扑；1–10000Mbps。分开说明新装、迁移、业务与性能证据 | 正式目标、方案和兼容合同已同步；0.2.0/未公开rc.1与跨OS/profile不直迁；不扩为任意发行版、容器或复杂路由 |
| G2 工程与隔离生命周期 | 准确正式候选通过现有静态、PTY、安装/root恢复、原生tc、ShellCheck、生成和摘要检查，完成九组新装及受影响来源生命周期 | 本地与Linux准确结果见[本轮记录](#stable-030-candidate)；准确Linux及九新装、五个Debian迁移、两个Ubuntu退出新装首次通过，16份归档核验完成；证据绑定189c84c，不借用旧rc.2结果 |
| G3 RC→正式版迁移 | 承诺来源通过固定资产、完整性、配置意图冻结、恢复、重启、目标应用/验证和失败接续；Ubuntu退出后新装按独立合同验证 | 五组Debian均达到COMPLETE；两个Ubuntu退出后新装、四次重启及目标恢复通过；配置/原值及完整性证据核验完成，不作全排列或自动Ubuntu迁移承诺 |
| G4 代表性现网验收 | 先只读盘点一台来源受支持、恢复条件清楚、正常业务基线稳定的主机；准确候选迁移/重启、严格服务、管理可达性、真实客户端连接/传输/重连通过 | 代表主机已完成[准确0.3.0退出后新装、两次重启和严格技术验收](#stable-030-real-host)；实际客户端连接/传输/重连及必要面板操作已由用户报告通过，和代理直接采集的技术证据分开记录；G4完成。没有固定2–3台、九台全迁或所有平台云主机要求 |
| G5 恢复与稳定使用 | 隔离环境覆盖普通回滚、适用purge、重配置及迁移失败接续；代表主机业务通过后至少30分钟实际正常使用，记录起止及无可归因漂移、OOM、异常服务重启/业务故障 | 准确候选隔离恢复已通过；代表主机16:34:24–17:04:27正常使用观察的七份系统采样及终点核验通过，用户确认全程正常无异常，G5完成。正常业务机不承担故障注入；有限窗口不证明长期稳定或性能提升 |
| G6 发布与维护 | 版本、双语文档、迁移/恢复入口、固定tag/资产、必需CI一致；已知限制处理明确。公开后校验下载、安装、显式跨线update及承诺迁移路径 | 27项运行资产与完整bundle/压缩包及回执已冻结，准确工程/隔离验证通过；实现已提交推送开发分支，文档收尾按准确HEAD Checks核验。G4/G5已完成；用户已接受R1–R3并授权本次正式发布，tag/Release/Latest、27项公开下载与准确tag CI均通过；[公开路径隔离回验](#stable-030-public-release)首次成功且原始归档核验完成，G6闭合。旧公开资产保持不变 |

G2的VM证据支持实际测试的平台功能范围；G4只支持实际主机和业务组合。只有隔离证据不能解释实质拓扑/业务差异时增加代表主机，不以Oracle/AWS或Ubuntu/ARM64云验收作为默认前提。最低资源与输入边界按受影响风险使用现有fixture/隔离验证；未覆盖项明确限制或处理决定。

测量执行、预算、拒绝无效样本和恢复行为需要工程证据；policer拐点、吞吐提升、持久HTB及高流量研究不属于默认发布门禁。rc.2单次低速窗口失败根因仍未知；保持既有阈值，若准确正式检查复现失败须诊断，不以连续重跑放行。真实内核故障注入缺口与替身证据分别说明，不能写成已完成实际故障验收。

<a id="stable-020-freeze"></a>

## 正式 0.2.0 未发布候选冻结（2026-11-26）

冻结实现为 `8ac7ed2d317a4c3ddf303df76d06e878ca397841`；[候选说明](releases/v0.2.0.md)维护安装器/清单/本地包摘要及制品边界。冻结时完成候选工程和隔离验证；后续首台实机技术验收见下方记录。尚无正式tag/Release或客户端业务验收。

- [主 CI 45749936888](https://github.com/alieismy/vps-tuning/actions/runs/45749936888)成功：206 项主回归（非 root 跳过 6 项）、22 项 root 恢复、13 项 root 迁移测试、安装、PTY、原生 tc 和 ShellCheck。新增四个测试调用当前真实迁移器 CLI，保留真实锁/活动登记/摘要/phase；profile 为故障替身、boot ID 模拟，sysctl 仅读取。覆盖来源 rollback 非零后 state 保留/消失接续、apply 无 state/残留 APPLIED 后合法退出重试、严格 verify 非零接续和后期退出目标不能重新 apply；不冒充生产掉电或代理业务测试。
- [平台 CI 45749936885](https://github.com/alieismy/vps-tuning/actions/runs/45749936885)11/11 全部成功，准确绑定上述提交。11 份归档均下载并校验 GitHub 大小与 SHA-256，归档中目标版本为 0.2.0/VERIFIED；迁移器与目标 profile 摘要匹配冻结 bundle。

| 作业范围 | 已核验证据 |
| --- | --- |
| 七组新装 | Debian 12/13、Ubuntu 24.04 的 x86_64/aarch64 adaptive，加 Debian 13 x86_64 legacy；实际架构、两次 boot ID 变化、17 项 sysctl 与 qdisc 回滚/再次重启恢复符合既有断言；客体安装、幂等、重配置与回滚完成 |
| Debian 13 rc.4/rc.5 fixed 与 Debian 12 rc.5 fixed 三组迁移 | 固定公开来源、5000 Mbps/100 ms、rc.4 auto 与 rc.5 explicit buffer、1024 MiB 项目 swap 保留；来源安装后重启及两次迁移重启完成；COMPLETE、目标自身 rollback、17 项来源/重启后/目标原值一致 |
| Debian 13 rc.4 adaptive 一组迁移 | 2C/1G、1000 Mbps/200 ms、auto、disabled swap；9 个检查点无实际 swap、项目 swap 文件或 fstab 条目；参数/profile/17 项恢复基线保持，COMPLETE 与目标自身 rollback 完成 |

旧 schema 1、旧来源资产及其证据保留，不由上述结果扩大历史迁移范围。rc.6 来源分支保留但未公开、未端到端验收，不作为已验证公开承诺；Ubuntu/ARM64 迁移未新增验收范围。实际云内核、网卡和代理业务仍以[首台实机方案](first-host-migration-acceptance.md)的当日检查和用户验收为准。用户后续选定的 Lightsail 主机属于原九台之外的样本，不重写原九台部署基线。

本地完整功能检查已执行；可选本地 ShellCheck 收尾因既有 fixture 的 PATH 自赋值报 SC2269，保留非零结果，未放宽规则。按 CI 方法重新提取九份未改写生产 helper 后 ShellCheck 通过，官方 Linux ShellCheck 也通过。详细限制及归档位置见项目备忘。

<a id="stable-020-first-host"></a>

## 首台 Lightsail 实机技术验收（2026-11-26）

用户授权只执行DVT升级、既有受管系统配置及只读服务验证；两次重启由用户手动执行。未操作代理配置、数据库、证书、客户端或云恢复，未运行公网测速。恢复点为用户确认完成的迁移前手动快照，未由代理核验或演练；DVT备份及分阶段checkpoint已离机保存并校验。

| 项目 | 实测结果 |
| --- | --- |
| 来源与目标 | Debian13/amd64、2vCPU/约939MiB；rc.4/schema4/VERIFIED → 冻结提交 `8ac7ed2d317a4c3ddf303df76d06e878ca397841` 的0.2.0/schema4/VERIFIED |
| 固定制品 | 候选26项文件逐一匹配冻结回执；COMPLETE后安装同一bundle，安装目录24项运行资产及manifest匹配，绝对入口 `/usr/local/bin/dvt --version` 为 `controller=0.2.0 release=v0.2.0` |
| 迁移与重启 | 原checkpoint依次到达两次重启门禁及COMPLETE；三个不同boot ID证明两次实际重启，活动登记已释放，未重建事务或手改状态 |
| 参数与基线 | `debian13-adaptive`、1000Mbps、200ms、auto-clamped、30769152 bytes保持；来源17项原值=第一次重启后系统基线=目标保存原值 |
| 无swap | 来源、来源退出、第一次重启后、目标应用后、第二次重启后均无活动swap；后续检查无项目swap文件/符号链接及fstab swap项，SwapTotal=0，目标state created=false/size=0 |
| 服务与入口 | 最终迁移严格verify及新入口独立严格verify均成功；BBR/fq和受管队列核验通过，fq unit enabled/active/Result=success；x-ui active，LimitNOFILE soft/hard=65536，严格验证包含实际Xray子进程运行证据；SSH重新连接成功 |
| 内核变化 | 原运行6.12.116，首次重启启用已安装且默认选中的6.12.118，第二次保持6.12.118；用户明确接受，代理未安装内核或修改引导。此结果不能独立归因于DVT或证明性能收益 |
| 时间与证据 | 首次受管写入16:04:41，最终技术验收16:14:13（Asia/Singapore），两者相隔9分32秒；这是操作时间，不是实测业务中断时长。私有归档 `.tmp/local/lightsail-020-acceptance/final-evidence/` 保存最终日志、状态、boot ID、checkpoint和摘要，公开文档不记录地址或凭据 |

当前结论仅为“首台DVT实机升级及技术验证通过”。客户端连接/传输/重连、面板业务操作和至少30分钟正常使用观察未执行，不记为通过；G4的业务部分、G5稳定使用和G6公开发布继续保留。无新增产品延期或扩大主机矩阵。Windows打包权限造成的prepare首次拒绝已通过root属主及文件权限修正解决，未改变冻结字节，拒绝及接续证据均保留。

<a id="coverage-summary-20261031"></a>
<a id="measurement-explanation-011-release"></a>

## rc.6 开发候选验证（2026-11-25）

实施与完成记录见[项目备忘](project-memo.md)，契约见[迁移实施设计](stable-migration-design.md)。W0 只读入口为 `tools/collect-migration-inventory.sh`，尚未在原九台 VPS 执行；另有用户本轮指定的 AWS 主机只读样本，见下文。本地候选不是已发布版本，不能借用 rc.5 的 CI 或真实运行记录填为 PASS。

- 新迁移函数与参数反例：`tests/test_stable_migration.py`；其中 root 归属/互斥测试须在 Linux sudo 运行。
- 历史 schema 1：`tests/fixtures/migration-rc5.sh` 为公开旧工具固定副本，旧恢复与 rc18 fixture 继续核验它；不表示当前新版接受所有历史来源。
- 真实来源迁移：`tests/platform-vm.py --migration-source ...`，固定 installer/manifest 摘要在 `tests/migration-sources.json`。Debian13 amd64/1C1G 覆盖 rc.4 的 auto 缓冲与 rc.5 的 explicit 缓冲，Debian12 amd64/1C1G 覆盖 rc.5 兼容；均以 5000 Mbps 作为配置输入，不发送公网测速流量。来源安装后一次重启，迁移两次重启，再核验目标回滚。
- 现有七组新装测试保留；新增路径触发条件已包含 migrator 和资产清单。ARM64 迁移未新增验收承诺。

候选实现 `bb42344a3951fe1ac01a0bc50bebe9b4bb98f93d` 的 [Linux 主检查](https://github.com/alieismy/vps-tuning/actions/runs/45428196095)与[平台生命周期](https://github.com/alieismy/vps-tuning/actions/runs/45428196235)均通过。主检查包括 202 项主回归（2 项 root 用例由后继 sudo 入口覆盖）、22 项 root 恢复、9 项迁移专项、安装、PTY、原生 tc/ShellCheck。平台 10/10 项通过，七组新装归档复核目标 rc.6/VERIFIED、架构、两次重启及 17 项 sysctl 恢复；三组迁移归档复核完整基线、参数和 swap 保留，均 COMPLETE，完成真实重启和目标回滚。初轮发现的 rc.5 只读预检白名单遗漏已修复，未跳过失败场景。

后继 `dc73690` 仅修正 W0 采集服务名和记录，其[主 CI](https://github.com/alieismy/vps-tuning/actions/runs/45431380963)通过；安装资产与上述实现一致。详细来源和归档位置由[项目备忘](project-memo.md)记录。正式目标 0.2.0 尚未冻结，其自身制品与迁移验证仍为 G2/G3 后续门禁。

**额外 AWS 只读样本。** 用户另行指定现有低负载主机并授权只读盘点，未纳入原九台基线或授权迁移。实际为 Debian13/x86_64、2 vCPU/约 939 MiB RAM、rc.4/debian13-adaptive、1000 Mbps/200 ms/auto-clamped，无 swap。状态记录 VERIFIED，17 项原值与完整 TCP 三元组、qdisc 快照及受管文件摘要核对通过；fq 服务 enabled/active/success，实际 mq + 两个 fq 子队列，x-ui/Xray 运行时 NOFILE 65536，盘点前后 state 摘要一致。没有执行 profile verify、迁移、重启或客户端业务测试。对应 adaptive/无 swap 场景已补充下述隔离证据；实际迁移前仍须确认保持无 swap 的策略、控制台、备份、业务基线和维护授权。

### 2026-11-26 adaptive / 无 swap 迁移补证

测试提交 `60f919db83d08103709bb1b956eabd9ac6a83e81` 在原平台矩阵增加 Debian13/amd64、2 vCPU/1024 MiB、固定 rc.4 来源的 adaptive 迁移。新增作业在[平台运行](https://github.com/alieismy/vps-tuning/actions/runs/45739042135)通过；同一提交的[Linux 主 CI](https://github.com/alieismy/vps-tuning/actions/runs/45739042130)通过，本轮完整 CI 状态见[项目备忘](project-memo.md)。运行资产未改变。

- 显式 `--swap-policy disabled`；1000 Mbps、200 ms RTT、auto-clamped 模式及来源计算的缓冲值 31686656 bytes 均保持，profile 始终为 `debian13-adaptive`，来源/目标 VERIFIED，checkpoint COMPLETE。
- 完成来源安装后重启、两次迁移重启及目标自身 rollback；未重启时的 continue 拒绝及 COMPLETE 重入继续核验。9 个阶段检查点确认运行时无 swap、无项目 swap 文件/符号链接、无 fstab swap 条目；来源/目标 state 均为 created=false、size=0、active=false。
- 来源 17 项原值、首次迁移重启后基线和目标保存的原值规范化一致，目标自身 rollback 后实际 sysctl 恢复通过。新归档已下载并独立复核上述状态与参数。
- 客体实际可用内存约 967 MiB、内核 `6.12.107+deb13-amd64`，与只读 VPS 的可用内存和 cloud 内核不同；不要求两者自动缓冲数值相同。客体无代理业务，不复刻 AWS 网卡或云环境，不证明实际主机迁移、服务业务或生产稳定性。

## 2026-10-31 离线解释工具 0.1.1

用户已授权将[最小覆盖摘要方案](tcpfit-minimal-adoption-plan-2026-10-31.md)推送并发布为独立源码 Pre-release。此次从干净主线 46f0c4e 提取解释器、测试和相关文档；此前工作区的运行代码修复及其原生验收不包含在此源码制品中。主程序 rc.4、安装资产、分类器和恢复实现保持。

本地实现与自检已通过 29 项解释器回归、8 个合成冻结归档的前后 JSON 对照（仅工具版本变化）、32 个源文件摘要不变，以及生产计划/共同 analyze 的 240 个纯函数组合和 18 个中文/JSON 入口检查。补充入口覆盖实际 HTB 分析后处理、恢复失败、reference 漂移、细扫中止、缺核心文件与旧计划解码失败。版本由本地 0.1.1-dev 转为 0.1.1 后，按发布候选重新执行工具回归、生成及文档检查。

发布已完成：[PR #44](https://github.com/alieismy/vps-tuning/pull/44) 合并为 `30d5ca4063274ae06a1c8497db745f2c3257b419`，annotated tag 对象为 `cb9d8447b7ae995baca1720db6566800c76f3bfc`，解引用到该提交。[合并 CI](https://github.com/alieismy/vps-tuning/actions/runs/41197058699)与[tag CI](https://github.com/alieismy/vps-tuning/actions/runs/41197087932)通过；主 Python 154 项 `OK (skipped=1)`，root 限定恢复用例由后继 sudo 20 项入口覆盖，静态、PTY、安装/迁移、隔离 HTB 和 ShellCheck 通过。

固定 ZIP 的 132 个文件逐 Git blob 相等，重复制包相同；大小 1707132 bytes，SHA-256 `eafed801458ba5965760ca508107e80c70f57e2689c5ffd76b41f8363c2a54c7`。Windows 无 .git 的中文/空格解包路径通过 29 项工具测试、生成及 24 项运行摘要检查，8 个合成归档的 32 个源文件保持；实际 PowerShell 说明命令通过。三个草稿资产的 GitHub digest 校验后公开为 [0.1.1 Pre-release](https://github.com/alieismy/vps-tuning/releases/tag/measurement-explanation-v0.1.1)，不设 Latest；随后无认证下载与本地制品逐字节一致，下载 ZIP 的 29 项测试通过。此前 17 个 Release 的记录和资产标识/摘要保持。实际主程序版本选择函数仍选 rc.4。制品、CI 日志、回验与输入范围回执保留于 `.tmp/local/measurement-explanation-release-20261031/`，公开下载及命令见[发布说明](releases/measurement-explanation-v0.1.1.md)。

现有完整 Linux CI 按原 workflow 运行，不因独立工具发布扩大平台生命周期矩阵。历史真实归档目录在当前本地不可用，此次没有新增真实报告回读、VPS、公网性能、业务收益或可靠 policer 识别验收。0.1.0 的四轮真实回读保持其历史版本边界。

<a id="rc2-fleet-acceptance"></a>

## 历史 rc.2 五台迁移与基本业务验收（2026-10-11）

本节保留当时五台部署的验收结果，接续下方开发、发布及单台历史记录。VPS-02 于 2026-10-09 完成验收，其余四台于 2026-10-11 完成；各轮经过保留在[项目阶段备忘](project-memo.md)。重装后的当前状态见[当前部署基线](#current-fleet-baseline)，本节不证明新部署仍使用原恢复材料。

| 编号 | 提供商 | 档位／带宽 | 来源版本 | 最终受管版本／入口 | TCP 恢复来源 | 迁移／状态 | 严格 x-ui 验证 | 基本业务验收 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| VPS-01 | VMRack | 1C1G／500 Mbps | 0.1.0-rc.11 | 0.2.0-rc.2 | replacement | COMPLETE／VERIFIED | 通过，零警告 | PASS_USER_CONFIRMED |
| VPS-02 | YunYoo | 1C1G／100 Mbps | 0.1.0-rc.12 | 0.2.0-rc.2 | replacement | COMPLETE／VERIFIED | 通过，零警告 | PASS_USER_CONFIRMED |
| VPS-03 | VMRack | 1C2G／500 Mbps | 0.1.0-rc.16 | 0.2.0-rc.2 | replacement | COMPLETE／VERIFIED | 通过，零警告 | PASS_USER_CONFIRMED |
| VPS-04 | VMISS | 1C2G／200 Mbps | 0.1.0-rc.12 | 0.2.0-rc.2 | historical | COMPLETE／VERIFIED | 通过，零警告 | PASS_USER_CONFIRMED |
| VPS-05 | VMISS | 1C1G／200 Mbps | 0.1.0-rc.17 | 0.2.0-rc.2 | replacement | COMPLETE／VERIFIED | 通过，零警告 | PASS_USER_CONFIRMED |

本次范围为 Debian 13 x86_64、1C1G／1C2G、100／200／500 Mbps 的五台既有部署。基本业务验收指用户逐台确认面板、真实代理业务和重新连接正常，不含并发性能、吞吐收益或长期稳定性结论。

- **证据来源。** VPS-02 的完整回传运行材料、资产和恢复归档经过本地摘要核验，后续业务确认另行记录；第二次重启由阶段序列、固定脚本和完成日志支持，最终 boot ID 未单独归档。其余四台依据用户回传的逐阶段输出、两次重启检查、COMPLETE/VERIFIED 和已安装入口严格验证，以及明确业务确认；未取得同等完整下载归档，也未由 Agent 独立远端复测。两类证据均按实际层级记录，不补造原始材料。
- **恢复来源。** VPS-04 使用同主机、同部署的历史原文件及用户确认的历史连续性；其余四台使用明确接受的 replacement，新恢复基线标记为 `historical_originals_recovered=false`。五台目标 state 保存的完整 TCP 原值均为 `4096 131072 6291456` / `4096 16384 4194304`，与各台第一次重启后、目标应用前的实测一致；数值相同不改变来源语义，也不代表当前调优缓冲上限。
- **保留材料。** 原始 state、逐台计划、恢复归档、迁移 checkpoint 及系统／业务备份继续保留在私有位置。公开文档只记录脱敏结论，不保存主机地址、私有绑定或业务配置。
- **完成边界。** 五台迁移、入口和基本业务验收已闭合。旧版回滚及新版本安装成功不等于 rc.2 普通卸载、所有重配置／故障恢复场景或整机还原演练均已实机验证；五台结果也不能填满下方 T1–T10 历史矩阵或替代其他平台证据。

<a id="current-validation-gates"></a>

## 当前门禁与历史矩阵的适用范围

| 工作范围 | 判据与当前状态 | 后续处理 |
| --- | --- | --- |
| 历史五台 rc.2 升级 | 当时的固定资产、恢复、迁移和基本业务确认已完成 | 保留历史证据；当前重装状态见[部署基线](#current-fleet-baseline) |
| 发布后文档收尾 | 当前验收记录、中英文入口、发布／验证指针一致，历史状态可辨，文档检查通过，运行资产不变 | 只更新相关文档；本地检查与后续提交／CI 状态分别记录 |
| rc.5 版本交付 | PR/主线/tag CI、Linux PTY、root 恢复、七平台归档、Pre-release 与 26 项公开回验通过，见[rc.5 发布验证](#rc5-release-validation) | 未新增 rc.5 实机迁移、业务或性能验收 |
| rc.4 版本交付 | 固定制品和平台证据见[rc.4 发布验证](#rc4-release-validation)；本轮新增用户确认的新部署基线 | 重新安装不等于历史跨版迁移、全部恢复场景或性能验收 |
| rc.3 版本交付 | 固定制品和七组平台记录已完成，见[rc.3 发布验证](#rc3-release-validation) | 保留历史范围，不再据此描述当前主机版本 |
| 首次正式版 | 按[新验收基线 G1–G6](#stable-release-gates)映射候选、隔离环境和代表性实机证据 | T1–T10 发布门槛已撤销；新门禁未完成，不将 rc.5 直接改为正式版 |
| 性能、判据与整形研究 | 需要可复现症状或明确研究／性能主张、独立环境、预算和停止条件 | 按默认验收路径的研究边界处理；判据校准维持[已延后决定](knee-calibration-design.md#131-延后决定) |
| 长期稳定性与整机还原演练 | 本次无完整验收证据 | 单独确定观察或演练范围，不作为已闭合迁移的补做指令 |

下方历史表中的 T 编号不是当前 VPS 编号，不能按顺序或相同规格直接对应。旧结果保持原版本和证据层级；新候选在 G1–G6 下补充记录，不继续回填已退役的 T1–T10 表。

<a id="rc5-release-validation"></a>

## 0.2.0-rc.5 代理 VPS 评审修复（2026-11-23）

范围见[rc.5 说明](releases/v0.2.0-rc.5.md)。用户明确授权 PR、合并、tag 和 Pre-release；本节记录已核验的后继结果，不改写历史版本证据。

- **本地门禁：** 首轮实施自检的完整静态入口通过（185 项 Python：173 通过、12 平台跳过），追加 29 项校准回归、HTB 实验静态入口、38 项 ShellCheck、生成及摘要通过。发布评审整改后另行通过 profile 11 项、预算 10 项、恢复 10 项中 9 项（1 平台跳过）、基线恢复 22 项中 20 项（2 平台跳过）；最终全量由下方 Linux CI 验证。两个新增测试文件按仓库规则统一 LF，语法树保持；运行摘要重新生成并核验。
- **Linux CI：** 受测 head `e4f437d235e2a636f225c7d1c987479674168ff6` 的[push CI](https://github.com/alieismy/vps-tuning/actions/runs/45150198843)及[PR CI](https://github.com/alieismy/vps-tuning/actions/runs/45150208593)通过。193 项 Python 中 192 项通过、1 项 root 限定跳过；另以 sudo 执行 22 项基线恢复测试全部通过。8 项 Linux PTY、7 个来源迁移 fixture、原生 tc 隔离 HTB 及 ShellCheck 通过。
- **平台生命周期：** [平台 CI](https://github.com/alieismy/vps-tuning/actions/runs/45150198919)绑定 `e4f437d235e2a636f225c7d1c987479674168ff6`，七组及下载归档核验通过。受测 head 与合并提交同 tree；重复主线平台作业 45163411375 已取消，不记为通过。 覆盖 Debian 12/13、Ubuntu 24.04 的 x86_64/ARM64 和 Debian 13 x86_64 legacy。归档验证 rc.5/schema 4/VERIFIED、架构、apply 与 rollback 后两次 boot ID 变化、17 项 sysctl 及 qdisc 恢复。属于隔离客体全新安装生命周期证据。
- **评审：** CodeRabbit 在 ee19931 完成实质评审；有效问题已修复并补回归，6 个行内线程已闭合。未知临时文件自动认领建议不采用，改为明确保全/核对/迁出指引；普通清理中断和信号预算结算另行修复。最终 e4f437d 的再次自动评审因额度限制为 NEUTRAL，不计为复审通过；独立反例复核及针对性回归已完成。
- **合并与 tag：** [PR #47](https://github.com/alieismy/vps-tuning/pull/47) 合并为 `f645be4c83b8a3c650a4c2c748ef8190ae2a27bc`，tree `2f6fec7aa440267afcda84237762da83ae97a243` 与受测 head 一致。[主线 CI](https://github.com/alieismy/vps-tuning/actions/runs/45163411701)和[tag CI](https://github.com/alieismy/vps-tuning/actions/runs/45163466983)通过；annotated tag 对象 `9a9f048ebfc653314c8ff428c85fbf25b5b85cde` 解引用到合并提交。
- **公开发布：** [v0.2.0-rc.5 Pre-release](https://github.com/alieismy/vps-tuning/releases/tag/v0.2.0-rc.5)不设 Latest，公开时间 `2026-11-23T11:21:54Z`。26 项公开下载与固定 tag blob、GitHub digest 和大小一致，24 项清单和安装器摘要链通过，固定源码恢复工具摘要已绑定；旧仓库 installer/manifest HTTPS 重定向字节一致。原 18 个 Release、280 项资产、35 条 tag refs 不变，新增仅 rc.5 Release 及两条 tag refs。
- **未验证与风险边界：** 无真实 VPS、存量迁移、3X-UI 3.11.0 客户端业务、长期稳定性或 2 Gbps 吞吐新验收。外部 root 在清理检查后并发写入时可能保留新材料但丢失部分事务文件；checkpoint 并发互斥和 fq 开机证据按评审限定结论保留。五台既有主机继续 rc.2。固定 tag 的候选文档保留发布前时间点，主线后继文档补充公开事实。

<a id="rc4-release-validation"></a>

## 0.2.0-rc.4 菜单版本兼容引导（2026-10-13）

范围见 [rc.4 说明](releases/v0.2.0-rc.4.md)。用户已授权验证通过后发布 Pre-release；本轮完成合并、固定 tag、公开发布和资产回验。日期按 Asia/Singapore。

- **缺陷复现：** 修改前新增 controller 断言，rc.2 VERIFIED 状态的默认选择实际为 `selected=status:1`，期望为本地 `diagnose`，明确失败。修改后将菜单版本不一致独立于状态默认项处理，且不修改底层拒绝契约。
- **本地门禁：** `bash tests/static-check.sh` 返回 0，controller、生成一致性、语法和摘要链检查通过；141 项 Python 测试运行完成，11 项因宿主条件跳过（含 8 项 Linux PTY），不能计为实际 PTY 验证。Markdown 相对链接与锚点、UTF-8/LF 和 diff 检查通过。
- **Linux CI：** 受测 head `e03531f9bd7bdb31118f1a0b93b0b12b94ae4d80` 的 [PR CI 38337747393](https://github.com/alieismy/vps-tuning/actions/runs/38337747393) 与 [push CI 38337708775](https://github.com/alieismy/vps-tuning/actions/runs/38337708775) 全部通过。141 项常规测试中 1 项 root 集成跳过，随后 20 项 root 恢复专项全部通过；8 项 Linux PTY 实际运行通过。controller、安装、6 组来源迁移 fixture（含 rc.2/rc.3）、隔离原生 HTB 和 ShellCheck 0.11.0 通过。
- **平台生命周期：** [平台 CI 38337708776](https://github.com/alieismy/vps-tuning/actions/runs/38337708776) 七组全部成功。七份 zip 大小与 GitHub SHA-256 一致；目标为 rc.4 / schema 4 / VERIFIED，架构与客体相符；apply 后和 rollback 后两次 boot ID 均变化，17 项 sysctl 及 qdisc 按恢复契约回到应用前状态。覆盖 Debian 12/13、Ubuntu 24.04 x86_64/ARM64 和 Debian 13 x86_64 legacy；属于隔离客体全新安装生命周期证据。
- **评审：** 独立代码及提交后复核均无阻断 finding；CodeRabbit 对 `e03531f` 完成实质评审，未产生 actionable comments。结果不替代运行门禁。
- **合并与 tag：** [PR #41](https://github.com/alieismy/vps-tuning/pull/41) squash 合并为 `589de37a2983be3d393aae56ef5e4df27d83db75`，tree `954a9a606740a878917a40fe6f89a54250e4ed3c` 与受测 head 相同；[主线 CI 38340234180](https://github.com/alieismy/vps-tuning/actions/runs/38340234180) 和 [tag CI 38340249002](https://github.com/alieismy/vps-tuning/actions/runs/38340249002) 均成功。annotated tag `v0.2.0-rc.4` 对象为 `e875bbd6526f3a627a9fba18312f7c0df97e5105`，解引用合并提交。主线重复平台矩阵 `38340234229` 因同一文件树主动取消，未计为通过，采用已核验的七组结果。
- **公开发布：** 先建立草稿并验证 26 项上传资产，tag CI 通过后公开为 [v0.2.0-rc.4 Pre-release](https://github.com/alieismy/vps-tuning/releases/tag/v0.2.0-rc.4)，不设 Latest，公开时间 `2026-10-13T03:14:12Z`。26 项公开下载文件与固定 tag blob、GitHub digest 和大小一致；24 项 manifest、安装器内置摘要链及固定源码恢复工具摘要通过。旧仓库 installer/manifest 地址经 HTTPS 重定向返回 200 且字节一致；原 16 个 Release、251 项资产和 31 条 tag refs 不变，新增仅 rc.4 Release 与两条 tag refs。固定 tag 内文档保留发布前时间点，发布后事实由本记录补充。
- **未验证边界：** 真实终端字体及客户端渲染矩阵、真实 VPS 菜单、rc.2/rc.3 → rc.4 实机迁移均未执行。PTY 保留真实终端和总控控制流程，系统调用边界使用测试替身；它不证明真实 profile/业务行为。五台主机继续 rc.2。

发布后文档由 [PR #42](https://github.com/alieismy/vps-tuning/pull/42) 交付；该 PR 的检查和合并状态独立追踪，运行代码与固定 tag 保持一致。本地 63 份 Markdown 的 538 项相对链接/锚点、UTF-8/LF、diff 和独立文档复核通过。

<a id="rc3-release-validation"></a>

## 0.2.0-rc.3 交互界面版本发布（2026-10-13）

范围见[发布说明](releases/v0.2.0-rc.3.md)和[交互界面详细设计](interactive-cli-design.md)：重做无 action 的 `dvt` 交互菜单，只读 update-preflight 与迁移器增加 `0.2.0-rc.2` 来源。日期按 Asia/Singapore；GitHub 时间戳为 UTC。

- 首轮 CI：[PR #39](https://github.com/alieismy/vps-tuning/pull/39) head `1e5ba69` 的 [PR CI 38278037151](https://github.com/alieismy/vps-tuning/actions/runs/38278037151) 与 [push CI 38278005677](https://github.com/alieismy/vps-tuning/actions/runs/38278005677) 中，静态、root 安装/rc18 迁移/恢复专项和原生 HTB 步骤通过，ShellCheck 0.11.0 报告三项发现（总控 SC2017，测试 SC2154、SC2001）而失败。`cadc23f` 修复：`ui_measure` 改为先乘后除，CJK 字节数为 3 的倍数，结果不变；测试补变量初始化及 SGR 去除的指令说明；重新生成清单与安装器内置摘要。`bd42f24` 处理评审意见，只改文档。`1e5ba69`、`cadc23f` 上的平台运行（38278046068、38279072080）因运行资产或文件树随后变化而主动取消，未计为通过。
- 最终 head `bd42f248ae67ada39e1b5c07918cf742cb0201c4`：[PR CI 38279329010](https://github.com/alieismy/vps-tuning/actions/runs/38279329010) 与 [push CI 38279323553](https://github.com/alieismy/vps-tuning/actions/runs/38279323553) 全部步骤成功，含 ShellCheck 0.11.0；rc18 检查包含新增的 `0.2.0-rc.2` 来源迁移 fixture。
- 七组平台生命周期绑定 `bd42f24`：[平台 CI 38279339634](https://github.com/alieismy/vps-tuning/actions/runs/38279339634)，结果：七组全部成功。归档复核：七份归档 zip 的大小与 GitHub SHA-256 一致；目标状态为 `0.2.0-rc.3` / schema 4 / `VERIFIED`；apply 后和 rollback 后两次客体重启的 boot ID 均变化；17 项 sysctl 与 qdisc 恢复为应用前快照。隔离客体证据覆盖全新安装生命周期，不代表 rc.2 → rc.3 迁移或五台存量主机。
- 评审：CodeRabbit 对 `1e5ba69` 处理 29 个文件，1 项 actionable（设计文档引用旧阶段），已在 `bd42f24` 修复并在线程中回复；之后的推送遇额度限制，未再评审。未另行安排独立评审。
- 合并与 tag：squash 合并提交 `08ce2045cb990e39ecc278ac5a9cd43227af5d06`，文件树 `04ee8b429d371f218fe44110e574b7cf66329545` 与 `bd42f24` 相同；[合并后 CI 38282886142](https://github.com/alieismy/vps-tuning/actions/runs/38282886142) 结果：success。主线自动触发的平台重复矩阵 38282886127 因文件树相同主动取消，未计为通过，平台门禁采用上条已核验结果。annotated tag `v0.2.0-rc.3`（对象 `0d2e686a443486fa2b3b7fcf92d797444e00606b`）解引用该合并提交，[tag CI 38284317901](https://github.com/alieismy/vps-tuning/actions/runs/38284317901) 结果：success。
- 公开发布：先以草稿上传 26 项资产，核对名称、大小、GitHub digest 与 tag 的 Git blob；tag CI 成功后公开为 [v0.2.0-rc.3 Pre-release](https://github.com/alieismy/vps-tuning/releases/tag/v0.2.0-rc.3)，不设 Latest，发布时间 2026-10-12T17:32:48Z。公开回验结果：26 项下载文件逐字节匹配固定 tag 与 GitHub digest，24 项 manifest 及安装器内置摘要链通过；旧仓库 installer/manifest 地址均经两次 HTTPS 跳转返回 200 且字节一致。原 15 个 Release、225 项资产及 29 条 tag refs 不变，新增仅 rc.3 Release 与其两条 tag refs，无遗留草稿。
- 边界：发布工作未连接或修改真实 VPS，未产生公网测速流量。`0.2.0-rc.2 → 0.2.0-rc.3` 迁移只有 CI fixture 证据；人工终端渲染矩阵未执行，字符宽度测试不证明各终端实际对齐。迁移器仍限 Debian profile 与 100–1000 Mbps 端口；rc.2 版恢复工具归档只被 rc.2 迁移器接受。

<a id="rc2-mainline-release-validation"></a>

## 0.2.0-rc.2 主线整合及公开发布（2026-10-11）

- 主线补交：[PR #36](https://github.com/alieismy/vps-tuning/pull/36) 合入 `fac9a3c`，两项 [Push CI 38111505607](https://github.com/alieismy/vps-tuning/actions/runs/38111505607) / [PR CI 38111509531](https://github.com/alieismy/vps-tuning/actions/runs/38111509531) 成功。CodeRabbit 对 `4b6709a` 实质评审无 actionable，独立评审无阻断；#34 记录保留。
- rc.2 整合：[PR #37](https://github.com/alieismy/vps-tuning/pull/37)，整合 head `d85c1b4f8828dc1650df3428110511527244e537`，与平台测试 head `764c016b2009ad21aae68ceee8d052f5469e7a72` 文件树一致；[Push CI 38111906793](https://github.com/alieismy/vps-tuning/actions/runs/38111906793) 与 [PR CI 38111910453](https://github.com/alieismy/vps-tuning/actions/runs/38111910453) 结果：两项均成功；常规 132 项测试中 root 集成在非 root 阶段跳过，随后 20 项 root 恢复专项全部通过，安装/迁移、隔离原生 HTB 及 ShellCheck 通过。独立评审已对 `764c016` 完整差异检查，无阻断发现；CodeRabbit rate-limited 不计为实质评审。
- 七组平台生命周期绑定 `764c016b2009ad21aae68ceee8d052f5469e7a72`：[平台 CI 38111714946](https://github.com/alieismy/vps-tuning/actions/runs/38111714946)，结果：七组全部成功；归档复核：七份下载归档均核对大小与 GitHub SHA-256、rc.2 VERIFIED 状态、两次客体 boot ID 变化、17 项 sysctl 及 qdisc 恢复。隔离 VM 证据不代表五台存量生产迁移。
- 平台结果复用：`764c016`、整合 head `d85c1b4` 与发布提交 `6f48443` 的 Git tree 完全相同。主线自动触发的重复矩阵 [38113231525](https://github.com/alieismy/vps-tuning/actions/runs/38113231525) 已主动取消，未计为通过；平台门禁采用上条已完成并核验的七组结果，避免同一文件树重复运行。
- 合并与 tag：主线合并提交 `6f48443e194531fe3692e3bbe0271713a5e40a65`，[合并后 CI 38113231529](https://github.com/alieismy/vps-tuning/actions/runs/38113231529) 结果：success；固定 `v0.2.0-rc.2` tag 解引用该提交，[tag CI 38113244765](https://github.com/alieismy/vps-tuning/actions/runs/38113244765) 结果：success。
- 公开发布：[v0.2.0-rc.2 Pre-release](https://github.com/alieismy/vps-tuning/releases/tag/v0.2.0-rc.2)。公开回验结果：26 项公开下载文件逐字节匹配固定 tag 与 GitHub digest，24 项 manifest 及安装器内置摘要链通过；旧仓库 installer/manifest 地址均经两次 HTTPS 跳转返回 200 且字节一致；源码恢复工具摘要一致；原 14 个 Release、199 项资产及旧 tag 指向未变。24 项清单运行资产、installer 与清单共 26 项；源码恢复工具另行绑定，不计入安装资产。

本次发布记录形成时，VPS-02 已有 `COMPLETE / VERIFIED` 和 `PASS_USER_CONFIRMED` 证据，其他四台尚未迁移；发布工作未连接或修改真实 VPS。此后五台均已完成，当前结果见[五台验收记录](#rc2-fleet-acceptance)。原始 `PENDING_USER_TEST` 及发布前待办保留为当时状态，由对应后继证据补齐。

本节的发布证据及 rc.2 入口同步由[文档收尾 PR #38](https://github.com/alieismy/vps-tuning/pull/38)交付；该批文档的 CI、评审与合并状态在该 PR 追踪。后继五台验收和本次文档同步不继承该 PR 的检查结果，文档交付与固定运行资产验证分别记录。

## 0.2.0-rc.2 逐台 TCP 基线恢复候选（2026-10-04）

范围见[恢复工具](tcp-baseline-recovery.md)。新增 20 项恢复测试：Windows 上 18 项通过，Linux 权限/flock 与 Linux root 迁移 CLI 集成两项跳过。完整静态套件返回 0，九份 profile 和控制器通过，132 项 Python 中 129 项通过、3 项平台条件跳过；本轮修改的迁移脚本通过 ShellCheck 0.11.0，新增 jq 归档契约与状态来源校验使用实际生成归档执行通过。后续 Linux CI 将运行全部恢复测试，包括两个模式的真实文件事务接迁移 CLI；profile 和 boot ID 仍为 fixture，不能称为真实系统迁移。

三台已有可信主机密钥的真实 VPS 通过新工具的 `inspect`，由 SSH stdin 执行，只读获取状态/部署绑定、运行参数、文件摘要，不在远端保存工具或写状态。新增可连接主机另通过固定 rc.12 来源 `verify_settings()` 与候选 `run_preflight()`，状态、文件、17 项 sysctl、qdisc、swap 和 boot ID 前后一致，其两个部署时间戳与历史候选匹配。另两台分别待主机密钥信任、远端关闭连接；生产基线激活、整机恢复、两个重启和业务验收均未执行。逐台编号、地址和计划保留在私有忽略目录。

实现提交 `3616444921d0bf688ee79e11f5816f0e41ef1485` 的[主 CI 37178357578](https://github.com/alieismy/debian-vps-tuning/actions/runs/37178357578)已成功，日志确认 132 项常规测试中只有 root 集成因普通用户运行跳过，随后 root 专项 20 项全部通过、无跳过；九份 profile、安装/迁移、原生 tc/信号恢复、HTB 静态和 ShellCheck 0.11.0 成功。新增恢复模式的端到端测试执行真实文件读写及迁移 CLI，两个 boot gate、源归档保留、PREPARING 拒绝 rollback、目标原值再次截断拒绝均通过；系统 profile 操作与重启仍是隔离 fixture。

[平台运行 37178357544](https://github.com/alieismy/debian-vps-tuning/actions/runs/37178357544) 的四组 x86_64 成功，四份 artifact 均完成 GitHub digest、目标 VERIFIED、两次真实客体重启及 17 项原 sysctl/qdisc 恢复核验；三组 ARM64 仍在运行。VM 门禁验证常规生命周期，不包含用户五台生产基线恢复；未发布候选与生产验收边界保持。

后续核验（2026-10-05）：该平台运行已整体 `success`，head SHA 仍为 `3616444921d0bf688ee79e11f5816f0e41ef1485`。七份归档均已下载并核对 GitHub digest、目标版本及 VERIFIED 状态、两次客体 boot ID 变化、17 项 sysctl 原值恢复和 qdisc 恢复；三组 ARM64 不再待完成。主 CI 也复核为同一实现提交的 `success`。

本轮实际连接四台 VPS，均通过恢复工具 inspect、固定来源 `verify_settings()` 和候选 `run_preflight()`；状态、受管文件、17 项 sysctl、qdisc、swap 和 boot ID 前后一致。此前待信任的主机现已使用登记的密钥严格校验通过；另一台的连接已恢复，但自动化公钥登录返回 `Permission denied (password)`，未取得状态，不计为通过。具体映射和四份已补齐实机绑定的计划仅存私有目录。未执行基线 activate、旧版 rollback、目标 apply、重启或业务验收；系统/业务恢复点和控制台可用性仍待确认，历史模式的部署连续性确认仍保留为未完成项。

2026-10-09 分工变更：此前待自动化认证的一台改由用户使用密码登录、手工执行测试与升级。已交付固定来源/候选/恢复工具的私有预检包，资产摘要、候选提交字节、归档回读和运行脚本 Bash 语法检查通过；脚本直接执行来源 CLI verify 和候选 CLI preflight，正常锁元数据写入属于其已说明的副作用。尚未收到用户实测输出，成功主机数量保持四台；密码登录本身不作为新的产品阻塞。

同日后续收到 VPS-02 实测材料：指定私有目录与工作区下载副本的九份结果文件逐字节一致，五份预检包文件与原交付一致；来源 verify 和候选 preflight 均零警告通过，x-ui active，前后 inspect 完全相同。五台现均有预检证据，其中其他四台保留 2026-10-05 检查时间，不冒充本日重新验证。用户确认 VPS-02 系统快照已离机保存、控制台/救援入口可用；Agent 未实施备份还原测试。

已为 VPS-02 准备固定提交的私有离线迁移包，核心资产保持原字节，四个手工阶段保留归档完整性、状态绑定和两个重启门禁。38 个归档文件、24 项目标运行资产、摘要链、五份 Bash 编排语法及控制器版本输出核对通过；独立只读复核没有阻断发现。新增编排尚未实机运行，恢复激活、迁移、安装入口、严格代理服务验证及真实客户端业务均仍待用户执行，不能把材料交付计为生产迁移通过。

同日后续迁移实测：VPS-02 已由用户手工执行四阶段流程并回传运行目录。38 个包文件与原交付逐字节一致，24 项目标资产、checkpoint 三项资产及两份恢复归档各 12 项 receipt 摘要核对通过。原始 state 得以保留，激活仅更改两项 TCP 原值及来源字段；replacement 与 `historical_originals_recovered=false` 保持。checkpoint 为 `COMPLETE`，终态为 `0.2.0-rc.2` / schema 4 / `VERIFIED` / `debian13-1c1g` / 100 Mbps，profile SHA-256 为 `d567e5824d25a3c742b5071912a673232985e15f9cc6b97186a7c0579fc7c254`。目标环境为 Debian 13、x86_64、1 vCPU、967 MiB、内核 `6.12.111+deb13-cloud-amd64`。

第一次重启前后 checkpoint boot ID 不同；第二次重启门禁通过由固定脚本的清洁环境调用、无跳阶段的 history 和第 04 阶段完成日志支持，最终 boot ID 未单独归档。第一次重启后采集的 `tcp_rmem=4096 131072 6291456`、`tcp_wmem=4096 16384 4194304` 与目标保存原值完整匹配；这是新卸载恢复基线，目标调优上限仍为 16 MiB。安装入口版本匹配 rc.2，严格 `REQUIRE_PROXY_SERVICE=1 PROXY_SERVICE_UNITS=x-ui.service /usr/local/bin/dvt verify` 零警告通过：x-ui active，配置、主进程及直接子进程 NOFILE soft/hard 均为 65536。该证据支持本次系统迁移与严格服务验证完成；真实客户端业务仍为 `PENDING_USER_TEST`，不证明性能收益、整机还原演练或其他四台迁移完成。Agent 本轮只核验下载材料，未连接或修改 VPS。

同日业务验收补记：用户随后明确确认“VPS-02 面板正常、代理业务正常、重新连接正常”。本机业务状态据此记为 `PASS_USER_CONFIRMED`，与前述已核验的系统迁移、严格服务验证共同闭合本次迁移验收。该项为用户实际测试回报，Agent 未重新连接 VPS 或独立复测客户端。原始运行摘要中的 `PENDING_USER_TEST` 保持原样，另存后续验收记录；不据此宣称量化性能收益、长期稳定性、整机还原演练或其他四台迁移完成。

## 0.2.0-rc.2 旧 schema 4 升级预检修复（2026-10-04，本地候选）

本轮修复与限制见[候选说明](releases/v0.2.0-rc.2.md)。新增 `tests/test_update_preflight.py`，修复前在实际 profile 预检与控制器 `run_update` 调用路径观察到旧 schema 4 拒绝；修复后七个测试方法通过，覆盖五组历史状态、普通模式版本边界、非 preflight 动作拒绝、schema/profile/provider/所有权与阶段门禁、来源 verify 失败停止，以及缺失 TCP 原值时不创建 checkpoint。合成状态逐字节不变；Windows fixture 隔离宿主探测、锁和 root 元数据，不证明目标机生命周期。

最终 `bash tests/static-check.sh` 返回 0，输出 `static checks passed for 9 scripts`；其中 112 项 Python 中 111 项通过，1 项因 Windows 缺少 flock 跳过，控制器检查通过，模板生成无漂移。ShellCheck 0.11.0 按 CI 文件清单检查 29 个脚本及九份提取的 helper，共 38 项全部通过。24 项运行资产摘要、installer 内置 manifest 摘要和候选说明中的安装摘要一致；README 在线命令保留已发布 rc.1 的固定地址和摘要。离线 probe 校准器增加同格式 rc.2 标识兼容，原有结果及证据不变回归通过。

`bash experiments/htb-aggregate/tests/static-check.sh` 返回 0，输出 `HTB aggregate experiment static checks passed`；其中故意注入的失败与恢复断言按预期处理。最终 `git diff --check` 通过。

候选尚未发布；本轮获准进入独立分支 Linux CI，实际结果绑定后续固定提交与运行记录。VM 重启和用户 VPS 生命周期尚未执行；既往 rc.1 CI 不能替代这些门禁。历史单值 TCP 快照仍阻断迁移，本地预检修复不构成原值恢复或生产升级成功。

获授权的两台 VPS 只读验证：固定已发布 rc.1 的原 `state_file_path_is_valid()` 拒绝当前 rc.16/rc.17 状态，候选同函数接受；执行真实 jq、stat 与真实状态文件，不模拟 root 元数据。受管文件全部匹配 state 摘要，配置文件的 17 项 sysctl 与当前内核一致，x-ui active。检查前后 state、受管文件、sysctl 和 boot ID 不变，两项历史 TCP 原值仍均缺项。测试经 SSH stdin 在内存中运行，不安装候选、不执行 DVT 动作或写锁；该结果不等同完整 `update`/`preflight` 或恢复验收。

后继只读测试以 `O_RDONLY` 打开既有锁文件并取得非阻塞共享锁，直接运行固定来源的 `verify_settings()` 与候选 `run_preflight()`；两台均返回 0，源码校验摘要分别匹配来源固定资产。未模拟 OS、资源、所有权、provider、qdisc 或 swap；仅不调用 CLI 的写锁/下载入口。前后核对 state、五项受管文件、原 qdisc/provider 备份、fstab、sysctl.conf、锁文件摘要，以及 17 项内核 sysctl、qdisc、swap、boot ID，全部一致。两台执行入口均仍为 rc.1，受管状态分别为 rc.16/rc.17。

实现提交 `540bbb456242d59ffe0fa24a2393592c0648293d` 的 [Linux 主 CI 37172239683](https://github.com/alieismy/debian-vps-tuning/actions/runs/37172239683) 全部通过：下载日志确认 112 项 Python 无跳过、九份生成 profile、root 安装、rc.16/17/18/19→rc.2 迁移 fixture、预算/进程、隔离原生 tc/iperf3 与 ShellCheck 0.11.0 成功。[平台矩阵 37172239733](https://github.com/alieismy/debian-vps-tuning/actions/runs/37172239733) 的四组 x86_64 已通过并下载归档核对 GitHub digest、rc.2 VERIFIED 状态、两次客体 boot ID 变化、17 项 sysctl 和 qdisc 恢复；三组 ARM64 仍在运行，不计为通过。这些是隔离 CI 客体证据，不是存量 VPS 的恢复或迁移。

后续完成核验：平台运行 `37172239733` 已整体成功，七组 artifact 均核对 GitHub digest、rc.2 VERIFIED、两次真实客体重启、17 项 sysctl 原值和 qdisc 恢复；三组 ARM64 不再处于待完成状态。仅文档提交 `89e7c7524dd114e192eab13c4ace02e069cef145` 的 [主 CI 37172611946](https://github.com/alieismy/debian-vps-tuning/actions/runs/37172611946) 也通过；相对实现提交仅三份文档变化。候选尚未发布，以上不补齐用户旧状态中的历史 TCP 原值。

## 测量证据解释工具（2026-09-30，独立 Pre-release）

当前发布为 [`measurement-explanation-v0.1.0`](releases/measurement-explanation-v0.1.0.md)，固定源码 `1c5e922c2fce916d5217bf6c238d6cd50a8c51b0`。[合并后 CI 36694985355](https://github.com/alieismy/debian-vps-tuning/actions/runs/36694985355) 与 [tag CI 36696765305](https://github.com/alieismy/debian-vps-tuning/actions/runs/36696765305) 均通过，日志确认 105 项 Python 无跳过及完整 Linux 门禁。发布的三个资产已从公开地址下载，与批准制品逐字节一致；解包目录通过 16 项工具测试与四轮 71 样本回读，1244 个源证据文件保持。主程序 Release 的 26 项资产及更新选择保持；这些结果不替代公网业务收益或存量迁移验收。以下保留对应开发提交的验证记录。

`tools/explain_measurement.py` 的接口和边界见[设计说明](measurement-explanation.md)。新增 `tests/test_measurement_explanation.py`，由既有 `unittest discover -s tests -p 'test_*.py'` 自动发现；覆盖合成持续上升/孤立单事件/最高档候选、缺失数据、整数边界、原分类保持、HTB 恢复门禁、源目录不变及篡改拒绝。合成测试不代表公网误报率或可靠拐点验收。

交付核对修正了缺少 `tested_rates` 或汇总遗漏实际较高 sweep 档时误报 `NOT_COVERED` 的问题，此时输出 `INCOMPLETE`；真实最高档候选仍为 `NOT_COVERED`。新增工具 16 项回归通过；本机全套 Python 105 项中 104 项通过，1 项因 Windows 宿主缺少 flock 跳过；生成检查通过。四轮真实归档共 71 个正式样本的派生解释与修正前逐字段一致，1244 个源文件摘要保持：旧候选仍为两个单事件越阈值且高档未确认上升，最新二十秒复验仍无候选。已发布测量运行源码、分类器、24 项固定运行资产未改；Linux CI、发布及新增公网运行不属于上述本地结果。后续状态记录于[项目备忘](project-memo.md)。

[PR #28](https://github.com/alieismy/debian-vps-tuning/pull/28) 的实现提交 `f11b5a59aa53960e818acd8a78d126d9b67252c5` 已通过 [push CI 36692509176](https://github.com/alieismy/debian-vps-tuning/actions/runs/36692509176) 和 [PR CI 36692533017](https://github.com/alieismy/debian-vps-tuning/actions/runs/36692533017)。下载日志确认 Linux 的 105 项 Python 全部通过、无跳过，另有九份 profile、安装/迁移、预算、原生 tc/iperf3 完整/INT/TERM 恢复与 ShellCheck 证据。后续评审修正仅完善缺失字段的中文显示和测试结果表述；最终提交状态以 PR 检查为准。此处 Linux CI 不替代两台存量主机迁移或公网业务收益验收。

评审修正后的功能提交 `7f90a1df6c33b8c6ade3a40ca7dcb8d3847f00a2` 已通过 [push CI 36693340984](https://github.com/alieismy/debian-vps-tuning/actions/runs/36693340984) 与 [PR CI 36693347720](https://github.com/alieismy/debian-vps-tuning/actions/runs/36693347720)，两套日志均确认上述完整门禁成功及 105 项 Python 无跳过。两条评审线程已解决。后继仅追加文档的提交及合并结果分别以 PR head 检查和默认分支 Actions 为准。

## 0.2.0-rc.1 第三阶段跨平台候选（2026-09-29）

生成 profile 扩为九份，纳入 ARM64、Ubuntu 24.04 LTS、内存自适应策略与 1–10000 Mbps 配置参数，契约和逐平台状态见[平台支持矩阵](platform-support.md)。固定 `d38ec3f` 的主 Linux CI [36531809720](https://github.com/alieismy/debian-vps-tuning/actions/runs/36531809720) 已通过；同版本真实 VM 在回滚读回中暴露 TCP buffer 原始向量截断，不能记为平台生命周期通过。

修正由完整向量回归、来源状态拒绝和回滚读回检查约束。`tests/platform-vm.py` 使用官方固定摘要镜像、原生客体 OS/架构、真实 boot ID 变化及系统状态对照；`tests/platform-htb-native.py` 补充 kernel-created fq 0: 与看护恢复。下列较早提交的通过证据均保留固定版本边界，不替代第三阶段最终提交的结果。

固定 `9ea12a6fcc191129cf09645c5c377e2e28cb3a94` 的 [Linux CI 36534049141](https://github.com/alieismy/debian-vps-tuning/actions/runs/36534049141) 和 PR CI 36534055685 全部通过，日志确认 89 项 Python 无跳过，另覆盖 root 安装/预算/迁移、原生 tc/iperf3 和固定 ShellCheck。平台 [36534049122](https://github.com/alieismy/debian-vps-tuning/actions/runs/36534049122) 的四组 x86_64 已通过且下载归档逐项核验：官方镜像摘要、实际 OS/arch、两次 boot ID 变化、17 项 sysctl 原值恢复、qdisc 参数、三类 fq 0: 恢复和 legacy swap。Debian 12/13 ARM64 随后通过并完成归档复核；Ubuntu ARM64 在 cloud-init/APT 索引处理阶段超时，尚未进入项目安装或 apply。整个 run 为 failure，测试准备修正和后继结果见平台支持矩阵。

经既有授权只读核对一台测试 VPS，确认它的 rc.16 来源状态中两项 TCP 原值各只有一个字段；rc.19 总控与旧状态并存，状态摘要前后未变。本轮未对该主机写入、测速或重启，新版迁移须继续阻断此类不完整来源。此事实不影响全新主机的生命周期实现，但阻止宣称该存量主机已经完成升级。

后继 `1b1ee5b` 的六组生命周期也通过并完成归档复核；Ubuntu ARM64 已通过依赖准备、安装、首次 apply 和同值幂等，但在重配置过程中触及 600 秒测试期限。`5b53adc` 仅调整该客体的 QEMU 指针认证模拟算法，全部期限与产品断言保持，详见[平台支持](platform-support.md)。该提交的 [push CI 36540841878](https://github.com/alieismy/debian-vps-tuning/actions/runs/36540841878) 与 [PR CI 36540847005](https://github.com/alieismy/debian-vps-tuning/actions/runs/36540847005) 均通过，日志核验 89 项 Python 无跳过、九份 profile、安装/迁移、原生 tc/iperf3 与 ShellCheck。

最终 [平台复验 36540841895](https://github.com/alieismy/debian-vps-tuning/actions/runs/36540841895) 的七组全部成功；七份归档的大小/GitHub digest、实际 OS/架构、两次 boot ID 变化、17 项原值、qdisc、三类 HTB 恢复和 legacy swap 均独立复核。Ubuntu ARM64 的准备约 5.5 分钟、首次应用阶段约 7 分钟，未放宽原期限或断言。26 项发布文件与 `5b53adc` 及固定运行实现 `9ea12a6` 逐字节一致；后继文档同步沿用这一明确绑定的功能证据，不扩大到公网高速、IPv6、特定云厂商硬件或代理业务收益。


## 0.2.0-rc.1 第二阶段临时 HTB 候选（2026-09-28）

低速短窗口采集修正 `cc821a8` 已通过 [Linux CI 36406911845](https://github.com/alieismy/debian-vps-tuning/actions/runs/36406911845)：80 项 Python 无跳过、6/6 低速 BBR 样本和完整 CLI 24/24 样本有效、原生恢复/信号/预算及安装生命周期通过。随后同机公共路径完整 CLI 正常退出并恢复，15 个正式样本中 11 个有效、无 receiver 背离；因一次窗口超差、三次 softnet 压力及控制漂移，整轮保持 `INSUFFICIENT_EVIDENCE`。原有效性与预算门禁保留，完整证据与剩余边界见[采样修正记录](temporary-htb-sampling-2026-09-28.md)。以下各段保留对应历史提交的证据，不代表当前汇总。

新增 [`htb-sweep`](temporary-htb.md)，此处与下节第一阶段固定提交的证据分开。当前已实现单根 fq 完整恢复事务、独立 watchdog、自动选点/预算复用、粗细扫描及 reference 门禁。离线检查覆盖 fq 单位与未知选项拒绝、所有权/路由、精扫、预算停止、恢复失败及报告门禁；原生入口 `tests/temporary-htb-check.sh` 在两个专有 netns/veth 上验证真实 tc 与 iperf3，不经过公网或 runner 主出口。

实现提交 `6fd5030ce37c4c85abf851bdfa2238f09f7aa59d` 的 [Linux CI 36393226085](https://github.com/alieismy/debian-vps-tuning/actions/runs/36393226085) 全部通过：73 项 Python、0 跳过，主静态/旧 HTB fixture、生成与安装资产一致性、root 安装/预算/迁移生命周期、固定 ShellCheck 0.11.0，以及新增真实 tc/iperf3 原生门禁。Windows 本地同一套 Python 为 72 通过、真实 flock 跳过 1 项；21 项清单资产及 installer 绑定、58 个本地文档链接和六份 profile 零差异已核验。

原生环境为 Ubuntu 24.04 runner，iproute2 6.1.0 与经官方 SHA-256 校验并在 runner 构建的 iperf3 3.18，流量只经过两个专有 netns/veth。完整验证了定制 fq 参数/显式 handle 恢复、变速、并发拒绝、接口 down 后恢复，root/class/leaf 写入失败，外部参数漂移及重复恢复拒绝，owner SIGKILL、忽略 TERM 后的看护期限恢复，以及完整 CLI 和 SIGINT/SIGTERM 后的 fq 恢复、清除活动登记、账本预留归零和无采集进程残留。中断分别要求退出 130/143、保留 `INCOMPLETE` 且没有 `COMPLETED`。

完整 CLI 的 24 个正式样本均观察到 HTB overlimits 增长；21 个有效，3 个因 `RECEIVER_DIVERGENCE` 被排除。隔离 netns 不暴露 `net.core.default_qdisc`，因此前后观察如实保留 `UNAVAILABLE`，其他已观察字段无变化，最终 `INSUFFICIENT_EVIDENCE`、无候选区间。CI 证明调度、真实整形、恢复和拒绝路径，不证明该环境产生了有效拐点建议。先前 iperf3 3.16 的 CPU 压力拒绝及 iproute2 旧文本兼容修正见[项目备忘](project-memo.md)。

2026-09-28，固定 `b172efc` 的[真实单机 HTB 验收](temporary-htb-acceptance-2026-09-28.md)已执行但未通过：完成公共端点选点和 18 次实际 HTB 采集，全部因 receiver 背离被排除；目标 iproute2 6.15.0 的 weights 解析问题导致自动恢复失败。已核对所有权后补救恢复原 fq 全部 14 项参数，受管状态及 17 项 sysctl 等观察一致，预留/进程/活动登记归零，保留不完整报告。账本共计 51.25 MiB；SIGINT/SIGTERM 按停止条件未执行。

修复增加完整恢复参数的无写入语法预检、受影响 weights 解析器的限定兼容、checkpoint 参数重放与校验。目标实际解析器已通过无 `dev` 的完整命令检查，qdisc 前后不变；本地新增六项回归，完整 Python 79 项中 78 通过、Windows flock 跳过 1 项。修复提交 `1986dea4a6cd8f30c3e2213be1577f389e265e7e` 的 [Linux CI 36397718732](https://github.com/alieismy/debian-vps-tuning/actions/runs/36397718732) 全部通过：79 项 Python 无跳过、主静态与旧 HTB 套件、root 安装/预算/迁移生命周期、真实 tc 正常/部分失败/看护/信号恢复及 ShellCheck。该轮原生 24 个样本中 23 个有效；隔离 netns 的配置观察缺口仍使结果为 `INSUFFICIENT_EVIDENCE`，不产生候选建议。

用户再次授权后，固定 `f08fd8c` 的[恢复复验](temporary-htb-retest-2026-09-28.md)通过：不启动 iperf3 的真实 tc 2/3/4 Mbps 正常事务自动恢复，以及公共 IPv4 首个采集窗口内的 SIGINT/SIGTERM，分别退出 130/143。三次均 `RESTORED`、原 `fq 8001:` 及 14 项参数一致，无进程/活动登记/预算预留残留；中断报告正确拒绝。共享窗口累计保守计账约 87.88/128 MiB，前 19 笔记录不变；112 项新证据摘要通过，三份冻结恢复源码与候选一致。

后续采样修正已补齐完整 sweep 的正常 CLI 完成报告和自动恢复，部分样本有效；整轮可靠拐点仍未验收。原 root `0:` 自动恢复分支（复验起点为 `8001:`）、目标机 SIGKILL/期限接管、更多内核/iproute2 组合、IPv6、安装迁移/重启及业务性能仍未验收。不同轮次、事务模块、产品 CLI、CI 和业务证据分别报告；持久 HTB 与平台 apply 范围未扩展。

## 0.2.0-rc.1 自动测量候选（2026-09-28）

本节覆盖未发布的第一阶段候选；以下 rc.19 及更早记录保留历史效力。实现与验收映射见[独立测量契约](automatic-measurement-design.md)。新测量不要求 profile，旧配置策略和生命周期保持原范围。

新增离线检查覆盖固定公共目录/公布端口、ICMP 失败与 mapped IPv6、端点路由、预算启动顺序/不足/失败结算、仅回收自有子进程、重复重传与低负载/首尾控制门禁、证据摘要和总控提前分发。复用原有有效窗口解析、profile 生成及受管生命周期 fixture。

实现提交 `8a59688664883cf55f734bbb5b595220471f5309` 的 [Linux CI](https://github.com/alieismy/debian-vps-tuning/actions/runs/36374065438) 已通过：Python 56 项通过、0 跳过，主静态与 HTB 套件、生成/资产一致性、root 安装生命周期、共享预算及 rc.16/17/18/19 → 0.2.0-rc.1 迁移 fixture、共享 benchmark 进程组超时回收、ShellCheck 0.11.0。安装使用 runner 的临时目录；迁移的 profile/boot ID 为合成值，进程用例使用假 iperf3 与真实 Linux 子进程，不访问公共服务。

2026-09-28，经授权在一台 Debian 13/x86_64 主机完成[单机低流量功能验收](automatic-measurement-acceptance-2026-09-28.md)：自动选择公共 IPv4 端点，1/2 Mbps 的 9 个样本完整有效；报告和预算结算通过；另用 loopback 真实 iperf3 完成 SIGINT/SIGTERM 清理，最终无预留/进程/监听残留，17 项受管 sysctl、qdisc/class 与原状态等观察一致。该运行证据独立于 CI fixture。

更多节点/平台、IPv6、高速区间、公共路径信号中断、真实安装/迁移/重启生命周期和业务效果仍未验收。完整结果与剩余边界记录在[项目备忘](project-memo.md)。发布和后续通用临时 HTB 不因本次有限验收通过而自动启动。

## rc.19 增量验证范围（2026-09-22）

rc.18 于 2026-09-15 发布，tag 指向 `79fc9957fcd9898a39f47f3ca3a348d1727b6b47`；rc.19 是独立 Pre-release。下表原有 rc.18 测试记录保留其历史证据效力，不能证明 rc.19 的目标机运行或业务验收。当前执行器、安装器与受管版本检查使用 rc.19；离线校准器 0.1.1 允许 rc.17/rc.18/rc.19 的同一严格证据契约，HTB 离线分析仍维持 rc.18/rc.19 边界。

2026-09-27，[v0.1.0-rc.19](https://github.com/alieismy/debian-vps-tuning/releases/tag/v0.1.0-rc.19) 已以固定提交 `9e4dd08862dff9707d26e0d50f66e36cfcb93dd6` 发布为 Pre-release；master 与 annotated tag 的 Linux CI 均通过。公开后通过无认证 URL 逐项重新下载并核验 19 个资产及 17 项清单摘要；[项目备忘](project-memo.md)记录发布后结果。该结果不证明目标 VPS 上的 rc.19 安装/迁移、重启恢复、代理业务或性能收益。

2026-09-24 本地 rc.17 兼容增量（当时状态）：先补回归，旧实现 28 个校准器测试出现 1 个 rc.17 接受用例错误；修改后全部 Python 33 项中 32 项通过，真实 flock 因 Windows 缺命令 skip 1 项。新增覆盖三版接受及来源保留/输入不变、rc.16/rc.20 拒绝、rc.17 末样本版本/脚本摘要/boot/状态变更拒绝。截至当日，增量尚未提交或跑新 Linux CI，真实 probe 也尚待采集；后续进展见下一段和[项目备忘](project-memo.md)。

2026-09-27 真实目录核验：用户提供一份 rc.17/iperf3 3.18 的完整三样本 IPv4 上传 probe，顶层与各样本摘要链通过，三次窗口有效且发送端重传为 0；本地校准器 0.1.1 对 67 个文件只读分析、退出 0，前后文件摘要不变。用户确认该端点代表主要 VPS 出向路径后，同一证据的离线决策为 `KEEP_CURRENT_CEILING`（当前及候选均为 16 MiB），不是自动参数应用或业务性能验收。对端临时入口已撤销，被测端共享窗口两笔记录均 `COMMITTED` 且 `reserved_bytes=0`；具体证据与限制见[项目备忘](project-memo.md)。

| 增量 | 验证入口与判据 | 运行边界 |
|---|---|---|
| 离线实测校准 | `tests/test_calibrate_probe.py`：双层摘要链、清单/引用样本集合、方向与 aggregate 计数、raw/meta 时长和预热绑定、重复采样上下文、raw/summary/row 对照、实际窗口容差、方向/时效/RTT 缺失、路径漂移、资源封顶、保留上限与候选输出；CLI 证据矛盾退出 2 且无报告，证据不足退出 0 且候选为 null | 无网络、无配置写入；包含自洽摘要的 SC-01/SC-02 反例，fixture 不证明真实性能或所有 iperf3 版本兼容性 |
| receiver 背离提示 | `tests/test_shell_adoption.py` 与 HTB 独立套件：sender 提高、receiver 降低时有提示；无效窗口或 reference 漂移不判断；shortlist 不变 | 描述性人工复核，不是自动生产选速 |
| swap 管道 | `tests/test_shell_adoption.py`：合法长路径列表、空列表、生产者失败 | Windows Bash 输出 fixture，不是实际 swapon 生命周期 |
| 锁诊断 | `tests/test_shell_adoption.py`：PID/starttime、持锁时间、陈旧/无效内容、竞争者不截断；有 flock 的 Linux 另外运行真实文件锁竞争 | Windows 缺 flock 时明确 skip；Linux 结果须单独记录 |
| 版本与派生资产 | `tools/render_profiles.py --check`、`tests/static-check.sh`、installer/迁移套件、摘要链及 pinned ShellCheck | 本地/CI/目标 VPS 分别报告；rc.18 公开资产不改写 |
| rc.19 迁移来源边界 | `tests/rc18-check.sh`：分别执行 rc.16/rc.17/rc.18→rc.19；核对来源/state hash、prepare 不改 state、rollback 清除旧 state、两次 boot ID 不变时拒绝且保持阶段/状态、最终 COMPLETE/VERIFIED；拒绝 rc.19/rc.20 来源并检查具体版本诊断及无 checkpoint 写入 | rc.17/rc.18 来源已有原发布 CI 证据；新增 rc.16 来源通过 [PR #22 CI](https://github.com/alieismy/debian-vps-tuning/pull/22/checks) 和[合并提交的 master CI](https://github.com/alieismy/debian-vps-tuning/actions/runs/36322058024)。boot ID 为模拟值，不代表真实重启验收 |

新增 Python 用例已并入原静态入口；使用说明见 [实测校准第一阶段](measured-calibration.md)。本轮实际结果与未完成门禁以 [项目备忘](project-memo.md) 的最新记录为准。

2026-09-23 外部审查发现并修复顶层 manifest 与子控制文件布局不匹配的问题；回归直接执行 `dvt-probe.sh` 的文件筛选表达式，并覆盖子控制文件缺失、篡改、清单与标记协同篡改、INCOMPLETE 和总读取上限。修复提交 `36390d2d9e65dcc67322d189c9347c0bbfca49aa` 的 [PR CI 35851155712](https://github.com/alieismy/debian-vps-tuning/actions/runs/35851155712) 全部通过，Python 30 项无跳过；旧 27 项测试通过记录不能替代此次 producer/consumer 契约验证。

2026-09-22，[Linux CI 35717516096](https://github.com/alieismy/debian-vps-tuning/actions/runs/35717516096) 对提交 `53951ec48a72935cab1fec5f4d38aa174bb8a0cc` 全部通过：27 个 Python 测试无跳过（包括真实 flock 竞争）、完整静态/HTB 套件、root installer、两条迁移来源 fixture、预算/benchmark 进程 fixture 和 ShellCheck 0.11.0。该证据不证明真实 probe 输入兼容性、目标 VPS 重启/恢复或性能收益，也不构成发布批准。

## 证据分层

验证结果必须分为：

1. 本地静态检查；
2. 同源模板与六个操作系统/内存变体的一致性；
3. 目标 VPS 运行、重启和回滚；
4. 3X-UI/Xray 与客户端业务连接；
5. 有预算的性能或网络机制研究。

各层不能相互替代。静态检查通过不证明 BBR、qdisc、swap、重启持久性或代理连接成功；
业务连接通过也不证明公网性能改善；研究样本不自动成为每台 VPS 或每个版本的发布门禁。

## 默认验收路径与研究边界

业务 VPS 的默认安装、升级和日常验收只要求 L0–L2/L3 中与该机相关的确定性门禁：固定资产
校验、只读基线、`preflight`、`apply`、重启后 `verify`、严格代理服务验证和少量真实客户端
业务冒烟。无主动流量的 `diagnose` 是症状诊断首选。

`benchmark`、`dvt probe`、TcpQuality、HTB200 reference、candidate sweep、A/B/A 和反向窗口
属于 L4 研究通道，不是跨版本迁移、每台 VPS 或稳定版的默认必做项。只有同时满足以下条件
才重新启用：存在可复现业务症状或明确性能主张；实验会改变真实决策；使用独立高额度测试机
和获授权 endpoint；执行前批准包含协议开销余量的硬流量预算与停止条件。失败不得无条件重试。

### 2026-09-11 当前 Basic 运行证据状态

VMISS Basic 的三次 HTB200 单流 IPv4 reference 已完成并关闭。三次样本约为
187–190 Mbit/s，sender retransmits 和主机级 `TcpRetransSegs` 增量均为 0，HTB root 与
FQ leaf 的 drops/requeues 均为 0，HTB root `overlimits` 为正；schema 3 测量窗口、root/leaf
qdisc totals、资源门禁、摘要链、HTB 停止和根 `fq` 恢复均已在该归档范围内通过。endpoint
closeout 也已完成：listener、`iperf3` 进程、transient unit 和临时 UFW 规则已清理，其他
UFW 规则未变化。该证据只覆盖本次 Basic reference 和 endpoint 生命周期，不覆盖默认 `fq`
对照、A/B/A、Core、真实 VLESS + REALITY + TCP 或持久化行为；因此 C29–C32 的本地 fixture
与受控 Basic 子集可记录为已复核，但目标机通用 L4 门禁仍按逐项矩阵保持未完成。candidate
sweep 已停止，不得把 reference 完成解释为后续流量或默认/持久 HTB 授权。

厂商预装 BBR/fq 时，运行值、持久化来源和配置所有权分别取证。`preflight` 可作为只读审计：
兼容的唯一 `/etc/sysctl.conf` 基线可选择由项目事务化接管，也可停在审计后保持厂商配置；
复杂或重复外部定义必须阻断。跨版本只能由旧版固定资产执行受管 rollback/purge 后重新安装
最新版，或在备份和控制台均已验证时干净重装；不得由新版覆盖旧 state 或手工删除受管资源。

## 总控入口验证矩阵

`debian-vps-tuning.sh` 只负责选择、校验和调用，但它决定最终执行哪一份 root 脚本，因此必须独立验证。控制器通过不代表目标 profile 或 VPS 生命周期通过。

| ID | 场景 | 预期结果 | 当前状态 |
|---|---|---|---|
| C1 | Debian 12/13，1 vCPU，384/512/767 MiB | 选择对应 `1c512m` profile，资源档 `1C512MB` | fixture 通过 |
| C2 | Debian 12/13，1 vCPU，768/1024/1535 MiB | 选择对应 `1c1g` profile，资源档 `1C1GB` | fixture 通过 |
| C3 | Debian 12/13，1 vCPU，1536/2048 MiB | 选择兼容 `1c2g` profile，资源档 `1C2GB` | fixture 通过 |
| C4 | Debian 12/13，2 vCPU，1536/2048 MiB | 选择兼容 `1c2g` profile，资源档 `2C2GB` | fixture 通过 |
| C5 | 非 Debian、非 amd64、超范围内存、2C512、2C1G 或 3C2G | 返回不支持，不调用 profile | fixture 通过 |
| C6 | 交互带宽直接 Enter | 使用 200 Mbps | fixture 通过 |
| C7 | `--port` 和 `PORT_SPEED_MBPS` | 只接受 100–1000，显式参数优先 | fixture 通过 |
| C8 | 清单缺失、重复条目、哈希不匹配 | 返回完整性错误，不调用 profile | fixture 通过 |
| C9 | curl 失败、404、超时或中断 | 返回下载错误，不回退其他来源 | fixture 通过；目标 VPS 的真实下载失败路径未注入 |
| C10 | profile 返回非零 | 控制器返回同一退出码 | fixture 通过 |
| C11 | `guided` | preflight 通过后询问；N/Enter 不 apply | rc.9 Debian 13 1C1G/1000 Mbps 的确认后 apply 路径通过；拒绝路径 fixture 通过 |
| C12 | 菜单 `apply` | 再次确认；N/Enter 不 apply | 目标 VPS 待测 |
| C13 | 无 TTY 且无 action | 返回 usage，不等待输入 | 目标 Linux 待测 |
| C14 | 状态档位与检测档位不一致 | 阻断，不自动换 profile | fixture 通过；目标 VPS 待测 |
| C15 | 固定 rc.18 Release assets | 外层固定 installer 摘要；installer 固定清单摘要；下载清单、总控、六份 profile、预算/迁移/证据/CLI/HTB 资产并逐项通过 SHA-256 | rc.18 已发布并完成当时的 19 个公开资产反向核验；rc.19 须在其独立 Release 发布后另行公开重下载，不能继承 rc.18 结果 |
| C16 | 已安装状态下无 `--port`/环境变量地重复 `apply` | 复用状态中的端口带宽；显式参数仍优先；无效状态值阻断 | fixture 通过；目标 VPS 待测 |
| C17 | `diagnose` | 默认 5 秒前后采样；输出 TCP/softnet、整机 CPU、接口和可识别 ethtool 错误增量；只读显示 TCP 非受管值、qdisc、队列、RPS/XPS/IRQ、Xray sockopt、代理进程资源和 IPv4/IPv6 policy rules；自定义 rule 才展开对应地址族全部路由表并警告常规网卡发现边界；无系统写入、主动流量或进程命令行 | CPU/接口增量、非受管 TCP 值、默认/自定义/不可读 policy rule 与条件路由表 fixture；目标 VPS 待测 |
| C18 | `benchmark` 未提供 host、iperf3、`setsid` 或 GNU `timeout`，无效端口/时长/预热/并行/地址族/run ID/1–300 秒 phase timeout，或输出目录非绝对路径/已经存在 | 明确拒绝；不覆盖旧证据，不安装软件、不改防火墙、不选择公共服务器 | 参数、timeout 和输出目录 fixture；目标 VPS 待测 |
| C19 | 用户授权的 `benchmark` | 仅向指定 iperf3 服务端执行 upload/download/both；每方向独立进程组和硬超时，TERM 后 5 秒升级 KILL；保存原始 JSON、sender/receiver、host-wide 计数、root/leaf qdisc 与 `policy-routing.txt`；校验测量窗口并以 `INCOMPLETE → COMPLETED` 提交哈希链 | schema 3 窗口、异常 JSON/计数器、mq leaf、HTB `parent 1:10`、HTB 缺叶、root 零 drop/leaf 非零 drop、manifest 失败、timeout 返回码、持久元数据和进程组回收 fixture；rc.17 目标机的一条 IPv4 上传路径已形成真实完整证据，见[项目备忘](project-memo.md)；其他方向、端点、版本和业务路径仍待测 |
| C20 | `update` 自动发现/`--target` | 同一 `major.minor` 内，rc 通道可选更高 rc 或稳定版，稳定通道排除 prerelease；显式目标允许跨线或 prerelease；拒绝降级和重复升级 | 版本优先级、稳定/rc 通道、非法版本 fixture 通过；GitHub API 真实查询待测 |
| C21 | `update` 只读升级检查 | 校验当前/目标资产，当前 verify、目标 `UPDATE_PREFLIGHT=1 preflight` 通过后输出固定 URL、哈希、端口和人工迁移顺序；不得调用 rollback/purge/apply/reboot | 调用顺序 fixture 与真实 `check_preflight_state` 状态矩阵通过；目标 VPS 只读 update 待测 |
| C22 | `/etc/sysctl.d` 等外部文件以相同值重复定义受管 key | `preflight`/`apply` 阻断；已安装状态的独立 `verify` 返回非零；`diagnose` 只读报告；项目自身文件及其符号链接不误报 | 同值冲突、受管文件别名和外部别名去重 fixture 通过；目标 VPS 负向注入不在生产机执行 |
| C23 | 旧总控与新版本 `SHA256SUMS`/profile 同目录 | 返回完整性错误，提示可能混用不同 Release 并要求独立目录；不得联网回退或修改系统 | 混合版本目录 fixture 通过；Debian 13 rc.9→rc.10 实测安全拒绝并通过隔离目录恢复 |
| C24 | `diagnose`/`benchmark` 在硬超时、`INT`/`TERM` 或其他异常中断 | 返回非零/对应信号退出码；timeout 在 TERM 已结束命令时通常为 124，需要 `--kill-after` 升级到 KILL 时可为 137；benchmark 回收隔离进程组，临时模式清理本次目录，持久模式保留含 stage/exit code 的 `INCOMPLETE`；只有完整提交才存在 `COMPLETED`；预算未知量按计划上界结算 | manifest 失败终态、timeout 124、TERM→KILL 137、实际进程组回收和 trap 结构 fixture；目标 VPS 真实信号待测 |
| C25 | 固定 TcpQuality 证据工具 | release tag、commit、三个脚本、rootfs manifest、rootfs 大小/哈希及内部 TCP_INFO/eBPF 审计元数据均一致；显式选择本地/公开模式并确认上游临时防火墙计数链；拒绝覆盖；每轮恰好一个 CSV 和 debug archive；提取流级指标来源，`nstat` 标记 `MEASUREMENT_DEGRADED`；节点响应通过 12 列 TSV schema；保存节点/CSV/debug 哈希、漂移、实际 URL、主机状态、原始日志和最终清单；任一关键步骤失败即停止；不调用本项目 apply | pinned/模式/确认/解析器 fixture、节点 schema/漂移和包装层静态门禁通过；完整 rootfs 的计数链创建/清理与中断恢复待目标 VPS 验证 |
| C26 | 厂商 `/etc/sysctl.conf` 唯一且相同值的 `fq`/`bbr` 基线 | `preflight` 零写入并报告 `PASS_WITH_PROVIDER_SYSCTL_TRANSFER`；`apply` 提交 schema 4 状态后完整备份并原子迁移；`verify` 校验原始/迁移后哈希；`rollback` 恢复原文件和安装前运行值；外部修改时拒绝覆盖并保留 `DEGRADED` | 只读分类、迁移/恢复、外部修改拒绝和 schema 3 仅限 update-preflight fixture 通过；Debian 12/13 目标 VPS 生命周期待测 |
| C27 | benchmark 流量预算与 opt-in pacing | 显式 `BENCHMARK_RATE_CAP_MBPS` 优先，否则只使用合法管理状态端口上限；按 `(seconds+omit)×方向数` 预留 payload；成功提交 sender bytes，失败、信号或超时按计划上界保守结算；只有 `BENCHMARK_ENFORCE_RATE_CAP=1` 才传递逐流 `--bitrate` | cap/公式/bitrate/持久元数据和失败保守结算 fixture；计费流量、真实吞吐和实际限速精度不由 fixture 证明 |
| C28 | HTB 实验排程生成器 | 只输出 schema 2 JSON；每次调用必须显式提供安全 `window-id`，且只能生成一个 `aba`（A1/B1/A2）或 `bab`（B2/A3/B3）三阶段窗口；反向窗口必须使用不同 ID、新证据目录和独立 operator invocation；至少 300 秒冷却，候选结论关闭后才可另建低速 A/C/A；不得执行 qdisc、流量或持久化 | `aba`/`bab` 独立窗口、缺少 ID、旧 `--repeat-cycles 2` 拒绝、180 Mbit/s 控制、非法冷却和非法控制速率 fixture 通过；目标机执行仍按独立 SOP 门禁 |
| C29 | HTB v0.4.0 执行器基线绑定 | 只接受 rc.18 schema 4、`VERIFIED`、200 Mbps 的 Debian 13 1C1G/1C2G；允许临时 100–200 Mbit/s，其中 200 仅用于端口额定 reference；活动状态保存实际 profile 和 managed-state SHA-256；profile/state 漂移、旧版本、超过端口或其他端口必须拒绝继续 | 两个允许 profile、100/200 边界及 profile/schema/version/port/hash/201 负向 fixture 通过；Basic 1C1G 的 rc.17 reference 绑定和恢复只作为历史归档，不继承为 rc.18 运行验收；1C2G smoke/A/B/A 仍待执行 |
| C30 | HTB reference/candidate 只读计划 | schema 3；默认 `reference-screen` 只生成 2–5 个 HTB200 样本且拒绝 `--rates`；显式 `candidate-sweep` 必须 ack 并绑定已复核 reference 的 manifest/analysis/completion 摘要，只接受 3–8 个唯一 100–199 Mbit/s 候选，在首尾生成相同 HTB200 reference 并正序/反序扫描；每阶段 `rate_cap_mbit == rate_mbit`，预算按实际 HTB rate/ceil 求和；sender 最低速率暴露比例、CPU idle/steal 和 softnet/interface 零异常要求必须冻结为 plan controls；不读取主机、不执行流量 | 计划与负向 fixture 通过；Basic 三次 HTB200 reference 已执行并关闭，未生成或执行 candidate-sweep；新的 candidate 计划仍需独立授权 |
| C31 | HTB reference/candidate runner | 要求 root 所有且不可被 group/world 写的固定计划、profile、稳定 HTB 工具和分析器；流量前 verify 并冻结 managed 绑定；每阶段执行 preflight→start→ACTIVE→受预算 benchmark→ACTIVE→stop→postflight；失败即停并尝试受管恢复 | mock 生命周期、绑定/hash/socket 隐私和超时进程组 fixture 通过；Basic 三次真实 reference 的 runner、endpoint 收尾和根 `fq` 恢复已在归档中复核；runner 信号中断、其他目标 VPS 和通用 A/B/A 仍待测 |
| C32 | HTB reference/candidate 分析 | 校验 source reference 摘要、session managed binding、每阶段 schema 3、COMPLETED、benchmark manifest/result hash、benchmark profile/script/state 绑定和 schema 3 测量/qdisc 契约；严格拒绝重复、缺失或非数字 CPU/softnet 计数；主吞吐使用 sender Mbit/s，重传使用 sender retransmits/GiB；每个样本必须有正 HTB root `overlimits`、完整 HTB→FQ 叶子、root/leaf drop/requeue 全零、达到冻结速率暴露比例并通过 CPU/softnet/接口门禁；旧摘要、缺字段或任一门禁异常均输出 `REVIEW_BLOCKED` 且 shortlist 为空 | 合成正/负 fixture 通过；Basic 三次样本的 schema 3、窗口、root/leaf 健康、重传和资源门禁已通过并形成 reference 结论；default-fq 对照、跨窗口复验和候选统计仍未完成 |
| C33 | 总控 `reconfigure` 参数与分派 | CLI 必须显式提供 `--port 100..1000`；默认值或 `PORT_SPEED_MBPS` 环境变量不能代替目标参数；菜单选项再次确认；只向选定的同版本 profile 透传目标端口和 `reconfigure` action | 参数、菜单和透传 fixture 待最终门禁；目标 VPS 待测 |
| C34 | profile 带宽重配置语义 | 只接受同一 rc.18/profile 的 `VERIFIED` 状态；先复算旧 buffer 契约并执行完整 verify；同值无写入；自动 buffer 随端口重算，显式 buffer 保留；有效值不变时不执行 `sysctl -p`，有效值变化时只应用项目 sysctl 文件；qdisc/swap/journald/NOFILE 不变 | 无状态、状态不一致、同值、100→200、200→500、500→200、显式 buffer 与候选验证 fixture；目标 VPS 与重启持久性待测 |
| C35 | `RECONFIGURING` 事务与恢复 | 旧 state/sysctl 固定 root-only 备份及 SHA-256 有效后才提交事务；候选状态、网络值、managed hash 和变化分类一致；失败自动按旧 sysctl→完整 verify→旧 state 顺序恢复；恢复失败保留 `DEGRADED`、备份和失败证据；普通 `verify`/`rollback`/`preflight`/`apply` 不得越过，手工 `recover` 只处理合法事务 | 元数据、备份篡改、失败注入、自动恢复、恢复失败和阶段门禁 fixture 待最终门禁；目标 VPS 故障注入待测 |
| C36 | `mq 0:` 叶 qdisc 转换与恢复 | 全 `fq_codel` 时选择无冲突的非零根 handle，重建后重新读取并保持 queue minor 集，再逐叶替换为 `fq`；已经全 `fq` 时无写入；混合自定义 `fq`/`fq_codel` 时在任何写入前拒绝；回滚用当前根 handle 与保存 minor 重建可寻址 parent；仅同一 `mq` 队列的 `:N`、`0:N`、`MAJOR:N` 可语义等价，ingress/clsact 保持独立 | 状态化 fake-`tc` 转换/无操作/拒绝/显式 handle/失败/漂移 fixture 与保存快照恢复 fixture 已通过；OCI A1 实机 `tc` 生命周期、驱动队列变化和重启持久性待测 |

本地检查入口：

```bash
python tools/render_profiles.py --check
bash tests/controller-check.sh
bash tests/static-check.sh
bash experiments/htb-aggregate/tests/static-check.sh
sha256sum -c SHA256SUMS
sudo bash tests/installer-check.sh
sudo bash tests/rc18-check.sh
shellcheck -x \
  debian-vps-tuning.sh \
  debian12-1c512m-vps-tuning.sh \
  debian12-1c1g-vps-tuning.sh \
  debian12-1c2g-vps-tuning.sh \
  debian13-1c512m-vps-tuning.sh \
  debian13-1c1g-vps-tuning.sh \
  debian13-1c2g-vps-tuning.sh \
  tcpquality-evidence.sh \
  dvt-traffic-budget.sh \
  dvt-migrate.sh \
  install.sh \
  dvt-probe.sh \
  dvt-htb.sh \
  experiments/htb-aggregate/htb-aggregate-experiment.sh \
  experiments/htb-aggregate/experiment-plan.sh \
  experiments/htb-aggregate/rate-sweep-plan.sh \
  experiments/htb-aggregate/rate-sweep-run.sh \
  experiments/htb-aggregate/rate-sweep-analyze.sh \
  tests/static-check.sh \
  tests/controller-check.sh \
  tests/installer-check.sh \
  tests/rc18-check.sh \
  experiments/htb-aggregate/tests/static-check.sh
```

主程序发布后必须从公开 Release 下载该版本 `SHA256SUMS` 列出的全部运行资产，以及 installer 和清单本身，在与仓库不同的独立临时目录复核 installer/manifest 固定摘要，并对全部 manifest 条目执行 `sha256sum -c SHA256SUMS`。0.3.0-rc.2 为25项运行资产、合计27项；冻结0.2.0的24项运行资产、合计26项仍属于其自身版本合同。五个实验脚本按清单相对路径放入 `experiments/htb-aggregate/`；GitHub 上传资产使用 basename 平铺。公开重下载未完成时，不得把远程资产验证标为通过；发布结果以实际 Release 和后续核验记录为准。历史 rc.18/rc.19 的 19 资产、17 清单项数量保留于各自日期化记录。

## 首发目标机矩阵

下表已于 2026-11-24 按用户决定退役，仅保留早期规划和当时版本结果，不再作为首次正式版门槛或现网主机清单。表中的“首要门槛”“待执行”等均属历史语境，不要求补做，也不改写为通过。当前要求见[首次正式版验收基线](#stable-release-gates)。

| ID | 系统 | 资源 | 磁盘/根文件系统 | 端口 | 内核基线 | 定位 | 状态 |
|---|---|---|---:|---:|---|---|---|
| T1 | Debian 12 | 1C1G | 10 GB / XFS | 200 Mbps | `6.1.0-51-cloud-amd64` | 主力/首要门槛 | rc.8 退出、rc.10 apply、重启严格 verify、重复 apply 通过；最终修复哈希待目标机复核 |
| T2 | Debian 12 | 1C2G | 15 GB / XFS | 200 Mbps | `6.1.0-51-cloud-amd64` | 主力/首要门槛 | 旧状态经 rc.8 profile 退出、rc.10 apply、重启严格 verify、重复 apply 通过；最终修复哈希待目标机复核 |
| T3 | Debian 13 | 1C1G | 约 10 GB / ext4 | 200 Mbps | `6.12.100+deb13-cloud-amd64` | 系统兼容 | rc.11 preflight/apply、立即与重启 verify、幂等门禁及历史 TcpQuality S1/S2 通过；后续 HTB campaign 已降为研究专用，不再作为该机升级门禁 |
| T4 | Debian 13 | 1C2G | 15 GB / ext4 | 200 Mbps | `6.12.101+deb13-cloud-amd64` | 系统兼容 | rc.12 profile 哈希绑定的 preflight/apply、立即与重启后 verify、重复 apply 通过；TcpQuality/HTB 双窗口已降为研究专用，不再作为逐机验收门禁 |
| T5 | Debian 12/13 | 1C1G | 10 GB / XFS 或 ext4 | 100 Mbps | 以实机为准 | 低带宽边界 | Debian 12 v5→rc.10 路径通过；Debian 13 rc.12 本地候选完成错误参数拒绝、purge、apply、重启 verify 和幂等门禁；最终修复哈希及严格代理验证待复核 |
| T6 | Debian 13 | 1C1G | 容量未采集 / ext4 | 1000 Mbps | `6.12.100+deb13-amd64` | 高带宽边界 | rc.9 完整退出和 swap 所有权迁移、rc.10 apply、重启严格 verify、BBR/fq/swap、重复 apply 通过；最终修复哈希待目标机复核 |
| T7 | Debian 12 | 2C2G | 以实机为准 | 200 Mbps | `6.1.x`，以实机为准 | 2C2G 资源契约 | 待执行 |
| T8 | Debian 13 | 2C2G | 以实机为准 | 200 Mbps | `6.12.x`，以实机为准 | 2C2G 系统兼容 | 待执行 |
| T9 | Debian 12 | 1C512MB | 以实机为准 | 200 Mbps | `6.1.x`，以实机为准 | 最小内存边界 | 待执行 |
| T10 | Debian 13 | 1C512MB | 以实机为准 | 200 Mbps | `6.12.x`，以实机为准 | 最小内存系统兼容 | 待执行 |

历史规划分别用 T1/T2 覆盖 Debian 12、T3/T4 覆盖 Debian 13、T5/T6 覆盖 100–1000 Mbps 输入、T7/T8 覆盖 2 vCPU、T9/T10 覆盖 512 MiB。这些固定主机要求已由 G1–G6 替代；生命周期、恢复、资源边界和业务可用性仍按当前能力范围验证。性能研究继续以明确主张和独立授权为前提。

上述目标机结果绑定测试时日志中的具体版本与 SHA-256。rc.18 不改变 rc.17 写入的 17 个 sysctl、swap、journald、NOFILE、预算或迁移状态契约，但会修正 `mq 0:` 的 qdisc 句柄处理，且 profile 版本和哈希已经变化，不能继承为 rc.18 目标机通过结论。当前环境没有目标 VPS 的 SSH 凭据，rc.18 最终哈希的首次生命周期、rc.17→rc.18 迁移、真实 OCI `mq 0:` 应用/回滚、重启持久性和真实代理链路均不能由本地或 CI fixture 冒充。

## rc.18 自动缓冲矩阵

该矩阵验证的是输入算法和资源上限，不是吞吐结论。目标 RTT 为 200 ms；512M/1G/2G 的自动目标分别为 1×/1.25×/1.5×BDP，再向上取 16/32/64 MiB 档。

| 资源档 | 100 Mbps | 200 Mbps | 500 Mbps | 1000 Mbps | fixture |
|---|---:|---:|---:|---:|---|
| 1C512MB | 16 MiB | 16 MiB | 16 MiB | 16 MiB + 截断警告 | 1000 Mbps 通过；其余待补 |
| 1C1GB | 16 MiB | 16 MiB | 16 MiB | 32 MiB | 100 Mbps 目标机候选通过；200/500/1000 Mbps fixture 通过 |
| 1C2GB/2C2GB | 16 MiB | 16 MiB | 32 MiB | 64 MiB | 200/500/1000 Mbps 通过；100 待补 |
| 2C2GB | 16 MiB | 16 MiB | 32 MiB | 64 MiB | 与 1C2GB 共用算法；控制器 CPU fixture 通过，目标机待测 |

rc.18 保持 rc.17/rc.16/rc.15/rc.14/rc.13/rc.12/rc.11/rc.10 的该矩阵。跨脚本版本时仍必须先通过只读 update 检查，再人工执行 rollback → reboot → preflight → apply → reboot → verify 建立同版本状态，不得用 `reconfigure` 接管旧版本 state。只有同一 rc.18 profile 的 `VERIFIED` 状态在服务商端口变化后才能重配置：100→200 Mbps 等价于保持 16 MiB；2G 档 200→500 Mbps 变为 32 MiB，500→200 Mbps 恢复 16 MiB。fixture 只验证推导、事务和恢复逻辑，不证明目标 VPS 的实时 sysctl、生效持久性或性能。

## 每台目标机的生命周期矩阵

下表保留退役 T1–T10 矩阵的历史生命周期记录。M 编号可用于定位既有测试意图，但历史空项不再构成补做要求；新候选按 G1–G6 记录版本、摘要、环境和结果。M13/M15 等主动测量仍按研究条件另行授权，恢复和故障注入优先使用隔离环境。历史已完成范围见[rc.2 验收记录](#rc2-fleet-acceptance)，当前部署见[最新基线](#current-fleet-baseline)。

| 阶段 | 操作 | 关键判据 | T1 | T2 | T3 | T4 | T5 | T6 | T7 | T8 | T9 | T10 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| M0 | 基线采集 | OS、内核、CPU、内存、根文件系统、磁盘、双栈、qdisc、swap 可追溯 | 待执行 | 待执行 | 待执行 | rc.12 通过 | 待执行 | 部分完成，磁盘容量与地址未采集 | 待执行 | 待执行 | 待执行 | 待执行 |
| M1 | 未安装状态执行 `verify` | 退出码 5；提示先运行 `preflight`/`apply`；无系统写入 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M2 | `preflight` | 退出码 0；识别资源档和文件系统；无系统写入 | 待执行 | rc.7 通过 | 待执行 | rc.12 通过（含厂商 sysctl 迁移门禁） | rc.12 修正前候选通过 | rc.9 通过 | 待执行 | 待执行 | 待执行 | 待执行 |
| M3 | `apply` | 退出码 0；状态为 `VERIFIED`；含 NOFILE drop-in，swap/qdisc 符合预期 | 待执行 | rc.7 通过 | 待执行 | rc.12 通过 | rc.12 修正前候选通过 | rc.9 通过 | 待执行 | 待执行 | 待执行 | 待执行 |
| M4 | 立即 `verify` | 退出码 0；sysctl、qdisc、journald、swap、drop-in 一致 | 待执行 | rc.7 通过 | 待执行 | rc.12 通过 | rc.12 修正前候选通过 | rc.9 通过 | 待执行 | 待执行 | 待执行 | 待执行 |
| M5 | 重启后 `verify` | 退出码 0；BBR、fq、sysctl、swap 持久 | 待执行 | rc.7 通过 | 待执行 | rc.12 通过 | rc.12 修正前候选通过 | rc.9 通过 | 待执行 | 待执行 | 待执行 | 待执行 |
| M6 | 重复 `apply` | 退出码 0；报告无需重复写入；无重复 fstab/unit | 待执行 | rc.7 通过 | 待执行 | rc.12 通过 | rc.12 修正前候选通过 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M7 | 安装 3X-UI 后严格验证 | `REQUIRE_PROXY_SERVICE=1 verify` 通过；x-ui/Xray 运行时 NOFILE ≥ 65536 | 待执行 | rc.7 通过 | 待执行 | 待执行 | 待执行 | rc.9 安装后及再次重启后通过 | 待执行 | 待执行 | 待执行 | 待执行 |
| M8 | VLESS + REALITY + TCP | IPv4/IPv6 按实际能力建立连接；连续传输无异常 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M9 | 普通 `rollback` | 恢复 qdisc/sysctl，删除 drop-in；脚本 swap 默认保留；状态可追溯 | 待执行 | rc.7 实际恢复通过；rc.8 后置验证待复测 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M10 | 回滚后重启 | `status` 正确；无残留 unit/sysctl/journald/drop-in | 待执行 | rc.7 通过 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M11 | 显式 purge | `swapoff` 成功才删除 swap/fstab 行；失败时保留证据 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M12 | 业务负载期间 `diagnose` | 记录 TCP/softnet/CPU/接口/ethtool、qdisc、队列/IRQ、Xray、代理进程及 policy rules；自定义规则时记录对应全部路由表；无配置写入 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M13 | 授权 iperf3 benchmark | 固定 endpoint/地址族/时长/run ID/新目录；验证进程组硬超时、`policy-routing.txt`、原始 JSON、计数、PASS/COMPLETED/哈希；确认不当作代理业务结果 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M14 | 固定 Release 安装器 | 外层 installer SHA-256、内置 manifest SHA-256、逐资产哈希均通过；版本化目录为 root-owned 且不可被 group/world 写；`current`/`dvt` 原子切换；安装前后 sysctl/qdisc/state 不变 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M15 | advisory-only `dvt probe` | `--plan-only` 零流量；超预算/无授权 host/无 cap 阻断；实际样本固定单流并记录 `rate_cap_enforced=true`；每个样本及顶层证据哈希通过；只输出 `REVIEW_REQUIRED`/`REVIEW_BLOCKED`，state/sysctl/qdisc 不变 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M16 | 同值或有效值不变的 `reconfigure` | 同值只验证无写入；100→200 等 buffer 档位不变时只更新管理文件注释、哈希和 state，不重写运行时 sysctl；qdisc/swap/journald/NOFILE 不变 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M17 | 有效值变化的 `reconfigure` | 2G 档 200→500 自动 buffer 从 16 MiB 变为 32 MiB；500→200 恢复 16 MiB；只通过项目 sysctl 文件应用；完成态为 `VERIFIED`，重启后再次 verify | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |
| M18 | 重配置失败与 `recover` | 在 sysctl 应用、候选验证和恢复步骤注入失败；可恢复路径回到旧 `VERIFIED` 配置；不可完整恢复时保留 `DEGRADED`、事务备份和失败证据，修复外部原因后 `recover` 成功 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 | 待执行 |

状态初始化还必须覆盖 jq 构造器失败路径：状态 JSON 未成功提交时，不得创建 sysctl、journald、helper、unit 或 x-ui drop-in；脚本应删除本次进程创建的 qdisc 快照、JSON 临时文件和空状态目录，并明确报告“未写入系统配置”。

状态兼容性测试必须使用 Debian 12 的 jq 1.6 语义，至少覆盖：0 字节、仅空白、`null`、缺字段对象、多个连续 JSON 对象、jq 编译失败、jq 转换失败和有效单对象。任何无效输入都不得覆盖既有状态。不能只用 jq 1.7/1.8 的 `-e` 空输入退出码证明兼容。

rc.2 空状态的 `recover` 必须拒绝一般损坏 JSON、有效状态、仍存在项目文件、脚本 swap/fstab 行、活动 fq helper 或 qdisc 不一致；成功时只能把状态目录改名隔离，不能删除证据。

已有任何管理状态时，`preflight` 不得输出可直接应用的“通过”：`VERIFIED`/`APPLIED` 应引导执行 `verify` 或先回滚，`SWAP_RETAINED` 应引导显式 purge；`RECONFIGURING` 或带合法 `.reconfigure` 元数据的 `DEGRADED` 必须先执行 `recover`，其他事务状态才要求完成 `rollback`。

独立 `preflight` 的状态阻断不得破坏重复 `apply`：相同参数且状态为 `VERIFIED` 时，`apply` 必须进入验证后无写入返回；参数不同或事务状态不允许时才阻断。

sysctl 校验应比较归一化后的字段值：内核通过 `sysctl -n` 返回的连续空格或制表符只用于显示对齐，不构成配置差异；字段数量或任一字段数值变化仍必须失败。NOFILE 审计必须把 `/proc/<PID>/limits` 的 soft/hard 两列分别输出，不能受脚本全局 `IFS` 影响。未安装 3X-UI 时，已托管 drop-in + 无服务属于正常待安装状态；安装后必须验证 `LimitNOFILESoft`、`LimitNOFILE`、主进程和直接 Xray 子进程，任一运行时 soft 或 hard limit 低于 65536 都失败。

事务阶段顺序必须为 `PREPARED → APPLYING → APPLIED → VERIFIED`。`APPLYING` 必须在首个系统文件写入前提交。`PREPARED`、`ROLLBACK_PENDING` 或 `DEGRADED` 只有在项目文件均不存在、外部 swap 未被脚本接管、当前 qdisc 与快照语义一致且原始 sysctl 已恢复时，才允许直接清理残留状态。

带宽重配置使用独立的 `VERIFIED → RECONFIGURING → VERIFIED` 事务。任何系统文件变化前必须存在可校验的旧 state/sysctl 备份；候选验证未完成前不得删除事务元数据。恢复必须先验证备份路径、类型、所有权、权限、摘要和旧状态语义，再恢复旧 sysctl 文件并应用、按旧状态完整验证，最后原子恢复旧 state。任何一步失败都不得清理恢复证据或把状态报告为 `VERIFIED`。

## qdisc 回归矩阵

自定义 qdisc 测试应在可恢复的测试 VPS 或控制台可救援环境执行。测试前后保存 `tc -j qdisc show`；比较 `kind`、`handle`、`parent` 和 `options`，不能只看 qdisc 名称。

| ID | 初始拓扑 | apply 预期 | rollback 预期 | 状态 |
|---|---|---|---|---|
| Q1 | 根 `fq`，含非默认参数 | 不执行 replace，参数不变 | 不执行 replace，参数不变 | 待执行 |
| Q2 | 根 `fq_codel`，仅含受支持参数 | 切换为 `fq` | 按快照恢复 `fq_codel` 参数 | 待执行 |
| Q3 | 根 `mq`，叶子全为自定义 `fq` | 不替换任何叶子 | 不替换任何叶子 | 待执行 |
| Q4 | 根 `mq`，叶子混合 `fq`/`fq_codel` | 只替换 `fq_codel` 叶子 | 原 `fq` 不动，恢复原 `fq_codel` | 待执行 |
| Q5 | HTB/TBF/CAKE 或未知层次 | `preflight` 阻断，无写入 | 不适用 | 待执行 |
| Q6 | 根 `fq_codel`，`tc` 显示 `limit 10240p`，JSON 时间比整毫秒少 1 微秒 | 切换为 `fq` | 用纯整数 `limit 10240` 恢复；±1 微秒视为语义一致 | 待执行 |
| Q7 | 默认参数、无附加层次的根 `pfifo_fast` | 切换为 `fq` | 恢复根 `pfifo_fast` 并通过语义比较 | fixture 通过；目标机待执行 |
| Q8 | 自定义参数或带附加层次的 `pfifo_fast` | `preflight` 阻断，无写入 | 不适用 | fixture 通过；目标机待执行 |

## 业务性能矩阵

本节用于获准的业务性能或负载验证，不是面板、代理连接与重连基本验收的同义项。当前五台用户确认不回填本表；只有明确性能主张或可复现症状需要这些证据时，才按独立方案和预算执行。

调优脚本不自动生成流量。应使用受控客户端和固定 VLESS + TCP + REALITY 配置，在相同路由时段记录至少三次测试；保留中位数以及异常值，不只保存最好结果。

| 并发 | 目标 | 必记指标 | 通过判据 |
|---:|---|---|---|
| 1 | 单连接起速与稳定吞吐 | 首包/握手时间、5 s/30 s 吞吐、重传、CPU、RSS | 无连接失败；与未调优基线相比不得出现可重复的明显退化 |
| 3 | 一般低并发 | 每连接吞吐、聚合吞吐、p50/p95 RTT、重传、softnet drop/time_squeeze | 三连接持续可用，无队列丢包持续增长 |
| 5 | 典型峰值 | 聚合吞吐、公平性、p95 RTT、CPU steal/system、Xray RSS | 五连接无异常断开；512M 档无 OOM/持续 swap thrash |
| 10 | 设计上限 | 成功连接数、聚合吞吐、p95/p99 RTT、重传、CPU、内存、swap | 10 个连接均建立并持续传输；无 OOM、服务重启或系统失联 |

四个资源档至少各取得 200 Mbps/200 ms 目标下的 1、3、5、10 并发证据。100、500、1000 Mbps 或其他自定义端口值用于带宽边界扩展；高 BDP 线路还要记录实际 RTT 和 profile 是否发生缓冲截断。不同 VPS 的吞吐绝对值不能直接互相替代。

## TcpQuality 重复测试协议

TcpQuality 只作为外部线路观察，不作为 sysctl、qdisc、3X-UI 或代理体验的单独验收。一次测试序列开始前必须固定并保存：

- TcpQuality release tag、commit SHA、三个脚本、`rootfs-manifest.json` 和 rootfs 的 SHA-256；
- 完整命令行以及显式 `-c`、`-s`、`-p`、`TCPQUALITY_MODE` 和运行模式；参数语义必须绑定固定 commit；
- VPS boot ID、内核、profile 脚本 SHA-256、管理状态和 `PORT_SPEED_MBPS`/RTT/BUF_MAX；
- IPv4/IPv6 默认路由、测试开始/结束时间和当前版本 `diagnose` 脱敏日志；
- 本地 debug archive、指标来源和可获得的机器可读结果；公开模式还要保存报告 ID，并记录报告/debug bundle 的上传边界；只有远程图片时必须标记不可复算。

rc.16 的 `tcpquality-evidence.sh` 沿用 rc.13 的固定 TcpQuality 资产和证据契约，必须使用预先固定的本地目录、rootfs SHA-256、显式模式和尚不存在的证据目录；每轮保存唯一 CSV/debug archive、通过固定 schema 校验的 `all`/`tos` 节点前后快照、节点/CSV/debug 哈希、逻辑节点增删、节点 IP 变化、主机状态、`retransmission-evidence.tsv` 和最终 `SHA256SUMS`。只有 `ebpf_*` 或 `tcp_info_*` 来源可用于流级重传比较；`nstat` 回退必须标记为降级，不能用于调优因果判断。旧版整机 `TcpRetransSegs` 裸增量与新版流级百分比不得拼接比较。成功批次必须存在 `COMPLETED` 且不存在 `INCOMPLETE`。节点快照不一致不自动删除证据，但变化节点不得直接进入同节点配对结论；固定本地资产不等于固定远端节点、测速端点、运营商路径或测试时段。

一次 smoke 或同日配对序列至少重复 3 次；要形成性能结论，同一配置还应覆盖低负载、白天和晚高峰，每个时段至少重复 5 次。比较中位数、P95 和异常节点复现率，不比较单次最佳值；工具 commit、节点集合、参数、VPS、内核、profile 或业务负载任一变化都应开始新的序列。即使固定 commit，远端测试节点和运营商路径仍可能变化，不能把时间先后直接解释为脚本因果。

## 已取得的目标机证据

2026-08-16，一台脱敏的 Debian 13.6、1 vCPU、1974 MiB、15 GB ext4、200 Mbps、内核 `6.12.101+deb13-cloud-amd64` 目标机，使用 `debian13-1c2g` rc.12 profile（SHA-256 `4381df00360eea2c0396184c40cb4157d12bd79f204eebdaf06069df609f4f1f`）完成只读 preflight、厂商 `/etc/sysctl.conf` 中 `fq`/`bbr` 归属迁移、apply、立即 verify、重启后 boot ID/受管文件哈希复核和重复 apply 幂等门禁。终态为 schema 4 `VERIFIED`、BBR、根 `fq`、16 MiB TCP 缓冲上限、活动项目 swap 和 active `proxy-vps-fq.service`。该证据覆盖 T4 的 M0、M2–M6；未执行未安装状态 M1、代理严格验证、真实业务、benchmark 或 HTB A/B/A，不得上推为这些阶段通过。

2026-08-02，Debian 12 1C1G、1000 Mbps 目标机使用 rc.6 完成受控空状态恢复，随后 `preflight` 通过。`apply` 已写入并切换到 fq，但 `verify` 把 `tcp_rmem`/`tcp_wmem` 的制表符对齐误判为值不一致，因此事务按设计自动回滚；日志确认“回滚完成，管理状态已清理”。这证明 recover 和该次失败回滚路径通过，不代表 M3 apply 通过，也不代表 rc.7 已在目标机通过。

2026-08-02，Debian 12 1C2G、200 Mbps、已有外部 `/swapfile-3xui` 的目标机使用 SHA-256 `8c241f3a5c58ab34c5d7286621ab52e2552dd17cdeaa4aa1c46137c17d53d7e4` 的 rc.7 完成干净迁移、preflight、apply、立即/重启后 verify、重复 apply、严格 3X-UI verify、rollback、回滚后重启、重新 apply 和最终重启后严格 verify。rollback 立即恢复为功能参数一致的 `fq_codel`，内核自动分配 `handle 8001:`，时间字段回显比快照少 1 微秒；重启后恢复为原始 `handle 0:`、`target 4999`、`interval 99999`。外部 swap 始终保留，x-ui/Xray 始终活动。该证据证明 rc.7 实际生命周期成功，同时暴露其恢复命令后缺少删除状态前语义复核；rc.8 已修复但尚未取得目标机运行证据。

2026-08-03，Debian 13 1C1G、929 MiB、1000 Mbps、ext4、内核 `6.12.100+deb13-amd64` 的目标机使用固定 `v0.1.0-rc.9` Release 总控入口，自动选择 `debian13-1c1g-vps-tuning.sh`，profile SHA-256 为 `9fd70c593b83d41337c6dfcada737855ce583e8bc3451ee8bb5952db850c81c6`。安全引导、preflight、首次 apply 和立即验证均为退出码 0、警告 0；安装 3X-UI 前重启后联网 verify 通过，`proxy-vps-fq.service` 为 loaded/active/enabled，BBR、默认 fq、`eth0` 实际根 fq 和 1024 MiB `/swapfile-proxy` 均保持。安装 3X-UI 后严格 verify 通过，再次重启后严格 verify 仍通过；新 `x-ui.service` 主进程和直接 Xray 子进程 NOFILE soft/hard 均为 65536/65536。该证据覆盖 T6 的 M2–M5、M7 和固定 Release 真实下载，不覆盖 M0 完整基线、M1、M6、M8–M11，也不证明业务性能。

2026-08-06，一台脱敏的 Debian 13 1C1G、200 Mbps、ext4、内核 `6.12.100+deb13-cloud-amd64` 目标机完成 rc.11 `preflight`、apply 后语义与受管文件哈希门禁、重启后 verify 和重复执行幂等门禁。相同固定 TcpQuality commit/rootfs 和 `-c 30 -s 0 -p 16 --all` 参数下，调优前 S1 与调优后 S2 各保存三轮文本、CSV 和节点快照。该证据证明 rc.11 生命周期与采集流程可执行；由于 S1/S2 时点不同、远端节点可变化且没有同时段随机交错对照，不能把组间差异识别为 rc.11 的因果性能收益，也不能替代 rc.12–rc.16 最终哈希验证。

2026-08-07，一台脱敏的 Debian 13 1C1G、967 MiB、100 Mbps、10 GB ext4、内核 `6.12.101+deb13-cloud-amd64` 目标机运行 rc.12 本地候选。已有 500 Mbps 状态时，`apply --port 100` 在系统写入前以退出码 4 拒绝；随后普通 rollback 恢复原 qdisc 并保留项目 swap，显式 `PURGE_CREATED_SWAP=1 rollback` 完成清理。按 100 Mbps 重新执行后，重启后 `verify` 与重复 `apply`/`verify` 均返回 0；运行值为 BBR + fq，1024 MiB 项目 swap 活动，失败 unit 为 0。服务商 minimal 镜像原本不存在 `/etc/sysctl.conf`，preflight、apply 和重启均未创建该文件，状态记录迁移为 `NOT_REQUIRED`。该运行暴露了“参数不一致时请先 rollback”提示会诱导不必要普通回滚，以及不存在文件却记录 `0/0/000` 占位所有权的问题；修正会改变 profile 哈希，因此本记录只作为缺陷复现和修正前候选证据，不能替代最终候选的哈希绑定复核。3X-UI 尚未安装，M7/M8 未覆盖。

qdisc 快照往返测试必须区分显示单位和命令输入：不得把文本输出的 `p` 后缀拼入 `limit`；`memory_limit` 使用 `tc -j` 返回的原始字节整数。`target`、`interval` 和 `ce_threshold` 可容忍 ±1 微秒回显量化差异。快照 `handle 0:` 与内核自动分配的 classless qdisc handle 视为等价；显式非零 handle、kind、parent、root 及其他 options 仍严格比较。恢复命令成功后还必须执行后置语义比较；不一致时保留状态和快照并进入 `DEGRADED`。

## 每台 VPS 的验收顺序

```text
基线采集
→ 总控脚本安全引导/独立 preflight
→ 总控脚本确认后 apply
→ verify
→ reboot
→ verify
→ 重复 apply
→ 安装/启动 3X-UI v3.4.2
→ REQUIRE_PROXY_SERVICE=1 verify
→ VLESS/REALITY 客户端连接
→ rollback
→ reboot
→ status
```

控制器目标机证据必须额外保存：控制器版本、固定 Release tag、自动档位、所选文件名、端口带宽、打印的 SHA-256、底层 action 和最终退出码。使用总控入口不得替代对同一 profile 的独立脚本回归；二者至少各执行一次 preflight、apply、verify 和 rollback。

## 必须保存的脱敏证据

```bash
cat /etc/os-release
uname -a
free -m
df -h /
findmnt -n -o FSTYPE /
ip -br address
ip -4 route show default
ip -6 route show default
sysctl net.ipv4.tcp_available_congestion_control
sysctl net.ipv4.tcp_congestion_control
sysctl net.core.default_qdisc
tc -j qdisc show
swapon --show
systemctl status proxy-vps-fq.service --no-pager
systemctl show x-ui.service -p LoadState -p ActiveState -p MainPID -p LimitNOFILE -p LimitNOFILESoft
ufw status verbose
```

不要上传密码、UUID、REALITY 私钥、API Token、TLS 私钥或未脱敏配置。

## 通过条件

以下是相关功能及负载场景的判据集合，须按[当前门禁](#current-validation-gates)选择适用项，不要求每次迁移都执行全部操作。重复 apply、普通 rollback、purge、重配置和并发负载各需对应证据；本次五台基本验收不自动证明这些额外场景通过。

- 所有命令退出码符合文档；
- `apply` 后关键验证全部通过；
- 重启后 BBR、fq、sysctl 和 swap 状态保持；
- 重复 `apply` 不产生重复 fstab 行或漂移文件；
- UFW 规则和代理配置不被修改；
- 先调优、后安装 3X-UI 时不需要额外重启；若 apply 时 x-ui 已活动，脚本不主动重启，必须在人工重启服务或主机后再通过严格验证；
- `x-ui.service` 和直接 Xray 子进程运行时 NOFILE soft/hard limit 均不低于 65536；
- VLESS + REALITY + TCP 可以实际建立连接；
- 回滚只删除本项目管理的文件；
- 回滚失败时状态和证据保留；
- 普通回滚保留 swap，显式 purge 只在 `swapoff` 成功后删除。
- 原本已经是 `fq` 的根或 `mq` 叶子在 apply/rollback 后保持原有参数；
- XFS 根文件系统允许创建 swap，已知不适用或未知文件系统只警告并跳过；
- 1/3/5/10 并发业务矩阵无连接失败、OOM、意外服务重启或持续增长的 softnet/qdisc 丢包。

## 失败路径

本节列出产品回归和适用目标环境测试的覆盖要求，不授权在正常业务 VPS 上注入故障；已有本地、CI、隔离 VM 与实机结果按层级分别引用。

至少覆盖：四个资源档边界、512M 自动缓冲截断和显式越界拒绝、已有 swap、同名非项目 swap 文件、XFS、已知不适用和未知根文件系统、磁盘不足、sysctl 冲突、厂商相同值 `fq`/`bbr` 的只读分类、事务迁移、故障恢复、外部修改拒绝、schema 3 只读升级兼容、同名非项目 unit/drop-in、带自定义参数的根 `fq`、常规和非常规 `pfifo_fast`、`mq` 下混合 `fq`/`fq_codel` 叶子、qdisc 快照仅 `refcnt` 不同、qdisc 时间回显相差 1 微秒、`fq_codel limit` 文本输出带 `p`、`noqueue`、复杂 qdisc、双栈不同默认网卡、未安装项目状态时执行 `verify`、已有 `DEGRADED` 状态时执行 `preflight`、0 字节/空白/多文档状态、状态 JSON 构造器编译失败、状态转换失败、rc.2 空状态 recover、状态提交前应用中断、`DEGRADED` 无活动配置恢复、调优后尚未安装 3X-UI、停止的 `x-ui.service`、NOFILE 低于 65536、缺失的 Xray 子进程、应用中断、`swapoff` 失败、`/etc/fstab` 过滤或原子替换失败，以及已安装非默认带宽下的重复 `apply`。

## README 迁入的历史验证摘要

以下内容从 `c8fcfbcc4d2cd4bb40eeb7bbc594e1d07d9c3a61` 的 README 迁入，保留原信息日期、样本数、版本与证据限制；不计为当前版本新增运行结果。

### 真实环境验证基线（截至 2026-08-07）

截至 2026-08-07，项目已取得下列脱敏目标机证据。表中编号代表验证记录，不代表 VPS 数量；同一资产在不同时期的同类配置可以形成多条记录。公开文档不记录服务商、区域、IP、域名、主机名、面板端口、订阅地址、账号、凭据、证书标识或可反查报告 ID。

| 记录 | 操作系统与内核系列 | VPS 配置 | 存储/网络 | 已覆盖路径 | 证据边界 |
|---|---|---|---|---|---|
| C1 | Debian 13；Linux 6.12 系列 | 1 vCPU / 约 1 GiB；`debian13-1c1g` | ext4；套餐上限 1000 Mbps | 固定 rc.9 资产校验、安全引导、`preflight`、`apply`、立即/重启后 `verify`、安装 3X-UI 后严格验证；BBR、fq、swap 和 NOFILE 重启后保持 | 只证明对应 rc.9 产物和该配置类别的主路径，不继承为后续 rc 结论 |
| C2 | Debian 12；Linux 6.1 系列 | 1 vCPU / 约 1 GiB；`debian12-1c1g` | XFS；套餐上限 200 Mbps | 退出 rc.8 后完成 rc.10 候选 `apply`、重启后普通/严格 `verify` 和重复 `apply`；重复执行未重写配置 | 不替代最终 Release 资产复核，不证明代理吞吐或线路质量 |
| C3 | Debian 12；Linux 6.1 系列 | 1 vCPU / 约 2 GiB；`debian12-1c2g` | XFS；套餐上限 200 Mbps | 退出 rc.8 后完成 rc.10 候选 `apply`、重启后普通/严格 `verify` 和重复 `apply`；3X-UI 主进程及 Xray 直接子进程 NOFILE 为 65536/65536 | 不覆盖 2C2G、512 MiB、其他文件系统或最终 Release 资产 |
| C4 | Debian 13；Linux 6.12 系列 | 1 vCPU / 约 1 GiB；`debian13-1c1g` | ext4；套餐上限 1000 Mbps | 使用隔离目录完成 rc.9→rc.10 候选迁移、重启后严格 `verify` 和重复 `apply` | 这是迁移记录，配置类别可能与 C1 重合；不代表新增一台独立 VPS |
| C5 | Debian 13；Linux 6.12 系列 | 1 vCPU / 约 1 GiB；`debian13-1c1g` | ext4；套餐上限 200 Mbps | 固定 rc.11 候选完成 `preflight`、`apply`、立即/重启后 `verify`、幂等门禁，以及固定 commit/rootfs 的三轮 S1 与三轮 S2 TcpQuality 采集 | 原始证据私有保存；只证明 rc.11 生命周期和两时段线路观察，不证明 rc.12–rc.16 最终哈希或调优导致性能改善 |
| C6 | Debian 13；Linux 6.12 系列 | 1 vCPU / 967 MiB；`debian13-1c1g` | 10 GB / ext4；套餐上限 100 Mbps | rc.12 本地候选完成校验和复核、错误参数退出、显式 swap purge、100 Mbps `preflight`/`apply`、重启后 `verify` 和重复 `apply`；BBR、fq、1024 MiB swap 持久，缺失的 `/etc/sysctl.conf` 未被创建 | 暴露并修正了改参提示和缺失文件元数据；原运行绑定修正前 profile 哈希，最终候选仍须重跑哈希绑定门禁；未安装 3X-UI，不覆盖严格代理验证或性能收益 |

每条记录均绑定测试时的脚本哈希。脚本内容或 SHA-256 改变后，必须按 [验证矩阵](validation.md) 重新取证；版本名称或配置值相同不足以继承原结论。rc.16 最终哈希尚未完成目标 VPS 生命周期、端口重配置与恢复、真实 benchmark 超时/信号回收、策略路由诊断、严格代理验证和 TcpQuality 证据工具验证。

### 1C2G / 200 Mbps 性能观察案例

同一 Debian 12、1C2G 配置类别曾在旧 v6 配置和 rc.10 配置下分别运行 TcpQuality。本文只保留聚合结果；报告 URL、报告 ID、精确测试时间、服务商和区域不公开。原始报告保存在维护者的私有证据集中。

三次报告均显示 `bbr`、`fq`、TCP 发送缓冲 `4K/64K/16M` 和接收缓冲 `4K/128K/16M`。下表每格依次为“零异常 / 1–20% / >20%”：普通回程按丢包率分档，大包回程按重传率分档，每类包含 93 个判定项。

| 脱敏样本 | IPv4 回程 | IPv4 大包回程 | IPv6 回程 |
|---|---:|---:|---:|
| v6 基线样本 | 93 / 0 / 0 | 91 / 0 / 2 | 69 / 24 / 0 |
| rc.10 样本 A | 92 / 1 / 0 | 84 / 7 / 2 | 67 / 23 / 3 |
| rc.10 样本 B | 93 / 0 / 0 | 92 / 0 / 1 | 79 / 14 / 0 |

同一 rc.10 配置的两个时段样本中，IPv4 大包零重传节点由 84 变为 92，IPv6 零丢包节点由 67 变为 79。组内波动已经大于或接近 v6 与 rc.10 样本 A 的组间差异。这三次观测不能证明 v6 或 rc.10 的内核参数更快，也不能将个别区域或运营商的集中异常唯一归因于某条路由。测试时段、运营商链路、测速节点、共享宿主机负载和工具版本均可能影响结果。

样本量同样不足：v6 只有一次，rc.10 只有两次，无法估计稳定分布。TcpQuality 未指定 `-s` 时随机使用内置包长，默认 `-c` 每个节点只发送 30 个包。该工具直接测试 VPS 网络栈，不经过 3X-UI、VLESS、REALITY 或客户端链路。现有证据以远程图片为主，缺少可供公开复算的机器可读原始表格。

这些报告不足以支持回退 rc.10、修改 rc.11–rc.16 的 17 个受管 sysctl，或增加激进参数。仅当准备形成可发布的性能或永久整形主张时，研究协议才固定 TcpQuality commit、脚本 SHA-256、节点文件和 `-c/-s/-p` 参数，并在受控环境比较中位数、P95 与异常节点复现率。普通业务 VPS 验收只覆盖真实 VLESS + REALITY + TCP 冒烟，不重复全量公网性能矩阵。完整分层见 [验证矩阵](validation.md)。
