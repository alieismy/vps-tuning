# docs-v0.3.0.2 — 操作指南与项目记录归档

发行类型：独立文档版，日期为2026-12-02（Asia/Singapore），tag为`docs-v0.3.0.2`。公开状态以[Release](https://github.com/alieismy/vps-tuning/releases/tag/docs-v0.3.0.2)为准。本版不设Latest、不进入`dvt update`；主程序仍为[v0.3.0](https://github.com/alieismy/vps-tuning/releases/tag/v0.3.0)。已正常运行的主机无需因本次文档发行重新apply、迁移或重启。

## 修订内容

- 固定交付PR #53已合并的[外部sysctl冲突处理](../usage.md#external-sysctl-conflicts)及中英文README入口：核对来源、独立备份、定向处理、相同带宽预检、应用与恢复边界。
- 明确v0.3.0预检未覆盖的其他sysctl.d目录和替代键名写法需要人工核对；已完成apply且重启后verify正常的主机无需补做。
- 将历史rc.2迁移和发布说明的安装链接固定到v0.3.0-rc.2，避免默认分支README更新后改变历史操作目标。这处理PR #52的两项文档意见，不代表运行问题已经修复。
- 归档此前本地项目备忘、PR #52/#53集成及验证回执，保留历史决策效力、用户报告与实测证据的区别，以及未关闭评审事项。

操作入口：[中文README](../../README.zh-CN.md)、[English README](../../README.md)、[操作指南](../usage.md)、[项目备忘](../project-memo.md)。

## 交付与校验

Release交付三项文件：`vps-tuning-docs-v0.3.0.2-source.zip`、`RELEASE-NOTES.zh-CN.md`及`SHA256SUMS`。ZIP为固定tag的完整Git源码快照，顶层目录为`vps-tuning-docs-v0.3.0.2/`，保留引用所需的源码、测试与MIT许可证。下载到同一目录并校验后阅读README和docs即可，无需运行安装器。

文档发行的`SHA256SUMS`仅校验上述ZIP和发行说明，不能作为主程序安装清单。归档中的27项运行文件与v0.3.0保持相同字节；后续v0.3.1-rc.1运行修复另行验证和发布，不进入本固定文档快照。

## 验证与效力

已有操作指南的58个Bash块语法、7个本地操作场景和两个扫描覆盖缺口反例证据见[PR #53](https://github.com/alieismy/vps-tuning/pull/53)。两个原生符号链接场景因Windows权限未执行；增量CodeRabbit复审限流的限制保留。本版不新增实机、业务、性能或故障恢复验收。

发行前检查历史安装链接、文档锚点、源码ZIP与准确Git对象逐项一致、27项运行资产不变、准确提交及tag的既有Linux CI和资产摘要；公开后重新下载三项文件核对，并确认Latest仍为v0.3.0、文档tag不被主程序更新选择器接受。准确提交、摘要和实际检查结果记在Release发行说明及后继项目备忘中，不回写固定tag或资产。

PR #52剩余运行/测试评审事项按v0.3.1-rc.1单独处理；不把已有CI成功或本次文档归档视为其关闭。旧v0.3.0、docs-v0.3.0.1及更早公开对象保持不变。
