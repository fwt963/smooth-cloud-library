# 私人影库方案 v0.3.1.1 模板

配合主文档《私人影库方案-115完整版v0.3.1.md》使用。打包交付时本目录改英文名 `templates-v0.3.1/`：zip 含中文目录名时 PowerShell 解压会乱码（盲测实测）。模板代码不要重写，只安装、填参、验证。

- 模板版本：v0.3.1
- 适配版本：Stash v0.32.1 / OpenList v4.2.10（2026-12-16 核对，详见主文档附录 A）；执行前先核对客户机器上实际安装的版本，差大版本先停下问客户，不要直接套用。
- 架构：单机 Windows，组件走 127.0.0.1；115 专用，其他网盘未验证。

## 文件清单

| 文件 | 用途 | 放到哪 |
|---|---|---|
| `potplayer-direct-handler.ps1` | 接 `potplayerdirect://` 链接，固定 UA 换直链、直链缓存、失败回退、启动 PotPlayer | `<安装根目录>\handler\` |
| `handler-config.example.json` | handler 配置示例，复制为 `handler-config.json` 后填真实值 | 同上 |
| `install-handler.ps1` | 注册协议、写 Chrome/Edge 免弹窗策略、初始化配置与只读账号密码/token 缓存文件并收紧权限 | 同上，填参后运行一次 |
| `custom.js` | Stash 场景页「直连播放」按钮（预取开关默认关） | Stash 程序所在目录，见主文档步骤 5 |
| `install-autostart.ps1` | 给 OpenList / Stash 建登录自启计划任务（CloudDrive2 用其自带自启） | `<安装根目录>\handler\`，带参数运行一次 |
| `验收清单.md` | 找片/播放/拖动/重启自启逐项核对表 | 验收时填写 |

## 参数说明（handler-config.json）

| 参数 | 含义 | 示例 |
|---|---|---|
| `OpenListBaseUrl` | 本机 OpenList 地址 | `http://127.0.0.1:5244` |
| `OpenListUsername` | 只读账号用户名（permission=0、base_path=/115） | `readonly` |
| `OpenListPasswordFile` | 只读账号密码文件名（与 handler 同目录；密码由 AI 生成强密码写入并收紧权限，客户不需要知道、不用填） | `openlist-readonly-password.txt` |
| `OpenListTokenFile` | 登录 JWT 缓存文件名（handler 自动生成，不要手工填；绝不要填设置页永久令牌，那是 admin 等价权限） | `openlist-readonly-token.txt` |
| `MountDrive` | CloudDrive2 挂载盘符 | `Y:` |
| `OpenListMountPath` | API 路径前缀：只读账号 base_path=/115 时留空（API 路径相对 base_path）；base_path=/ 时才填 `/115` | ``（空） |
| `PotPlayerPath` | PotPlayer 主程序完整路径，以客户机器实际安装为准 | 见示例文件 |
| `UserAgent` | 换链与播放共用的固定 UA，两处必须完全一致，改了要两处一起改（脚本自动保证） | 见示例文件 |
| `CacheTtlMinutes` | 直链缓存有效期（分钟），取 20（实测缓存直链 19 分钟后仍可用，待长测校准，不要调大） | `20` |
| `ApiTimeoutSeconds` | 调 OpenList 接口超时（秒） | `15` |
| `ShowFallbackNotice` | 回退挂载路径播放时是否弹窗说明原因 | `true` |
| `LogFile` / `CacheFile` | 日志与缓存文件名（与 handler 同目录） | 见示例文件 |

## 人机分工（与主文档一致）

客户只做扫码、登录、UAC 确认、拍板；填参、建存储、建账号由 AI 调接口完成，禁止让客户填 `qrcode_token`、`limit_rate` 等复杂字段。只读账号密码 AI 生成存本地文件，客户可选自设。执行权限模式：建议需确认模式；客户开全自动时 AI shell 多为管理员身份、装软件不弹 UAC，须先报备等确认或经 explorer 非提权拉起（主文档 2.1）。install-handler 已修提权会话 ACL 假失败（主动清 Administrators 组 ACE）。

## 注意事项

- `.ps1` 文件含中文，保存/编辑时必须保持 **UTF-8 带 BOM** 编码；用记事本另存或某些编辑器保存成无 BOM 后，Windows PowerShell 5.1 会按 GBK 解码导致乱码甚至脚本报错。改完先在 PowerShell 里跑一遍语法检查再用。
- `openlist-readonly-password.txt` 与 `openlist-readonly-token.txt` 含密钥，不要发给任何人、不要进聊天记录、不要上传网盘；备份时单独保管（token 缓存可不备份，handler 会自动重登生成）。
- `direct-link-cache.json` 里是未过期的直链，同样不要外发；删掉它只是清缓存，不影响使用。
- custom.js 触发协议必须用 `window.location.href`，不要改回隐藏 iframe（Edge 静默拦截、点了没反应，盲测实测）。
- 升级模板时先备份旧 handler 目录，再覆盖脚本文件，配置、密码与 token 文件不要覆盖。
