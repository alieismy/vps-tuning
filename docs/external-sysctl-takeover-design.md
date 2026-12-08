# 新装主机外部 sysctl 配置接管详细设计

日期：2026-12-05（Asia/Singapore），修订 2。状态：**按 RV-01—RV-06 修订并经用户批准进入本地实现；针对性设计复审结果见 §12。** 本文使用 `rd-design`，作为本地实现工作的已批准控制输入。用户随后确认本地候选版本 `0.3.2-rc.1`，下文 `V` 在本工作包中绑定该版本。授权覆盖本地实现及必要验证，不包括真实 VPS、提交、推送、tag 或发布。实现和运行证据见[本地候选记录](releases/v0.3.2-rc.1.md)及[验证说明](validation.md#external-sysctl-032-local)；设计结论不替代运行验证。公开 `v0.3.1` 及旧 tag、Release、资产保持不可变。

## 1. 输入、证据与需求追踪

### 1.1 已批准输入

用户批准按可行性分析的边界形成详细设计：首次 apply 前、一个明确选择的外部文件、三个受限参数、显式确认、完整备份与恢复；在设计阶段明确要求暂不修改运行代码；后续本地实现授权见本文状态说明。多文件自动合并、全部受管参数自动接管、持续覆盖其他工具、生产操作和发布不在授权范围。

本地代码基线为 `cee0e0e2635398d17194fa211dfa8df36194e229`。0.3.1 的现有行为继续以源码、[操作指南](usage.md#external-sysctl-conflicts)、[平台支持](platform-support.md)及对应发布说明为准。本文的“必须”“拒绝”等约束只规定拟议能力，不表示当前程序已经具备。

| ID | 控制需求 | 设计位置 | 验证要求 |
|---|---|---|---|
| R1 | 省去重复手工修改，但不能静默接管 | §3、§4 | T01、T02、T07 |
| R2 | 单文件，仅 fq/bbr/swappiness；其他内容保持 | §2、§5 | T03、T04、T05 |
| R3 | 预检只读，确认绑定实际计划，失败不绕过保护 | §3、§6 | T02、T06、T08 |
| R4 | 备份、接管、恢复纳入同一 apply 生命周期 | §5—§7 | T08—T12 |
| R5 | 旧状态与固定来源恢复不被新能力破坏 | §8 | T13、T14 |
| R6 | 验证发现写回、损坏和所有权漂移 | §7、§9 | T09、T15 |
| R7 | 不改调优策略和现有发布物；运行代码仅进入新本地候选 | §2、§10 | T16；版本与资产差异核对 |

### 1.2 真实样本及证据层级

用户提供的原始备份文本包含以下七项活动赋值；用户说明它由 **DMIT 安装 Debian 13 时默认生成**。文件来源属于用户现场回执，尚未独立检查镜像生成流程、文件元数据或持续写入者。不得按文件名、品牌或“全新安装”跳过检查。

| 键 | 用户提供的原文件值 | 本设计处理 |
|---|---|---|
| `net.core.default_qdisc` | `fq` | 符合限定值，可接管 |
| `net.ipv4.tcp_congestion_control` | `bbr` | 符合限定值，可接管 |
| `vm.swappiness` | `15` | 明示持久值 15 → 当前 profile 目标 20，确认后接管 |
| `kernel.panic` | `-1` | 原样保留，不归 DVT 接管 |
| `net.ipv6.conf.all.accept_ra` | `2` | 原样保留，不归 DVT 接管 |
| `net.ipv6.conf.default.accept_ra` | `2` | 原样保留，不归 DVT 接管 |
| `net.ipv6.conf.all.autoconf` | `1` | 原样保留，不归 DVT 接管 |

原文件还包含 swappiness、panic 和 IPv6 的英文说明。它们必须按原字节保留，不能当作已核实的产品结论或执行指令；特别是注释中的“0 = never swap until OOM”和“15 widely-recommended”不作为本设计依据。Linux 官方文档将 swappiness 定义为 0–200 的相对 I/O 成本参数，0 也不等同于绝对禁用 swap。[内核 vm 文档](https://docs.kernel.org/admin-guide/sysctl/vm.html)

用户报告该主机经手工处理后 apply、verify、status 成功，贴出的 verify 显示 0.3.1、debian13-1c1g、500 Mbps、警告为零；代理未安装，Xray active config 未验证。本设计不能将这些结果外推为新能力验证、重启证据或业务验收。已经成功安装的本机无需补做接管。

### 1.3 已核对的实现与外部契约

| 来源 | 本次确认的事实 | 设计影响 |
|---|---|---|
| [profile 模板](../tools/profile-template.sh.in)：`report_sysctl_conflicts` | 目前扫描 `/etc/sysctl.conf`、`/etc/sysctl.d/*.conf`，仅匹配普通点分键；例外只有 sysctl.conf 中唯一严格 fq/bbr | 扩大识别必须先于开放有限写入 |
| 同上：`state_file_is_valid`、`write_initial_state_files`、`transfer_provider_sysctl_ownership`、`restore_provider_sysctl_ownership` | schema 4 的旧迁移对象固定单一路径、固定备份、最多两个严格值；普通写路径同时检查 script_version | 保持旧对象含义，用 V 限定的独立扩展；格式选择比较见 §5.1 |
| 同上：`apply_settings`、`apply_failure_handler`、`rollback_internal` | profile 持有 fd 9 flock；先提交状态再写配置；失败走自动 rollback；完整回滚后清理状态 | 接管是 apply 内部步骤，不增加外围清理事务 |
| [总控](../debian-vps-tuning.sh)：`run_profile`、`dispatch_action` | 总控选择 profile、显示确认并调用；不负责写系统配置 | 新输入由总控校验和显式传递，profile 再校验并写入 |
| [迁移器](../dvt-migrate.sh)：`validate_migration_edge`、`freeze_intent`、`validate_source_state_directory` | 当前来源校验同时要求白名单版本及 schema 4，恢复文件目录使用精确白名单 | 不因保留 schema 4 就允许旧工具把 V 当作已支持来源 |
| [既有测试](../tests/static-check.sh)、[恢复测试](../tests/test_profile_recovery.py) | 包含只读扫描、备份同一性、拒绝覆盖外部编辑等用例 | 扩展现有入口，不建立第二套通用测试框架 |

systemd 按目录优先级处理同名文件，再按文件名字典序加载；语法还包含斜线键名、减号前缀和通配。procps `sysctl --system` 另外列出 `/lib/sysctl.d/` 和 `/etc/sysctl.conf`。识别必须覆盖本机实际使用的启动加载与现有 apply/rollback 加载路径，不能只模拟其中一种。[systemd 257 sysctl.d](https://www.freedesktop.org/software/systemd/man/257/sysctl.d.html)、[Debian trixie procps sysctl](https://manpages.debian.org/trixie/procps/sysctl.8.en.html)

## 2. 范围与准入规则

### 2.1 固定边界

首个完整验收对象为 Debian 13 新装场景；共享实现仍须覆盖项目已支持平台的回归要求。是否在其他平台开放新选项，由 §10 的平台证据决定，不改变它们现有无接管安装能力。

新接管仅允许 `/etc/sysctl.d/` 的一个直接子文件，文件名以 `.conf` 结尾，不能是 DVT 自己的 `90-proxy-vps.conf`。候选文件含三个白名单键的非空子集即可；每个出现的键必须只有一条活动赋值，所有可接管冲突必须集中在所选文件。不得按 basename 硬编码品牌特例。

文件可以同时包含不受 DVT 管理的配置，例如真实样本中的 panic 和 IPv6 项；这些字节必须保留。如果还包含其余 14 个 DVT 受管键的外部定义，继续冲突，不通过扩大接管键集合解决。

| 条件 | 接受 | 拒绝及理由 |
|---|---|---|
| DVT 状态 | 完整检查确认无状态、无半成品、无受管路径冲突 | 存在旧状态、SWAP_RETAINED、未完成恢复或活动迁移登记；不得视为新装 |
| 路径与类型 | 规范绝对路径；路径组件可核验；普通文件；链接计数 1 | `..`、控制字符、符号链接、目录别名、硬链接、特殊文件或类型无法确认 |
| 归属与权限 | root 所有；父目录可信；组和其他用户无写权限 | 其他所有者、可被非 root 替换，或检查失败 |
| 文件属性 | 可完整读取和恢复 uid/gid/mode；无扩展 ACL/xattr；源父目录无 default ACL，避免替换临时文件继承不支持的 ACL；文件属性位为空或仅有 extents 标记 `e` | `i`、`a` 及其他未支持属性位均拒绝；不能完整枚举时停止，不假装属性不存在 |
| 内容 | LF 文本、无 NUL；大小不超过 1 MiB；可保留无末尾换行的文件 | CRLF、二进制、超限或读取不完整；1 MiB 是本功能处理上限，不是内核限制 |
| 来源维护 | 包数据库精确查询为非软件包归属；操作者明确确认当前由自己负责、无持续生成者 | 软件包拥有、diversion/替代关系、已知 cloud-init/配置管理持续重写，或操作者不能确认 |
| 原配置值 | qdisc=`fq`；congestion=`bbr`；swappiness 为十进制整数 0–200 | 其他算法、表达式、非法数值、不支持格式；不尝试临时写内核来探测合法性 |
| 其他冲突 | 所有相关加载路径下来源可解释且计划后不存在第二所有者 | 重复赋值、多文件冲突、加载关系不明、相关复杂语法 |

包归属检查必须区分“确无归属”与命令故障。仅通过包检查不能证明没有生成者；确认计划时须明示这项责任。程序不扫描整个主机寻找所有可能写入程序，也不承诺抵御另一个不合作的 root 进程。

`e` 表示文件用 extents 映射磁盘块，不属于必须人工还原的用户调优属性；不能将正常 ext4 文件一律判为“特殊标志”。首批不承诺保存其他属性位，也不自动安装属性检查工具。实现选择必须满足完整枚举或明确拒绝的契约。[Debian chattr(1)](https://manpages.debian.org/trixie/e2fsprogs/chattr.1.en.html)

首次新接管不与旧 `/etc/sysctl.conf` 自动迁移合并执行。若两者同时需要转移，返回多来源冲突并保留人工路径；旧窄例外在无新接管请求时保持原语义。

### 2.2 配置发现与格式子集

识别层读取 `/etc/sysctl.conf`、`/etc/sysctl.d/`、`/run/sysctl.d/`、`/usr/local/lib/sysctl.d/`、`/usr/lib/sysctl.d/`、`/lib/sysctl.d/` 的适用文件；去重规范路径但保留逻辑加载来源。目录不存在可接受；读取失败不能按空目录处理。

1. 分别计算 systemd 启动与 procps `--system` 的同名遮蔽和加载关系；记录被遮蔽文件。`/lib` 与 `/usr/lib` 等指向同一目录时不制造假重复。
2. 对三个候选键，除 §2.3 已批准的只读发行版基线外，任一加载路径存在来自其他物理文件的活动定义、同文件重复行或不同解释即拒绝。同一物理文件因兼容别名被两种加载路径引用不算两个所有者，但须记录并证明语义一致。
3. 被同名高优先级文件完全遮蔽的定义只报告；保留所选文件及 basename，不通过删除或改名使低优先级文件重新显露。无法证明持续被遮蔽则拒绝。
4. 识别点分与斜线等价键名、前导 `-`、相关通配规则和排除规则。首批只改写“可选空白 + 精确点分键 + 可选空白 + `=` + 单值 + 可选空白”的行；相关等价/复杂写法被识别后明确拒绝，不静默漏过。行尾注释不属于首批写入语法，独立注释行允许。
5. 无关正常赋值和注释原样保留；无法判断是否可能命中受管键的语法返回不支持。无需实现通用 sysctl 编辑器。
6. 新计划识别覆盖全部受管键的外部冲突；只有三项可进入接管集合。无显式新接管请求时不静默改变已发布版本的历史判据；新版本无接管路径的行为差异须经 T16 回归与发布说明记录。

实现只计算这 17 个受管键的来源、同名遮蔽和加载关系；对可能命中的复杂规则报告不支持，不解释任意 glob 或实现完整 sysctl 求值器。源文件全量内容和属性参与确认；其他文件仅将相关定义与影响它们的路径/遮蔽关系纳入摘要，无关注释和无关键变化不使授权失效。每次 apply/verify/rollback 都重新完整枚举相关目录，不能用摘要缓存跳过新文件检查。

### 2.3 实施补充：发行版 qdisc 基线的只读共存

用户在原生 Debian 13 验证发现额外发行版定义后，明确批准“补充窄例外，先明确条件再实现”。这是对 §2.2 的唯一例外，不是接管包配置。原始失败、包归属及内容记录对照见[验证说明](validation.md#external-sysctl-032-local)。本补充继续使用 R1—R7、schema 4 与版本 V，不引入新的事务或恢复责任。

仅同时满足以下条件时，允许这一基线与接管计划共存：

1. 固定规范路径 `/usr/lib/sysctl.d/50-default.conf`，仅允许 `/lib/sysctl.d/50-default.conf` 这一同名物理别名并去重；其他有效加载别名一律拒绝，不能由 realpath 去重隐藏晚加载的文件名；root:root 所有的普通单链接文件、可信路径/权限、可确认的属性，大小不超过 1 MiB。必须由 `linux-sysctl-defaults` 精确拥有，内容与本机该包的 md5sums 记录一致。MD5 仅核对本地包数据库的一致性，不是来源认证或抗 root 篡改机制；查询失败、缺项、重复记录、内容或属性不符均拒绝。
2. 只允许其中唯一的 `net.core.default_qdisc = fq_codel` 定义，允许发行版使用 `-` 错误抑制前缀和普通空白；不允许 glob、行内注释、其他值、其他路径或其他包。文件中任何其他受管键仍按原规则拒绝。
3. 选中文件本身必须明确包含合法的 `net.core.default_qdisc = fq`。发行版基线在 systemd 和 procps 两种加载关系中均有效，文件名字典序必须同时早于选中文件和 DVT 的 `90-proxy-vps.conf`。同名遮蔽按原规则处理；不从“包拥有”推定优先级安全。
4. 此基线保持只读：不注释、不备份接管、不替换、不整体加载；原件恢复仍只针对选中文件，运行恢复仍只写原 17 项。其相关定义、加载关系及精确包身份纳入库存摘要，并在锁内 apply、verify 和每次恢复写入前复查。包文件手工修改导致内容不符时拒绝；正常包更新只有在新内容仍与包数据库匹配且相关定义/加载关系完全不变时，才可能继续通过，不绑定与本次行为无关的包版本号或注释。
5. 人类摘要明确显示该路径、包、fq_codel 和“保留不改”；计划新增必填 `distribution_baselines` 数组，空或一项，非空项固定为 `{path,key,value,package,action}`，分别为上述规范路径、`net.core.default_qdisc`、`fq_codel`、`linux-sysctl-defaults`、`preserve`。总控严格验证该对象及 fq 选择条件，未知字段、重复项或其他值拒绝；该数组进入计划摘要。

不增加 managed-state 字段：现有 `inventory_sha256` 绑定只读基线身份和相关语义，`plan_sha256` 绑定其展示。重复 apply 从已校验原件和当前只读库存重建同一固定基线列表；库存或准入条件变化即拒绝，不追认新的基线，不重建备份。plan_version=1 仍限定未发布候选 V；旧计划因目标脚本摘要变化失效，不提供跨候选构建的计划复用。cleanup-ready 与 SWAP_RETAINED 的纯清理分支仍遵循原合同，不新增系统写入或重新接管。

验证补充映射至 T04/T05/T06/T09/T10/T15：原生发行版未修改的正例；包归属/内容/查询故障、错误值/路径、晚于源或 DVT、源无 fq、重复及其他受管键的拒绝；发行版变化时恢复写前停止；计划封装篡改；实际生命周期和故障恢复后发行版文件字节及属性不变。新能力仍只在既定本地 Debian 13 范围验证，不以该例外扩大到任意发行版配置。现有锁、同步顺序、失败对账与版本恢复职责不变；无新增 API 服务、数据库、凭据或外部通信需求。

### 2.4 无接管路径的 Ubuntu 24.04 兼容回归修正

扩大别名识别后，原受支持 Ubuntu 24.04 的 procps 默认 `-net.core.default_qdisc = fq_codel` 被新扫描拒绝。为保持 §2.1 的既有无接管安装能力，只读保留固定 `/etc/sysctl.d/10-bufferbloat.conf`：须为 root 普通单链接文件、非符号链接，精确归属 procps，内容匹配本机包 Conffiles 中唯一合法且非 obsolete 的 MD5 记录；仅一条上述精确形式的 qdisc 定义，其他受管键继续拒绝。来源文件排序必须早于固定 `90-proxy-vps.conf`。MD5 只证明与本机包记录一致，不提供来源认证或抗 root 篡改保证。

文件保留原样，无新增所有权、计划或状态字段。内容、归属、平台、文件名或定义形式变化仍拒绝；不开放 Ubuntu 接管，不改变 §2.3 的 Debian 新接管例外。官方 procps 源包 fixture 与失败日志已核对，最终仍须由真实 Ubuntu 新装及旧版退出后新装生命周期回归确认。

## 3. 外部接口与确认契约

本节为**版本 V 的新增接口契约，0.3.1 不支持**，不是要求在当前 VPS 执行的操作步骤。沿用 action 集合，不增加 cleanup、force 或 keep-external 同义动作。

| 输入/接口 | 接受位置 | 含义、缺省与错误 |
|---|---|---|
| `--takeover-sysctl <absolute-path>` | `preflight`、`apply`、`guided` | 单次只允许一个；选择待评估文件。选择本身不授权写入；重复、空值、非法路径返回 2 |
| `--accept-sysctl-plan <sha256>` | 仅 `apply` | 64 位小写十六进制；确认准确计划及静态维护责任。缺失时新接管 apply 返回 4，不猜测授权；不得用于其他 action |
| 无新参数的 `preflight`/`apply` | 原入口 | 保持既有默认；发现新类冲突输出候选提示并返回 4，不自动选择或接管 |
| 显式选择后的 `preflight` | 只读 | 全部检查通过返回 0 和 `PASS_WITH_EXTERNAL_SYSCTL_TAKEOVER_CONFIRMATION_REQUIRED`、计划摘要及字段；不是接管授权 |
| 显式选择后的 `apply` | 写入 | 在锁内重算计划并比对确认摘要；匹配才进入事务。变化返回 4，无新的系统配置写入 |
| `guided`/菜单 apply | 交互 | 可展示唯一候选供选择；先运行所选 preflight，集中展示写入范围、swappiness 变化和维护责任，默认 N；确认一次后以摘要调用 apply |
| `verify`、`status`、`rollback` | 现有状态 | 使用已保存记录，不再要求接管参数或确认摘要；传入这些新参数返回 2 |
| `update`、`migrate`、`reconfigure`、`recover` | 原职责 | 不接受接管参数；不得从环境继承启动接管。新接管失败用 rollback，不扩张 recover 的既有用途 |

显式 CLI apply 不因有 TTY 自动询问或取得新权限；批处理必须提供选择与摘要。交互取消/EOF 输出“未执行 apply”，保持既有交互取消语义；未完成的执行不得打印成功。计划不含生产主机标识明文，但摘要绑定当前 boot ID；重启后须重做预检。

总控通过新增内部环境值 `DVT_SYSCTL_TAKEOVER_PATH`、`DVT_SYSCTL_TAKEOVER_ACCEPT` 向同一固定制品的 profile 显式传参。无对应 CLI 输入时清空二者；其他 action 遇到非空值即拒绝。直接调用 profile 的操作者仍须提供相同语义的输入；profile 执行独立校验，不能信任总控已检验。审计统一记录 `plan-digest` 确认，不猜测调用来自交互还是批处理，不增加第三个模式参数。此内部接口不新增外部 API、网络服务或秘密。

### 3.1 计划与摘要

只读计划在内存构造，不写持久 plan 文件，不产生第二份权威状态。输出人类可读摘要及单行 `takeover_plan_sha256`；总控内部捕获经校验的结构数据，不能从自由文本推断授权。

计划对象版本固定为 `plan_version=1`；规范化 JSON 使用 UTF-8、对象键排序、无无意义空白，行/键集合按路径、行号或规范键名稳定排序。摘要为该对象的 SHA-256，不是签名或身份认证。

摘要覆盖：目标脚本版本及摘要、OS/profile、boot ID、源路径及源内容/属性、相关配置库存与加载关系摘要、只读发行版基线列表、所选键及行号、原文件值、三个所选键的运行值、目标值、完整 apply 意图（port/RTT/buffer/swap/服务意图）、候选变换后内容摘要、来源声明类型。展示后任何这些值变化均使原确认失效；不把生成时间或临时目录名加入摘要。

展示必须含原文件值、当前运行值和目标值三个独立栏，不能以原文件值冒充已生效值。本样本显示 swappiness 持久值 15 → 目标 20；运行值通过现场读取填入，不在设计中猜测。来源声明为 `operator-attested-static`，表示操作者承诺管理责任，不能显示为“已证明厂商不会写回”。

### 3.2 结构化交换格式

仅在显式选择接管的 preflight 成功时，profile 输出一行 `DVT_SYSCTL_TAKEOVER_PLAN_V1=` 加紧凑 JSON。封装为 `{plan,sha256}`；sha256 不包含自身。该标记不是普通日志中的建议文本，总控只接受恰好一份、版本正确且可重新计算摘要的对象；零份、重复、损坏或子进程非零均不得进入确认。原文件正文不进入交换对象，临时捕获若落盘则使用 0600 私有临时文件并在完成读取后清理，不成为可重用授权文件。

| `plan` 字段 | 类型与校验 |
|---|---|
| `plan_version` | 整数 1 |
| `target` | `{script_version,script_sha256,os_id,os_version,profile_id,boot_id}`；非空字符串，摘要为 64 位小写十六进制，boot ID 须与本机读取一致 |
| `source` | `{path,sha256,metadata,transferred_sha256}`；路径规则见 §2，metadata 结构见 §5.2 |
| `inventory_sha256` | 64 位小写摘要；按 §2.2 的相关定义、逻辑/规范路径及有效/遮蔽关系排序计算；不包含其他文件的无关正文；拒绝未完成枚举 |
| `distribution_baselines` | 必填数组，空或一项；唯一允许的对象与只读语义见 §2.3，纳入计划摘要，不新增状态字段 |
| `keys` | 1–3 项，按规范键名排序；每项 `{key,line_number,persisted_value,runtime_value,target_value}`，键唯一、行号正整数、值均为规范字符串 |
| `apply_intent` | `{port_mbps,target_rtt_ms,buffer_mode,buffer_max_bytes,swap_enabled,swap_mib,proxy_units,proxy_units_explicit,require_proxy_service}`；沿用 profile 的数值范围与单位；swap_enabled/proxy_units_explicit/require_proxy_service 为 boolean；swap 关闭时 swap_mib=null；proxy_units 为按 ASCII 顺序去重排序的 unit 名数组；proxy_units_explicit 绑定显式非空服务列表的严格核验语义，即使其 unit 名恰好等于默认列表也不能复用隐式列表的确认摘要 |
| `source_attestation` | 固定 `operator-attested-static`；预检表示需要确认的声明，只有 apply 提交相同摘要时才视为操作者接受 |

不允许未知控制字段、重复 JSON 对象键、重复数组成员或隐式类型转换。无动态部分使用空数组或明确 null，不省略必填键。runtime_value 来自现场，不持久重复到接管状态中；提交初始状态前再次核对其与冻结的 original_sysctls 一致，否则停止事务，不把未确认的新运行基线保存为成功接管。

## 4. 内部职责与不变式

采用模板中的有边界函数职责，名称为设计建议；不增加常驻服务或通用插件层。

| 职责 | 输入 → 输出 | 不变式与失败传播 |
|---|---|---|
| 发现与分类 | 系统文件、平台、白名单 → 文件库存、定义/遮蔽关系、原因码 | 只读；不完整数据不得变成可接管计划 |
| 构造接管计划 | 规范输入、库存、运行值、profile 意图 → 计划及摘要 | 唯一源文件、唯一行集合；不修改内核以探测 |
| 准备事务 | 已确认计划、原运行值/队列 → V 的 schema 4 扩展状态 PREPARED 及原件 | 先验证并同步备份，再发布状态；系统文件尚未修改 |
| 执行接管 | 有效 PREPARED、匹配现场 → TRANSFERRED | 只修改计划中的行；发布前后核对，任何失败走对账 |
| 核验接管 | V 的严格扩展状态、源文件、备份、配置库存 → 通过或具体失败 | 不修复、不重建备份、不自动重新注释 |
| 恢复接管 | 状态、备份、当前文件及受管文件 → RESTORED 或保留现场 | 仅覆盖能证明仍属于本事务的内容；禁止无条件重放 |

所有持久化/文件输入均在边界校验后使用。内部不会重复解析已建立不变式的对象，但文件可能被外部修改，写入和恢复前必须重新核对。

## 5. 状态格式、备份与生命周期

### 5.1 schema 选择

**决策 D1：本工作包不升级到 schema 5；保留顶层 schema 4，在目标版本 V 中增加 `external_sysctl_takeover` 扩展。** 这是比较后的明确选择，不是通过放宽旧校验偷渡新的旧字段语义。旧 `provider_sysctl_transfer`、原始运行值及其他既有字段的含义保持；旧文件不原地转换。

| 候选 | 隔离与恢复能力 | 兼容/维护成本 | 决策 |
|---|---|---|---|
| schema 4 + V 限定扩展 | 写入/恢复同时绑定 script_version、profile 和扩展 format_version；旧对象不变 | 新增扩展校验和固定备份白名单，仍需版本拒绝测试；无接管新装无需改变顶层格式或既有字段意义 | 采用；足以表达本次有限新增责任 |
| 所有 V 状态升级 schema 5 | 顶层即可拒绝不识别新格式的消费者 | 无接管和旧窄例外也需新 schema 分支，来源/目标检查与诊断均扩大；并不能代替版本/恢复材料校验 | 本范围无额外必要收益，不采用 |
| 同一 V 按是否接管分别写 4/5 | 避免无接管状态变格式 | 一个版本两种完整恢复格式，增加分支和组合测试 | 不采用 |

决定依据不仅是版本号：下表逐类检查消费者和副作用。证据来自当前仓库源码，不冒充全部历史二进制已实测。发布前须用实际固定旧资产验证拒绝 V；发现任何受支持写消费者绕过版本/扩展校验，应停止该能力发布并重开 D1，不能默默忽略扩展。

| 消费者 | 已检查的读取/写入边界 | V 的实现义务 |
|---|---|---|
| 模板及生成 profile：state validator / apply / verify / rollback / reconfigure | 普通写路径同时约束 schema、script_version、profile；UPDATE_PREFLIGHT 仅可用于只读 preflight | 所有 V 状态必须含扩展字段；按本节严格验证，非法状态无写入；清理例外仅按 §7.3 |
| 总控 `read_existing_state` / 菜单 | 只读版本、档位及显示事实；真正系统写入交给 profile | 不把“可显示旧状态”当作可写；清空继承接管参数 |
| 迁移器 `validate_migration_edge` / `freeze_intent` / 恢复包白名单 | 显式来源/目标版本边 + schema 4；旧恢复由固定来源脚本执行 | 按 §8 明确来源边；V 作为目标写扩展 null；未来以 V 为来源须理解新备份，不能仅添加版本到白名单 |
| [TCP 基线恢复工具](../tools/recover_tcp_baseline.py)：`validate_plan` | 固定历史来源版本、schema 及状态摘要后才能写 | 不扩展其来源范围，V 必须被拒绝 |
| [HTB 实验](../experiments/htb-aggregate/htb-aggregate-experiment.sh)：`verify_managed_host_baseline` | 固定版本/schema/profile 基线，另有实验状态 | 不扩展实验授权；V 不成为新的实验基线 |
| [盘点工具](../tools/collect-migration-inventory.sh)、[probe](../dvt-probe.sh) | 前者只读摘要，后者读取端口供独立测量；不写 managed state 或执行接管恢复 | 原字段语义不变；不因读取 schema 4 授予接管或测速权限 |

V 写出的每份状态都必须有 `external_sysctl_takeover`，无接管为 null，有接管为严格 format_version=1 对象；对于 script_version=V，缺字段是损坏，不等同于 null。只读兼容旧版本时允许字段缺失，但不能据此进入 V 的系统写入或转换。扩展格式未知则拒绝。不得仅修改 script_version 或删除字段来降级。

新旧对象互斥：旧 `provider_sysctl_transfer.required=true` 时扩展必须为 null；扩展非 null 时旧对象为 NOT_REQUIRED。保留两个外部表示以不改变旧窄例外，不建立两套通用事务引擎：内部复用文件摘要、已登记替换和恢复校验原语；准入规则、持久字段和恢复策略分别显式分派，不以宽泛“兼容模式”合并。未来多文件或旧字段语义变化才重新评估 schema 5。

### 5.2 `external_sysctl_takeover` 字段

有新接管时该字段为下表对象；缺字段不是 null 的同义词，应判为 V 状态无效。只有列明的阶段可修改，禁止通过手改 JSON 跳过检查。

| 字段 | 类型/约束 | 创建与更新语义 |
|---|---|---|
| `format_version` | 整数，固定 1 | 独立标识对象契约 |
| `phase` | `PREPARED`、`TRANSFER_PENDING`、`TRANSFERRED`、`RESTORE_PENDING`、`RESTORED` | 由 §6—§7 转移；异常由顶层 DEGRADED 表达 |
| `plan_sha256`、`inventory_sha256` | 64 位小写 SHA-256 | 前者绑定确认，后者供审计，不据此免除后续扫描 |
| `source_path` | 规范绝对路径，满足 §2 | 恢复时再次按白名单校验，不信任 JSON 任意路径 |
| `backup_path` | 固定 `${STATE_DIR}/external-sysctl.original` | root:root 0600 普通单链接文件；不是用户可选路径 |
| `original_sha256`、`transferred_sha256` | 64 位 SHA-256 | 从真实原件和候选字节计算；PREPARED 时均非 null |
| `original_metadata` | `{uid,gid,mode,size,device,inode}` | 非负整数；mode 为 3–4 位八进制字符串；uid=0；记录原件身份，恢复不要求复用 inode |
| `keys` | 长度 1–3，规范键名唯一，按键排序的数组 | 每项为 `{key,line_number,persisted_value,target_value}`；行号为正整数；值为规范字符串，符合 §2 |
| `authorization` | `{method,accepted_plan_sha256,accepted_boot_id,accepted_at,source_attestation}` | method 固定 `plan-digest`；摘要等于 plan_sha256；时间为 UTC；attestation 固定上述声明值 |
| `pending_file` | null 或 `{purpose,path,expected_sha256,expected_uid,expected_gid,expected_mode}` | purpose 为 `transfer` 或 `restore`；path 为源目录下唯一非 .conf 临时名；必须在创建前登记，生命周期见 §5.3；不接受任意目录 |
| `last_error` | null 或 `{reason_code,operation,observed_phase,at}` | 仅保存已定义的原因码和阶段，不复制原文件正文、命令行或秘密 |

运行原值只有顶层 `original_sysctls` 一个权威来源；对象内不另存副本。持久值与运行值允许不同。备份内容必须与 original_sha256 相等；不另存一个可与其矛盾的“原件备份值”。keys 的 target_value 必须与同一版本、同一已冻结意图的生成 profile 一致，不能把状态中的任意数字当作目标。

### 5.3 文件与状态的生存期

在现有初始状态暂存目录内，先排他创建并核对原件备份、原始 sysctl/队列快照和完整 PREPARED。通过结构与文件引用校验后发布最终状态目录；在此之前不得替换源文件或写入系统设置。备份只读保留到完整恢复，不能因 apply 验证失败删除。

生成接管内容时，仅给命中的原行添加固定注释前缀 `# DVT ownership transferred: `；原行字节留在后面。其他字节（含注释、顺序和末尾换行状态）不变。不重排、不格式化、不执行配置内容。变换后的文件保留原 uid/gid/mode，并仍叫原 basename。

候选与恢复临时文件位于源目录，名称为 `.dvt-sysctl-<随机标识>.tmp`，标识至少 128 位随机量；先在状态中登记精确路径，再排他创建普通单链接 0600 文件，不跟随链接、不覆盖既有对象。写完按预期设置属性、核对字节、同步，再原子 rename。恢复成功且全局 rollback 完成后，才按更新后的清理白名单删除备份和状态；SWAP_RETAINED 期间继续保留恢复记录。

`pending_file` 不提供“按名字删除”的权限：重入时文件不存在可继续；若存在，只有类型、root 归属、单链接、预期属性及完整摘要均匹配时才可使用/删除；部分写入、异常属性或未知内容保留并报告人工核对。进程仍持有排他创建的文件描述符时可清理自己尚未完成的文件；强杀后不能凭路径推定身份。不增加扫描删除目录或通配清理功能。

### 5.4 持久化顺序与故障保证（RV-06）

`durable_commit` 是所需原语契约，不是已实现的新框架：写完整临时 JSON → 验证结构和约束 → 同步临时文件 → rename 到 state.json → 同步父目录。同步必须检查错误；rename 成功但目录同步失败属于结果未知，保留现场并进入对账，不继续下一个写阶段。文件同步不能替代目录项同步。[Debian fsync(2)](https://manpages.debian.org/trixie/manpages-dev/fsync.2.en.html)

| 顺序 | 必须完成的持久动作 | 失败时允许行为 |
|---|---|---|
| P1 | 在同文件系统的初始暂存目录保存完整原件、队列及 PREPARED；每个文件同步，再同步目录；发布最终 STATE_DIR 后同步其父目录 | 源文件未改；不继续接管。临时材料无法证明可清理则保留 |
| P2 | durable_commit 登记 TRANSFER_PENDING 与 pending_file，再创建/写入候选；核对内容和元数据并同步候选文件 | 不替换源；捕获失败可补偿，重启按精确路径规则对账 |
| P3 | 最后核对源、运行值和配置来源；rename 候选到源并同步源父目录 | 源可能旧/新；均有 P1 的恢复材料和 P2 的意图，不猜测重复接管 |
| P4 | 核对源为新字节后 durable_commit TRANSFERRED、pending_file=null | 若提交失败，用源摘要与 TRANSFER_PENDING 对账 |
| P5 | 开始其他 apply 副作用前，其原始快照、managed_files 写前记录和 swap 所有权记录按同一先登记后写入次序持久化 | 不能只保证三行的恢复而跳过其所属 apply 事务；不能同步时停止 |
| P6 | 恢复前 durable_commit RESTORE_PENDING 与恢复临时路径；准备并同步原件候选；rename 回源并同步源父目录 | 原件恢复未确认前不删除 DVT sysctl；源旧/新状态可判定 |
| P7 | 原件核验成功后移除 DVT sysctl 并同步其父目录，durable_commit 接管 RESTORED；再完成其余全局恢复、核验和结果提交 | RESTORED 不等于全局完成；失败保留状态，不先删备份，按 §7.3 接续 |
| P8 | 完整退出后 durable_commit rollback_cleanup_ready=true；仅删除白名单恢复材料并同步 STATE_DIR；最后删除 state.json、同步目录，再移除空目录并同步父目录 | 合法已删备份由 cleanup-ready 分支处理，不再进入系统恢复 |

这些顺序是设计约束，具体最小实现和工具能力由 Q3 验证，不留给实现者重新决定顺序。既有未启用扩展的事务不因本功能静默改变；扩展非 null 时调用上述持久化原语，需覆盖所有影响其恢复的写前记录。

实现细化（仍限定 V 的非 null 扩展）：P5 使用 `swap.creation_pending` 布尔字段记录固定 swap 路径的排他空文件创建意图，prepare 为 false；创建前持久提交 true 和请求大小，取得 inode 后与既有 swap 所有权一起提交 false。中断重入时，文件缺失可对账并清除意图；文件存在但未登记 inode 时不能仅凭 root:root、0600 或空字节认领，因为排他创建可能被其他进程抢先。此时保留文件及事务，要求人工对账；成功创建但尚未持久登记 inode 的崩溃窗口也遵循此限制。只有意图为 false 才可继续外部文件恢复或清理。已持久登记身份、空字节、未激活且无 fstab 引用的未初始化文件可安全清理，已初始化的非空 swap 保持原有保留契约。此字段不改变旧版本及无接管状态的 swap 行为，不新增 schema 5 或通用资源登记框架。

支持的是单机、本地文件系统上成功同步且存储遵守同步语义的恢复；源文件替换在同目录完成，状态与源可在不同本地文件系统，跨系统次序由 P1/P2 成功后才进入 P3 保证。网络文件系统、只读/不支持目录同步或错误被忽略的环境不开放接管。不承诺抵抗磁盘介质损坏、存储谎报持久化或任意 root 篡改；这类情况停止并保留材料。进程强杀与受支持存储上的突然重启分别验证，不建立覆盖所有硬件的掉电测试项目。

## 6. 接管流程、状态机与并发

### 6.1 正常路径

| 步骤 | 前置条件/动作 | 可观察结果与失败边界 |
|---|---|---|
| A1 预检 | 检查平台/能力/资源及全部既有门禁，发现候选并完成 §2 检查 | 输出计划；配置和受管状态零写入。既有 `/run/lock` 锁诊断写入不算系统配置变更，必须如实区分 |
| A2 确认 | 展示完整意图、三个值栏、保留项和维护责任；用户默认 N | 同意生成/提交摘要；取消不创建受管状态 |
| A3 apply 重算 | 取得同一 profile flock；校验无状态、无活动迁移；重算计划 | 摘要不同返回 4，提示重新预检确认；不自动接受新值 |
| A4 准备 | 冻结全部 17 项运行原值及队列；备份源文件并核验；按 P1 发布 V 的 schema 4 扩展状态 | 顶层 PREPARED、接管 PREPARED；外部文件保持原样 |
| A5 写前登记 | 置顶层 APPLYING；按 P2 登记 TRANSFER_PENDING 和候选路径、准备并同步候选 | 预期旧/新内容摘要在替换前已存在，便于中断对账 |
| A6 替换 | 按 P3/P4 核对现场、原子发布、同步并读回核对内容、元数据和无新增冲突 | 接管 TRANSFERRED；不重复产生第二备份 |
| A7 继续 apply | 写 DVT sysctl、journald、NOFILE、fq 和既有配置，应用内核、按意图处理 swap | 仍走原有全局失败处理；接管成功不代表 apply 成功 |
| A8 核验 | 原有 verify 加接管核验全部通过 | 顶层 APPLIED → VERIFIED；提示重启后验证，不伪造重启/业务验收 |

与原文件相关的确认摘要检查不能仅发生在总控：profile 在自己的锁内负责最后决策。非接管的既有幂等路径继续保留。

### 6.2 转换与重试

| 当前接管阶段 | 合法下一阶段 | 守卫 |
|---|---|---|
| PREPARED | TRANSFER_PENDING 或 RESTORE_PENDING | 前者须计划与现场匹配；后者用于取消/失败补偿 |
| TRANSFER_PENDING | TRANSFERRED 或 RESTORE_PENDING | 新文件完整则可对账；旧文件完整则尚未替换；其他内容进入 DEGRADED |
| TRANSFERRED | RESTORE_PENDING | 仅全局 rollback/失败补偿；不允许再接管 |
| RESTORE_PENDING | RESTORED | 外部原件已恢复、DVT sysctl 已移除且无不明临时文件；全局运行值/队列等是否完成另行判断 |
| RESTORED | 无新接管转换 | 只继续全局恢复核验/清理；新安装须完成旧状态退出 |

发生 SIGINT/SIGTERM 或可捕获错误时，沿用 apply failure handler 尝试补偿；原操作仍返回非零，不能把“失败后恢复成功”显示成 apply 成功。SIGKILL、SSH 断开造成的进程去向不明或断电后，以文件摘要和已提交阶段对账，不据“没有收到成功输出”直接重试写入。

未完成状态再次 apply 返回 4，指向同版本 rollback。同版本 VERIFIED 且参数完全一致的重复 apply 仍可只读核验并返回成功；如果携带原接管参数，必须与状态中 source_path 和 accepted_plan_sha256 一致，使用已提交记录核验，不能针对已注释文件生成一笔新接管。不同路径/意图拒绝，不能借重复调用覆盖原件备份。

### 6.3 并发与威胁边界

复用 profile 的非阻塞 fd 9 flock，竞争返回 4，不无限等待；不新增第二把接管锁。预检与 apply 之间不长期持锁，靠摘要绑定检查变化。写入过程不等待用户输入，交互确认在持久事务开始之前完成。

活动迁移登记存在时，新接管拒绝；迁移器调用目标时必须清空接管输入。锁只协调遵循同一协议的 DVT 进程，不能阻止其他 root 工具。最终检查与 rename 之间不能用普通 flock 宣称完全消除外部写入竞态；在静态维护前提下缩小窗口、写后再次检查，发现偏离立即停止并保留材料。持续竞争写入者属于不支持环境，不能通过循环覆盖“修好”。

## 7. 失败恢复与退出契约

### 7.1 对账规则

必须先按 §7.3 区分“仍需恢复”“已恢复仅保留 swap”“清理接续”，不能对所有状态无条件要求备份存在。仍需恢复时，在停止服务、恢复 qdisc、替换文件或写 sysctl **之前**核验状态格式、源路径、文件类型/元数据、备份摘要、pending_file 及 DVT managed_files 所有权。

恢复准入重新扫描全部 17 个受管键的来源，覆盖 §2.2 的目录和语法边界。允许的活动定义只有经过摘要校验的 DVT 配置，以及恢复过程中源文件恢复出的原始接管行；其他文件新出现的相关定义、相关遮蔽关系变化或无法判定的语法均阻断，不通过“已接管”豁免。先进行无副作用的完整恢复可行性检查，再进行每次关键写入前的复核；与其他 root 竞争的限制仍按 §6.3。

因此，管理员在其他文件新增 swappiness=60，即使源文件、备份、DVT 文件摘要均未变，rollback 也必须在第一个系统副作用之前返回 6 并保全，不写回旧运行值。不得要求操作者先运行 verify 才能触发该保护。对于没有文件来源的运行值漂移，现有 verify/恢复证据仍需报告；本设计不声称能识别所有人为意图或防御并发 root 写入。

源文件当前内容仅允许等于 original_sha256 或 transferred_sha256；其他内容、缺失、链接变化或元数据异常均停止自动恢复，顶层尽可能记录 DEGRADED，保留原状态/备份并返回 6。状态写入失败也要以非零结果和现场路径报告，不能声称已记录 DEGRADED。

在登记新的恢复临时路径前，必须先对账旧 pending_file：路径不存在且源是已登记的旧/新内容，可能尚未创建或已被 rename/unlink 消耗，仍须同步父目录确认后才可清除记录；路径存在且完整符合登记摘要/属性，可在核验源旧/新状态后删除该唯一临时文件并同步目录；随后 durable_commit 清空 pending_file。部分或未知内容不得覆盖、删除或丢弃记录，先保留并停止。源已为原件时不再创建同义恢复候选，pending_file 保持 null；仅继续其余恢复步骤。

原 device/inode 用于接管前识别源文件，不要求原子替换后或恢复后的 inode 等于原值。接管后/恢复时的属性核验使用 uid/gid/mode、普通单链接类型、§2.1 的属性允许集合及对应内容长度；不能因合法 rename 改变 inode 误判外部编辑，也不能仅凭内容摘要忽略权限变化。

| 故障点 | 现场判据 | 恢复行为 |
|---|---|---|
| 确认前或 A3 不匹配 | 无已发布状态、源未变 | 停止；重新预检，不使用旧确认 |
| 准备/备份失败，状态未发布 | 原文件未写；可能有私有暂存目录 | 仅清理能证明属于本次且不承担唯一恢复证据的临时材料；否则保留并提示，禁止假称已清理 |
| TRANSFER_PENDING 且源=原件 | 替换尚未生效或已恢复 | 进入恢复流程，不执行接管重放；核验全局副作用后退出 |
| TRANSFER_PENDING 且源=接管后 | 替换完成但状态确认丢失 | 认定该文件写入已发生，进入恢复；不能覆盖原备份或重新注释 |
| 接管成功后其他 apply 步骤失败 | 来源与备份可恢复 | 整体 rollback，恢复配置文件及运行值，处理本次创建 swap 等原有责任 |
| 尚需系统恢复时原件备份缺失/损坏 | 无法证明恢复内容完整 | 在停止服务、删受管配置前拒绝恢复，保留现场；已提交 cleanup-ready 的例外见 §7.3 |
| 其他文件新增受管键定义或相关加载关系改变 | 源与备份可能仍有效，但独占恢复权已不成立 | 第一个系统副作用前停止；不改新文件，不强制恢复旧运行值 |
| 管理员或工具后续编辑源文件 | 当前摘要或元数据不匹配 | 不覆盖、不做猜测性三方合并；报告需要人工核对 |
| restore rename 完成但阶段写入丢失 | RESTORE_PENDING 且源=原件 | 只核验并继续全局恢复，不再次修改原件 |
| 状态 JSON 损坏/丢失 | 无法建立路径和恢复归属 | 拒绝 apply/自动恢复；备份存在也不授权猜测执行 |

### 7.2 恢复顺序

新接管分支在全局 rollback 中执行，继承已有 qdisc、swap、服务和清理门禁，不复用旧迁移记录冒充恢复完成。

1. **写前检查全部恢复前提。** 按 §7.1 验证备份、所有权及当前竞争来源。此阶段失败不停止服务、不改 qdisc、不删配置、不写内核；只可记录错误状态。
2. 持久登记全局 ROLLBACK_PENDING、接管 RESTORE_PENDING；确需替换时一并登记精确恢复临时路径。按 P6 先恢复外部原件并同步、读回核验；原件未成功恢复前保留 DVT sysctl。源已等于原件则不重复替换、不生成临时文件，仍检查其他前提。
3. 原件恢复确认后，核验并移除 DVT sysctl，按 P7 同步目录，接管阶段记为 RESTORED。此处允许两份已知配置在事务内部短暂共存，但程序不进行全局加载；完成/VERIFIED 状态必须满足唯一所有权。不承诺跨文件原子性，重启可能看到 DVT 值或原配置值，但避免先删后恢复所新增的“两边都缺失”窗口。
4. 按既有所有权契约停用 DVT fq 服务、恢复 qdisc、退出其他 DVT 配置及处理 swap；错误保留全局 DEGRADED，不把文件恢复成功当作整体恢复成功。每次重入都按 §7.3 判断已完成部分，禁止再次接管。
5. **新扩展非 null 的恢复分支不调用 `sysctl --system`，也不加载整份外部源文件。** 只按 top-level original_sysctls 对固定 17 项 DVT 受管键逐键恢复并读回核验；顺序沿用 profile 的既有固定键序列。写前再次确认没有 §7.1 所述竞争来源。原文件中的接管键重新出现属于经过校验的原件恢复，不能使这些键被错误跳过；其他未知来源则必须停止，不能无条件强写。旧窄例外/无扩展分支的既有加载语义不在本次改变。
6. 原件字节/属性、17 项运行原值、qdisc、服务和 swap 等必要项目全部恢复并核验后，按 §7.3 进入 SWAP_RETAINED 或清理。清理前持久提交完成凭据，最后才删除备份和 state。

非受管行保持字节不变；本分支不主动写入 panic、IPv6 等非受管 sysctl 的运行值，不增加它们的快照/所有权。验证须设置它们的运行值与文件值不同，证明 rollback 没有因为全局重载而改变它们；外部服务或管理员的独立变化不属于本程序保证。

持久配置与即时运行值可能原本不同：即时恢复以 original_sysctls 为准，之后重启按原始持久文件及实际加载关系生效，两者分别验收。重新加载全系统不再作为新接管恢复成功的必要动作。

### 7.3 全局阶段、提前返回与清理接续（RV-05）

先验证状态的结构及版本，再按下表从上到下分派。结构验证不得无条件检查备份文件存在；外部材料的存在性由阶段决定。`rollback_cleanup_ready` 继续使用既有字段，不新增同义清理状态。

| 顶层/扩展组合 | 允许的行为与证据 | 禁止行为 |
|---|---|---|
| ROLLBACK_PENDING + cleanup-ready=true + RESTORED + pending_file=null | 只接续白名单清理；这是 P8 已完成恢复的持久凭据，备份/队列材料可以已被合法删除。记录“历史恢复已完成，仅清理接续”，不声称本次再次验证系统 | 不重新写 sysctl/qdisc/服务，不要求已删备份重现；cleanup-ready 与其他扩展阶段组合无效 |
| SWAP_RETAINED + RESTORED + cleanup-ready 未置 true | 原文件恢复历史已完成；只按原有 swap 所有权和明确 purge 输入处理保留 swap，或只报告保留状态。无其他系统恢复；完成后提交 cleanup-ready 再清理 | 不因用户后来改外部文件而覆盖它；不把保留 swap 视为可重新 apply |
| PREPARED + PREPARED | 必须确认原件为 original、无 DVT 系统写入、17 项运行值和队列仍为原基线；成立则先推进 ROLLBACK_PENDING/RESTORE_PENDING，再记录 RESTORED、清理凭据并退出，各步不写系统配置。否则进入恢复诊断 | 不直接按“尚未 TRANSFERRED”删除证据，不跳过合法阶段 |
| APPLYING + PREPARED/TRANSFER_PENDING/TRANSFERRED；APPLIED/VERIFIED + TRANSFERRED；或对应中断后的 DEGRADED | 先 §7.1 准入，再原件恢复及整体 rollback；合法组合见下文 | 不从不完整状态重新 apply，不因运行值碰巧相同而跳过文件恢复 |
| ROLLBACK_PENDING/DEGRADED + RESTORE_PENDING | 根据源=原件或接管后、DVT 文件是否存在及 pending_file 对账，按 §7.2 继续；备份必需 | 不删除未知临时文件，不无条件重放 rename |
| ROLLBACK_PENDING/DEGRADED + RESTORED，cleanup-ready=false | 先确认源为原件、DVT sysctl 不存在、相关来源仍符合恢复权限；继续未完成的全局队列/运行值/服务恢复，备份仍保留 | 不把 RESTORED 当作全局已恢复或直接清理 |
| 任意其他非法组合/未知格式 | 返回冲突或恢复失败，保留现场 | 不自动修改阶段来使其“合法” |

合法前向组合精确限定为：顶层 PREPARED 仅配扩展 PREPARED；APPLYING 配 PREPARED/TRANSFER_PENDING/TRANSFERRED；APPLIED 或 VERIFIED 只配 TRANSFERRED。错误 handler 可将这些阶段记为 DEGRADED，但仍须按原子文件事实对账。正常开始 rollback 时在同一次 durable_commit 中把顶层与扩展推进到 ROLLBACK_PENDING/RESTORE_PENDING，禁止产生一半更新的组合。

修改 `rollback_already_restored` 的判据：存在扩展时，必须额外确认源文件为 original（非 transferred）、元数据符合、无待处理临时文件、无新增竞争定义，再检查已有运行/队列/受管路径条件；只有这些成立才能转 RESTORED 并进入清理。`provider_sysctl_transfer.required=false` 不能被当成没有外部恢复责任。

恢复接续进入快捷路径时，若原接管阶段已为 RESTORE_PENDING/RESTORED，即使文件和运行值已恢复，仍须成功完成 daemon-reload 与 journald 重启后才能清理状态；服务失败保留恢复材料。尚未写入的 PREPARED 分支不因此新增服务副作用。PREPARED 原基线不匹配时只诊断并拒绝，不能落入写回原快照的全量恢复。

清理固定白名单新增 `external-sysctl.original`，不允许任意文件通配。未知内容出现则保留。P8 删除 state 之后若空目录删除失败，状态读取必须报告残留目录，禁止覆盖新装；下一次同版本 rollback 只允许清理 root 所有、无链接且确为空的固定状态目录，不扫描/删除其他目录。非空或无法确认归属继续人工处理。此清理无内核、服务或外部文件写入。

### 7.4 评审修复补充：重配置恢复与旧恢复入口

2026-12-06 用户批准修复 CR-01—CR-04，保留 schema 4。对非 null 接管扩展，重配置恢复必须在恢复 DVT sysctl 文件前、加载恢复参数前分别核验外部来源及维护权；外部源仍须是 TRANSFERRED 字节，不能把操作者后来恢复原件的行为追认为重配置的一部分。当前 DVT 文件只接受已登记的旧备份摘要，或从已登记 target_network 和当前固定 profile 准确重建的候选字节，覆盖候选发布后尚未更新状态的中断窗口。

两份重配置备份及其目录须在发布持久 RECONFIGURING 之前完成同步；恢复 DVT 文件须同步候选、原子替换后同步文件与父目录，之后才允许提交恢复后的 VERIFIED 并清理备份。begin 提交返回失败时，非 null 扩展保留状态和备份，不凭返回码推断状态未发布；事务是否已经发布由当前状态与恢复材料对账。未提交时的 VERIFIED 可以核验后重试，已登记事务使用 recover，未知或损坏结果保留并停止。无接管分支维持既有语义。

最终重配置提交若已发布 VERIFIED 并移除 `.reconfigure`，但同步返回失败，不能据此推断仍可恢复旧事务。非 null 接管下的自动恢复或显式 recover 允许对该状态进行幂等完成确认：严格校验当前状态、登记网络意图、外部来源、受管文件和运行配置，再同步受管文件及其父目录、状态文件及状态目录；不重新 apply、不改写状态、不删除备份或失败证据。任一核验或同步失败仍拒绝并保留原件。成功只报告当前 VERIFIED 提交已确认持久化，不报告已恢复旧配置；其他状态及无接管分支保持原有 recover 契约。

恢复旧 state 的 rename 若已发布与旧 VERIFIED 备份完全相同的状态，但随后目录同步失败，同样保留该状态和备份并返回失败，不再把没有 `.reconfigure` 的旧状态改为 DEGRADED。后续沿用上述严格核验和同步确认；rename 前失败仍保留原重配置事务及原有失败分派。

源文件的包归属、diversion、alternatives 准入不只在首次接管检查；verify、重复 apply 和仍需系统恢复的守卫均重新检查。初始静态责任确认不豁免后来可观察的维护权变化。cleanup-ready 与 SWAP_RETAINED 的纯清理分派不重新接管、不覆盖外部文件。

旧空状态 recover 即使显式设置 ALLOW_EMPTY_STATE_RECOVERY=1，发现固定 external-sysctl.original（包括符号链接）也必须拒绝，不移动权威状态目录、不报告 UNMANAGED。不得用旧恢复开关解除新接管责任。新增回归需覆盖上述拒绝及真正旧空状态正例；最终制品须取得非 null 接管下重配置中断、来源竞争写前拒绝、解除测试故障后 recover、rollback 与重启证据。

## 8. 状态与版本兼容矩阵

| 场景 | 契约 |
|---|---|
| 0.3.1 及旧固定版本继续管理自己的 schema 4 | 不改资产、不改文件格式；原 verify/rollback/迁移证据保持其版本边界 |
| V 遇到其他版本 schema 4 | 只读识别；UPDATE_PREFLIGHT 按明确来源白名单允许旧格式缺少扩展字段；不原地加字段，不由 V 执行旧状态 rollback |
| V 遇到 schema 3 | UPDATE_PREFLIGHT 只读识别限定为 `0.1.0-rc.1`—`rc.11`；未知或与 schema 不匹配的版本拒绝。普通写入仍拒绝，不能据此取得迁移许可 |
| V 新装，无外部接管 | 写 schema 4，新增字段为 null；既有字段语义不变 |
| V 新装，旧 sysctl.conf 窄例外 | 写 schema 4，保留原 provider_sysctl_transfer 契约，external_sysctl_takeover=null |
| V 新装，新外部接管 | 写 schema 4，provider_sysctl_transfer 为 NOT_REQUIRED，新对象为 format_version=1 |
| V 同版本状态 | 扩展字段必须存在；verify/status/rollback/reconfigure 按阶段严格校验；带宽重配保留接管原件、摘要、授权记录，不删除或重建扩展 |
| 固定旧工具遇到 V | 普通写/恢复按版本拒绝；老只读显示可能可用，不代表理解扩展。不能删除扩展或修改 script_version 使旧工具继续 |
| 未知顶层 schema、未知扩展 format_version、同版本缺字段/非法组合 | 返回冲突/验证失败；原件和状态保留，不猜测升级或修复 |
| 未来版本以 V 为迁移来源 | 暂不承诺；须理解扩展和新备份，并保留 V 固定恢复入口，不能仅因仍是 schema 4 就直接接受 |

### 8.1 迁移目标集成的确定责任

保留现有迁移 action 和已支持来源的产品能力；具体 V 发布号与新增来源决策可稍后确定，但实现责任不可延期为“发布时再想”：

1. V 的只读目标预检按来源 script_version 分派旧格式校验，不能套用 V 的“扩展字段必需”规则拒绝合法旧状态，也不能因此跳过原有版本/profile/恢复材料校验。
2. 固定旧来源脚本退出并完成原有重启门禁后，目标 V 创建新的 schema 4 状态、扩展字段 null。既有 checkpoint 不复制、转换或继承新接管确认；既有旧原值/网络/swap/代理意图继续按原契约保存。
3. 来源恢复可能重新带回的 sysctl.conf 窄例外按既有合同处理。任何必须新接管的外部文件，均须在来源回滚前通过当前来源状态和其恢复材料进行只读检查并阻断该迁移路径；如果无法推断退出后的配置，明确返回证据不足，不能先退出再要求临时编辑。
4. 当前迁移器的精确来源/目标白名单及固定脚本版本仍必须更新到批准的 V；保留 schema 4 不是省略这一步的理由。新增 V 为未来来源的能力本轮不实现。
5. 对当前支持的各来源跑原有只读 update、来源恢复、目标状态生成、目标失败回滚和两次重启门禁；增加 V 扩展字段 null 的断言。含新接管对象的 V 状态不得混入旧恢复包或绕过备份白名单。

这组责任是 D1 的兼容成本：版本分派、扩展校验和恢复文件登记仍不可省，但无需为了本功能将无接管状态及所有 schema 消费者升级为 5。未完成上述验证不能发布为保持既有升级能力的替代版本。当前真实 0.3.1 主机无需为了这项新装功能升级、退出或重新接管。

## 9. 错误、输出与安全约束

沿用 profile 退出码：2 输入错误，3 平台/工具/能力不支持，4 冲突或事务写入失败，5 verify 失败，6 rollback 不完整。INT/TERM 保留 130/143。apply 的后续错误仍返回原动作非零码，并单独报告补偿结果；不新增“自动修复成功”零退出语义。

新增原因标签用于诊断，不替代退出码：`TAKEOVER_CONFIRMATION_REQUIRED`、`TAKEOVER_SOURCE_UNSUPPORTED`、`TAKEOVER_MULTIPLE_OWNERS`、`TAKEOVER_SYNTAX_UNSUPPORTED`、`TAKEOVER_PLAN_CHANGED`、`TAKEOVER_BACKUP_INVALID`、`TAKEOVER_SOURCE_CHANGED`、`TAKEOVER_RECOVERY_REQUIRED`。每条输出包括动作、阶段、具体路径/键及下一步类别；不输出整份未知配置或进程命令行。

verify 必须检查：备份内容完整且权限合格；源文件等于接管后预期字节和元数据；已转移键不再在源文件活动；新扫描没有竞争定义；DVT 目标与运行值及既有服务条件通过。源文件哪怕只追加无关注释，也按“外部编辑”失败并报告，首批不做语义合并。其他文件的无关编辑不应只因全局库存摘要变化导致 verify 失败，重新检查相关键和加载关系即可。

status 增加来源、接管阶段、备份路径、计划摘要和上次失败标签，区分“记录为 TRANSFERRED”与“本次 verify 已核验”；代理未安装时沿用原提示，不能把接管成功解释为代理业务成功。

root 为既有执行主体，不新增登录、RBAC、API key、外部传输或遥测。用户可控路径和 JSON 只能作为数据，不 source、不 eval；配置/备份可能包含无关敏感注释，备份 0600、状态目录 0700，普通日志仅打印白名单键和必要元数据。备份或状态无法安全读取时停止。防护目标是误操作和非预期竞争，不声称防御已控制 root 的攻击者。

## 10. 验证矩阵与进入实现条件

### 10.1 责任与证据要求

本节规定未来验证，**本轮未执行这些测试**。由后续实现责任人落实，评审者逐项核对原始结果。复用 [静态入口](../tests/static-check.sh)、[事务测试](../tests/test_profile_transactions.py)、[恢复测试](../tests/test_profile_recovery.py)、[迁移测试](../tests/test_stable_migration.py)、[菜单测试](../tests/test_interactive_menu.py)及[平台生命周期](../.github/workflows/platform-lifecycle.yml)。新增用例进入相应入口，不建立独立通用框架。

| ID | 场景 | 必须观察到的判据 |
|---|---|---|
| T01 | 用户样本七项赋值及完整英文注释 | 只处理三行；panic、三项 IPv6 和全部注释字节不变；swappiness 展示 15→20 |
| T02 | 无选择/无确认、取消、EOF、直接 profile | 不写系统配置或受管状态；明确区分普通冲突与已选但待确认计划；退出语义符合 §3 |
| T03 | 符号/硬链接、非 root、组写、ACL/xattr、非允许属性位、超限、CRLF；普通 extents 文件 | 前者在修改前拒绝；仅 e 或无属性位可通过；读取/属性工具失败不被当作不存在 |
| T04 | 重复键、多文件、slash/minus/glob、同名遮蔽、/lib 别名、sysctl.conf 兼容别名 | 不漏相关冲突；不把合法同一物理来源计两次；被遮蔽项不因接管重新显露 |
| T05 | 软件包归属/diversion、生成者确认缺失、其他受管键混入、非法 swappiness | 拒绝；保留原件；合法子集和混合非受管配置能按边界处理 |
| T06 | 预检后原件、权限、相关定义/加载关系、运行值、带宽/目标、boot ID 变化；其他文件无关注释变化 | 相关变化使原摘要失效；旧确认不产生写入；无关时间/其他文件注释不破坏摘要 |
| T07 | 交互与非交互输入、继承环境、非法 action 组合 | 不发生隐藏接管；菜单一次确认绑定计划；update/migrate/reconfigure 不继承授权 |
| T08 | A4—A8 / P1—P5 每个持久写点前后失败、INT/TERM/SIGKILL，含部分临时文件 | 与旧/新字节对账一致；完整登记文件可接续，未知/部分临时文件保留并明确停止；无覆盖原备份、空有效状态或重复注释 |
| T09 | 原件/备份/状态损坏；源未变而其他文件新增受管键定义/遮蔽变化 | 第一个服务/qdisc/文件/内核副作用前拒绝；不覆盖第三方内容、不猜测恢复；保留证据 |
| T10 | 完整生命周期；受管运行原值与持久值不同；panic/IPv6 运行值与文件不同 | 即时恢复原 17 项、重启按原持久配置分别验收；新分支不调用全局加载，非受管运行值在 rollback 前后不被程序改动 |
| T11 | 原件恢复前/后、DVT 文件删除前/后及 RESTORED 后中断；模拟原件 rename 失败 | 恢复失败时 DVT 配置仍在；成功恢复原件后才移除；临时共存不由程序重载；重入按 §7.3 继续 |
| T12 | 并发/重复调用、SWAP_RETAINED；备份删除后 state 删除前中断；A6 后 A7 前中断 | 一次备份；正常同意图幂等；源仍为 transferred 时不得提前清理；cleanup-ready 可在备份已删时仅接续清理；保留 swap 不重新恢复外部配置 |
| T13 | 旧 schema 4、V schema 4+null/对象/缺字段、未知格式、双对象冲突；固定旧工具遇 V | 旧只读兼容与写拒绝准确；V 缺字段拒绝；旧状态字节不变；实际旧资产的错误版本恢复无副作用 |
| T14 | 目标 V 的原有迁移来源回归、目标失败恢复、恢复目录白名单 | 固定旧来源负责旧恢复；目标 schema 4 扩展字段为 null；预先阻断需新接管的迁移；无授权穿透或删除未知恢复材料 |
| T15 | 其他工具写回、源仅改注释、备份权限变更、reconfigure | verify 报告真实变化且不自修复；带宽重配保持原接管/备份记录 |
| T16 | 无接管及旧 sysctl.conf 窄例外、全部生成 profile/安装器/菜单/发布清单 | 原既有功能及恢复保证保持；新版本完整资产一致，旧公开制品不变 |
| T17 | P1—P8 同步调用顺序/失败及支持的本地文件系统突然重启 | 恢复材料先于原件修改持久化；文件/目录同步缺一不可；失败不推进；cleanup-ready 先于证据删除；不支持的存储拒绝新接管 |

首个新增完整场景采用 Debian 13、debian13-1c1g、500 Mbps 和本次真实内容，不运行公网测速。共享模板/状态/恢复修改须跑现有相关全矩阵；新增复杂冲突与故障组合主要在局部 fixture 中覆盖，不扩成所有排列的真实主机矩阵。每个拟开放平台至少验证其实际加载规则和一个新接管生命周期；平台证据不齐时不能对外承诺该平台的新能力。真实 VPS、重启与业务试点分别需要用户授权。

### 10.2 待决与门禁

| ID | 事项与状态 | 责任/核验动作 | 影响阶段 |
|---|---|---|---|
| Q1 | 原始样本文本及 DMIT 来源回执已取得；文件属性、内核、加载配置及是否持续生成未实测 | 后续实现责任人取得脱敏基线或构造隔离镜像；用户提供的生产环境信息按单独授权读取 | 不阻塞文档；不把样本称为已通过准入；真实试点前必需 |
| Q2 | D1 已选 schema 4 + V 限定扩展；六项整改复审见 §12，用户已批准本地实现 | 实现遵循本次明确授权；发布和生产采用仍须另行决定 | 实现授权已满足；不扩展到发布/生产 |
| Q3 | P1—P8 顺序已确定；本地 Linux 原生核心原语及最终候选分层证据见[验证记录](validation.md#external-sysctl-032-local) | 运行结果以对应冻结字节和日志为准；不把成功路径或局部注入扩大为全部写点断电证明，不自动安装 VPS 依赖 | 首次接管写入及后续恢复验证；不能重定设计顺序 |
| Q4 | 用户已确认本地候选 `0.3.2-rc.1`；迁移集成责任由 §8.1 固定 | 实现责任人保留已支持来源边，验证实际固定旧资产拒绝 V；不创建 tag 或发布 | 版本/清单冻结及发布前 |
| Q5 | 新能力仅对 Debian 13 开放本地候选验证，进度与范围见[验证记录](validation.md#external-sysctl-032-local)；其他平台不开放新接管 | 按 §10.1 核对实际日志；本地代表客体不替代全平台发布矩阵或真实 VPS 验收 | 平台开放及发布前 |

未决定开发日程，不编造工期。需求范围与修订范围已批准；后续实现及验证状态以链接记录为准，本文不声明发布或生产采用完成。设计规定的进入实现最低条件是针对性复审无未解决 Critical、用户明确授权编码，并先落实 Q3 的隔离验证安排。已取得的真实样本用于 T01，不要求用户为文档再次执行主机修改。

## 11. 交付与后续变更清单

修订 2 的设计阶段只修订本文并更新[项目阶段备忘](project-memo.md)，当时不更新表示当前功能的 README/usage，不改 AGENTS、源码、生成 profile、测试、版本、schema 实现或发布清单。状态机与时序采用表格表达，无额外图示、数据库、Web API 或独立制品需求。

实施阶段预期触及：总控参数/确认/清洁传参；模板的有限发现、计划、V 扩展校验、初始事务、持久化原语、接管、verify、rollback、清理；生成器产物；迁移目标集成；既有测试入口与对应文档/新版本资产清单。原子替换及校验原语只服务当前两类单文件恢复，不建通用事务框架。逐项由批准的实现范围决定，不能从本清单推导生产或发布授权。

设计阶段验证：已对照源码检查旧迁移、状态校验、初始事务、apply/rollback、锁及清理入口；核对官方加载和 swappiness 语义；完成需求—接口—状态—失败—测试追踪及文档链接/差异检查。该设计阶段没有运行候选、故障注入、真实启动或业务证据；后续实施结果按 §10 独立记录，不能由设计完整性替代。

## 12. RV-01—RV-06 修订与针对性复审

2026-12-05，按 `rd-review` 设计模式进行本轮针对性复审；评审对象为本文件修订 2，基线为 §1.1 的同一源码 HEAD。由本轮代理完成设计层走查，**不是另一个独立评审者或多代理交叉验证**。不重新扩大到全仓或生产安全审计。

| 问题 | 修订位置与实质变化 | 反例走查及结论 | 实现验证责任 |
|---|---|---|---|
| RV-01 / Critical | §7.1、§7.2：恢复副作用前扫描 17 键来源，排除新增竞争；不能以曾接管为写回授权 | 源未变、管理员另加 swappiness=60：在停服务、改 qdisc、改文件/运行值之前拒绝；设计问题已关闭 | T09；后续实现责任人，执行日期待定 |
| RV-02 / Major | §7.2：扩展恢复分支禁用全局/整源文件加载，只恢复受管 17 键 | panic/IPv6 文件值与运行值不同：不由本分支重新加载；文件字节保留和运行值副作用边界已分开，已关闭 | T10；后续实现责任人 |
| RV-03 / Major | §5.1、§8：比较三候选及读写消费者，选 schema 4 + V 扩展；明确未知/缺字段拒绝和迁移责任 | 无接管 V 状态无需顶层升级；旧读写分离；同 schema 不能越过版本门禁。决策论证缺口已关闭，旧资产拒绝仍须实测 | T13/T14/T16；实现与发布评审责任人 |
| RV-04 / Critical | §5.4 P6/P7、§7.2：先恢复原件确认，再删除 DVT 文件；中间不全局重载 | 原件 rename 失败时 DVT sysctl 仍在；恢复成功而删除失败时保留两份已知配置及恢复状态，不能报完成。已关闭 | T11；后续实现责任人 |
| RV-05 / Major | §7.3：组合状态、已恢复判据、保留 swap 与 cleanup-ready 分派 | A6 后 A7 前中断不能因无 DVT 文件清证据；备份合法删除后只清理；保留 swap 不重新覆盖外部文件。已关闭 | T12；后续实现责任人 |
| RV-06 / Major | §5.2—§5.4：pending_file 精确记录、P1—P8 同步顺序、明确支持/停止边界 | 登记后未创建、替换后未记完成、部分临时文件、清理中断分别有对账/保全路径；不再将持久化顺序留给实现者。已关闭 | T08/T17；后续实现责任人 |

复审中修正了两处局部接续歧义：pending_file 已登记但尚未创建时允许按源旧/新内容对账；PREPARED 无副作用退出仍经过合法 RESTORE_PENDING 转换。没有为通过检查弱化原件、竞争来源或恢复完成判据。

**针对性复审结论：通过（限设计层与本轮六项问题）。** 未发现尚未解决的 Blocker/Critical/Major；六项均有明确契约和验证映射。此结论不表示 T01—T17 已运行，也不批准实现、生产或发布。Q1、Q3—Q5 是明确分配的现场/实现/发布验证，不再包含未决定的恢复顺序或 schema 策略；若验证反驳存储/旧消费者假设，停止相应阶段并重新评审，不静默降级保证。

## 附录 A：用户提供的原始文本样本

以下仅保存 2026-12-05 用户粘贴的内容，供 T01 构造真实内容 fixture；不是推荐配置，注释中的观点未经本设计背书。聊天文本不能证明磁盘编码、末尾换行、权限或原始文件摘要；这些由现场基线或隔离 fixture 明确记录。用户说明的来源为 DMIT 安装 Debian 13 默认生成。

```text
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
# vm.swappiness=15 — light swap pressure (15 = mildly prefer keeping
# pages in RAM but allow occasional swap to free memory under
# pressure). 0 = "never swap until OOM" is fine on host-class
# hardware but causes thrashing on smaller cloud VMs that hit the
# memory limit unexpectedly. 15 is a widely-recommended balance for
# database / mixed workloads.
vm.swappiness = 15
# kernel.panic=-1 — on a panic, reboot IMMEDIATELY (no wait). A PVE
# template has no live operator to read the panic message anyway; the
# faster the VM recovers, the lower the customer's downtime. Positive
# values delay N seconds; 0 = halt forever; -1 = no delay.
kernel.panic = -1
# IPv6 Router Advertisements: accept and add default route on all
# interfaces (=2 keeps RA processing even when forwarding is on,
# which is the right default for cloud VMs that may NAT containers).
net.ipv6.conf.all.accept_ra = 2
net.ipv6.conf.default.accept_ra = 2
net.ipv6.conf.all.autoconf = 1
```
