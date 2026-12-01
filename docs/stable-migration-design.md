# 正式版迁移实施契约

2026-12-01。用户已批准以公开0.3.0-rc.2为基线准备首次正式目标 `0.3.0`，本页规定[修订方案](stable-release-plan.md)的迁移兼容与恢复合同。准确候选及验证状态见[0.3.0说明](releases/v0.3.0.md)和[验证记录](validation.md#stable-030-candidate)。旧冻结0.2.0的制品/state与已有checkpoint保留各自效力；生产维护、重启和公开发布另行授权。

## 输入与兼容

- 保留 migrate prepare/rollback/continue/status/cancel。目标必须与当前迁移器版本相同；当前为 `0.3.0`。公开来源为 `0.2.0-rc.4`、`0.2.0-rc.5`、`0.3.0-rc.2`；未公开rc.6仅保留代码兼容，不作真实来源验收承诺。历史迁移边不授予旧工具执行新目标的能力；不接受旧冻结0.2.0或未公开0.3.0-rc.1的受管状态直迁。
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

## 验证责任与完成边界

本地实际函数测试覆盖来源/目标白名单、参数冻结、环境、快照校验与状态接续；Linux root测试覆盖登记/并发和完整事务。既有四组rc.4/rc.5隔离迁移保留，新增Debian13 amd64 rc.2 legacy迁移；Ubuntu安全退出后新装分别覆盖24.04 amd64和26.04 ARM64，验证即时17项恢复、原队列/文件、真实重启、新基线及意图保留。九组新装保持，不扩全排列；只在可丢弃客体执行。

W0盘点只输出非敏感状态摘要，不输出地址、完整代理配置或凭据。本机Windows不具备可用WSL/Docker/QEMU，准确0.3.0的本地与Linux/隔离结果分别由[验证记录](validation.md#stable-030-candidate)记录，缺失结果保持待验证。rc.2以及旧0.2.0的成功记录只证明各自准确字节，不代替本候选运行；实机技术证据也不代替业务和至少30分钟正常使用观察。
