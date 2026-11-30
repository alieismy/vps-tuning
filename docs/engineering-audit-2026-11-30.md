# 工程质量自查与修复记录（2026-11-30）

状态：首轮修复及后续自检补正均已完成 Linux 主 CI 与 13 组隔离验证，归档复核通过。自检补齐一项悬空 swap 链接的前置检查遗漏，并修正两处文档表述；仍为未发布开发修订，正式版本及采用边界另行处置，没有公开发布或操作真实 VPS。

## 基线与完成判据

- 当前分支 `codex/ubuntu2604-adaptive`，起始 HEAD `70a4adf1de48001bf081f05fe208b1bbd02a0046`；版本 `0.3.0-rc.1`。0.2.0 冻结资产、历史公开资产和其他工作树不在修改范围。
- 开始时只有 `docs/project-memo.md` 存在未提交的首次正式发布路线评估，须完整保留。
- 按当前需求和实际调用关系审查全部生产模块类别；模式问题追查同类消费者。仅修复有可复现行为或直接契约证据的问题，不按文件长度、测试数或模型来源评价质量。
- 本地阶段完成判据：覆盖清单形成；确认问题修复并有针对性回归；生成资产/摘要同步；适用本地门禁真实执行；缺少的 Linux/原生依赖证据明确保留；项目备忘更新。该阶段未获提交、推送或发布授权；后续用户授权的 CI 接续见文末。全程禁止连接真实 VPS、公网测速或发布。

## 覆盖清单与事实归属

| 范围 | 入口与消费者 | 持久化/外部依赖 | 审查重点与状态 |
|---|---|---|---|
| CLI 与调度 | `debian-vps-tuning.sh`，安装后 `dvt` | Linux 主机发现、profile/companion 完整性、TTY | 已审查参数、菜单、完整性、分发与退出码；未确认需改动 |
| 持久配置 | `tools/profile-template.sh.in` → 十份生成 profile | managed state schema 4、sysctl、tc、systemd、swap、受管文件 | 已审查原始值、所有权、原子状态、锁、重配置/回滚；修复 F1–F3 |
| 安装与迁移 | `install.sh`、`dvt-migrate.sh`、`tools/recover_tcp_baseline.py` | 固定 bundle、版本目录/current、checkpoint、boot ID | 已审查固定资产、环境隔离、接续和原始证据；修复 F4 |
| 独立测量与预算 | `dvt-measure.py`、runtime、`dvt-probe.sh`、`dvt-traffic-budget.sh` | endpoint catalog、iperf3、ledger、证据目录 | 已审查编排/解析、预算互斥、超时、部分报告与分类；未确认需改动 |
| 临时整形与实验 | `dvt_htb_transaction.py`、`dvt-htb.sh`、`experiments/htb-aggregate` | tc、watchdog、事务证据、共享预算 | 已审查原拓扑、固定恢复代码、接口身份、后台恢复、外部漂移拒绝；未确认需改动 |
| 离线消费者 | `tools/explain_measurement.py`、`tools/calibrate_probe.py`、`tcpquality-evidence.sh` | 完整性清单、原始结果和派生报告 | 已审查缺失/无效证据、归档绑定、派生指标与候选限制；未确认需改动 |
| 生成、安装与验证 | `tools/render_profiles.py`、`SHA256SUMS`、`.github/workflows`、`tests/` | 单一模板、安装 allowlist、Git Bash/Python、Linux root/VM | 生成物/摘要同步；补调用者行为回归；适用本地检查完成，环境跳过及原生缺口见下文 |

项目没有 Web 前端、数据库服务或通用供应商插件接口。用户界面为 shell CLI；后台任务主要是有期限的测量子进程和临时整形恢复 watchdog。历史 `analysis/` 为已归档分析，不是安装依赖或当前运行路径。

已读取项目 `AGENTS.md`、`CLAUDE.md` 及 `.claude/settings.json`，以当前源码、设计范围、平台支持、稳定迁移契约、交互设计、测量设计及验证入口界定范围。用户级个人规则和所用 Skill 只控制工作方法，不复制到项目。`AGENTS.md` 的阶段标题仍以首次正式版为中心；后继分支的实际实现和历史验证以 README、0.3 候选说明及准确提交区分，本轮不改变首次发布决策。

## 确认问题与修复

