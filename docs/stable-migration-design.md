# 正式版迁移实施契约

2026-12-01。用户已批准以公开0.3.0-rc.2为基线准备首次正式目标 `0.3.0`，本页规定[修订方案](stable-release-plan.md)的迁移兼容与恢复合同。准确候选及验证状态见[0.3.0说明](releases/v0.3.0.md)和[验证记录](validation.md#stable-030-candidate)。旧冻结0.2.0的制品/state与已有checkpoint保留各自效力。用户在2026-12-01当前会话追加批准一项限定冻结0.2.0安全退出后新装合同及一组隔离验证，开发分支可提交推送；生产写入和重启仍待具体维护方案确认，公开发布另行授权。

## 输入与兼容

- 保留 migrate prepare/rollback/continue/status/cancel。目标必须与当前迁移器版本相同；当前为 `0.3.0`。公开来源为 `0.2.0-rc.4`、`0.2.0-rc.5`、`0.3.0-rc.2`；未公开rc.6仅保留代码兼容，不作真实来源验收承诺。历史迁移边不授予旧工具执行新目标的能力；不接受旧冻结0.2.0或未公开0.3.0-rc.1的受管状态直迁。限定冻结0.2.0的独立手工退出后新装见下节，不新增生产白名单或转换原state。
- checkpoint只接受Debian12/13既有profile，端口1–10000 Mbps；源/目标同OS、架构与profile，实际资源由固定profile核验。保留ARM64代码路径，不宣称额外实机验收。Ubuntu rc.2使用下节“安全退出后新装”合同，Ubuntu自动checkpoint、跨OS/profile及原地OS升级均不在范围。
- checkpoint schema 2，与既有 schema 1 分离。旧 checkpoint 使用自己的固定工具，禁止新版原地转换。managed state schema 4 不变。
- prepare 从来源完整 VERIFIED 状态冻结 port、RTT、auto/explicit buffer。已有项目 swap 自动保留其大小意图；未创建项目 swap 时要求显式 `--swap-policy disabled` 或 `--swap-policy create --swap-mib N`，不从 false 推断用户意图。对已有项目 swap 不允许借迁移更改大小/启用策略。
- 可显式指定一个 `--proxy-unit UNIT`；未指定时，在准备时发现已加载 x-ui.service 则绑定它。配置阶段不启用严格运行时代理验证，第二次重启后按绑定 unit 严格验证。

## 持久材料与互斥

checkpoint 位于受管目录外，包含原始 state、队列/厂商恢复文件、固定来源/目标脚本及迁移器。恢复目录清单摘要写入 checkpoint，每次继续都核验；未知源目录内容先拒绝，不代为搬移账本。

单次写操作持有独立 migration flock，与 profile 的 fd 9 锁分离。root-only 的迁移登记目录保存唯一 active checkpoint，跨重启约束未完成任务；只有 COMPLETE 或未执行系统写入的 cancel 释放登记，历史证据不删除。半成品 prepare 保留并停止，不伪造 PREPARED。锁不承诺阻止其他 root/旧工具，维护窗口仍须串行。

所有阶段 JSON 更新先写临时文件，校验后原子替换。每个 boot gate 绑定实际 boot ID；重复 continue 不跳过重启。COMPLETE 重复读取/核验不再次 apply；cancel 只接受 PREPARED 且来源 state 未变。

## 阶段及恢复

PREPARED → ROLLBACK_RUNNING → ROLLED_BACK_REBOOT_REQUIRED → APPLY_RUNNING → TARGET_APPLIED_REBOOT_REQUIRED → VERIFY_RUNNING → COMPLETE。

来源固定脚本 rollback/purge；失败停留并保全。第一次重启后读取并记录来源受管键的实际基线，核对来源原值，不符合则停止；重试 apply 前核验基线未变。目标 apply 成功须 VERIFIED，APPLIED 残留不推进。第二次重启后确认目标、参数、恢复基线、配置与绑定服务，才 COMPLETE。

目标调用使用清洁环境和已冻结选项，来源恢复也隔离继承环境。不可把旧 state 拷回作为回退；目标失败用目标恢复路径，回到来源需单独确认并用固定来源资产重新应用。

## Ubuntu rc.2 安全退出后新装

这是一项显式重建配置的维护流程，不转换旧state或checkpoint。仅适用于同一Ubuntu24.04/26.04、同架构/profile的公开0.3.0-rc.2；其他来源须另行决定。沿用原OS、业务配置与网络意图，不重装系统。

1. **准备与归属。** 在写入前保全旧版完整固定bundle、校验摘要、完整state/原始队列和厂商配置恢复材料、业务备份、boot ID及port/RTT/auto或explicit buffer/swap策略/服务unit；资料保存在受管树外root-only目录。未知资料和预算ledger核验后迁出，不能通过删除绕过清理门禁。来源须VERIFIED、无活动重配置/HTB/迁移，并由固定旧profile通过verify；确认控制台、SSH及适用swapoff内存余量。
2. **退出守卫。** 只调用旧版固定profile执行rollback；原项目swap需要完全退出时显式 `PURGE_CREATED_SWAP=1`，外部swap不归项目删除。退出后立即逐项核对17项sysctl与归档原值完全一致，核对来源原qdisc拓扑/选项、受管文件清理及厂商文件恢复；有项目swap时确认活动项、原路径和fstab项已消失，state已由工具正常清理。失败停止并保全现场，不删state、不猜原值、不用目标工具卸载来源。
3. **第一次重启与新基线。** 人工重启并确认boot ID变化、管理可达、旧受管状态/文件无残留、队列和厂商配置恢复。读取本次启动17项基线并归档。Ubuntu26.04的tcp_rmem可能随内核启动时可用页数变化；只有来源即时回滚已经17项精确恢复且本次启动值有可核验依据时，才将本次实际值作为全新安装基线。隔离测试用systemd-sysctl前只读探针精确核对；其他16项、队列和文件仍按完整断言核对。任何不能解释的差异停止，不把任意差异当正常默认值，不放宽Debian checkpoint的跨启动门禁。
4. **应用与验证。** 使用准确0.3.0本地bundle先preflight，再按已保存意图显式传入port、RTT、auto/explicit buffer、swap启用与大小后apply。auto仍为auto，不能把旧auto-clamped字节固化成explicit；新计算值变化须由资源/内核解释。目标state的17项原值必须等于本次启动基线，目标须VERIFIED。第二次人工重启后用固定目标严格verify并核对意图、状态、实际队列与服务；随后切换经验证的入口并做管理/客户端业务验收。新装成功不叫旧state迁移COMPLETE。
5. **失败与回退。** 来源退出失败时保持来源材料和状态；目标已写入后失败使用目标自己的恢复路径，先确认目标基线恢复再考虑继续。返回rc.2须在目标可靠退出后另行确认，以固定rc.2资产重应用已保存配置并验证，不能拷回旧state。两版bundle及树外归档保留至维护验收完成。

<a id="frozen-020-exit-fresh"></a>

## 限定冻结0.2.0安全退出后新装

**批准输入与效力。** 用户于2026-12-01当前会话选择使用已有代表主机，并批准本合同及一组隔离验证。只读资格盘点已完成；用户随后确认恢复点、控制台和业务备份均已具备、客户端当前正常，这些条件尚未由代理独立验证。维护前仍须核对材料、当前业务和管理通道，不能将用户确认记成实际恢复演练。新增限定VM已完成并通过，准确测试修订、原始归档及前期失败记录由[新增验证记录](validation.md#frozen-020-exit-fresh-validation)维护；该结果不替代当前测试修订的主CI或实机验收。实际rollback、apply、两次重启和业务观察仍待具体维护方案确认。本路径使用原封不动的0.2.0来源与已冻结0.3.0目标，27项目标运行资产不变；生产迁移白名单继续拒绝0.2.0，不新增checkpoint或自动接续能力。

### 固定来源和限定前提

| 项目 | 必须满足的合同 |
|---|---|
| 来源身份 | 未公开冻结0.2.0，固定提交 `8ac7ed2d317a4c3ddf303df76d06e878ca397841`；24项清单运行文件与完整bundle一致，不构造Release下载URL |
| 来源清单SHA-256 | `803b371b754757e054faeadfb08fa3d03036e927a89c3cc2c108fed40c7fcc0b` |
| 来源安装器SHA-256 | `b062c3031046d9d0c989e8efcc4b436872b00e5d94f966a9210e64b39d21ab78` |
| OS/资源/profile | Debian13/amd64、2个逻辑CPU、约1GiB RAM、`debian13-adaptive`；不改变OS、架构或profile |
| swap | 来源及实际系统均无swap，state created=false/size=0/active=false，无项目路径或fstab项；目标显式保持 `ENABLE_SWAP=0` |
| 网络意图 | 保留1000Mbps、RTT200ms、auto buffer意图；auto-clamped仍作为auto，目标资源感知结果须有解释，不改成explicit值 |
| 完整恢复证据 | 来源VERIFIED、17项原值完整（两项TCP三元组完整）；保存的原qdisc摘要可验证、默认接口集合一致，仅一个常规默认出口接口；原拓扑mq根句柄0及两条fq_codel叶，当前为同根/两条fq叶 |
| 所有权与服务 | 5项受管文件摘要及适用厂商文件恢复材料完整，无未知外部写入、重配置/HTB/迁移；实际x-ui/Xray服务与NOFILE可核验 |

这些限定来自当前只读盘点，不自动推广到其他0.2.0主机、swap、多出口接口、其他资源/profile或历史版本。维护开始前必须重新核验来源版本、摘要、状态、17项运行值、boot ID和队列未漂移；本轮只读盘点前后state、boot、sysctl和qdisc均未改变，不据此推断未来维护窗口仍然满足。

旧0.2.0存在已确认的swap所有权/查询、多接口快照及安装目录竞争缺陷，当前合同没有修复旧版。无swap、单默认接口、已保存完整原值/队列与复用既有已核验来源资产，分别限制这些失败路径的暴露；这不是旧版安全保证。任一限定失效或资料归属不明时停止，不能借新目标修复推断旧来源恢复也已修复。

### 顺序、守卫与失败责任

1. **固定来源verify。** 仅使用匹配上述冻结身份的原profile核验当前状态；不重新运行旧安装器切换入口，也不用0.3.0工具卸载0.2.0。verify、资产/受管文件摘要、17项原值、默认接口集合或qdisc恢复摘要任一不符即停止。
2. **树外备份与控制台恢复点。** 在rollback前保存root-only的完整来源bundle、state、原qdisc/厂商配置恢复实体和摘要、受管文件清单、17项当前/原值、boot ID及业务/网络意图；归档位于受管清理树外，核对副本。用户已确认系统恢复点、控制台和业务备份具备，客户端正常；代理尚未独立验证。维护开始前核对恢复资料与管理连接可用性，并记录用户确认及适用证据，不预记实际恢复成功。不存在活动事务、未知资料或外部写入；备份留存不授权回灌state。
3. **旧版rollback与即时恢复。** 调用固定旧profile的普通rollback，保持无swap，不设置PURGE来触发未使用的swap退出分支。只有命令成功、工具正常清理state、5项受管文件及适用厂商转移恢复后，才核对17项实际值与来源原值按空白规范化逐项精确一致；mq根、两条叶的集合/parent、fq_codel类型及完整选项须恢复到归档原值，限定句柄规范化沿用现有mq恢复合同。无swap、无项目路径/fstab项及原默认接口集合仍成立。任一失败保全现场，停止在退出阶段，不重启掩盖未完成恢复。
4. **第一次重启与干净基线。** 人工重启后确认boot ID变化、控制台/SSH可达、原受管状态和文件无残留、无swap；再次精确核对17项原值、完整mq根/两叶和适用厂商配置，默认接口集合不变。此Debian限定路径没有Ubuntu26.04的tcp_rmem例外；任一变化须诊断，不猜默认值、不写sysctl迎合比较。核验后的完整17项成为新安装基线并单独归档。
5. **冻结目标fresh apply。** 校验完整0.3.0 bundle，安装独立入口，不提前覆盖来源唯一恢复入口；以显式清洁输入执行目标preflight/apply，保持1000Mbps、RTT200ms、`BUF_MAX=auto`、`ENABLE_SWAP=0`和实际服务意图。目标state须0.3.0/schema4/VERIFIED、同profile且17项原值等于步骤4基线；网络意图、无swap、受管文件和mq/fq集合符合目标合同。没有checkpoint，不记为迁移COMPLETE。
6. **第二次重启与验收。** 人工重启、确认boot ID变化后，用固定目标严格verify，核对实际x-ui/Xray进程及NOFILE、fq启动服务、网络意图、状态和管理可达性。完成新旧固定资产与新入口核对后，再做固定本机节点的客户端连接/传输/重连及G5至少30分钟正常使用，分别记录技术与业务结果。

任一阶段中断后，先核对实际版本/state/boot、队列、文件归属与已完成记录，不能因命令未返回就重试apply或直接进入下一步。来源退出失败先处置来源恢复，不借复制旧state宣告恢复。目标已写入后失败由固定目标rollback恢复步骤4的新安装基线，核验配置、队列、文件和状态后再决定后续；恢复失败保留现场并使用已确认控制台恢复点。重新部署0.2.0是目标可靠退出后的独立决定，须使用固定来源重新应用配置并验证，不是把备份文件/state复制回去，也不属于自动降级。

## 验证责任与完成边界

本地实际函数测试覆盖来源/目标白名单、参数冻结、环境、快照校验与状态接续；Linux root测试覆盖登记/并发和完整事务。既有四组rc.4/rc.5隔离迁移保留，新增Debian13 amd64 rc.2 legacy迁移；Ubuntu安全退出后新装分别覆盖24.04 amd64和26.04 ARM64，验证即时17项恢复、原队列/文件、真实重启、新基线及意图保留。九组新装保持，不扩全排列；在原16组准确候选隔离证据之外，仅新增上述Debian13/amd64/adaptive、2CPU/约1GiB、无swap的冻结0.2.0退出后新装一组，验证源固定资产、原生veth双tx队列上显式mq `100:` 根及两条fq_codel叶的完整恢复、17项即时/跨重启恢复、应用重启及目标恢复；准确测试修订的新增VM已通过，完整证据及失败记录见[独立验证记录](validation.md#frozen-020-exit-fresh-validation)。veth不能自然复现目标主机mq `0:`，该组不作为云NIC或mq `0:` 原生覆盖证据；mq `0:` 继续由既有fixture和待执行的限定实机验收分别支撑，不把显式根结果替代它们。只在可丢弃客体执行。

W0盘点只输出非敏感状态摘要，不输出地址、完整代理配置或凭据。本机Windows不具备可用WSL/Docker/QEMU，准确0.3.0的本地与Linux/隔离结果分别由[验证记录](validation.md#stable-030-candidate)记录，缺失结果保持待验证。rc.2以及旧0.2.0的成功记录只证明各自准确字节，不代替本候选运行；实机技术证据也不代替业务和至少30分钟正常使用观察。
