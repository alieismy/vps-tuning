# PR #52 评审闭合记录

日期：2026-12-02（Asia/Singapore）。范围为原 PR 的 15 条行内意见；逐项核对当前实现并以真实函数反例确认，15 条不等于 15 个独立缺陷。文档两项已通过 [PR #54](https://github.com/alieismy/vps-tuning/pull/54) 合并并固定在 `docs-v0.3.0.2`。运行与测试修复进入新的 `v0.3.1-rc.1`，不修改旧发布资产。

## 问题、修复与回归

评论链接均指向原评审；测试调用真实实现，命令替身只用于故障注入和宿主隔离。

| 原评论 | 确认问题及影响 | 最小修复与验证入口 |
|---|---|---|
| [4756682372](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682372) | swap 文件创建失败的补偿可能删除预存 fstab 行 | 单独登记 `fstab_entry_created`；缺失或 false 时保留预存行；`test_profile_recovery.py` 创建失败回归 |
| [4756682386](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682386)、[4756682610](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682610) | 同一缺陷：SWAP_RETAINED 的 purge 查询/swapoff 失败被改写为 DEGRADED，阻断正确接续 | 保持 SWAP_RETAINED、保留 swap/state；同文件查询失败、swapoff 失败及重试回归 |
| [4756682399](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682399)、[4756682420](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682420) | 历史 rc.2 安装链接随默认分支漂移，可能安装不同目标 | migration 和 rc.2 release note 固定到 `v0.3.0-rc.2` 中英文 README；核对标签内容及安装锚点 |
| [4756682427](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682427) | create 冻结意图可被未创建 swap 的目标误判成功 | create 必须实际拥有且大小一致；disabled 必须未创建；`test_stable_migration.py` 冻结意图正反例 |
| [4756682501](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682501) | 外部活动 swap 可使迁移先退出来源、再因目标无法创建 swap 而失败 | prepare 在任何 checkpoint 写入前检查创建方案，排除待 purge 项目 swap 后拒绝外部活动 swap、查询失败和不支持的文件系统；同文件守卫回归 |
| [4756682521](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682521) | checkpoint 可占用 active/active.tmp 等登记路径 | canonical 路径拒绝 active、active.tmp、lock 及其后代；保留普通 registry 子目录；同文件函数与 Linux CLI 回归 |
| [4756682530](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682530) | 归档/metadata 失败前已经发布 active，留下无效活动登记 | checkpoint 完整且验证通过后才原子发布 active；半成品保留而不登记；同文件归档/校验故障回归 |
| [4756682539](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682539)、[4756682562](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682562) | 两个 guest 清理断言可吞掉首个 test 失败，误报清理成功 | 显式传播逐项和管道失败；`test_cleanup_guards.py` 提取实际两个函数，验证残留文件/目录/链接及正常对照 |
| [4756682546](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682546) | 非 UTF-8 默认编码下，迁移测试发现阶段解码失败 | 源码读取显式 UTF-8；默认编码反例及实际测试入口 |
| [4756682573](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682573) | 初始 state 构建中断可留下空/半成品正式目录，阻断后续 apply | 同父目录 staging 完成并验证后无覆盖发布；未知目标保留；`test_profile_recovery.py` SIGKILL、快照失败和目标竞争回归 |
| [4756682593](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682593) | fstab 无末尾换行时追加 swap 会粘连原行 | 补分隔换行，预登记新条目所有权后单次追加，保留原 inode 和并发追加的其他行；同文件末尾换行、追加失败及权限回归 |
| [4756682626](https://github.com/alieismy/vps-tuning/pull/52#discussion_r4756682626) | 多接口 qdisc 计数的首个失败可被后一个成功掩盖 | 每接口管道失败立即返回非零；同文件 tc/awk 首接口失败、后接口成功反例 |

## PR #55 复审补充

运行修复提交后发现的集成失败与边界问题同样保留记录，不以旧反例通过替代新实现复验。

- 非 root Linux 的权限夹具、旧事务夹具缺少新函数、提取守卫缺少 registry 变量：由 `66562e8` 补齐，保留生产权限检查，并增加 Linux root 真实属主/权限回归。
- ShellCheck SC2030/SC2031：临时路径改为单次函数调用的变量绑定，继续保留子 shell 隔离，未屏蔽检查。
- [fstab ACL](https://github.com/alieismy/vps-tuning/pull/55#discussion_r4764902800) 与[并发追加](https://github.com/alieismy/vps-tuning/pull/55#discussion_r4764902831)：新增采用单次追加，保留 inode/ACL 和其他写入；删除自有条目时保留原 ACL/属主/权限。增加并发写入及原生 Linux ACL 回归。
- [purge 所有权读取错误](https://github.com/alieismy/vps-tuning/pull/55#discussion_r4764902808)：在任何 swapoff 前读取一次并验证 fstab 所有权，读/解析错误停止；历史缺失字段可按未拥有处理，错误不能当作 false。
- [保留 staging 的提示](https://github.com/alieismy/vps-tuning/pull/55#discussion_r4764902816)：当前构建留下暂存材料时报告准确路径，失败处理不再声称已清理，原失败退出码保留。

- [备忘迁移范围歧义](https://github.com/alieismy/vps-tuning/pull/55#discussion_r4765432283)：明确旧列表仅描述 `v0.3.0` 正式版，并链接RC新增的Debian/Ubuntu `0.3.0` 来源范围。

原PR #52的15条线程及PR #55的6条复审线程（5条运行/测试意见及1条文档意见）均已闭合。修复已固定在公开预发布 `v0.3.1-rc.1` 的 `7a4e502`，并通过 [PR #55](https://github.com/alieismy/vps-tuning/pull/55) 合并到master `3de1a70`；准确CI、18组生命周期及公开安装/迁移回验均通过，详见 [RC验证状态](releases/v0.3.1-rc.1.md#验证状态)。测试替身与原生权限/ACL证据分别记录；合并后独立触发的检查见 [master核验](releases/v0.3.1-rc.1.md#master-合并后核验)。

## 版本及证据边界

- profile 与独立测量 runtime 从权威模板生成，schema 4 保持不变；新增 fstab 字段可选，不能据其缺失推断拥有旧条目。此次不改变 17 项 sysctl、BDP/BBR+fq、HTB 参数或持久性。
- 本地 Windows/Git Bash 回归不能替代 Linux root、PTY、真实 swap 和重启。适用 Linux CI、新装及迁移客体结果由 [RC 发布说明](releases/v0.3.1-rc.1.md) 维护；发布证据与线程状态分开核对，线程是否解决以对应GitHub PR为准。
- 新目标仍调用固定旧来源恢复，不能追溯修复旧版 rollback。真实 VPS、生产业务、内核 swap 异常/断电注入及真实多接口故障未在本轮执行；正式版需另行决定。