### F1 / P1：swap 外部效果早于持久所有权，失败补偿会删除仍使用的路径

- **位置与触发。** 模板 `create_swap_if_needed`、`state_set_swap_created`、`purge_owned_swap`、`rollback_already_restored`、`remove_managed_state`。原实现在分配、mkswap、swapon 之后才记录 device/inode；激活后强杀时，磁盘 state 仍为 `created_by_script=false`。状态写入或 fstab 失败分支还使用 `swapoff || true` 后删除路径。
- **影响与依据。** 无所有权的 purge 原先返回成功，恢复清理可能丢失现场；swapoff 失败时删除活动 swap 路径使恢复更困难。固化原 HEAD 函数的 `swap-repro.sh` 实际复现 exit 137 后 state=false/purge=0/文件与模拟活动状态残留，以及 swapoff=77 后路径仍被删除。违反现有“持久所有权、失败保全、swapoff 成功后删除”契约。
- **修复。** 排他创建空文件，先原子登记 device/inode 和 `active=false`，再分配/初始化/激活；dd fallback 保持同一 inode，激活命令失败后先查询外部结果，不能截断已激活文件。失败由现有统一回滚路径处理，不重复实现吞错补偿。无所有权但路径存在时停止并保留事务；最终清理同样拒绝遗留路径。
- **回归。** 分配、初始化、激活三个阶段真实 SIGKILL 后，以新启动的 Bash 从磁盘状态恢复；模拟 swapoff 失败、所有权写入失败、fstab 写入失败、fallback 和无所有权残留。内核 swap 操作用有状态替身隔离；文件、inode、子进程和 JSON 写入是真实的。
- **剩余边界。** 空文件创建与所有权登记之间不存在跨资源原子提交。该窄窗口中断留下未归属路径时自动恢复明确拒绝，保留文件/state，需人工核实；不根据路径名猜测归属，不声称断电持久性。正常 rollback 继续保留已创建 swap，显式 purge 才删除。

### F2 / P1：swap 查询失败被当成无活动 swap

- **位置与触发。** `check_swap_preconditions`、`create_swap_if_needed`、`purge_owned_swap` 的 `if swapon ... | grep ...`。生产者错误和 grep 的“未匹配”都进入 false 分支。
- **影响与依据。** 创建路径继续操作；purge 跳过 swapoff 后删除文件。原 `test_swap_long_list_and_producer_error` 仅验证管道退出码，不能证明调用者会拒绝失败。
- **修复与消费者。** 三个写入消费者先检查 swapon 成功，再判断列表内容；verify 原有管道本就将失败计为验证失败，保留。长列表必须完整消费。旧测试收窄为验证路径的管道测试，新增调用者级断言证明查询失败后没有分配或删除。

### F3 / P1：多接口 qdisc 快照可不完整并报告成功

- **位置与触发。** `write_qdisc_snapshot` 的接口循环；前一接口失败、后一接口成功时，循环退出码只反映末尾结果，原 JSON 校验只要求非空。
- **影响与依据。** apply 可处理全部默认路由接口，而原始快照/恢复只保留一部分。实际函数反例中 `ethA` 返回 77、`ethB` 成功，整体返回 0 且保存仅 `ethB`。
- **修复。** 每个采集命令立即传播失败，快照必须与预检 `IFACES` 的唯一完整集合一致，拒绝空集合、重复或错接口。采集或集合校验失败不会替换已有快照；最终写入沿用原有 `install`，不声称任意发布 I/O 失败下的原子替换保证。mq 寻址、参数及恢复算法没有改动。
- **回归。** 三个不同名称接口，失败位于首/中/末；完整成功；错误接口、重复和空集合。所有生成 profile 由同一模板同步。已丢失的历史接口原始数据无法由本补丁推算，本轮未调查现网是否触发过。

### F4 / P2：安装器竞争发布可能使用未通过本次校验的最终目录

