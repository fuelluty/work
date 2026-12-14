# DSH + Aurabot QQ 配置全过程记录

> 记录一次完整尝试：在 Windows 上用 DeepSeek Harness（DSH）+ Aurabot 插件接入 QQ 的部署过程、遇到的问题、走过的弯路，以及截至当前的真实状态。

**最终状态：未完成。** QQ 网关未能建立，卡点在硬件层（BIOS 虚拟化关闭）。

---

## 目录

1. [目标](#1-目标)
2. [环境基线](#2-环境基线)
3. [关键结论速览](#3-关键结论速览)
4. [详细过程](#4-详细过程)
   - [阶段一：Aurabot 安装与配置](#阶段一aurabot-安装与配置)
   - [阶段二：QQ 网关方案调查](#阶段二qq-网关方案调查)
   - [阶段三：LiteLoader + LuckyLillia 装机尝试](#阶段三liteloader--luckylillia-装机尝试)
   - [阶段四：Docker 路线](#阶段四docker-路线)
5. [核心卡点：CPU 虚拟化](#5-核心卡点cpu-虚拟化)
6. [已落地的配置改动](#6-已落地的配置改动)
7. [遗留与待办](#7-遗留与待办)
8. [经验与教训](#8-经验与教训)

---

## 1. 目标

在 Windows 本机部署 **Aurabot**（「大肥鱼」QQ AI 伙伴插件），具体要求：

| 需求 | 说明 |
|---|---|
| QQ 接入 | 机器人小号 `2677408099` 进入 QQ |
| 主人号 | `451422137` |
| 回复范围 | **仅私聊**，暂不接群 |
| 核心原则 | 不浪费每一个 token；不泄露主人个人信息 |
| 记忆 | 保留短期记忆与聊天记录，关闭每日整理（省 token） |

---

## 2. 环境基线

| 项目 | 实测值 |
|---|---|
| 操作系统 | Windows 11 IoT 企业版 LTSC，Build 26100 |
| DSH | 桌面版，安装于 `O:\FISH\`，CLI 在 `O:\FISH\resources\runtime\cli\bin\dsh.cmd` |
| Node | v24.18.0（插件要求 ≥ 22.13.0 ✅） |
| QQ | NT **9.9.37-54395**（安装于 `C:\Program Files\Tencent\QQNT`） |
| QQ 版本目录 | `versions\` 下仅 `9.9.37-54395` 一个 |
| profile | `desktop`，路径 `%USERPROFILE%\.dsh\profiles\desktop` |
| Aurabot | 已安装（`dsh-aurabot-qq`），数据目录 `%USERPROFILE%\.dsh\plugins-data\aurabot\` |

### 同 profile 已装插件

- `@deepseek-ai/dsh-subagent-claude-code`、`@deepseek-ai/dsh-subagent-codex`
- `@vectorize-io/hindsight-coding-agents`
- `dsh-aurabot-qq`（`git+https://github.com/aureth-labs/dsh-aurabot-qq.git#a138d14e...`）
- `dsh-pet`、`dshmarket`、`dsh-plugin-wallpaper-engine`

---

## 3. 关键结论速览

| 结论 | 详情 |
|---|---|
| ❗ SnowLuma 上游仓库已 404 | `github.com/SnowLuma/SnowLuma` 打不开，镜像仅剩 v2.4.2 |
| ❗ NapCatQQ 已停止 | 仓库只剩一句 "Ending"，release 数为 0 |
| ⚠️ LiteLoaderQQNT 已归档 | 1.4.1（2026-05-09 最后提交），与 QQ 9.9.37 **不兼容**，注入后 QQ 直接崩溃 |
| ⚠️ 旧版 QQ NT 安装包全 404 | 9.9.11 / 9.9.15 / 9.9.16 / 9.9.17 均无法下载 |
| 🔥 **CPU 虚拟化在 BIOS 中关闭** | `VirtualizationFirmwareEnabled = False`，导致 WSL2 / Hyper-V / Docker 全部不可用 |
| ✅ 唯一活跃维护的框架 | LuckyLilliaBot v9.0.13（LLOneBot 改名，4089 stars，2026-12-12 仍在推送） |

---

## 4. 详细过程

### 阶段一：Aurabot 安装与配置

#### 发现

Aurabot 插件**已在 desktop profile 中安装**，无须重装：

```
%USERPROFILE%\.dsh\profiles\desktop\node_modules\dsh-aurabot-qq\
```

数据目录已初始化：

```
%USERPROFILE%\.dsh\plugins-data\aurabot\
├── config.json      (初始值 setupDone: false, botQQ: "", ownerQQ: "")
├── memory.sqlite
├── modules/
├── modules-data/
└── personas/
```

#### 配置改动（已生效）

按「只回私聊、其他定时任务全关」的要求，修改了 `config.json` 的 5 个开关：

| 字段 | 原值 | 新值 | 作用 |
|---|---|---|---|
| `diary.enabled` | true | **false** | 关闭定时空间日记 |
| `qzoneSocial.enabled` | true | **false** | 关闭定时逛动态 |
| `speakUp.enabled` | true | **false** | 关闭主动搭话 |
| `memory.dailyConsolidate` | true | **false** | 关闭每天 4 点/16 点记忆提炼（最耗 token） |
| `memory.gistEnabled` | true | **false** | 关闭长期记忆批处理 |

**保留项：**

- `memory.enabled = true`
- `memory.shortTerm = true`（短期记忆）
- `memory.keepChatlogDays = 7`（聊天记录保留 7 天）
- `mood.enabled = true`（本地数值，不调模型）
- `stickers.enabled = true`（仅私聊触发）

**安全默认保持原样：**

- 总开关 `enabled = false`
- 试运行 `dryRun = true`
- 群白名单 `allow.groups = []`
- 私聊白名单 `allow.private = []`

**备份**：`config.json.bak-20261213-152556`（9659 bytes）

#### 未填写的字段

- `botQQ`（2677408099）
- `ownerQQ`（451422137）
- `snowluma.wsUrl`、`httpUrl`

> 原因：这些属于向导操作，且 `ownerQQ` 是个人敏感信息，不作为 AI 擅自写入。等网关就绪后由用户在面板中填写，或明确授权后填写。

---

### 阶段二：QQ 网关方案调查

Aurabot 的通信链路：

```
QQ ⇄ 网关（OneBot v11）⇄ Aurabot 插件 ⇄ DSH 会话
```

**Aurabot 只是 OneBot 客户端，不自带 QQ 协议实现**，因此必须有一个能登录 QQ 号的网关进程。

#### 本机端口扫描

两次扫描全部回环端口（42 个），**没有发现任何明文 OneBot 服务**：

- 端口 9128：`{"code":"NOT_FOUND"}`
- 端口 9210 / 9410：返回 JWT「令牌校验失败」/「请求数据结构错误」
- 其余均为系统或第三方服务

结论：本机无可直接接入的网关。

#### 候选框架调研

| 框架 | 状态 | 结论 |
|---|---|---|
| SnowLuma | 上游 404，镜像 v2.4.2（2026-11-09） | 依赖注入，同样会崩 |
| NapCatQQ | 仓库只剩 README："到这里告一段落。" | 不可用 |
| LiteLoaderQQNT | 已归档（1.4.1），2026-05-09 最后提交 | 版本不兼容 |
| LagrangeV2 | 已归档 | 不可用 |
| **LuckyLilliaBot** | v9.0.13，4089 stars，2026-12-12 推送 | **唯一活跃维护** |

**LuckyLilliaBot 依赖 LiteLoaderQQNT 加载器**，这就是后续问题的根源。

---

### 阶段三：LiteLoader + LuckyLillia 装机尝试

#### 准备工作

下载并校验了三个组件：

| 组件 | 来源 | 大小 | 校验 |
|---|---|---|---|
| `LiteLoaderQQNT.zip` | `LiteLoaderQQNT/LiteLoaderQQNT` release 1.4.1 | 32,911 B | ✅ |
| `LuckyLillia.zip` | `LuckyLilliaDev/LuckyLilliaBot` release v9.0.13 | 2,311,407 B | ✅ |
| `dbghelp_x64.dll` | `LiteLoaderQQNT/QQNTFileVerifyPatch` DllHijack_1.1.2 | 419,840 B | ✅ MZ 头，SHA256 `4BB8CD08...` |

#### 官方 README 的安装要求

按 LiteLoaderQQNT 官方说明：

1. 把 `dbghelp.dll` 放到 `QQ.exe` 同级（绕过 QQNT 文件校验）
2. 在 `resources\app` 下创建 `app_launcher\LiteLoader.js`，内容为 `require(String.raw\`<LiteLoader 绝对路径>\`)`
3. 把 `resources\app\package.json` 的 `main` 改为 `./app_launcher/LiteLoader.js`
4. 插件解压到 `LiteLoaderQQNT\plugins\`

#### 安装结果

**安装脚本全部执行成功**（管理员权限下）：

```
>>> Check admin                    [OK]
>>> Locate active QQ version       [OK] version 9.9.37-54395
>>> Backup active version dir      [OK]
>>> Install dbghelp.dll            [OK]
>>> Extract LiteLoaderQQNT         [OK]
>>> Create app_launcher             [OK]
>>> Patch package.json main        [OK]
>>> Install LuckyLillia plugin     [OK]
>>> Write config (WS 3001)         [OK]
>>> Done
```

**但 QQ 启动后立刻崩溃**：进程存活不到 5 秒即消失。

#### 根本原因

- LiteLoaderQQNT 1.4.1 最后提交于 2026-05-09，针对旧版 QQ NT
- 本机 QQ 为 9.9.37-54395（远新于 LiteLoader 支持范围）
- `app\package.json` 显示 `isByteCodeShell: true`，属于字节码壳布局，LiteLoader 无法适配

#### 回滚

运行 `uninstall-qq-onebot.ps1` 完整恢复：

```
[OK] restored from package.json.bak-20261213-160156
[OK] removed dbghelp.dll
[OK] removed app_launcher\LiteLoader.js
[OK] removed LiteLoaderQQNT
```

回滚后 QQ 正常启动（4 个进程）。**QQ 数据无损失。**

---

### 阶段四：Docker 路线

选择用 Docker 跑 SnowLuma，绕过 QQ 注入。

#### 执行过程

| 步骤 | 命令/操作 | 结果 |
|---|---|---|
| 1. 检查 Docker/WSL | `docker --version`、`wsl -l -v` | 均未安装 |
| 2. 启用 Windows 功能 | `dism /enable-feature` | ✅ WSL + VirtualMachinePlatform 已启用 |
| 3. 重启系统 | — | ✅ 重启后 CBS 挂起清除 |
| 4. 下载 Docker Desktop | 605,010,864 B | ✅ 签名有效（Docker Inc） |
| 5. 安装 Docker Desktop | `install --quiet --accept-license --backend=wsl-2` | ✅ ExitCode=0，v29.10.1 |
| 6. 安装 WSL 内核 | `wsl_update_x64.msi` | ❌ **1603 失败** |
| 7. 启动 Docker 引擎 | — | ❌ **Docker Desktop is unable to start** |

#### WSL 报错分析

```
错误代码: Wsl/CallMsi/Install/REGDB_E_CLASSNOTREG
```

尝试过的修复：

- ✅ 清楚 CBS 挂起（重启）
- ✅ 重新注册 WSL Appx（`Add-AppxPackage -Register`，exit=0）
- ❌ 直接运行 Store 版 wsl.exe（2.3.26.0），仍报 REGDB_E_CLASSNOTREG 并挂起

#### 最终定位

检查 CPU 虚拟化支持：

```
VirtualizationFirmwareEnabled           : False
SecondLevelAddressTranslationExtensions : False
VMMonitorModeExtensions                 : False
HypervisorPresent                       : False
```

**CPU 虚拟化在 BIOS/UEFI 中被关闭。**

这是所有后续失败的根本原因：WSL2、Hyper-V、Docker 全部依赖硬件虚拟化。WSL 报的 `REGDB_E_CLASSNOTREG` 是这个连锁故障的表象，不是安装包问题。

---

## 5. 核心卡点：CPU 虚拟化

| 项目 | 状态 |
|---|---|
| CPU 虚拟化（BIOS/UEFI） | ❌ **Disabled** |
| WSL2 | ❌ 依赖虚拟化，无法启动 |
| Hyper-V | 功能已启用但无法实际运行 |
| Docker Desktop | ❌ 任何后端都依赖虚拟化 |

### 解决方式

进入 BIOS/UEFI 开启虚拟化：

1. 重启，Logo 出现时连按 **Del / F2 / F10**
2. 找到 **Intel Virtualization Technology (VT-x)** 或 **AMD-V / SVM Mode**
3. 设为 **Enabled**
4. F10 保存退出

开启后即可运行 Docker，进而部署 SnowLuma。

---

## 6. 已落地的配置改动

| 改动 | 位置 | 状态 |
|---|---|---|
| Aurabot 关 5 个定时开关 | `%USERPROFILE%\.dsh\plugins-data\aurabot\config.json` | ✅ 已生效 |
| 配置备份 | 同目录 `config.json.bak-20261213-152556` | ✅ |
| QQ NT 安装目录备份 | `_qqnt-backup\QQNT-20261213-154310`（4018 文件） | ✅ |
| QQ 版本目录备份 | `_qqnt-backup\ver-9.9.37-54395-20261213-160156` | ✅ |
| QQ 注入文件 | — | ✅ 已回滚干净 |

### Windows 系统状态

| 项目 | 状态 |
|---|---|
| WSL 功能（Microsoft-Windows-Subsystem-Linux） | Enabled |
| VirtualMachinePlatform | Enabled |
| Hyper-V | Enabled |
| Docker Desktop | 已安装 v29.10.1（引擎无法启动） |
| CBS 挂起 | 已清除 |

---

## 7. 遗留与待办

### 阻塞项

- [ ] **开启 BIOS 虚拟化**（唯一彻底解法）

### 开启后需要执行

1. 验证 WSL 可用（`wsl --status`）
2. 启动 Docker 引擎（`docker info`）
3. 拉取并运行 SnowLuma 容器：
   ```bash
   docker run -d --name snowluma -p 3001:3001 <snowluma-image>
   ```
4. 验证 `ws://127.0.0.1:3001` 的 `get_login_info` 返回 `2677408099`
5. 写入 Aurabot 的 `snowluma.wsUrl`
6. 在面板填写 `botQQ`、`ownerQQ`、私聊白名单

### 备选方案

- 找一台已有 Linux/NAS 的机器跑网关，`wsUrl` 填远程地址
- 换一台标准 QQ NT 的机器

---

## 8. 经验与教训

### 走了弯路的环节

1. **先查文档再看现状**：一开始没发现 Aurabot 已安装，差点重复安装。
2. **在 WSL 安装上耗时过多**：`wsl_update_x64.msi` 1603 其实是"已安装更高版本"的正常现象，真正的故障是虚拟化关闭。
3. **判断 LiteLoader 兼容性偏晚**：应该在下载前就核对 LiteLoader 的维护状态与 QQ 版本。

### 应当记住的

1. **Aurabot 只是 OneBot 客户端**，任何使用场景下都离不开网关进程。
2. **框架生态已剧变**（2026 年末）：SnowLuma、NapCat 上游都已消失，旧版本安装包撤链。
3. **Windows 虚拟机化是硬门槛**：Docker/WSL2/Hyper-V 三件套一荣俱荣、一损俱损。
4. **PowerShell 执行策略会静默拦截脚本**：默认策略下运行 `.ps1` 会报"未数字签名"，需 `-ExecutionPolicy Bypass`。这个坑导致过一次"以为跑了但没跑"。

---

## 附录：网关注册与 Aurabot 配置结构

### OneBot v11 关键参数

- 正向 WebSocket 地址：`ws://127.0.0.1:<端口>`（LuckyLillia 默认 3001）
- 验证方法：`curl http://127.0.0.1:3001/get_login_info`，应返回 `{"status":"ok","data":{"user_id":机器人QQ,...}}`

### Aurabot 配置关键字段

```jsonc
{
  "snowluma": {
    "wsUrl": "ws://127.0.0.1:3001",   // 网关地址
    "httpUrl": "",
    "dir": "",                         // 仅内置 SnowLuma 模式需要
    "autoStart": false                 // 接外部网关时关闭
  },
  "enabled": false,                    // 总开关
  "dryRun": true,                      // 试运行
  "botQQ": "2677408099",
  "ownerQQ": "451422137",
  "allow": {
    "private": [],                     // 私聊白名单
    "groups": []                       // 群白名单（本方案留空）
  }
}
```

---

*文档生成时间：2026-12-14*
