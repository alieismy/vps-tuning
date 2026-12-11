# 升级、旧状态与历史恢复

**当前固定目标为 `v0.3.3`。** 准确制品和来源契约见[正式版说明](releases/v0.3.3.md)及[下方操作](#migration-v033)。选定主机的实际迁移及业务验收见[实机记录](validation.md#stable-033-x86-canary)，发布状态和公开下载、安装、迁移结果见[公开回验记录](https://github.com/alieismy/vps-tuning/blob/master/docs/validation.md#stable-033-public-release)。旧目标章节保留原版本、摘要和阶段效力。

**历史正式版 `v0.3.0` 已于 2026-12-01 发布**，以公开 0.3.0-rc.2 为基线。范围及固定制品见[发布说明](releases/v0.3.0.md)，公开下载、安装、显式跨线 update 和迁移回验见[发布验证](validation.md#stable-030-public-release)。选定的冻结 0.2.0 代表主机已完成限定退出后新装及技术、业务和正常使用验收，见[实机记录](validation.md#stable-030-real-host)；该结果不自动授权其他主机的写入或重启。下面保留完整固定 bundle 和独立目标入口流程；公开 rc.2 及更早目标的命令、摘要仍只适用于对应版本，不直接替换版本号套用。

**历史问题（2026-10-04）：** 已发布 rc.1 的目标 profile 会把旧 schema 4 的版本不一致报告为笼统状态错误；旧版 verify 成功不能解除此拒绝。[rc.2 预发行版](releases/v0.2.0-rc.2.md)修复只读预检，仍保留恢复完整性门禁。当前正式版继续保留原值完整性门禁；下方历史 rc.5 及更早目标的固定资产说明仅用于接续原任务，不替代当前目标的准确版本验证。

盘点原值时应直接读取受管状态，而不是当前内核的调优值。下面命令只输出非敏感摘要，不修改状态：

```bash
jq '{schema_version,script_version,state,profile_id:.profile.id,
     port_speed_mbps:.network.port_speed_mbps,
     original_tcp_rmem:.original_sysctls["net.ipv4.tcp_rmem"],
     original_tcp_wmem:.original_sysctls["net.ipv4.tcp_wmem"]}' \
  /var/lib/proxy-vps-tuning/state.json
```

两项原值各须为完整的三个整数。若各只有 `4096`，即使目标预检通过，仍应停在恢复证据核查；`ALLOW_EMPTY_STATE_RECOVERY=1` 不适用于有效旧状态的缺失三元组。历史完整三元组只有在能证明对应同一主机、本次部署的应用前状态及其间配置连续性时，才能作为恢复依据。对于明确接受新恢复语义的历史 rc.5 目标任务，rc.5 完整源码另提供[带来源的 TCP 基线恢复工具](tcp-baseline-recovery.md)：保留原件，区分历史证据与替代值，再接续迁移；该工具不由安装器部署，不属于下面命令的通用强制选项，其归档只被同版本迁移器接受，不能交给 rc.2 迁移器解除缺失原值门禁。

<a id="migration-v033"></a>

## 迁移或安全退出后新装到 v0.3.3

### v0.3.3 的来源与固定目标入口

| 来源与实际状态 | 路径 |
|---|---|
| Debian 12/13，同 profile 的 `0.2.0-rc.4`、`0.2.0-rc.5`、`0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1`、`0.3.1` | 固定来源 checkpoint，保留 17 项原值、配置意图与两次重启门禁 |
| Debian 12/13，`0.3.2-rc.1` 或 `0.3.2`，且接管扩展唯一为 null | 同一 checkpoint；未登记原件或扩展缺失/重复均拒绝 |
| Debian 13，已接管外部 sysctl 的 `0.3.2-rc.1` 或 `0.3.2` | 由对应固定 Release 恢复退出，重启核验后新装 0.3.3 并重新确认接管 |
| Ubuntu 24.04/26.04，`0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1`、`0.3.1`，或合法无接管的 `0.3.2-rc.1`、`0.3.2` | 固定来源恢复退出、重启核对干净基线，再新装目标 |

不直接迁入的来源、准备要求及恢复材料与 [v0.3.2 节](#migration-v032)相同。以下 root Bash 命令准备独立目标入口；`/root/dvt-target-0.3.3` 和 checkpoint 应尚不存在。公开下载安装器时先核对[发布回执](https://github.com/alieismy/vps-tuning/blob/master/docs/validation.md#stable-033-public-release)，固定 URL 失败即停止；发布前只能使用已核验的完整离线 bundle 及 `--source-dir`。

```bash
(
  set -Eeuo pipefail
  test "$(id -u)" -eq 0
  test ! -e /root/dvt-target-0.3.3
  test ! -L /root/dvt-target-0.3.3
  dvt_install_dir="$(mktemp -d)"
  trap 'rm -rf -- "$dvt_install_dir"' EXIT
  curl --fail --show-error --silent --location \
    --proto '=https' --proto-redir '=https' \
    --connect-timeout 15 --max-time 120 --max-redirs 5 --remove-on-error \
    --output "$dvt_install_dir/install.sh" \
    'https://github.com/alieismy/vps-tuning/releases/download/v0.3.3/install.sh'
  printf '%s  %s\n' \
    'd71ef0c9dd8db0b3448020640121436954bc8ca923f4cdf146c079d8affd2db1' \
    "$dvt_install_dir/install.sh" | sha256sum -c -
  bash "$dvt_install_dir/install.sh" --prefix /root/dvt-target-0.3.3 --no-launch
  test "$(/root/dvt-target-0.3.3/bin/dvt --version)" = 'controller=0.3.3 release=v0.3.3'
)
```

全局旧入口继续承担来源状态恢复。安装目标入口后，先用全局入口运行严格 verify（例如 `env REQUIRE_PROXY_SERVICE=1 PROXY_SERVICE_UNITS=x-ui.service dvt verify`），再按实际状态选择下一节；发布后 `dvt update --target v0.3.3` 可做只读检查。

### v0.3.3 的 Debian 无接管来源 checkpoint

swap 与服务参数的选择规则同 v0.3.2 节；示例对应无项目 swap 且业务服务为 `x-ui.service` 的主机。

```bash
/root/dvt-target-0.3.3/bin/dvt migrate prepare \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.3 \
  --swap-policy disabled --proxy-unit x-ui.service
bash /var/lib/debian-vps-tuning-migrations/to-0.3.3/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.3
```

核对 PREPARED、准确来源与 `0.3.3` 目标、profile、网络参数、swap 和服务列表后：

1. 执行 `bash /var/lib/debian-vps-tuning-migrations/to-0.3.3/dvt-migrate.sh rollback --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.3`，到达 ROLLED_BACK_REBOOT_REQUIRED 后第一次人工重启。
2. 重连后执行同一 checkpoint 的 `continue`，到达 TARGET_APPLIED_REBOOT_REQUIRED 后第二次人工重启。
3. 重连后再次 `continue`，到达 COMPLETE 后用同一准确安装器（`--source-dir` 或上方固定 URL）切换全局入口，保留 `--no-launch`。
4. 核对 `dvt --version`、status、严格 verify、服务及管理可达性，再检查客户端连接、传输、断开重连与面板，完成至少 30 分钟正常使用观察。

失败或 SSH 中断时，按 v0.3.2 节的对账与[阶段及恢复契约](stable-migration-design.md#阶段及恢复)接续。

### v0.3.3 的已接管来源与 Ubuntu 退出后新装

已接管外部 sysctl 的 `0.3.2-rc.1` 或 `0.3.2` 来源不进入 checkpoint：先由与来源相同的固定 Release 完成 verify、原件校验与 rollback/purge，重启核对接管前持久值和运行值，再新装准确 0.3.3，重新执行 takeover preflight 并用新计划摘要 apply。旧授权不跨版本或跨启动继承。

Ubuntu 的 `0.3.2` 与更早来源均由各自准确旧版恢复退出、重启后新装 0.3.3：按 [Ubuntu 退出后新装步骤](#ubuntu-v031-exit-fresh)的六阶段控制执行，但目标安装、预检、apply 和最终 verify 必须使用本节固定 0.3.3 制品（上方安装命令或[离线 bundle](usage.md#offline-v033)），来源恢复仍使用各自准确旧版；记录为“来源固定版本退出、0.3.3 全新应用”。除 Ubuntu 26.04 外，使用较新内核的 Ubuntu 24.04 主机也可能出现 `tcp_rmem` 默认上限随启动变化（实测见[测试 VPS 路径](validation.md#stable-033-candidate)）；按该节的同启动依据处理，其余 16 项、队列和文件仍须满足恢复检查。

<a id="migration-v032"></a>

## 迁移或安全退出后新装到 v0.3.2

### 来源与固定目标入口

| 来源与实际状态 | 路径 |
|---|---|
| Debian 12/13，同 profile 的 `0.2.0-rc.4`、`0.2.0-rc.5`、`0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1`、`0.3.1` | 固定来源 checkpoint，保留 17 项原值、配置意图与两次重启门禁 |
| Debian 12/13，`0.3.2-rc.1` 且接管扩展唯一为 null | 同一 checkpoint，未登记原件或扩展缺失/重复均拒绝 |
| Debian 13，`0.3.2-rc.1` 已接管外部 sysctl | 按下方固定 RC 退出和重新确认流程 |
| Ubuntu 24.04/26.04，`0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1`、`0.3.1` 或合法无接管 `0.3.2-rc.1` | 固定来源恢复退出、重启核对干净基线，再新装目标 |

冻结 `0.2.0`、未公开 `0.3.0-rc.1`、同版本、跨 OS/profile 及其他未列来源不直接迁入。未公开 `0.2.0-rc.6` 保留代码兼容，未增加公开来源验收承诺。来源须为合法 VERIFIED 状态，原值、原件和所有权完整；活动重配置、迁移、HTB 或恢复事务必须先按其固定工具解决。

先确认控制台、业务备份和维护窗口。将完整来源安装包、state、qdisc/厂商/接管原件、17 项原值、boot ID、配置意图和业务恢复材料保存到受管树外 root-only 目录，并回读摘要。以下 root Bash 命令准备独立目标入口；`/root/dvt-target-0.3.2` 和 checkpoint 应尚不存在。发布前可使用已核验的完整离线 bundle；公开下载安装器时先核对[发布回执](https://github.com/alieismy/vps-tuning/blob/master/docs/validation.md#stable-032-public-release)，固定 URL 失败即停止。

```bash
(
  set -Eeuo pipefail
  test "$(id -u)" -eq 0
  test ! -e /root/dvt-target-0.3.2
  test ! -L /root/dvt-target-0.3.2
  dvt_install_dir="$(mktemp -d)"
  trap 'rm -rf -- "$dvt_install_dir"' EXIT
  curl --fail --show-error --silent --location \
    --proto '=https' --proto-redir '=https' \
    --connect-timeout 15 --max-time 120 --max-redirs 5 --remove-on-error \
    --output "$dvt_install_dir/install.sh" \
    'https://github.com/alieismy/vps-tuning/releases/download/v0.3.2/install.sh'
  printf '%s  %s\n' \
    '7c141fdcef543a763ad9ee525bafbacfbf12ac15b72055f77a1af73737fdc34c' \
    "$dvt_install_dir/install.sh" | sha256sum -c -
  bash "$dvt_install_dir/install.sh" --prefix /root/dvt-target-0.3.2 --no-launch
  test "$(/root/dvt-target-0.3.2/bin/dvt --version)" = 'controller=0.3.2 release=v0.3.2'
)
```

安装器核对内置清单摘要及全部 25 项运行文件。全局旧入口继续承担来源状态恢复。安装目标入口后，用准确来源 profile 运行严格 verify，再按实际状态选择下一节；发布后 `dvt update --target v0.3.2` 可做只读检查。

### Debian 无接管来源的 checkpoint

来源没有项目 swap，且明确决定目标也不创建时，可使用下例。来源有项目 swap 时保留其既有策略；确需创建时按[迁移契约](stable-migration-design.md)显式设置 `--swap-policy create --swap-mib N`。按实际业务显式设置 `--proxy-unit`，示例中的 `x-ui.service` 仅适用于该服务。

```bash
/root/dvt-target-0.3.2/bin/dvt migrate prepare \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.2 \
  --swap-policy disabled --proxy-unit x-ui.service
bash /var/lib/debian-vps-tuning-migrations/to-0.3.2/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.2
```

核对 PREPARED、准确来源与 `0.3.2` 目标、profile、网络参数、swap 和服务列表全部符合预期。prepare 写入树外恢复材料，后续始终使用 checkpoint 固定工具。

1. 执行 `bash /var/lib/debian-vps-tuning-migrations/to-0.3.2/dvt-migrate.sh rollback --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.2`。确认旧状态退出、恢复成功并到达 ROLLED_BACK_REBOOT_REQUIRED 后，执行第一次人工重启。
2. 重连后执行 `bash /var/lib/debian-vps-tuning-migrations/to-0.3.2/dvt-migrate.sh continue --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.2`。工具检查 boot ID、17 项原值并按冻结意图预检/apply；达到 TARGET_APPLIED_REBOOT_REQUIRED 后，执行第二次人工重启。
3. 重连后再次执行同一 continue。严格 verify、冻结意图及基线检查通过后才到 COMPLETE。核对状态，再使用相同准确安装器切换全局入口，保留 `--no-launch`。安装器 SHA-256 为上方固定值，完整离线包可通过 `--source-dir` 安装。
4. 核对 `dvt --version`、status、严格 verify、服务及管理可达性，再检查固定客户端连接、传输、断开重连与面板，完成至少 30 分钟正常使用观察。

失败或 SSH 中断后先对账实际阶段和 boot ID，再按[阶段及恢复契约](stable-migration-design.md#阶段及恢复)接续。PREPARED 且来源未变时可 cancel。目标 rollback 后重装旧版，须先确认恢复后的干净基线，再重新预检和确认。已完成同字节 0.3.2 灰度的主机在公开时无需重复上述迁移和重启。

### 已接管 RC 与 Ubuntu 的退出后新装

Debian 13 已接管外部 sysctl 的 RC 来源须由固定 `v0.3.2-rc.1` 完成 verify、原件校验与 rollback/purge，核对外部文件字节、元数据、17 项即时运行值及旧状态退出，再重启。重启后分别核对接管前持久值和运行值的合同，保留差异依据；确认干净基线后新装准确 0.3.2，重新执行 takeover preflight 和 apply 确认，使用新计划摘要。目标完成后再重启并严格 verify，完整边界见[接管来源升级契约](stable032-migration-and-canary.md#3-已接管-rc-的退出与重新接管)。

Ubuntu 采用同样的来源固定恢复、重启后新装责任顺序。按[Ubuntu 退出后新装步骤](#ubuntu-v031-exit-fresh)的六阶段控制执行，但目标安装、预检、apply 和最终 verify 必须使用本节固定 0.3.2 制品，来源恢复仍使用各自准确旧版。保留无项目 swap 时的明确 disabled 决策，buffer auto 意图及显式服务列表。Ubuntu 26.04 的启动后 TCP 默认上限变化仍需按该节记录依据；来源/目标/原值不匹配时停止。

<a id="migration-v031"></a>

## 迁移或安全退出后新装到 v0.3.1

### 来源、固定材料与停止条件

本节适用于固定 `v0.3.1`，先按[固定制品](releases/v0.3.1.md#固定制品)核验完整 bundle；在线下载先核对[当前公开回执](https://github.com/alieismy/vps-tuning/blob/master/docs/validation.md#stable-031-public-release)。安装入口不会迁移 state；`0.3.1-rc.1` 也必须完成下述路径，不能直接 apply 正式版或手改版本。

| 来源 | 路径与边界 |
|---|---|
| Debian12/13 `0.2.0-rc.4`、`0.2.0-rc.5`、`0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1` | 同 OS/架构/profile 的 schema2 checkpoint；来源 VERIFIED，完整 17 项原值、网络/swap/服务意图与恢复材料，两次人工重启 |
| Ubuntu24.04/26.04 `0.3.0-rc.2`、`0.3.0`、`0.3.1-rc.1` | [固定旧版退出后新装](#ubuntu-v031-exit-fresh)，不支持 Ubuntu checkpoint 或旧 state 转换 |
| 未公开 `0.2.0-rc.6` | 仅保留 Debian 代码兼容，不增加公开来源验收承诺 |
| 冻结 `0.2.0`、未公开 `0.3.0-rc.1`、跨 OS/profile、原地 OS 升级及其他未列来源 | 不直接迁入；下方限定冻结来源合同保持原目标和指定主机的历史范围 |

先用准确来源 profile 核验状态；完整来源 bundle、state、qdisc/厂商文件、17 项原值、boot ID、配置意图及必要业务备份放在受管树外 root-only 目录并校验摘要。确认控制台/救援、SSH和适用的 swapoff 内存余量。原值缺失、来源非 VERIFIED、活动重配置/HTB/迁移、归属不明或恢复失败均停止。**正式目标不会修复旧来源 rollback**；来源与现存 checkpoint 始终使用其固定原工具，不删除状态、active、账本或改版本绕过。

### Debian：独立目标入口和 checkpoint

以下约定准确完整 bundle 已校验并位于 `/root/dvt-0.3.1-bundle`，独立 prefix 和 checkpoint 尚不存在；这些是本地路径约定，不是下载成功声明。安装后不提前切全局入口：

```bash
bash /root/dvt-0.3.1-bundle/install.sh \
  --source-dir /root/dvt-0.3.1-bundle --prefix /root/dvt-target-0.3.1 --no-launch
/root/dvt-target-0.3.1/bin/dvt --version
```

版本须为 `controller=0.3.1 release=v0.3.1`。来源固定旧 profile 先 verify；公开后可显式执行 `dvt update --target v0.3.1` 做只读检查，发布前不调用依赖未公开目标的在线 update。下面 prepare 示例仅用于**来源没有项目 swap，且明确决定目标也不创建**的情况：

```bash
/root/dvt-target-0.3.1/bin/dvt migrate prepare \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.1 \
  --swap-policy disabled
bash /var/lib/debian-vps-tuning-migrations/to-0.3.1/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.1 |
  jq -e 'select(.phase=="PREPARED" and .target_version=="0.3.1") | {phase,source_version,target_version,profile_id,intent}'
```

来源有项目 swap 时省略 disabled，保留原大小；来源无项目 swap 但决定创建时显式用 `--swap-policy create --swap-mib N`（512–4096）。create 遇到外部活动 swap 或不支持的根文件系统时在来源退出前拒绝，不能靠删除外部 swap 绕过。按实际服务指定适用的 `--proxy-unit NAME.service`，核对 port、RTT、buffer、swap、unit 全部冻结意图后才维护。

以下步骤分阶段人工执行，前一步成功且达到对应阶段才继续：

1. 用 checkpoint 固定工具执行 `rollback --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.1`。到达第一次重启门禁后人工重启；失败保全来源状态、材料和输出，不提前重启。
2. 重连后用同一工具执行 `continue --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.1`。核对新 boot ID、17 项原值和目标预检后才按冻结意图 apply；达到 TARGET_APPLIED_REBOOT_REQUIRED 后第二次人工重启。
3. 重连后再次 continue，严格验证成功才到 COMPLETE。核对 status 和准确目标版本，再使用同一已校验 bundle 的安装器切换全局入口，保留 `--no-launch`；不再次 apply。最后核对版本/status/verify、适用的严格服务、SSH/控制台及客户端连接、重连和小量传输，按维护方案完成正常使用观察。

PREPARED 且来源未变时可用固定工具 cancel；其他失败按[阶段及恢复契约](stable-migration-design.md#阶段及恢复)接续。COMPLETE 只表示技术事务完成，不代表业务验收；目标 rollback 也不等于自动降级。

<a id="ubuntu-v031-exit-fresh"></a>

### Ubuntu：固定旧版退出后新装 v0.3.1

仅限上表准确公开来源、同 OS/架构/profile。逐台保存阶段记录，无 checkpoint 自动续跑保证；不执行 Ubuntu 系统升级。目标使用本节准确 0.3.1 bundle，来源必须使用其**自身版本**的固定 bundle，不能用 RC1 代替 0.3.0 或 rc.2 执行旧状态恢复。

1. **来源核验。** 固定旧 profile verify，通过后归档完整恢复材料和 port、RTT、buffer_mode/显式值、swap 归属/大小、代理 unit、原队列与 17 项原值；created=false 不等于已决定 disabled，须明确目标意图。
2. **固定旧版退出。** 对应旧 profile rollback；有项目 swap 且需完全退出时显式 purge，先确认内存余量。核对 state/受管文件完整清理、项目 swap 的活动项/路径/受管 fstab 行，以及厂商文件和队列恢复。外部配置不归本工具删除；失败保留材料，不用新版卸载旧状态。
3. **即时恢复核验与第一次重启。** 将全部17项运行值与归档原值按空白规范化后精确比较，核对完整 qdisc/文件/厂商恢复结果，成功后才重启。状态消失本身不是恢复证据。
4. **新启动基线。** 核对 boot ID变化和管理可达，归档新启动的17项值。Ubuntu26.04 的 tcp_rmem 默认上限可能随启动变化：须有同启动默认值依据，其余16值及队列/文件仍须满足恢复检查；无法解释的差异停止，不放宽 Debian checkpoint 的17项跨启动检查。
5. **按意图全新应用。** 对准确 0.3.1 Ubuntu profile 显式传入已核验的 port、RTT、buffer、ENABLE_SWAP 和适用的 SWAP_MB，先 preflight 再 apply。auto/auto-clamped 保持 auto 意图，explicit 使用原显式值；资源上限不允许时停止。目标须 VERIFIED，original_sysctls 等于步骤4的新基线。
6. **第二次重启与业务。** 重启后用准确目标 profile verify，核对网络/swap/队列和适用严格服务；再用同一 bundle 切换全局入口并完成客户端和正常使用验收。记录“来源固定版本退出、0.3.1全新应用”，不记录旧 state 迁移 COMPLETE。

目标写入后失败使用目标自己的恢复流程；返回来源版本须先可靠退出目标，再另行核对固定来源 bundle 和原意图，不复制归档 state 伪造回退。

<a id="migration-v030"></a>

## 迁移或安全退出后新装到 v0.3.0

### 适用范围和固定材料

| 来源 | 目标路径 | 边界 |
|---|---|---|
| Debian12/13 `0.2.0-rc.4` / `0.2.0-rc.5` / `0.3.0-rc.2` | 0.3.0 schema2 checkpoint迁移 | 同OS/架构/profile，来源VERIFIED，保存输入1–10000Mbps、完整17项原值和恢复材料；两次人工重启 |
| Ubuntu24.04/26.04 `0.3.0-rc.2` | 固定旧版安全退出、重启后全新应用0.3.0 | 同OS/架构/profile；不转换旧state，不调用自动checkpoint迁移 |
| 未公开 `0.2.0-rc.6` | 只保留Debian代码兼容 | 没有新增真实来源端到端承诺 |
| 限定冻结 `0.2.0` Debian13/amd64/adaptive、2CPU/约1GiB、无swap | [旧版退出后新装](#frozen-020-exit-fresh) | 单默认接口、完整原值/队列/文件证据；不走checkpoint，生产白名单仍拒绝0.2.0 |
| 其他 `0.2.0`、未公开 `0.3.0-rc.1`、更早来源、跨OS/profile或OS原地升级 | 不在本次直接迁入范围 | 保留对应原工具、状态与恢复路径，另作采用决定 |

先确认控制台/救援、系统与代理业务备份、SSH、实际服务及适用swapoff内存余量。保存完整来源bundle、state、qdisc/厂商文件恢复材料、boot ID和网络意图；放在受管状态树外root-only目录并核对摘要。未知文件、预算ledger和checkpoint不得留在受管清理树内，也不能删除来绕过门禁。目标必须是[发布说明](releases/v0.3.0.md)所列完整固定bundle；可按[下载、目录还原与校验步骤](https://github.com/alieismy/vps-tuning/blob/docs-v0.3.0.2/docs/usage.md#下载与校验)从公开 Release 准备，不能从可变分支直接执行。

### Debian：固定 bundle 与独立入口流程

以下示例约定完整 v0.3.0 bundle 已保存在 `/root/dvt-0.3.0-bundle`，且 `/root/dvt-target-0.3.0`、checkpoint路径尚不存在；不是下载命令。先按发布说明核对安装器、清单摘要及全部运行文件，再安装独立入口，不提前切换全局dvt：

```bash
bash /root/dvt-0.3.0-bundle/install.sh \
  --source-dir /root/dvt-0.3.0-bundle --prefix /root/dvt-target-0.3.0 --no-launch
```

来源先使用其固定旧profile执行 `verify`。对本节支持的公开来源，可用来源入口执行 `dvt update --target v0.3.0` 做只读检查；该命令不安装目标或迁移状态。随后使用独立目标总控的prepare；它解析公开固定来源资产并执行来源核验、目标预检和恢复完整性检查。来源下载或校验失败即停止，没有分支回退：

```bash
bash /root/dvt-target-0.3.0/lib/debian-vps-tuning/0.3.0/debian-vps-tuning.sh \
  migrate prepare --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0
bash /var/lib/debian-vps-tuning-migrations/to-0.3.0/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0 |
  jq -e 'select(.phase=="PREPARED" and .target_version=="0.3.0") | {phase,source_version,target_version,profile_id,intent}'
```

上例不带swap参数，仅适用于已创建项目swap、迁移器保留原大小的来源。未创建项目swap时，prepare必须追加 `--swap-policy disabled` 或明确的 `--swap-policy create --swap-mib N`（512–4096，仍受资源/文件系统/磁盘检查）。不从created=false推断用户意图。自定义服务可加 `--proxy-unit NAME.service`；未指定时发现已加载x-ui.service则绑定。port、RTT、auto/explicit buffer与swap意图须逐项核对；auto-clamped保留auto意图，不将当前字节强行固化。

只有PREPARED且意图正确，才在获授权窗口执行以下三个阶段；每段是独立人工步骤，必须重新确认主机可达后继续，不将其拼成无人值守脚本：

1. 固定checkpoint工具执行 `rollback --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0`。来源旧版按自身状态恢复并purge项目swap，外部swap不归其删除。成功到达第一次重启门禁后人工重启；失败保全来源state/checkpoint及输出，不提前重启。
2. 重连后用同一工具执行 `continue --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0`。它要求boot ID变化、17项原值精确恢复和目标预检通过，才按冻结意图apply。到达 `TARGET_APPLIED_REBOOT_REQUIRED` 后第二次人工重启。
3. 重连后再次continue，目标严格验证通过才达到COMPLETE。用status核对目标0.3.0和COMPLETE，随后用同一bundle运行 `bash /root/dvt-0.3.0-bundle/install.sh --source-dir /root/dvt-0.3.0-bundle --no-launch` 切换全局入口；不要再次apply。核对 `dvt --version`、status、verify及适用严格服务，并完成管理和客户端业务验收。

准备撤销只允许PREPARED且来源未变时使用checkpoint内固定工具cancel；旧checkpoint始终用原工具。失败接续遵循[实施契约](stable-migration-design.md#阶段及恢复)：不改phase/版本、不删active登记、不另建checkpoint绕过。COMPLETE重复continue不再次apply，完成技术事务不代表业务通过。来源恢复仍由固定旧版执行，0.3.0修复不会追溯改写其行为。

<a id="ubuntu-rc2-fresh-install"></a>

### Ubuntu rc.2：安全退出后新装

此流程只重建本工具管理的配置，不升级Ubuntu版本。开始前固定同一主机的profile、来源完整bundle和新目标bundle，将完整恢复材料与配置意图归档至受管树外；逐台维护与重启另行授权。它没有迁移checkpoint的自动续跑保证，每个成功或失败阶段均须保存记录。

1. **来源核验与意图记录。** 用完整固定rc.2的对应Ubuntu profile执行verify，确认VERIFIED、无活动重配置/HTB/迁移。记录port、RTT、buffer_mode及explicit值、swap实际归属/大小、代理unit、17项原值、队列与厂商配置恢复材料。created=false时另行确认目标是否创建swap，不能据此推断disabled。
2. **固定旧版退出。** 用该rc.2 profile执行rollback。有项目swap需完全退出时使用 `PURGE_CREATED_SWAP=1 bash /absolute/rc2-bundle/ubuntu2604-adaptive-vps-tuning.sh rollback`；24.04选择其对应文件。这里 `/absolute/rc2-bundle` 为已经核对的实际目录占位，不能直接照抄。没有项目swap时普通rollback即可，外部swap保留。确认命令成功、state正常清理、受管文件无残留、厂商文件及qdisc已恢复、项目swap的活动项/路径/fstab项已清理。任何失败停止并保全，不删除state或用新版卸载旧状态。
3. **即时恢复核验。** 从树外归档source-state读取17项原值，与当前 `sysctl -n KEY` 按空白规范化后逐项精确比较；核对完整来源队列拓扑与选项、受管文件清单和厂商文件摘要/权限。源state消失本身不证明恢复。保存核验结果后才人工重启。
4. **重启和新装基线。** 确认boot ID变化、SSH/控制台可用、来源受管配置无残留；核对重启后恢复基线并归档全部17项。Ubuntu26.04的内核tcp_rmem默认上限可能随启动变化，因此本次全新安装保存本次启动实际基线，不声称该值仍等于旧state原值。只有来源即时17项已精确恢复、其余16项及队列/文件检查通过、tcp_rmem本次默认值有可核验依据时继续；隔离验证使用systemd-sysctl前只读启动探针精确对照。无法解释的差异停止，不改sysctl迎合比较，不放宽Debian自动迁移门禁。
5. **按意图应用正式版。** 在完整0.3.0本地bundle使用对应Ubuntu profile先preflight、再apply：显式传入 `PORT_SPEED_MBPS`、`BUFFER_TARGET_RTT_MS`、`BUF_MAX`、`ENABLE_SWAP` 和适用的 `SWAP_MB`。`BUF_MAX=auto`保留auto/auto-clamped意图；explicit使用原显式值，新资源上限不允许时停止。值须来自步骤1已核验的意图，不继承不明shell环境。目标state必须VERIFIED，且17项original_sysctls与步骤4新基线一致。auto计算字节变化须由资源/内核变化解释，不能强行改显式值迎合旧结果。
6. **第二次重启与业务。** 人工重启，确认boot ID变化后，用固定目标profile执行verify；按来源服务选择显式严格服务核验，核对网络/swap意图及实际队列。通过后安装同一0.3.0 bundle的全局入口并核对版本，完成客户端新建连接/重连、小量传输及至少30分钟正常使用观察。记录“rc.2安全退出、0.3.0全新应用”，不记录旧state迁移COMPLETE。

目标已写入后失败使用目标自己的恢复路径；返回rc.2需要先可靠退出目标，再另行确认以固定旧bundle重应用来源意图并核验，不能复制归档state作为回退。两版完整bundle和恢复归档保留至维护验收及保留期完成。测试入口见[实施契约](stable-migration-design.md#验证责任与完成边界)，测试脚本只用于可丢弃客体，不是生产执行器。

<a id="frozen-020-exit-fresh"></a>

### 限定冻结0.2.0：旧版退出后新装

仅适用于用户选定并已完成只读资格盘点的Debian13/amd64、2CPU/约1GiB、`debian13-adaptive`、无swap、单默认接口主机。固定来源提交、安装器/清单摘要及完整守卫由[限定实施契约](stable-migration-design.md#frozen-020-exit-fresh)维护；来源未公开，必须使用已保存且逐项校验的完整冻结bundle，不能编造Release URL或从可变分支取得替代字节。目标使用本页已冻结0.3.0完整bundle及独立入口，27项运行字节不变。

这不是 `migrate prepare` 路径，生产工具继续拒绝0.2.0直迁。选定代表主机已按单独批准的维护方案完成rollback、两次重启和apply；以下保留实际采用的分阶段控制顺序，不能据此重复执行已完成的维护或推广到其他主机。

1. 用来源固定 `debian13-adaptive-vps-tuning.sh verify` 核验；核对24项清单运行资产、5项受管文件摘要、完整17项原值及当前运行值，保存的mq根/两fq_codel叶恢复材料与其摘要、当前mq根/两fq叶及默认接口集合。确认无swap、项目路径/fstab项，无其他活动受管事务；来源或现场与只读盘点不同就停止。
2. 将原bundle、state、qdisc/厂商配置恢复实体、受管文件清单、17项原值/运行值、boot ID、1000Mbps/RTT200ms/auto buffer/无swap及服务意图备份至root-only树外目录并核对副本，用户已确认恢复点、控制台与业务备份具备、客户端正常，代理尚未独立验证；维护前核对实际恢复材料、管理通道及客户端基线并保存记录。保留固定来源恢复入口，目标独立prefix不提前替代它。
3. 只由固定旧profile执行普通rollback。此来源无swap，不设置 `PURGE_CREATED_SWAP=1`；旧工具正常清理state后，立即逐项精确比较17项实际值与归档原值，检查5项受管文件已清理、适用厂商文件已恢复、完整mq根及两条fq_codel叶的集合/parent/选项已恢复，无项目swap残留。任一步失败保全现场并停止，不先重启，不删state绕过。
4. 第一次人工重启后确认boot ID变化和管理可达，再次核对17项原值、原mq完整队列、文件清理及无swap。此Debian路径要求17项全部精确一致，不使用Ubuntu的tcp_rmem例外。保存本次干净基线；差异未解释前停止，不能改sysctl迎合结果。
5. 使用已核验的0.3.0完整bundle及独立prefix，显式给出 `PORT_SPEED_MBPS=1000 BUFFER_TARGET_RTT_MS=200 BUF_MAX=auto ENABLE_SWAP=0` 执行目标对应profile的preflight和apply；这组值仅适用于本限定来源，auto-clamped意图保持auto。确认目标0.3.0/schema4/VERIFIED、同profile、17项新原值等于步骤4基线、无swap和目标mq/fq集合正确。不要调用 `migrate` 或手改state版本。
6. 第二次人工重启后由固定目标严格verify，核对实际代理进程/NOFILE、服务、队列、参数和SSH/控制台；核对经验证的最终全局入口后，完成固定本机节点的实际客户端新建连接、重连、小量传输及至少30分钟正常使用。技术与业务分开记，不称为checkpoint COMPLETE。

中断后先核查当前state/版本、boot ID、队列/文件和已保存阶段记录，不盲目继续或重跑apply。目标已写入后失败，先用固定目标rollback并确认其新安装基线恢复；来源恢复失败或未知结果保留现场，使用已确认控制台恢复路径。重新部署旧0.2.0需要独立决定，不以复制归档state/文件充当回退。旧版swap/查询、多接口及安装器风险没有被本合同修复，限定前提变化就停止，不能扩大为一般0.2.0升级指南。

新增一组隔离验证在原生veth双tx队列配置显式mq `100:` 根及两条fq_codel叶，不是云NIC或mq `0:` 原生复现；mq `0:` 的既有fixture和已完成的限定实机验收分别记录。新增限定VM已通过，准确修订、归档、原失败记录和独立主CI状态见[验证记录](validation.md#frozen-020-exit-fresh-validation)；代表主机技术证据、用户报告的客户端业务及30分钟正常使用验收见[实机记录](validation.md#stable-030-real-host)。

### 发布后的在线路径

固定 v0.3.0 URL、27项公开资产摘要及在线安装已核验；公开路径隔离回验完成了独立prefix安装、来源/目标两端显式 `update --target v0.3.0`、rc.5来源迁移与目标恢复，只读检查前后state、入口、sysctl和qdisc不变。该组及其他来源的证据边界见[发布验证](validation.md#stable-030-public-release)，不承诺所有来源重新执行公开路径测试。0.2→0.3跨minor不会由默认update自动选择，必须明确目标；未公开的冻结0.2.0继续使用本地固定来源及上方限定退出流程。

## 历史公开 rc.2 目标

以下完整rc.2命令仅用于该固定目标或接续原任务，不是正式0.3.0的下载入口。

<a id="migration-v030-rc2"></a>

## 迁移到 v0.3.0-rc.2

### 适用范围与冻结意图

- 承诺的公开来源为 Debian 12/13 的 `0.2.0-rc.4` / `0.2.0-rc.5`、同 profile、原状态中已保存的 1–10000 Mbps。版本符合仍须通过来源 VERIFIED、完整原值、资源、文件所有权及目标预检。
- 未公开 `0.2.0-rc.6` 仅保留代码兼容，不承诺额外来源验收；不支持 `0.2.0` 或 `0.3.0-rc.1` 受管状态直迁、不支持 Ubuntu 受管迁移、跨 OS/profile 或原地 OS 升级。更早来源及既有 checkpoint 先用固定原工具接续，不改 state 版本绕过白名单。
- schema 2 checkpoint 冻结原始 state、来源/目标固定脚本及摘要、port、RTT、auto/explicit buffer、swap 意图和代理 unit。已有项目 swap 保留原大小；未创建项目 swap 时须显式选择 disabled 或 create/size，不能从 false 推断意图。
- 迁移前确认控制台/救援、系统与代理业务备份、SSH 和 swapoff 内存余量；保留来源完整资产。checkpoint、预算 ledger 和其他资料必须在受管状态树外。维护写入、重启和业务验收按逐台授权执行，不把版本发布当作现网迁移授权。

### 1. 在独立目录取得完整目标 bundle 并只读检查

本步骤安装到独立 prefix `/root/dvt-target-0.3.0-rc.2`，不切换全局 `/usr/local/bin/dvt`，也不改受管配置。目录必须尚不存在；已有目录时先核对原任务，不能覆盖或换名绕过未完成 checkpoint。固定资产的可用状态及下载回验结果分别见本页文首的 Release 与验证记录。

```bash
(
  set -Eeuo pipefail
  test "$(id -u)" -eq 0
  test ! -e /root/dvt-target-0.3.0-rc.2
  test ! -L /root/dvt-target-0.3.0-rc.2
  dvt_i="$(mktemp)"
  trap 'rm -f -- "$dvt_i"' EXIT
  curl --fail --show-error --silent --location \
    --proto '=https' --proto-redir '=https' \
    --connect-timeout 15 --max-time 120 --max-redirs 5 \
    --remove-on-error -o "$dvt_i" \
    https://github.com/alieismy/vps-tuning/releases/download/v0.3.0-rc.2/install.sh
  printf '%s  %s\n' \
    '762a8de6ded091b5d43fb8fc0155eec9dc87eb17e0bc8ce432f95d4ee7d7ba72' "$dvt_i" | sha256sum -c -
  bash "$dvt_i" --prefix /root/dvt-target-0.3.0-rc.2 --no-launch
)
```

随后调用该完整 bundle 的总控做跨发布线只读检查：

```bash
bash /root/dvt-target-0.3.0-rc.2/lib/debian-vps-tuning/0.3.0-rc.2/debian-vps-tuning.sh \
  update --target v0.3.0-rc.2
```

只有来源 verify、目标预检均通过且明确未修改系统配置，才进入 prepare；成功也不能代替原始恢复证据。来源下载、完整性或原值检查失败即停止，不能退回可变分支或旧版 rollback 绕过拒绝。

### 2. 使用目标总控准备 checkpoint

根据实际来源选择参数；以下命令不带 swap 参数，仅适用于已创建项目 swap、由迁移器自动保留原大小的来源。若来源 `.swap.created_by_script=false`，必须追加下表选项后执行。

| 来源与意图 | prepare 参数 |
|---|---|
| 已创建项目 swap，保持原大小 | 不传 swap 参数；不允许借迁移关闭或调整大小 |
| 未创建项目 swap，本次明确不创建 | `--swap-policy disabled` |
| 未创建项目 swap，本次明确创建 | `--swap-policy create --swap-mib N`；N 为 512–4096，仍受目标资源/文件系统/磁盘检查 |
| 需要绑定自定义代理服务 | 另加 `--proxy-unit NAME.service`；未指定时准备阶段发现已加载 x-ui.service 则绑定 |

```bash
set -Eeuo pipefail
test ! -e /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2
test ! -L /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2
bash /root/dvt-target-0.3.0-rc.2/lib/debian-vps-tuning/0.3.0-rc.2/debian-vps-tuning.sh \
  migrate prepare --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2
bash /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2 |
  jq -e 'select(.phase=="PREPARED" and .target_version=="0.3.0-rc.2") | {phase,source_version,target_version,profile_id,intent}'
```

核对来源、目标、profile 及 intent；任一错误停止，不编辑 checkpoint。prepare 仅创建恢复/归属证据，不修改受管配置。只在 PREPARED 且来源 state 未变时可以用该 checkpoint 内固定工具 `cancel --checkpoint PATH` 撤销准备，证据保留。半成品 prepare 不伪装成 PREPARED，不删 active 登记重来。

### 3. 在维护窗口恢复来源并第一次重启

checkpoint 内的**旧版固定 Release**按原状态恢复并显式 purge 项目 swap；外部 swap 不归项目删除。当前目标的恢复修复不改写该旧版实现，执行前须确认 swapoff 内存余量、完整备份和救援入口；正常迁移证据不保证旧版所有故障都能自动恢复。必须完成命令再重启，失败保全 state、checkpoint 和输出。

```bash
set -Eeuo pipefail
bash /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2/dvt-migrate.sh rollback \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2
reboot
```

### 4. 第一次重启后应用目标并第二次重启

确认主机与管理通道可达后，用固定原 checkpoint 继续。它核验 boot ID、实际恢复原值和冻结意图，才执行目标 preflight/apply；只有目标 VERIFIED 才推进第二次重启门禁。

```bash
set -Eeuo pipefail
bash /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2/dvt-migrate.sh continue \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2
reboot
```

### 5. 第二次重启后验证，再切换全局入口

```bash
set -Eeuo pipefail
bash /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2/dvt-migrate.sh continue \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2
bash /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.3.0-rc.2 |
  jq -e 'select(.phase=="COMPLETE" and .target_version=="0.3.0-rc.2") | {phase,source_version,target_version,profile_id}'
```

只有 COMPLETE 后，才按 [README 固定 rc.2 安装块](https://github.com/alieismy/vps-tuning/blob/v0.3.0-rc.2/README.zh-CN.md#安装)安装全局入口，保留 `--no-launch`，不再次 apply；最后运行 `dvt --version`、`dvt status`、`dvt verify`，并完成适用的严格代理服务验证、控制台/SSH 和真实客户端连接/重连/小量传输验收。COMPLETE 不代表这些业务项目已通过。

### 失败接续与恢复边界

`status` 读取实际 phase；完整固定工具与恢复材料不可变。APPLIED、DEGRADED、未知外部结果或恢复失败时停止，先保全 state/checkpoint/日志，再按目标固定 profile 的恢复路径处理，不直接重试 apply。目标状态退出后仍由同一 checkpoint 核对已冻结基线再接续；verify 失败停在 VERIFY_RUNNING，不重新 apply。COMPLETE 重复 continue 不再次应用。不得换 checkpoint、改版本/phase、删登记、猜原值或以重启代替未完成的恢复。

## 历史候选与既有目标

以下 rc.6、rc.5 及更早说明保留原目标与证据效力，只用于审阅或接续已有任务。当前 rc.2 的允许来源和操作以上节为准，不能将旧命令简单替换版本号执行。

## rc.6 本地候选与 W0 盘点

[本地实施契约](stable-migration-design.md)使用 schema 2 checkpoint，三组固定 profile 及一组 adaptive/无 swap 的真实 Linux 迁移已通过；实际主机的 profile/swap、恢复条件和业务仍须独立验收，维护写入与重启须另行授权。本文下面的固定 rc.5 命令保持其历史目标，不直接替换版本号执行。

获授权操作者可先审阅并运行仓库中的 `bash tools/collect-migration-inventory.sh`，只读采集状态与服务摘要；没有远程下载即执行入口。此前已完成用户另行指定的一台 AWS 主机只读盘点，原九台尚未采集，结果见[候选验证](validation.md#rc6-开发候选验证2026-11-25)。回传时按九台盘点表的主机代号分别标识，并另记代理应用版本、控制台/备份是否可用、常用业务基线；不要回传凭据或完整代理配置。脚本不替代来源 verify、恢复或业务验收。

候选通过工程门禁并获维护授权后，在目标 bundle 目录调用 `bash debian-vps-tuning.sh migrate prepare --checkpoint /root/dvt-migration-rc6`。未创建项目 swap 的来源须追加 `--swap-policy disabled` 或 `--swap-policy create --swap-mib N`；自定义代理服务可用 `--proxy-unit UNIT`。使用输出的固定 checkpoint 工具执行后续阶段；只可在 PREPARED 阶段 `cancel --checkpoint PATH`，证据保留。半成品 prepare、损坏材料或来源漂移须停止并核查，不手改 phase/active 或删登记后重来。旧 checkpoint 仍使用自己的旧工具。

## rc.5 的恢复提示

[rc.5](releases/v0.2.0-rc.5.md)以 rc.5 为目标，增加 rc.4 来源。只接受 rc.5 恢复工具产生、明确批准以 rc.5 为目标的归档。已有 rc.4 已批准归档继续使用[历史 rc.4 目标](#历史-rc4-目标)，不自动转换为 rc.5 批准。

rc.5 迁移器在调用旧来源 rollback 前检查来源状态目录。遇到账本、未知目录或文件时，先保留并核验它们，再迁到状态树之外。checkpoint 本身也必须在状态树之外。

若目标 apply 被不可捕获中断并留下 APPLIED，rc.5 会停在 APPLY_RUNNING。先保存 state、checkpoint 和当时日志，核对目标固定脚本的版本与摘要。按目标脚本的 rollback 流程恢复原始配置和队列，确认回滚完成并按需清理项目 swap，再重启后用同一 checkpoint 继续。若本次迁移使用 TCP 基线恢复归档（`migration.json` 的 `baseline_recovery` 非空），重试 `continue` 前先用 `sysctl -n net.ipv4.tcp_rmem` 和 `sysctl -n net.ipv4.tcp_wmem` 读取当前值，按三个整数比较 checkpoint 中 `post_reboot_tcp` 的对应值；任一不同或记录缺失时停止并保留现场，不执行 `continue`，也不修改 checkpoint 或调整系统值来迎合比较。`APPLY_RUNNING` 重试不会重新记录该基线。发生原值、所有权或队列恢复失败时，保留现场处理该错误。普通 verify 只读，无法把 APPLIED 写成 VERIFIED。

## 历史 rc.5：先判断能否迁移

安装新入口、迁移 managed state、重启持久性和真实业务验收是不同步骤。`dvt --version` 显示执行入口版本，不一定等于状态里的 `script_version`。`update` 只检查和生成计划，不执行 rollback、purge、apply、reconfigure 或 reboot。

**恢复原值不完整时，普通迁移停止在只读检查。** 更早版本可能只保存了 `net.ipv4.tcp_rmem` / `net.ipv4.tcp_wmem` 的第一项。三元组缺项时，新迁移器拒绝创建 checkpoint；旧版 verify 成功也不能证明原值完整。不得手改状态、猜默认值冒充历史快照，或调用旧版 rollback 绕过拒绝。选择新基线时须独立完成上文恢复工具的逐台计划、归档和来源记录，不能直接解除完整性门禁。已发布流程的处置边界见 [平台支持：旧状态与迁移](platform-support.md#旧状态与迁移)。

历史 rc.5 迁移器接受已定义的 `0.1.0-rc.1`–`0.1.0-rc.19`、`0.2.0-rc.2`、`0.2.0-rc.3` 与 `0.2.0-rc.4` Debian 来源，端口带宽限 100–1000 Mbps；**不支持 `0.2.0-rc.1` 来源**，Ubuntu 24.04 的 rc.2/rc.3/rc.4 主机和端口超出该范围的主机也不在其范围内。还必须通过实际来源状态、profile、资源、所有权、原值和目标预检。版本在此范围内不等于必然可迁移。跨 OS、资源变化导致的 profile 切换不由以下步骤自动处理。

**已有 rc.2/rc.3/rc.4 主机：** rc.5 提供评审修复，是否采用仍须结合具体缺陷、维护窗口和恢复条件。现网重装 rc.4 的用户确认见[当前部署基线](validation.md#current-fleet-baseline)，不以历史 rc.2 材料推定新部署恢复原值。CI、fixture 和隔离客体结果不能代替逐台业务验收。已有 rc.2、rc.3 或 rc.4 版 TCP 基线恢复归档或未完成 checkpoint 时，先按下方历史附录接续各自固定目标，再独立评估 rc.5；归档不能交给其他版本迁移器。[RC→正式版方案](stable-release-plan.md)已形成 [0.2.0 未发布候选](releases/v0.2.0.md)，自身工程/隔离验证已通过并冻结，实机验收尚未完成；不能将本页命令直接替换成正式版本执行。

迁移前确认控制台/救援入口、系统及代理业务备份、SSH 管理路径与 swap 清理所需内存余量。保留来源版本的完整资产和备份。不同 Release 的总控、`SHA256SUMS`、profile 与伴随工具不得混放；发生失败保留 state/checkpoint，不跳阶段。

<a id="迁移到-v020-rc1"></a>
<a id="迁移到-v020-rc2"></a>

## 迁移到 v0.2.0-rc.5

以下命令在被迁移主机的 root shell 中分步执行。示例目录必须尚不存在；已存在时检查并接续原任务，不能覆盖或换名绕过未完成状态。任何命令失败即停止。

### 1. 获取固定目标入口并执行只读检查

不要提前安装新 `dvt` 或 apply。直接下载目标总控到独立目录，以固定摘要校验后让它取得、核验来源和目标资产。即使现有 `dvt` 与状态版本已经不同，也由目标总控调用来源版本的 profile 做核验。

```bash
set -Eeuo pipefail
test "$(id -u)" -eq 0
test ! -e /root/dvt-to-0.2.0-rc.5
test ! -L /root/dvt-to-0.2.0-rc.5
install -d -m 0700 /root/dvt-to-0.2.0-rc.5
curl --fail --show-error --silent --location \
  --proto '=https' --proto-redir '=https' \
  --connect-timeout 15 --max-time 120 --max-redirs 5 \
  --remove-on-error \
  -o /root/dvt-to-0.2.0-rc.5/debian-vps-tuning.sh \
  https://github.com/alieismy/vps-tuning/releases/download/v0.2.0-rc.5/debian-vps-tuning.sh
printf '%s  %s\n' \
  '1f3340172cf4bbb043dca2d3bc6f9d7eb68bd95f2601b691ddfd18871aa586a1' \
  /root/dvt-to-0.2.0-rc.5/debian-vps-tuning.sh | sha256sum -c -
bash /root/dvt-to-0.2.0-rc.5/debian-vps-tuning.sh update --target v0.2.0-rc.5
```

检查输出中的来源版本、profile、端口带宽和目标 `v0.2.0-rc.5`。只有来源 verify、目标预检均通过，并显示“升级检查通过；系统配置未修改”才继续。此步骤成功仍不证明原始快照可以恢复；下一步 prepare 必须检查该条件。

### 2. 使用目标总控准备 checkpoint

仍使用刚校验的目标总控，不使用可能属于旧版的 `dvt migrate prepare`。prepare 写入 root-only checkpoint、固定两版 profile 和迁移器，但不修改当前受管配置。

```bash
set -Eeuo pipefail
test ! -e /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5
test ! -L /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5
bash /root/dvt-to-0.2.0-rc.5/debian-vps-tuning.sh migrate prepare \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5
bash /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5 |
  jq -e 'select(.phase=="PREPARED" and .target_version=="0.2.0-rc.5") | {phase,source_version,target_version,profile_id,port_speed_mbps}'
```

核对显示的来源版本和 profile 与原主机一致。原值完整性、来源状态或任何检查失败时，到此停止，不执行下方回滚和重启。

### 3. 在维护窗口恢复来源并第一次重启

checkpoint 内固定的**旧版固定 Release** profile 执行受管 rollback，并显式清理由它创建的 swap。这一步会修改主机；外部 swap 不归项目删除。

```bash
set -Eeuo pipefail
bash /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5/dvt-migrate.sh rollback \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5
reboot
```

成功重启并确认主机可达后继续。swapoff 或恢复失败时保留状态，不能强制清理。

### 4. 第一次重启后应用目标并第二次重启

continue 检查 boot ID 已变化，再运行目标 preflight/apply。失败时保留 checkpoint 和输出，不重复 apply 或编辑 state。

```bash
set -Eeuo pipefail
bash /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5/dvt-migrate.sh continue \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5
reboot
```

### 5. 第二次重启后完成验证并切换入口

再次 continue 核验第二个 boot gate 和目标配置。只有 `COMPLETE` 才表示迁移器流程完成。

```bash
set -Eeuo pipefail
bash /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5/dvt-migrate.sh continue \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5
bash /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/to-0.2.0-rc.5 |
  jq -e 'select(.phase=="COMPLETE" and .target_version=="0.2.0-rc.5") | {phase,source_version,target_version,profile_id}'
```

随后按[固定 rc.5 README 安装块](https://github.com/alieismy/vps-tuning/blob/v0.2.0-rc.5/README.zh-CN.md#安装)安装 `v0.2.0-rc.5` 入口（保留 `--no-launch`）；这一步不再 apply。若入口已是该版本，核对版本与完整性后可跳过重复安装。最后执行：

```bash
dvt --version
dvt status
dvt verify
```

适用时执行[严格代理服务验证](../README.zh-CN.md#路径-b应用持久配置)，并独立确认控制台/SSH、服务与真实客户端业务。迁移不要求公网测速，不证明线路性能改善。旧目录、checkpoint 和备份保留供恢复与核验。

## 失败、混合版本与恢复

- checkpoint 中途失败：查看其 `status`，依据实际 phase 接续；不得跳过两个 reboot gate。
- 新入口配旧状态：rc.4 菜单显示冲突，阻断 1–6、9 和 HTB，默认 7 本地诊断；显式 8 才运行联网升级检查。CLI 普通 `status`/`verify` 仍可能报告版本或 schema 不匹配；单凭这条错误不能推断状态损坏。使用固定目标的只读 update 核对来源，不能直接 recover/apply。
- 带宽重配置的 `RECONFIGURING` / `DEGRADED`：属于同版本事务恢复，见[操作指南](usage.md#状态与重复执行)，不是跨版本迁移。
- 未知损坏、原值缺失或早期无可靠所有权状态：保留只读证据。没有应用前原始证据时，需另行评估有可恢复业务备份的干净系统重建；不能把删除旧文件当作恢复。
- 新安装本身不会迁移旧状态，也不授权用当前版本的 rollback 卸载任意历史版本。


## 历史版本迁移附录

本附录保留原目标版本、URL、摘要和恢复行为，仅用于处理与原前提一致的旧任务。所有历史 rollback/reboot 前仍必须满足 [原值完整性条件](platform-support.md#旧状态与迁移)；缺少原值时停在只读盘点，旧版 verify 成功不能替代该检查。不要把本附录当作当前版本安装步骤。

旧流程中的短命令 `dvt migrate prepare` 只在已校验的 `dvt` 恰好属于该节目标版本时适用。入口仍是来源版本或已切到其他版本时，必须使用该节已取得并核验的目标总控绝对路径调用 prepare；其他版本入口不能用于准备这些历史目标；当前 README 的 rc.2 安装块也不能代替历史固定版本入口。

<a id="迁移到-v020-rc4"></a>

### 历史 rc.4 目标

已有 rc.4 恢复归档或未完成 rc.4 checkpoint 时，按[固定 rc.4 迁移指南](https://github.com/alieismy/vps-tuning/blob/v0.2.0-rc.4/docs/migration.md#迁移到-v020-rc4)接续原目标；总控 SHA-256 为 `1e5e7e3065d67aa483b94e2ca7a61cad75611f14c7cf46a36937fb395a428e84`。不要使用当前 README 安装块替代历史 rc.4 步骤，安装入口也须使用固定 rc.4 README。完成原目标后再独立评估 rc.5，归档批准不能跨版复用。

<a id="迁移到-v020-rc3"></a>

### 历史 rc.3 目标

已发布 rc.3 的固定命令原文见[该 tag 下的迁移指南](https://github.com/alieismy/vps-tuning/blob/v0.2.0-rc.3/docs/migration.md#迁移到-v020-rc3)；目标总控 SHA-256 为 `2c7b0eba904a8490df0da042e39f525d6bd3cf40bcd06f5c72fe2a1254c421a9`。rc.3 来源范围为 `0.1.0-rc.1`–`0.1.0-rc.19` 与 `0.2.0-rc.2` Debian profile、100–1000 Mbps。已有 rc.3 版恢复工具归档或未完成 rc.3 checkpoint 时，按原目标及实际阶段接续，不能以 rc.4 工具改写归档或跳过重启门禁；完成 rc.3 后再独立评估迁移 rc.4。

### 历史 rc.2 目标

2026-10-11 五台主机迁移到 `v0.2.0-rc.2` 时使用的固定命令原文，见[固定提交中的迁移指南](https://github.com/alieismy/vps-tuning/blob/b48608ec4048e4cb74bd9276e02d1a44a22850ce/docs/migration.md#迁移到-v020-rc2)；rc.2 目标总控 SHA-256 为 `7d8769a8cd09e562b2f074034e7a1a6f71c71bb2fddc1302ebd28fb9794b95bd`。只在主机已有 rc.2 版恢复工具归档、必须以 rc.2 为目标时使用；不要把其中的版本号换成 rc.3 套用。

### 早期 rc 的历史 rc.17 升级检查

2026-09-29 补充：旧版本可能保存了不完整的 TCP 缓冲原值。历史命令仅供追踪，执行任何旧版 rollback 前必须先满足[原值完整性与恢复条件](platform-support.md#旧状态与迁移)；旧版自身报告 verify 成功不能证明原始三元组完整。

**历史 rc.16 直接升级到 rc.19 的完整步骤见[下文专节](#从-rc16-升级到-rc19)。** 下列固定 rc.17 的命令保留为历史只读检查示例，不是 rc.16→rc.19 的迁移入口。

由 rc.9–rc.16 管理的 VPS，在 rc.17 发布后可下载 rc.17 总控并执行 `update`。该操作读取状态中的资源档和端口带宽，校验当前 profile、目标 `SHA256SUMS` 和目标总控脚本，然后依次运行当前版本的 `verify` 与目标版本的只读 `update-preflight`。输出包括维护窗口所需的固定 URL、SHA-256 和迁移顺序。`update` 不执行 `rollback`、purge、`apply`、`reconfigure` 或重启，也不替换已发布的旧 Release 资产。

总控、`SHA256SUMS` 和 profile 构成一个不可拆分的 Release 包。不同版本的资产不得放在同一目录。例如，rc.16 总控不能与 rc.17 的 `SHA256SUMS` 和 profile 混放；总控检测到版本不一致时会拒绝执行，且不会自动改用联网下载。以下联网命令和后续回滚示例均使用独立的 `mktemp -d` 目录。

```bash
(
  set -e

  dvt_tmp="$(mktemp -d)"
  trap 'rm -rf -- "$dvt_tmp"' EXIT

  curl --fail --show-error --silent --location \
    --proto '=https' \
    --proto-redir '=https' \
    --connect-timeout 15 \
    --max-time 120 \
    -o "$dvt_tmp/debian-vps-tuning.sh" \
    https://github.com/alieismy/debian-vps-tuning/releases/download/v0.1.0-rc.17/debian-vps-tuning.sh

  printf '%s  %s\n' \
    '2530f70a5a675c4733d5bc0109ccbcc35daee23a9e460d920a4b346a3216bfc7' \
    "$dvt_tmp/debian-vps-tuning.sh" | sha256sum -c -

  bash "$dvt_tmp/debian-vps-tuning.sh" update
)
```

使用 `update --target v0.1.0-rc.17` 可指定目标版本。自动发现不跨 `major.minor` 发布线：当前版本为 rc 时，可选择同线更高 rc 或稳定版；当前版本为稳定版时，自动排除 prerelease。跨线升级必须通过 `--target` 指定目标，且仍会拒绝降级和重复升级。显式指定 prerelease 视为主动选择，不受稳定通道的自动排除规则限制。

`update` 只检查升级兼容性并生成操作计划，不改写磁盘上的旧脚本、系统配置或 3X-UI。检查通过不表示升级完成。维护窗口内仍需按输出和对应历史流程顺序执行 rollback/purge、重启、目标版本的 `preflight`/`apply`、再次重启及 `verify`。GitHub API 查询失败或触发匿名速率限制时，可用已审阅的 `--target` 跳过自动发现；目标 Release 资产仍会接受校验。

跨版本可以采用“清除旧版后安装最新版”，但清除必须由**旧版固定 Release**根据旧状态执行
`verify → rollback/purge`。不得手工删除 sysctl 文件、unit、状态目录或 swap，也不得让新版
`apply` 覆盖旧版 state。旧版恢复检查和第一次重启通过后，才进入最新版
`preflight/apply → reboot → verify`。若旧状态缺失、损坏或来自没有可靠状态契约的早期脚本，
应先保存只读证据，再使用对应旧版恢复逻辑、经审查的人工清理，或在业务备份和控制台均已
验证时干净重装 OS。干净重装是独立恢复路径，不等于在原系统手工删除文件。

### 从 rc.16 升级到 rc.19

历史流程补充限制（2026-09-29）：若 `original_sysctls` 中的 `net.ipv4.tcp_rmem` 或 `net.ipv4.tcp_wmem` 只有一个字段，停止在只读检查，不执行下列 rollback/reboot。旧版恢复代码不能补回缺失原值；处理边界见[旧状态与迁移](platform-support.md#旧状态与迁移)。

**可以直接迁移，不必先经过 rc.17/rc.18。** 以下编号流程适用于主机仍由原版 rc.16 管理、`dvt --version` 显示 rc.16、现有 profile 的 `status`/`verify` 通过且状态为 `VERIFIED` 的情况；目标系统、资源档及 100–1000 Mbps 端口带宽也须仍落在 rc.19 支持范围内。若 `dvt` 总控已提前切到 rc.19、但状态仍记录 rc.16，请改用[下文的混合版本入口](#总控已是-rc19但状态仍是-rc16)，不要用 rc.19 的 `dvt status`/`verify` 代替旧 profile 核验。其他版本、状态或原版核验不符时，停在只读盘点，不运行 `recover`、`apply`、`rollback` 或覆盖状态文件。rc.19 的发布只验证了 Linux fixture 与资产完整性，不能代替这台 VPS 的迁移验收。

迁移会撤销 rc.16 受管配置（包括清理由它创建的 swap），然后应用 rc.19 配置，**需要两次人工重启**。在维护窗口前确认服务商控制台/救援入口可用、系统与代理业务备份可恢复、SSH 管理路径和内存余量足够。以下每个代码块均在被迁移 VPS 的 root shell 执行；任一命令失败即停止，不跳过 checkpoint 阶段，也不要把不同版本的总控、清单和 profile 放在同一目录。

1. **只读核对 rc.16 状态并取得固定 rc.19 总控。** 下方目录必须尚不存在；已存在时先检查旧任务，不覆盖或换名绕过。下载后用固定 SHA-256 校验，`update` 依次验证 rc.16 来源与 rc.19 目标的只读预检，不会回滚或应用配置。

   ```bash
   set -Eeuo pipefail
   test "$(id -u)" -eq 0
   dvt --version
   dvt status
   dvt verify
   test ! -e /root/dvt-rc16-to-rc19
   test ! -L /root/dvt-rc16-to-rc19
   install -d -m 0700 /root/dvt-rc16-to-rc19
   curl --fail --show-error --silent --location \
     --proto '=https' --proto-redir '=https' \
     --connect-timeout 15 --max-time 120 --max-redirs 5 \
     --remove-on-error \
     -o /root/dvt-rc16-to-rc19/debian-vps-tuning.sh \
     https://github.com/alieismy/debian-vps-tuning/releases/download/v0.1.0-rc.19/debian-vps-tuning.sh
   printf '%s  %s\n' \
     'fb3d69bf9ca4bdf2a961411d8262fd77950c7f72f68ecb886e33ae3d3509f84e' \
     /root/dvt-rc16-to-rc19/debian-vps-tuning.sh | sha256sum -c -
   bash /root/dvt-rc16-to-rc19/debian-vps-tuning.sh update --target v0.1.0-rc.19
   ```

   预期升级计划显示来源 `0.1.0-rc.16`、目标 `v0.1.0-rc.19`、当前 profile 及保留的端口带宽，最后输出“升级检查通过；系统配置未修改”。这一步仍未完成升级。特别注意，当前安装的 `dvt` 仍是 **rc.16**：下一个 `migrate prepare` 必须调用刚校验的 **rc.19 总控**，不能直接运行 `dvt migrate prepare`。该总控会从固定 Release 校验并取得旧版 profile、目标 profile 和迁移工具。

2. **准备 checkpoint，核对后才进入写入阶段。** checkpoint 路径也必须尚不存在。`prepare` 会创建 root-only checkpoint、复制并固定两版 profile 和迁移器，但不修改当前受管配置。

   ```bash
   set -Eeuo pipefail
   test ! -e /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
   test ! -L /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
   bash /root/dvt-rc16-to-rc19/debian-vps-tuning.sh migrate prepare \
     --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
   bash /var/lib/debian-vps-tuning-migrations/rc16-to-rc19/dvt-migrate.sh status \
     --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19 |
     jq -e 'select(.phase=="PREPARED" and .source_version=="0.1.0-rc.16" and .target_version=="0.1.0-rc.19") | {phase,source_version,target_version,profile_id,port_speed_mbps}'
   ```

3. **在维护窗口回滚旧版并重启。** 此步使用 checkpoint 内固定的 **rc.16 profile** 执行 `PURGE_CREATED_SWAP=1 rollback`，会更改主机配置。命令成功并提示第一次重启后，人工执行 `reboot`，再从控制台或 SSH 确认主机重新可达。

   ```bash
   set -Eeuo pipefail
   bash /var/lib/debian-vps-tuning-migrations/rc16-to-rc19/dvt-migrate.sh rollback \
     --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
   reboot
   ```

4. **第一次重启后应用 rc.19，再人工重启。** `continue` 会验证 boot ID 已变化，执行目标 profile 的 `preflight`/`apply`，并写入第二次重启门禁。若它失败，保留 checkpoint 和现场输出，先诊断，不重复 `apply` 或手工修改 state。

   ```bash
   set -Eeuo pipefail
   bash /var/lib/debian-vps-tuning-migrations/rc16-to-rc19/dvt-migrate.sh continue \
     --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
   reboot
   ```

5. **第二次重启后完成严格核验，最后切换 `dvt` 安装入口。** 第二次 `continue` 只有在 boot ID 再次变化且目标 `verify` 形成 `VERIFIED` 后才把 checkpoint 标记为 `COMPLETE`。此前不要运行 rc.16 的 `dvt verify` 来判断 rc.19 状态；`dvt` 的安装入口要在 checkpoint 完成后才更新。

   ```bash
   set -Eeuo pipefail
   bash /var/lib/debian-vps-tuning-migrations/rc16-to-rc19/dvt-migrate.sh continue \
     --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
   bash /var/lib/debian-vps-tuning-migrations/rc16-to-rc19/dvt-migrate.sh status \
     --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19 |
     jq -e 'select(.phase=="COMPLETE" and .source_version=="0.1.0-rc.16" and .target_version=="0.1.0-rc.19") | {phase,source_version,target_version,profile_id}'
   curl --fail --show-error --silent --location \
     --proto '=https' --proto-redir '=https' \
     --connect-timeout 15 --max-time 120 --max-redirs 5 \
     --remove-on-error \
     -o /root/dvt-rc16-to-rc19/install.sh \
     https://github.com/alieismy/debian-vps-tuning/releases/download/v0.1.0-rc.19/install.sh
   printf '%s  %s\n' \
     '3bef587d479f5771da9af8d193baa63b7a7f8480016adf5514dfc944429a8ed3' \
     /root/dvt-rc16-to-rc19/install.sh | sha256sum -c -
   bash /root/dvt-rc16-to-rc19/install.sh --no-launch
   dvt --version
   dvt status
   dvt verify
   ```

   最后还需独立确认控制台/SSH、3X-UI/Xray 服务和真实客户端业务连接。安装器只切换 `dvt` 文件入口，不执行 `apply`；旧版目录、checkpoint 与备份保留供核验和恢复，不因命令完成而立即删除。此流程不运行 `probe`/iperf3，也不宣称线路性能改善。

#### 总控已是 rc.19，但状态仍是 rc.16

这种中间状态下，`dvt status`/`verify` 调用 rc.19 profile；该 profile 要求自己的版本与 schema 4 状态中的 `script_version` 一致，因此可能把有效的 rc.16 状态报告为笼统的“状态文件为空、损坏、包含多份 JSON 或 schema/profile 不匹配”。**单凭这条报错不能判断状态已损坏，也不能据此运行 `recover`。** 先只读检查 `state.json` 是 root 所有的非空普通文件、只有一个 JSON 对象且标明 rc.16；然后运行 `dvt update --target v0.1.0-rc.19`。当前 rc.19 总控会从固定 rc.16 Release 获取并校验来源 profile，用它执行旧版 `verify`，再执行 rc.19 目标只读预检。任一步失败都停止；不能把仅通过 JSON 结构检查当作可迁移证明。

```bash
set -Eeuo pipefail
STATE=/var/lib/proxy-vps-tuning/state.json
test "$(id -u)" -eq 0
test -f "$STATE" && test ! -L "$STATE" && test -s "$STATE"
test "$(stat -c '%u' "$STATE")" = 0
jq -e -s 'length == 1 and (.[0] | type == "object" and .schema_version == 4 and .script_version == "0.1.0-rc.16" and (.profile.id | type == "string") and (.network.port_speed_mbps | type == "number"))' "$STATE"
dvt update --target v0.1.0-rc.19
```

仅在输出“升级检查通过；系统配置未修改”且来源 `verify`、目标预检均成功后，使用已安装的 rc.19 总控准备 checkpoint；不必重新运行上面第 1 步的 `dvt status`/`verify`，也不需要另建目录下载总控。下面路径也必须尚不存在：

```bash
set -Eeuo pipefail
test ! -e /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
test ! -L /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
dvt migrate prepare --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19
bash /var/lib/debian-vps-tuning-migrations/rc16-to-rc19/dvt-migrate.sh status \
  --checkpoint /var/lib/debian-vps-tuning-migrations/rc16-to-rc19 |
  jq -e 'select(.phase=="PREPARED" and .source_version=="0.1.0-rc.16" and .target_version=="0.1.0-rc.19") | {phase,source_version,target_version,profile_id,port_speed_mbps}'
```

此后按上面第 3、4 步使用 checkpoint 内固定的迁移器，完成旧版回滚与两次人工重启；第 5 步执行到 `COMPLETE` 检查为止。由于 `dvt` 入口已经是 rc.19，跳过第 5 步的安装器下载和 `--no-launch`，直接执行 `dvt --version`、`dvt status`、`dvt verify`，并独立检查业务。中途失败时保留现场和 checkpoint，不跳阶段。

### 从 rc.15 升级到 rc.16

rc.16 不改变 17 个受管 sysctl、BBR + fq、自动缓冲矩阵、swap、journald、NOFILE、schema 4、预算 ledger 或迁移 checkpoint。新增的是 benchmark 硬超时/进程组回收与策略路由只读证据。先从独立目录运行 rc.16 总控的只读 `update --target v0.1.0-rc.16`；维护窗口确认控制台和备份后执行：

```bash
dvt migrate prepare --checkpoint /var/lib/debian-vps-tuning-migrations/rc15-to-rc16
bash /var/lib/debian-vps-tuning-migrations/rc15-to-rc16/dvt-migrate.sh rollback --checkpoint /var/lib/debian-vps-tuning-migrations/rc15-to-rc16
# 人工 reboot；确认 boot ID 已变化后：
bash /var/lib/debian-vps-tuning-migrations/rc15-to-rc16/dvt-migrate.sh continue --checkpoint /var/lib/debian-vps-tuning-migrations/rc15-to-rc16
# 再次人工 reboot；确认 boot ID 已变化后重复 continue，执行最终 verify：
bash /var/lib/debian-vps-tuning-migrations/rc15-to-rc16/dvt-migrate.sh continue --checkpoint /var/lib/debian-vps-tuning-migrations/rc15-to-rc16
```

编排器固定复制 rc.15 与 rc.16 profile、校验摘要和 boot gate；它不自动重启，也不替代服务商控制台、维护窗口、严格代理验证或真实业务冒烟。任一步中断时按 checkpoint 的 `phase` 恢复，不手工删除旧状态或跳过重启。

### 从 rc.14 升级到 rc.15

rc.15 不改变 17 个受管 sysctl、BBR + fq、自动缓冲矩阵、swap、journald、NOFILE 或 schema 4。新增的是共享流量预算 ledger 与持久化迁移 checkpoint。先从独立目录运行 rc.15 总控的只读 `update --target v0.1.0-rc.15`；维护窗口确认控制台和备份后执行：

```bash
dvt migrate prepare --checkpoint /var/lib/debian-vps-tuning-migrations/rc14-to-rc15
bash /var/lib/debian-vps-tuning-migrations/rc14-to-rc15/dvt-migrate.sh rollback --checkpoint /var/lib/debian-vps-tuning-migrations/rc14-to-rc15
# 人工 reboot；确认 boot ID 已变化后：
bash /var/lib/debian-vps-tuning-migrations/rc14-to-rc15/dvt-migrate.sh continue --checkpoint /var/lib/debian-vps-tuning-migrations/rc14-to-rc15
# 再次人工 reboot；确认 boot ID 已变化后重复 continue，执行最终 verify：
bash /var/lib/debian-vps-tuning-migrations/rc14-to-rc15/dvt-migrate.sh continue --checkpoint /var/lib/debian-vps-tuning-migrations/rc14-to-rc15
```

编排器固定复制旧版与目标版 profile、校验摘要和 boot gate；它不自动重启，也不替代服务商控制台、维护窗口、严格代理验证或真实业务冒烟。任一步中断时按 checkpoint 的 `phase` 恢复，不手工删除旧状态或跳过重启。

### 从 rc.13 升级到 rc.14

rc.14 不改变 17 个受管 sysctl 的集合、BBR + fq、自动缓冲矩阵、swap、journald、NOFILE 或 schema 4 基础结构；新增的是显式带宽重配置事务和恢复元数据。由于 profile 版本和哈希已变化，rc.14 不得对 rc.13 状态直接执行 `apply` 或 `reconfigure`。

rc.14 发布后，先用其总控执行 `update --target v0.1.0-rc.14` 做只读检查。在维护窗口使用固定且已校验的 rc.13 Release 执行 `verify`、`PURGE_CREATED_SWAP=1 rollback` 和重启，再从独立目录运行 rc.14 `preflight`、`apply`、重启和严格 `verify`。建立 rc.14 `VERIFIED` 状态后，服务商后续改变端口带宽才使用 `reconfigure`。

### 从 rc.12 升级到 rc.13

rc.13 不改变 rc.12 的 17 个受管 sysctl、qdisc、自动缓冲矩阵、swap、journald、NOFILE 或 schema 4 状态结构。变化仅包括只读 TCP 诊断字段、TcpQuality `v1.00013` 固定资产与流级重传证据契约，以及 HTB 实验器对当前脚本版本的绑定。由于 profile 版本与哈希已经变化，rc.13 仍不得直接对 rc.12 状态执行 `apply`。

迁移管理状态时，先用 rc.13 总控执行 `update --target v0.1.0-rc.13` 做只读检查。检查通过后，在维护窗口使用固定且已校验的 rc.12 Release 依次执行 `verify`、`PURGE_CREATED_SWAP=1 rollback` 和重启；随后从独立目录运行 rc.13 的 `preflight`、`apply`、重启及严格 `verify`。如只需新诊断或 TcpQuality 证据能力，可继续由 rc.12 管理配置生命周期，并从独立目录运行 rc.13 的只读/独立工具；不得用 rc.13 `apply` 改写 rc.12 状态。

### 从 rc.11 升级到 rc.12

rc.12 不改变 rc.11 的 17 个 sysctl、qdisc、自动缓冲矩阵、swap、journald 或 NOFILE。状态 schema 升级为 4，用于记录厂商 `/etc/sysctl.conf` 的原始哈希、备份、迁移后哈希和恢复状态；只有只读 `update-preflight` 可以读取合法的 schema 3 状态。rc.12 不得直接对已有 rc.11 状态执行 `apply`。新增测量能力包括结构化 benchmark 证据和独立 TcpQuality 证据工具。

迁移管理状态时，先用 rc.12 总控执行 `update --target v0.1.0-rc.12` 做只读检查。检查通过后，在维护窗口使用固定且已校验的 rc.11 Release 依次执行 `verify`、`PURGE_CREATED_SWAP=1 rollback` 和重启；随后从独立目录运行 rc.12 的 `preflight`、`apply`、重启及严格 `verify`。

如果只需要新增测量能力，可继续由 rc.11 管理配置生命周期，并从独立目录执行 rc.12 的只读 `diagnose`、显式授权的 `benchmark` 或 `tcpquality-evidence.sh`。不得用 rc.12 的 `apply` 改写 rc.11 状态。

### 从 rc.10 升级到 rc.11

rc.11 不改变 rc.10 的 17 个 sysctl、qdisc、swap、journald、NOFILE 或状态结构；主要新增内容是只读 `diagnose` 和用户授权的 `benchmark`。由于六份 profile 的脚本版本和 SHA-256 已改变，rc.11 不得直接对已有 rc.10 状态重复执行 `apply`。

先用 rc.11 总控执行 `update --target v0.1.0-rc.11` 做只读检查。检查通过后，在维护窗口使用固定且已校验的 rc.10 Release 依次执行 `verify`、`PURGE_CREATED_SWAP=1 rollback` 和重启；随后从独立目录运行 rc.11 的 `preflight`、`apply`、重启及严格 `verify`。rc.10 与 rc.11 的总控、清单和 profile 不得放在同一目录。

如果只需要新增诊断或 benchmark，而不迁移管理状态，可继续由已安装的 rc.10 管理配置生命周期，并从独立临时目录运行 rc.11 profile 的只读 `diagnose` 或显式授权的 `benchmark`。不得用 rc.11 的 `apply` 覆盖 rc.10 状态。

### 从 rc.8/rc.9 或旧 v5/v6 升级到 rc.10

`tcpFastOpen` 查询无输出不是必须升级的故障。rc.10 只增加检测和说明，不修改 3X-UI/Xray 配置。其主要配置变化是按 512M、1G 和 2G 使用 1×、1.25× 和 1.5× BDP 档位；200 Mbps 仍为 16 MiB，1000 Mbps 下的 1G 和 2G 分别为 32 MiB 和 64 MiB。

对已经由 rc.8 或 rc.9 管理、且 `/var/lib/proxy-vps-tuning/state.json` 有效的主机，先使用该历史版本对应的 rc.10 总控的 `update --target v0.1.0-rc.10` 做只读兼容性检查并保存它输出的 URL、SHA-256、profile 和端口带宽。检查通过后，另选维护窗口。以 rc.9 为例，应在独立临时目录重新下载并校验 rc.9 总控，再由 rc.9 固定 Release profile 完成 verify/rollback/purge：

```bash
(
  set -e

  dvt_rc9_tmp="$(mktemp -d)"
  trap 'rm -rf -- "$dvt_rc9_tmp"' EXIT

  curl --fail --show-error --silent --location \
    --proto '=https' \
    --proto-redir '=https' \
    --connect-timeout 15 \
    --max-time 120 \
    -o "$dvt_rc9_tmp/debian-vps-tuning.sh" \
    https://github.com/alieismy/debian-vps-tuning/releases/download/v0.1.0-rc.9/debian-vps-tuning.sh

  printf '%s  %s\n' \
    '09cbb77591760fa1789729c31f64e03b29f145f50c8c419bca6057b23f492979' \
    "$dvt_rc9_tmp/debian-vps-tuning.sh" | sha256sum -c -

  bash "$dvt_rc9_tmp/debian-vps-tuning.sh" verify

  env PURGE_CREATED_SWAP=1 \
    bash "$dvt_rc9_tmp/debian-vps-tuning.sh" rollback
)

dvt_rc9_status=$?
printf 'rc9_rollback_exit=%s\n' "$dvt_rc9_status"
[ "$dvt_rc9_status" -eq 0 ] || exit "$dvt_rc9_status"

reboot
```

重新登录后，在另一个独立临时目录中下载并校验 rc.10 总控，执行 `preflight --port <原状态中的端口带宽>`。预检通过后，再执行 `apply --port <相同带宽>`、重启和 `verify`。已安装 3X-UI 时，还应使用该历史版本的严格代理验证；不能借用当前安装入口完成旧版核验。

`PURGE_CREATED_SWAP=1` 只尝试删除状态确认由本项目创建的 `/swapfile-proxy`。如果 `swapoff` 失败，脚本会保留 swap、fstab 行和状态，不能强制删除。外部 swap 不归 rollback 管理，也不会被删除。任何步骤失败后都应停止并保留当前状态；不得跳过重启或直接执行后续 `apply`。

旧 v5/v6 不具备 rc.8+ 的状态与所有权契约，rc.10 无法判断原 sysctl、qdisc 或 swap 的归属。迁移前应保存 `sysctl`、`tc -j qdisc show`、systemd unit、swap 和旧脚本备份，按对应旧脚本的清理流程退出旧配置并重启。确认旧 sysctl/service 文件不再生效后，才能运行 rc.10 `preflight`。出现 sysctl 冲突时，必须按实际文件归属合并或移除；rc.10 的 `rollback` 不能作为旧脚本的卸载器。

### rc.2 空状态恢复

早期 rc.2 曾在初始 JSON 构造失败时留下空 `state.json`，但 qdisc 快照仍然存在。`recover` 只处理这一已知的“首次系统写入前”遗留场景，并要求显式确认：

```bash
env ALLOW_EMPTY_STATE_RECOVERY=1 \
  bash ./debian12-1c1g-vps-tuning.sh recover
```

只有满足以下全部条件时，`recover` 才会隔离状态目录：`state.json` 是空 JSON 流；不存在项目管理文件；不存在 `/swapfile-proxy` 或对应 fstab 行；fq helper 未运行；当前 qdisc 与保存快照的语义一致。原状态目录会改名保留，不会删除。一般 JSON 损坏、有效状态，或无法证明问题发生在首次系统写入前的情况，不得使用 `recover`。