- **位置与触发。** `install.sh:main` 在最终目录不存在检查后，以 `mv stage final` 发布；另一安装进程在两步之间先发布相同版本目录。
- **影响与依据。** mv 将 stage 嵌入已存在目录，安装器仍切换 current 并报告成功，实际入口可能来自不同 bundle。实际 main 的竞争注入用例在修复前返回 0，并错误切换入口。
- **修复。** 使用 `mv -T`，非空最终目录竞争立即失败，不切换入口。保持同内容同版本重装、不同内容拒绝覆盖，不新增全局安装服务或锁框架。
- **回归。** 真实本地摘要校验/cp/mv，检查同版本重复、既有内容漂移和目录发布竞争。root 元数据由替身提供；MSYS 中仅入口符号链接用文本替身，Linux 使用真实符号链接。本地阶段未执行完整 root 安装门禁，随后 Linux CI 已通过该门禁，见下文接续记录。失败暂存目录保留供诊断，不自动删除竞争方材料。

### 已有版本的适用范围

只读比较本地 Git 对象：`v0.2.0-rc.5` → `9a9f048ebfc653314c8ff428c85fbf25b5b85cde`，`codex/stable020-release-readiness` → `ea1b22aed28c5cf6f436b339b43058794e043ba4`。两者的 `create_swap_if_needed`、`check_swap_preconditions`、`purge_owned_swap`、`write_qdisc_snapshot` 及安装器 `main`，均与本次修复前 HEAD 对应函数逐字一致。因此 F1–F4 也适用于这些已检查代码，不能只把它们归为 Ubuntu26.04 新增问题。该结论不依赖远端是否更新，也不证明现网曾触发故障。

本轮没有改这些 refs、其他工作树、公开或冻结 bundle、真实主机。0.2.0 已通过的具体测试与实机技术记录仍保留其历史证据效力，但首次发布前必须处置新确认的恢复/安装缺陷，不能直接沿用“工程就绪”作为无条件放行结论。由于冻结候选已产生实机 state，后续采用修复需要明确唯一版本、迁移/恢复范围和准确资产验证；不在原版本目录同号覆盖运行字节。

## 保留的设计与未证实疑点

- **固定值的依据。** 17 项受管 sysctl、兼容 profile ID/策略、自适应内存上限、迁移来源白名单、测量首尾控制/重复数和预算上限均有当前合同依据。旧 HTB 研究面固定 200 Mbps、接口和来源版本，是明确受限实验；不把它们推广为通用业务模型。一次性 TCP 原值恢复工具的主机编号与版本范围同样是已限定恢复计划，不进入主程序注册。
- **职责与可替换性。** 总控负责选择/完整性/交互，profile 负责系统事务；共享模板集中实现，生成文件用于独立发布。`MeasurementRun` 负责预算和采集，`HTBMeasurementRun` 增加整形及恢复，供应商数据在端点目录。没有证据支持增加工厂、插件体系、持久化框架或按行数拆分文件。
- **事实来源。** 迁移器的持久 checkpoint 冻结原始 state、参数、固定脚本、恢复摘要和 boot ID；继续操作读取原操作证据，不通过换键重新 apply。账本预留/未知结算持久保存，未知消费不会因进程重启释放。已确认的完整终态与业务结论分开。
- **测试与产品隔离。** 核对安装 allowlist、总控 companion 路径、生成器、Python import 和 CI 调用；没有发现默认 fake/mock/fixture、测试账号或测试绕过进入安装图。历史分析和 VM 探针不在安装资产中。关键词检索仅作交叉检查，不单独构成结论。
- **测试证据。** 静态检查中大量源码字串断言只能证明结构；F2 正说明管道码测试不等于调用行为。本轮补的是实际消费者、磁盘与子进程失败断言，未用更多字串断言替代恢复验证。CI 的 platform lifecycle 有路径触发条件；没有发现 continue-on-error 把失败转为通过。
- **未升级为缺陷。** 独立测量候选端口只轮换前两轮，但现有目录包含 19 个主机、最多 8 次尝试，合同优先不同候选而非穷举所有端口。尚无承诺或复现支持改调度；若少量候选需要耗尽全部允许尝试，再重新评估。
- **项目规则。** 现有 AGENTS 已要求所有权、恢复、证据分层和生成同步，本轮以回归测试落实，未新增重复口号或通用规则，也未修改全局配置/Skills。

## 工作计划完成情况

1. 已核对有效契约、调用关系和现有验证入口，记录基线检查。
2. 已审查上述链路，建立最小复现，修复四项确认问题及全部生成消费者。
3. 已运行针对性回归及适用本地检查，核对 Skip、生成物、安装摘要和 diff；未执行的原生门禁单列。
4. 已完成问题、保留设计及未覆盖项记录，并更新项目备忘。

