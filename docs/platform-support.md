# 跨平台持久配置支持

`v0.3.3` 增加 `0.3.2` 来源：Debian 无接管来源走 checkpoint，已接管来源及 Ubuntu 由固定 `v0.3.2` 退出后新装，见[迁移指南](migration.md#migration-v033)；准确隔离结果、测试 VPS 实机路径及单台 Debian 13/x86_64 业务验收见[候选验证](validation.md#stable-033-candidate)和[实机记录](validation.md#stable-033-x86-canary)。较新内核的 Ubuntu 24.04 主机与 26.04 一样，`tcp_rmem` 默认上限可能随启动变化。

`v0.3.2` 新增的来源与恢复边界见[升级契约](stable032-migration-and-canary.md)，准确隔离结果见[28 项平台验证](validation.md#stable-032-candidate)。单台 Debian 13/x86_64 的真实迁移与业务验收见[实机记录](validation.md#stable-032-x86-canary)。

日期：2026-12-02。本页支持合同面向 **v0.3.1**，延续 [v0.3.1-rc.1](releases/v0.3.1-rc.1.md) 修复。平台与策略范围保持，新增该 RC 到正式版的来源路径；准确工程、21 组平台和实机结果见[正式版说明](releases/v0.3.1.md)。在线入口的[当前公开回执](https://github.com/alieismy/vps-tuning/blob/master/docs/validation.md#stable-031-public-release)在发布后独立维护。

已公开的 [v0.3.0](releases/v0.3.0.md)、[v0.3.1-rc.1](releases/v0.3.1-rc.1.md)、更早版本及独立文档版的 tag/Release/资产保持不变，证据只绑定原版本。旧冻结 [0.2.0](releases/v0.2.0.md)和未公开 0.3.0-rc.1 不直接迁入；原[限定 0.2.0 退出合同](migration.md#frozen-020-exit-fresh)保留其 0.3.0 目标与指定主机的历史效力，不扩展新白名单。

## 平台与资源选择

当前范围纳入 Debian 12、Debian 13、Ubuntu 24.04/26.04 LTS，架构为 `x86_64` 与 `aarch64`。使用原生 systemd 的完整 Linux 主机；需要实际可用的 BBR、fq、sysctl 和可恢复 qdisc，系统名称不替代能力检查。其他 Ubuntu 版本、其他发行版和容器持久化未纳入。

- 原 Debian 四个 CPU/内存组合仍映射原六份 profile，ID、BDP 系数、内存上限、swap/journald 默认保持兼容；ARM64 上也按相同的资源组合选择。
- 其他 Debian 组合选择 `debian12-adaptive` 或 `debian13-adaptive`；Ubuntu 24.04/26.04 分别选择 `ubuntu2404-adaptive` / `ubuntu2604-adaptive`。至少 1 个可用逻辑 CPU、384 MiB 可识别物理内存，不再按最大 CPU/RAM 档位拒绝。
- 已有 `.profile.id` 必须与选择结果一致。跨 OS、资源缩放导致的 profile 切换不自动覆盖旧状态；仍需按原恢复和迁移流程处理。
- 安装器只安装经过同一清单校验的资产。持久 `preflight/apply/verify/reconfigure/rollback` 复用既有事务、文件所有权、mq/fq 拓扑处理与恢复入口。

## 缓冲和带宽策略

受管 `--port` 接受 **1–10000 Mbps**，默认仍为 200 Mbps。此值是服务商套餐上限的配置输入，参与 BDP（带宽时延积）计算，不创建限速器，也不代表通过相应速率的性能验收。

自适应 profile 使用以下明确上限：

```text
socket_cap = min(256 MiB, max(16 MiB, physical_RAM / 32))
BDP_target = port_Mbps × 125 × target_RTT_ms
auto_buffer = min(socket_cap, 向上选择 16/32/64/128/256 MiB)
```

BDP 超过封顶时明确报告 `auto-clamped`；显式 `BUF_MAX` 超过资源上限则拒绝。socket 上限不是预分配内存，也不是所有连接的总内存保证；连接数与业务占用仍须观测。现有 profile 保留 1×/1.25×/1.5×BDP 的策略。全部计算使用字节，不新增 `tcp_mem`，不假定 ARM64 的内存页大小。

新增 profile 默认 `ENABLE_SWAP=0`，管理员仍可显式启用原有受管 swap 事务。journald 使用固定 128 MiB 持久/64 MiB 运行上限，不随物理内存无限放大。17 项受管 sysctl、BBR+fq 默认和非持久 HTB 边界保持。

schema 4 的 `profile` 增加 `os_id`/`os_version` 描述字段；Debian 保留 `debian_version`，Ubuntu 将其置为 `null`。旧 schema 4 读取契约不要求新增字段，不会把 Ubuntu 伪装成 Debian。当前0.3.1的Debian checkpoint来源为 `0.2.0-rc.4` / `0.2.0-rc.5` / `0.3.0-rc.2` / `0.3.0` / `0.3.1-rc.1`，同OS/架构/profile、已保存带宽1–10000Mbps；未公开rc.6仅保留代码兼容，不新增来源验收承诺。Ubuntu24.04/26.04的rc.2、0.3.0和0.3.1-rc.1采用各自固定旧版完整恢复退出、重启后新装目标的路径，不提供自动checkpoint或旧state转换。冻结0.2.0、未公开0.3.0-rc.1不直接迁入，不支持跨OS/profile或原地OS升级。

## 旧状态与迁移

历史问题（2026-10-04）：rc.1 对旧 schema 4 存在目标预检版本误拒绝。[rc.2 预发行版](releases/v0.2.0-rc.2.md)修复这一只读预检；rc.2 的平台结果按下方独立提交记录，不由 rc.1 生命周期结论替代。[rc.3](releases/v0.2.0-rc.3.md) 只改交互界面、版本标识和迁移来源，其平台结果同样按固定提交单独记录。[rc.4](releases/v0.2.0-rc.4.md)修正异版菜单引导并接受 rc.3 来源，调优与原恢复门禁保持；其 CI 结果须独立记录。

安装新版本只替换执行入口，不迁移旧managed state。现有主机保留来源完整固定资产和状态，按[当前迁移指南](migration.md#migration-v031)使用准确0.3.1本地bundle及独立prefix，不提前切换全局dvt。未发布目标不能运行依赖公开Release的在线update；本地Debian prepare仍核验公开固定来源，只有PREPARED后才进入恢复、两次重启、目标apply/verify与COMPLETE，再切换入口。未创建项目swap时显式选择disabled或create/size，原swap大小、RTT及buffer意图由checkpoint冻结。

Ubuntu的rc.2、0.3.0和0.3.1-rc.1须由各自固定旧版先verify/rollback，立即核对17项原值、原队列/文件与完整清理，重启后以经核验的新启动基线全新应用0.3.1并再次重启验证，详见[Ubuntu退出后新装](migration.md#ubuntu-v031-exit-fresh)。Ubuntu26.04的tcp_rmem默认值可能随内核启动变化；该路径不放宽Debian迁移的17项跨启动原值检查，不宣称旧state原值迁移。预算ledger和未知材料先核验迁到树外，不能删除来绕过恢复门禁。

历史限定冻结0.2.0到0.3.0路径仅适用于已只读确认的Debian13/amd64、2CPU/约1GiB、debian13-adaptive、无swap、单默认接口且恢复证据完整的来源。固定旧版先verify、树外备份及确认控制台恢复点，再rollback核对17项原值/完整mq两fq_codel叶/受管清理；重启后再次精确核对，才按原1000Mbps、RTT200ms、auto buffer、无swap意图全新应用目标并再次重启严格verify。其[限定契约](stable-migration-design.md#frozen-020-exit-fresh)不转换旧state、不生成checkpoint，不覆盖旧版swap/查询、多接口或安装器缺陷，也不扩展到其他0.2.0主机。该路径的既有实机结果见[0.3.0验收](validation.md#stable-030-real-host)，不作为本轮0.3.1的未执行迁移或新授权。

现网重装状态见[当前部署基线](validation.md#current-fleet-baseline)。是否采用须结合恢复缺陷、维护窗口及逐台条件；隔离 CI 不证明真实客户端业务，历史 checkpoint 及 TCP 基线恢复归档只由对应固定原工具接续，不跨目标复用。

本轮发现更早版本可能只保存 `tcp_rmem/tcp_wmem` 的第一项。缺少另外两项时，新迁移器拒绝创建 checkpoint，新回滚路径保留状态并拒绝写入。即使项目文件已经消失，仍不能据此证明内核原值已恢复，因此完整性检查也不为“仅清理残留状态”跳过。这是有意保留的恢复边界。

遇到拒绝时，保留状态、原版完整资产和备份，停在只读盘点。只有可核验的应用前快照或原始配置能支持逐项恢复；不能把当前调优值、发行版默认值或同型号主机的值猜作原值，也不要删除/修改状态来绕过检查。没有原始证据时，应在独立恢复任务中评估有业务备份的干净系统重建；历史 rc.5 目标可在明确接受新恢复语义并单独授权后，使用[有来源的 TCP 基线恢复工具](tcp-baseline-recovery.md)建立替代基线；当前0.3.1不接受该工具的历史目标归档，不能据此绕过完整性检查。本版不能自动补回历史丢失字段。历史 rc.5 目标的来源范围为 `0.1.0-rc.1`–`0.1.0-rc.19`、`0.2.0-rc.2`、`0.2.0-rc.3` 与 `0.2.0-rc.4`，端口带宽限 100–1000 Mbps；不支持 `0.2.0-rc.1` 来源。该历史范围不作为当前0.3.1的来源允许列表。恢复归档只被同工具版本迁移器接受，rc.2/rc.3/rc.4 归档须先完成各自目标，不能跨版本复用。

## 验证矩阵

### 0.3.1 准确版本验证

固定运行提交 `f4d4d97dfc4410bde100811e8ac69e4fb9947a68` 的本地与 Linux/root/ACL 门禁通过；21 组原始归档全部核验，包括9组新装、8组Debian迁移、4组Ubuntu退出后新装，首轮20组成功，另一组仅复验一次后成功。准确来源、恢复与失败过程见[验证记录](validation.md#stable-031-candidate)，不以旧RC结果替代。选定0.3.0 Debian13/amd64 adaptive、2CPU/约939MiB、无swap主机已完成两次重启和COMPLETE，25项技术终检通过；16:00:13–16:30:16（Asia/Singapore，约1803秒）的7次技术采样及终点25项检查全部通过，严格verify退出0且state字节不变。用户独立报告客户端与面板业务及观察全程正常、无新增异常，见[实机记录](validation.md#stable-031-real-host)。公开路径仍由发布后的[动态回执](https://github.com/alieismy/vps-tuning/blob/master/docs/validation.md#stable-031-public-release)维护。

### 历史 0.3.0 验证

准确版本状态见[验证记录](validation.md#stable-030-candidate)。必要范围为九组新装、既有四组rc.4/rc.5来源迁移、新增Debian13 amd64 rc.2 legacy迁移，以及Ubuntu24.04 amd64/26.04 ARM64的旧版退出后新装两组。新增入口或本地fixture成功不计为Linux/真实客体通过；未执行部分保持待验证，不借用rc.2或0.2.0的旧结果。在原16组之外新增的一组限定冻结0.2.0退出后新装测试状态见[独立记录](validation.md#frozen-020-exit-fresh-validation)，新增限定VM已经通过，准确测试修订、归档、原失败记录和独立主CI状态由该记录维护，不借原结果替代。该组仅原生veth双tx显式mq100根两fq_codel叶，不是云NIC或mq0原生覆盖；mq0的既有fixture和限定实机验收保持独立。代表实机业务及至少30分钟正常使用、正式公开发布/回验另行记录。

### 0.3.0-rc.2 验证

准确提交、Linux 主 CI、九组新装及四组固定来源迁移结果见[统一验证记录](validation.md#rc2-030-release-validation)。原 0.3.0-rc.1 开发修订的 13 组验证只适用于其原字节，见[工程自查验证](validation.md#工程自查后的开发修订2026-11-30)。本次不得借用历史结果宣布新版本已验收。

### rc.5 验证矩阵

平台固定提交 `e4f437d235e2a636f225c7d1c987479674168ff6`；受测 head 与合并提交同 tree；重复主线平台作业 45163411375 已取消，不记为通过。 [平台生命周期 CI](https://github.com/alieismy/vps-tuning/actions/runs/45150198919)七组成功且归档已核验：Debian 12/13、Ubuntu 24.04 的 x86_64/ARM64 和 Debian 13 x86_64 legacy，均为 rc.5 VERIFIED、两次客体 boot ID 变化、17 项 sysctl 及 qdisc 恢复通过。详细版本与发布绑定见[rc.5 验证记录](validation.md#rc5-release-validation)。属于隔离客体全新安装生命周期，不能替代存量迁移、实际代理业务或吞吐验收。

### rc.4 历史验证矩阵

rc.4 运行资产固定提交：`e03531f9bd7bdb31118f1a0b93b0b12b94ae4d80`；[平台生命周期 CI 38337708776](https://github.com/alieismy/vps-tuning/actions/runs/38337708776)。七组全部成功，七份归档均完成大小与 GitHub SHA-256、rc.4 VERIFIED 状态、两次客体 boot ID 变化、17 项 sysctl 及 qdisc 恢复复核。完整结果、必需 CI、Linux PTY 回归及 26 项公开资产回验见[验证说明](validation.md)及[发布说明](releases/v0.2.0-rc.4.md)。这些是隔离客体全新安装生命周期证据，不代表 rc.2/rc.3 → rc.4 实机迁移或存量主机验收。

| 平台 | x86_64 | ARM64 |
|---|---|---|
| Debian 12 | e03531f 完整生命周期通过 | e03531f 完整生命周期通过 |
| Debian 13 | e03531f 完整生命周期通过 | e03531f 完整生命周期通过 |
| Ubuntu 24.04 LTS | e03531f 完整生命周期通过 | e03531f 完整生命周期通过 |

另有 Debian 13 x86_64 legacy：e03531f 完整生命周期通过。下方 rc.3 及更早结果属于历史版本证据，不能替代 rc.4 的固定提交验证。真实 SSH 客户端视觉和真实 VPS 菜单作业仍未验收。

### rc.3 历史验证矩阵

rc.3 固定提交：`bd42f248ae67ada39e1b5c07918cf742cb0201c4`（与发布合并提交 `08ce204` 文件树相同）；[平台生命周期 CI 38279339634](https://github.com/alieismy/vps-tuning/actions/runs/38279339634)。结果：七组全部成功。七组归档复核：七份归档均核对大小与 GitHub SHA-256、rc.3 VERIFIED 状态、两次客体 boot ID 变化、17 项 sysctl 及 qdisc 恢复。这些是全新安装生命周期证据，不代表 rc.2 → rc.3 迁移或存量主机验收。

| 平台 | x86_64 | ARM64 |
|---|---|---|
| Debian 12 | bd42f24 完整生命周期通过 | bd42f24 完整生命周期通过 |
| Debian 13 | bd42f24 完整生命周期通过 | bd42f24 完整生命周期通过 |
| Ubuntu 24.04 LTS | bd42f24 完整生命周期通过 | bd42f24 完整生命周期通过 |

另有 Debian 13 x86_64 legacy：bd42f24 完整生命周期通过。

### rc.2 历史验证矩阵

rc.2 固定提交：`764c016b2009ad21aae68ceee8d052f5469e7a72`；[平台生命周期 CI 38111714946](https://github.com/alieismy/vps-tuning/actions/runs/38111714946)。结果：七组全部成功。七组归档复核：七份下载归档均核对大小与 GitHub SHA-256、rc.2 VERIFIED 状态、两次客体 boot ID 变化、17 项 sysctl 及 qdisc 恢复。这些隔离客体证据不代表五台存量 VPS 迁移或业务验收。

五台 Debian 13 存量 VPS 的迁移和基本业务验收已取得独立于上述 CI 的逐台证据，见[五台验收记录](validation.md#rc2-fleet-acceptance)。其范围为 1C1G／1C2G、100／200／500 Mbps，不扩大本页其他平台、硬件或性能证据。

| 平台 | x86_64 | ARM64 |
|---|---|---|
| Debian 12 | 764c016 完整生命周期通过 | 764c016 完整生命周期通过 |
| Debian 13 | 764c016 完整生命周期通过 | 764c016 完整生命周期通过 |
| Ubuntu 24.04 LTS | 764c016 完整生命周期通过 | 764c016 完整生命周期通过 |

另有 Debian 13 x86_64 legacy：764c016 完整生命周期通过。运行资产保持已验证候选字节；既有 rc.1 的开发和失败记录保留如下，不冒充 rc.2 证据。

### rc.1 历史验证矩阵

| 平台 | x86_64 | ARM64 |
|---|---|---|
| Debian 12 | `5b53adc` 完整生命周期通过 | `5b53adc` 完整生命周期通过 |
| Debian 13 | `5b53adc` 完整生命周期通过 | `5b53adc` 完整生命周期通过 |
| Ubuntu 24.04 LTS | `5b53adc` 完整生命周期通过 | `5b53adc` 完整生命周期通过 |

证据来自固定 `5b53adc72320471225c1b3c55bf741703985d81f` 的 [CI 36540841895](https://github.com/alieismy/debian-vps-tuning/actions/runs/36540841895)，七个 job 全部成功，七份归档的大小、GitHub digest 和客体状态均已逐项复核。表中六组 adaptive 外另有 Debian 13 x86_64 legacy，其 1024 MiB swap 创建、重启验证和回滚清理通过。26 项发布文件与该提交及固定运行实现 `9ea12a6` 逐字节一致，后续发布文档同步不改变这些运行资产。

Ubuntu ARM64 首轮在 cloud-init 处理 APT 索引时达到 25 分钟准备期限，尚未执行项目安装。后继测试由同版本 ARM runner 提供官方 jq 依赖包，准备阶段通过，但仍花费约 22 分钟；安装、首次 apply、同值幂等通过后，在重配置过程中达到 600 秒测试期限。两次失败记录均保留，不计为通过。

第二轮客体启用 QEMU `max` 的 QARMA5 指针认证算法。[QEMU 8.2.2 官方说明](https://github.com/qemu/qemu/blob/v8.2.2/docs/system/arm/cpu-features.rst#tcg-vcpu-features)明确指出 QARMA 软件模拟开销高。`5b53adc` 只对 Ubuntu ARM64 TCG 客体使用 `max,pauth-impdef=on`，保留指针认证能力，记录 CPU 模型；它不提供密码强度或硬件性能证据。镜像、产品代码、资源、期限、两次重启与全部恢复断言不变。后继完整生命周期通过：准备约 5.5 分钟、首次应用阶段约 7 分钟，随后两次重启与全部恢复对照通过；这一测试环境修正不修改 VPS 配置。

`tests/platform-vm.py` 使用固定日期目录和官方镜像摘要、一次性 SSH 凭据、严格主机密钥校验和独立 QEMU 客体；生命周期覆盖校验安装、重复安装、preflight、apply、同值幂等、1→10000→1 Mbps 重配置、真实客体重启、verify、rollback 及再次重启。比较 17 项 sysctl、qdisc 参数、受管文件和状态，保存镜像/架构/内存/页大小/boot ID 及运行输出。客体内不执行公网 iperf3，不接触用户 VPS。

adaptive 矩阵的 x86_64 客体为 KVM 4C4G，ARM64 客体在 ARM runner 上使用 QEMU/TCG 2C1536M；legacy 为 x86_64 1C1024M。软件模拟验证的是实际 ARM64 内核与用户态的功能行为，不用于比较性能。更大 RAM 的封顶另由输入边界回归覆盖；本矩阵不能证明特定云厂商 24 GiB 等大内存机型、64 KiB 内存页或其业务性能。

0.3.2-rc.1 的 Ubuntu 26.04 ARM TCG 启动修正候选使用 `max,pauth=off`，保留其余 max 特性及上述资源和门禁；它不覆盖 PAuth 能力或返回地址保护。Ubuntu 24.04 的 impdef 配置和上方历史证据不变，KVM 不变。准确诊断与候选验证状态见[启动修正记录](validation.md#release-032-arm-boot-validation)。

控制器与资源策略另有原有档位、扩展组合、极端输入、缓冲封顶及显式超限的离线回归。它们不能替代上表的原生生命周期，更不能证明 3X-UI/Xray 业务或吞吐改善。

首轮固定 `d38ec3f` 的 x86_64 客体在回滚读回对照中失败：快照采集把 `tcp_rmem/tcp_wmem` 的制表符分隔三元组截为首项，内核接受单值写入但保留后两项。修正保留完整向量、在回滚前拒绝不完整旧快照，并在恢复后读回核对。迁移准备也拒绝缺少原值的来源状态；更早版本丢失的字段不能由本候选自动重建，不应手工猜值或绕过检查。首次失败不记为生命周期通过，后继修正须重新运行。

客体另外覆盖内核自动创建的 `fq 0:` 完整参数恢复、owner SIGKILL 及期限看护接管，不发送公网测试流量。这些属于隔离 VM 证据，不冒充用户业务 VPS 的故障注入验收。

## 与前两阶段的关系

自动 `measure` 仍不修改系统配置。临时 `htb-sweep` 仍只接受单根 fq；Ubuntu/ARM64 的持久 apply 支持不会扩大临时实验到 mq。候选区间必须满足原预算与有效性门禁；未出现可靠拐点并不阻止独立的平台功能验收。持久 HTB 仍是需临时实验与业务对照的独立策略，没有在本候选中启用。

旧 `probe`、离线 `calibrate_probe.py` 和 `dvt htb` 研究入口保留各自的速率/证据范围。离线校准明确拒绝 adaptive profile，不能把生成器中 256 MiB 的绝对封顶误当成小内存主机的实际资源预算；这不影响独立 `measure`、`htb-sweep` 或持久配置生命周期。
