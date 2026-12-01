# docs-v0.3.0.1 — v0.3.0 文档修订

发行类型：独立文档版，已于 2026-12-01 23:05（Asia/Singapore）[公开发布](https://github.com/alieismy/vps-tuning/releases/tag/docs-v0.3.0.1)，annotated tag `docs-v0.3.0.1` 固定于 `08a97cd2dace10710849ce0ba91a24b6c8d1dd2c`。本版不设为 Latest，不进入 `dvt update`，不是主程序升级包。主程序仍为 [v0.3.0](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.0)，已安装主机无需因本次文档发行执行 apply、迁移或重启。

## 修订内容

- 中英文 README 同步首次正式版定位、固定版本在线安装、迁移来源表、已完成验收与已接受限制。
- 操作指南同步 0.3.0 的安装目录、清单/安装器/总控摘要、离线资产目录还原、显式 update 和备用 verify 地址；旧来源恢复入口保留。
- 迁移指南同步正式发布、代表主机和公开路径回验状态，保留完整 bundle、独立目标入口、旧版恢复、两次人工重启和完整性要求。
- 冻结 0.2.0 的退出后新装仅适用于已选定并完成只读资格盘点的代表主机；不能推广到其他同规格主机。未公开来源继续使用已保存的本地 bundle。

操作入口：[中文 README](../../README.zh-CN.md)、[English README](../../README.md)、[安装与日常操作](../usage.md)、[迁移与恢复](../migration.md#migration-v030)。

## 交付方式

Release 交付三项文件：

| 文件 | 用途 |
|---|---|
| `vps-tuning-docs-v0.3.0.1-source.zip` | 固定 tag 的完整 Git 源码快照，保留文档引用所需的源码、测试及 MIT 许可证 |
| `RELEASE-NOTES.zh-CN.md` | 发行说明、准确提交及归档摘要 |
| `SHA256SUMS` | 上述 ZIP 和发行说明两项文件的 SHA-256 |

将三项文件下载到同一目录并校验后解包。归档顶层目录为 `vps-tuning-docs-v0.3.0.1/`；阅读其中 README 和 `docs/` 即可，无需 root、SSH 或运行安装器。源码快照保留的运行文件与 v0.3.0 相同；新装或维护主机仍使用 [v0.3.0 的安装与恢复流程](../../README.zh-CN.md#快速开始)。本 Release 的 `SHA256SUMS` 是文档发行清单，不能作为安装器的运行资产清单。

## 验证与效力

文档修订已完成链接/锚点、Bash 语法、双语命令、表格结构、固定摘要与历史内容保留检查；离线固定摘要校验片段已实际执行通过。准确提交及 tag 的既有 Linux CI、归档 Git 对象比较、草稿摘要与公开下载核验均已完成，记录如下；后继文档收尾不改变固定 tag 或公开资产。

本版不改变27项运行资产、安装版本、迁移白名单或受管状态。此前 v0.3.0 的工程、隔离和代表主机证据继续绑定其原始版本与范围，不因文档版重复运行主机生命周期，也不增加性能或长期稳定性承诺。已接受的 HTB、真实内核 swap 及多接口故障注入限制见[风险记录](v0.3.0-release-readiness.md#剩余风险与建议处置)。旧 tag、Release 和资产保持不变。

## 发布核验记录

- [准确提交 CI 46672197532](https://github.com/alieismy/vps-tuning/actions/runs/46672197532)与[tag CI 46673400905](https://github.com/alieismy/vps-tuning/actions/runs/46673400905)均首次通过，静态/生成、root 安装与恢复、原生 tc/HTB 和 ShellCheck 全部成功。未重跑或放宽阈值。
- 源码 ZIP 为 2009528 bytes、161个文件，全部逐项匹配固定 Git 对象；SHA-256 为 `55cffc1a39fe7457fb2d94cec720b9e7f2171a5787f9b32fb502addedc210817`。三项草稿资产的名称、大小和 GitHub 摘要核验通过；公开后从无认证固定 URL 下载全部三项，与上传文件逐字节一致。
- Latest 仍为 v0.3.0；实际公开 Release 列表经版本选择函数验证，稳定及 RC 通道均忽略文档 tag。旧21个 Release 的身份/发行属性、360项资产标识/大小/摘要及旧 tag 引用保持。没有执行真实 VPS 操作、新平台矩阵或业务验收。
- 发布过程、CI日志和下载回执保存在忽略目录 `.tmp/local/readme-release-20261201/`；仅公开上述三项资产。工作区原有33行历史备忘保留且未纳入发行提交，结果收尾见[项目阶段备忘](../project-memo.md)。