## 验证记录

- 本机为 Windows + Git Bash + Python；WSL 未安装，未发现 Docker。Linux 原生 systemd/tc/PTY、root 生命周期和真实重启不能由 Windows fixture 代替。
- 本地完整检查日志保留于忽略目录 `.tmp/local/engineering-audit-20261130/`，不属于安装或发布资产。
- 本地生成检查 `python -B tools/render_profiles.py --check` 通过；十份 profile 同步自同一模板，测量 runtime 重生成后字节未变。manifest 仍含原 25 项运行文件，没有加入测试或工具。
- 针对性事务回归 8/8 通过，其中强杀测试分别覆盖 allocation/initialization/activation；安装发布回归 2/2 通过；恢复安全测试 11 项中 10 通过、1 项原生 Linux 符号链接跳过。
- `bash experiments/htb-aggregate/tests/static-check.sh` 全部通过。其故障注入日志中的 mock failure 是预期反例，并非实际主机失败。
- ShellCheck 0.11.0 对 `.github/workflows/shellcheck.yml` 同一列表的 32 个脚本和 10 份完整生成 helper（每份 6,827 字节）通过。使用官方固定版本便携程序，下载包 SHA-256 与 GitHub Release API 的 `8a4e35ab0b331c85d73567b12f2a444df187f483e5079ceffa6bda1faa2e740e` 一致；仅放在本轮忽略目录，没有修改全局 PATH 或安装配置。
- `tests/static-check.sh` 修复后首轮发现两个旧清理 fixture 缺少顶层生产常量 `SWAP_FILE`；已给两者补充独立临时路径，原断言保留，失败日志 `static-fixture-failure.log` 保留。最终单元测试实际发现 218 项，201 项通过、17 项跳过，见 `final-static.log`。
- 静态入口采用分段完成证据：上述单元测试通过后，本轮临时诊断 wrapper 的 ERR trap 错误拦截了原入口故意运行的 `invalid-action` 非零用例，因此该次完整命令并非成功。移除 wrapper 干扰后，从原入口生成接续脚本，仅调整临时位置所需的 repo root，并复用相同源码/测试的已通过单元结果；其余原入口正文完整执行，退出码 0，见 `remaining-static.sh`、`remaining-static.log`。原 `tests/static-check.sh` 未修改，SHA-256 为 `defb5e925beefce12434f11ddd75631292ebd602825423c6c7c49d6215d79b14`；日志中的 eBPF 元数据 FAIL 是预期拒绝用例。没有把失败轮或跳过项计作通过。
- 实际环境跳过共 17 项：8 个 Linux PTY、1 个 Linux 符号链接、6 个 Linux root 事务/CLI/所有权、1 个 POSIX 权限/锁、1 个宿主缺少 flock 的真实竞争用例。
- 最终生成一致性、25 项运行资产摘要、安装器固定 manifest 摘要、开发候选摘要、变更文档相对链接及 `git diff --check` 通过。原有未提交发布路线评估保留；未改其他工作树或公开/冻结资产。

## 本地阶段未覆盖项和采用条件

- 本地阶段未连接或修改 VPS，未跑公网测速、实际 Linux swap、原生 tc/netns、systemd、root 安装生命周期、QEMU/真实重启或客户端业务验收；没有以旧准确提交的 CI 代替新字节验证。后续获授权补齐的原生/隔离证据见下一节，不追溯修改本地阶段结果。
- 新增 SIGKILL 用例是跨 Bash 进程及真实文件状态验证，内核命令是有状态替身；不证明断电、文件系统 fsync 保证或真实内核资源回收。完整临时 HTB 测量的历史原生用例覆盖正常/INT/TERM，其独立 watchdog 用例包含 KILL，二者证据不混用。
- 本地阶段没有改版本号、提交、推送、tag、Release、全局规则或配置。正式采用前仍须确定唯一修订版本、冻结准确资产并处理现有候选与实际 state 的迁移边界；开发分支的 CI 不授予同版本覆盖已有安装的权限。
- 需要保留的本轮临时材料：原缺陷复现、红/绿日志、完整检查日志、helper 和经校验工具，用于复验与审阅；均在 `.tmp/local/engineering-audit-20261130/`，未进入安装清单。没有清理其他会话的目录。

## Linux CI 与隔离验证接续（2026-11-30）

- **授权与范围。** 用户明确允许提交、推送当前开发分支，修复验证失败并更新记录；不发布、不操作真实 VPS。保留原有未提交的首次正式发布路线评估，不将其纳入本次提交。
- **执行计划。** 提交本轮修复及回归后，跟进该准确提交的 `shell-static-checks` 与 `platform-lifecycle`。复用既有 9 组新装和 4 组迁移矩阵，不新增云资源或公网测速。核对实际执行步骤、跳过项和归档；范围内失败定位原因后修复并复验。
- **完成判据。** Linux 主 CI 与受影响隔离任务成功，准确运行资产、实际状态/重启/恢复证据可追踪，失败与未覆盖边界如实记录；最后提交并推送记录，文档提交的主 CI 单独核对，运行资产不变时复用其已通过隔离证据。
- **准确提交。** 从本地/远端共同基线 `70a4adf1de48001bf081f05fe208b1bbd02a0046` 提交并推送修复为 `65ad1fa798609b77e08d9ab127ebe047308448ba`；27 项安装制品逐 Git blob 复核，回执与本轮证据位于 `.tmp/local/engineering-audit-20261130/ci/`。原有发布路线评估留在工作区，没有进入提交。
- **Linux 主 CI。** [运行 46370790619](https://github.com/alieismy/vps-tuning/actions/runs/46370790619) 在该提交全部成功。主回归 218 项中 212 通过、6 项因非 root 条件跳过；随后 root 恢复 22 项及迁移 13 项无跳过通过，涵盖前述需要 root 的用例。完整静态入口、实验检查、真实安装/重复安装/篡改拒绝、rc.18、原生 tc/netns/iperf3 与固定 ShellCheck 均完成；本轮 Linux 入口无需本地 wrapper 的分段接续。
- **隔离运行。** [运行 46370790513](https://github.com/alieismy/vps-tuning/actions/runs/46370790513) 在同一提交首次运行 13/13 成功，无失败、重跑或断言调整。新装包括 Debian 12/13、Ubuntu 24.04/26.04 的 amd64/ARM64 八组 adaptive，以及 Debian 13 amd64 legacy；迁移为既有三组 legacy 固定来源和一组 rc.4 adaptive/无 swap。新装覆盖两次客体重启，迁移 runner 覆盖三次客体重启；amd64 使用 KVM，ARM64 使用 TCG，均为隔离功能证据。
- **归档验收。** 13 份 ZIP 的 GitHub 摘要、大小、准确提交、固定镜像及 COMPLETED 标记逐一核对，guest tar 可读取，阶段日志齐全。九组新装的状态、两对 boot ID、网络意图、17 项即时恢复原值及根 qdisc 逐项比较通过；Ubuntu 26.04 重启后的 tcp_rmem 仍按已有同次启动内核探针比较。四迁移核对 checkpoint COMPLETE、来源 state 实际摘要、目标 profile/迁移器摘要、冻结意图、恢复原值和恢复清单摘要不漂移。原始归档及 `artifact-verification.json`、`candidate-receipt.json`、主 CI 日志保存在本节证据目录。
- **已经补齐的证据与限制。** legacy 新装与三组 legacy 迁移完成真实 swap 创建、活动状态 verify 与最终 purge；新装证据显示 device/inode 跨重启保持，四迁移均 COMPLETE，来源 state 摘要、目标资产、原始 17 项值及恢复清单摘要一致。无 swap 迁移九个阶段检查通过。真实内核的强杀/停用失败注入及真实多网卡采集失败仍未覆盖；这些反例由真实进程/磁盘与命令替身测试支持。归档没有另存 purge 后的 swapon/fstab 全量快照、迁移全部恢复材料实体或全部启动 ID，不扩大证据层级。
- **收尾与采用边界。** 本轮 CI 没有发现需要追加代码修改的失败；文档收尾 `12fa907102dde0c65a77c43db4f6a62f968c5944` 的[主 CI 46374364246](https://github.com/alieismy/vps-tuning/actions/runs/46374364246)已成功，全部 27 项安装制品不变，隔离证据继续绑定 `65ad1fa`。未改版本号、冻结/公开资产、全局配置或真实主机，未创建 tag/Release。无新增产品延期；正式采用的唯一版本与迁移边界、G4/G5 业务及 G6 发布仍未闭合。

## 改动自检与补正（2026-11-30）

- **对象与方法。** 对 `70a4adf..12fa907` 的四项修复、全部生成消费者、测试与文档复核误判、遗漏、兼容性和过度设计；复用准确提交的既有 CI 与归档，不以测试通过替代调用链审查。
- **P2：预检漏掉悬空 swap 链接。** `check_managed_paths` 对固定 swap 路径原先只检查 `-e`。无 state 且该路径为悬空符号链接时，关闭自动 swap 可跳过创建和相应 verify；新增恢复守卫却会因 `-L` 拒绝清理，导致首次应用后不能正常结束回滚事务。该路径应在写前作为未知归属冲突拒绝；仅补 `-e || -L`，保留恢复守卫，不删除链接、不新增状态字段。十份 profile 和安装摘要同步。
- **回归与证据边界。** 本地以真实生产函数和明确标注的 Bash 路径谓词替身复现前置放行/清理拒绝，不冒充原生 symlink 或完整 apply。新增 Linux 原生悬空链接用例，通过实际 `run_preflight apply` 检查启用/关闭 swap 时均在后续检查及 state 创建前拒绝，并保留原链接；同时检查移除冲突后可以通过。Windows 事务回归 9 项中 8 通过、该原生用例跳过；随后 Linux CI 已实际执行并通过。临时复现及日志位于 `.tmp/local/engineering-audit-20261130/self-review/`。
- **另外两条失败链。** 复用既有外部依赖替身，实际执行 EXIT → `apply_failure_handler` → `rollback_internal` → purge：激活后 fstab 失败能够自动恢复；同时 swapoff 失败则保留 DEGRADED、原 inode、state 和活动标记，恢复依赖后可接续清理。它们不构成真实内核故障注入证据。
- **文档补正。** F4 的“本轮尚未执行 root 安装门禁”改为区分本地阶段与随后成功的 Linux CI；F3 的快照保证限定为采集/集合校验失败，未扩大为任意发布 I/O 失败原子性。补记 `12fa907` 收尾 CI 已成功。
- **保留设计。** 未发现原四项缺陷误判、额外平台依赖或需新增框架的证据。`mv -T` 与安装器既有 current 发布依赖一致，提前登记与 fallback 保持 inode，未知归属保护继续保留。没有改动状态 schema、公开接口、mq 寻址、恢复算法或正式采用边界。
- **准确提交与 Linux 结果。** 沿用本会话授权提交并推送 `bcfc1a21e9b26bbc1f8c8e4a5e7996c5ab3012b6`。[主 CI 46376993122](https://github.com/alieismy/vps-tuning/actions/runs/46376993122)全部成功：219 项主回归中 213 通过、6 项非 root 跳过由随后无跳过的 root 恢复 22 项/迁移 13 项补齐，安装、rc.18、原生 tc/netns/iperf3 与 ShellCheck 成功。27 项资产回执绑定本提交；[隔离运行 46376993026](https://github.com/alieismy/vps-tuning/actions/runs/46376993026)首次运行 13/13 成功，九组新装及四组迁移均完成，无失败、重跑或断言调整。首轮 218 项和 13 组结果保持历史效力，本次结论使用补正后的准确提交。
- **归档与收尾。** 本次 13 份归档的 GitHub 大小/摘要、提交、镜像、COMPLETED 标记及阶段日志均通过复核；新装核对状态、两对重启 ID、17 项即时恢复及根 qdisc，Ubuntu 26.04 延续同次启动 tcp_rmem 探针；迁移核对 COMPLETE、来源 state 摘要、恢复清单摘要、目标资产、意图、原值和九个无 swap 检查点。结果在本节证据目录的 `artifact-verification.json`。文档收尾保持 27 项安装制品与 `bcfc1a` 完全一致，隔离证据绑定该提交；原有未提交评估逐字节保留。
- **成熟度与剩余边界。** 本次自检补正的工程与隔离功能验证完成，无新增产品范围或延期事项；真实内核故障注入、真实多接口采集失败和生产业务仍未验证，命令替身证据不升级为这些结论。唯一版本、正式采用及 G4/G5/G6 边界不变。
