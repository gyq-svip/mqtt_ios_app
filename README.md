# MQTT 控制台 (iOS / Android)

一个**可扩展**的 MQTT 客户端 App，专门对接你那块 **ESP32 局域网网关（MQTT Broker + ESP-NOW 桥接）**。
用 Flutter 写，可同时出 iOS（`.ipa`，自己签名装 iPhone）和安卓。

---

## 一、它能干什么（已内置，且都可扩展）

| 模块 | 功能 |
|---|---|
| **设备** | 4 路继电器开关，单路开关 + A+B / C+D 组合 + 全开/全关/全部切换。**状态自动回显**（继电器上报 `nodes/<id>/state`） |
| **传感器** | 订阅任意主题显示最新值，支持从 JSON 提取字段（如 `{"temp":25.3}` 取 `temp`），支持单位 |
| **自定义** | 你自己加按钮：**点一下把指定主题 + 内容发出去**（这就是你要的“发送指定参数”）。控红外、场景、任意设备都行 |
| **设置** | 改 Broker 地址/端口/账号；配置可**一键导出/导入**（剪贴板），方便备份和分享 |

> 所有设备 / 传感器 / 按钮都能在 App 里**增删改**，不需要重新编译。多块继电器改 ID（`relay1`/`relay2`…）即可。

---

## 二、对接的 MQTT 协议（你的网关）

| 用途 | 主题 / 命令 |
|---|---|
| 继电器状态（上行） | `nodes/relay1/state` → `{"a":0,"b":0,"c":0,"d":0}` |
| 控制继电器（下行） | 往 `cmd/relay1` 发 `JDQaon` / `JDQaoff` / `JDQallon` / `JDQalloff` / `JDQabsw` / `JDQcdsw` / `JDQsw` … |
| 广播命令 | 往 `cmd/broadcast` 发（所有节点收到） |
| 温度 | `sensors/dht22/temperature`（字符串数值） |
| 湿度 | `sensors/dht22/humidity` |
| 自定义传感器 | `sensors/<id>/<指标>` 任意 |
| Broker | `192.168.71.89:1883`，**MQTT 3.1.1**，局域网无认证 |

> 协议在 `lib/app_store.dart` 的继电器命令表（`_chCmd`）和 `lib/models.dart` 里，想加新命令改这里即可。

---

## 三、怎么把它装到 iPhone（Windows 也能，不用自己有 Mac）

原生 `.ipa` 必须在 macOS 上编译，但你可以**用 GitHub 的云 Mac 帮你编译 + 用 Windows 上的 Sideloadly 自签**：

### 第 1 步：把代码推到 GitHub
1. 注册一个 GitHub 账号，新建一个**私有**仓库（比如 `mqtt-controller`）。
2. 把本项目整个目录（`mqtt_ios_app/`）push 上去。
   ```bash
   cd mqtt_ios_app
   git init
   git add .
   git commit -m "init"
   git branch -M main
   git remote add origin https://github.com/你的用户名/mqtt-controller.git
   git push -u origin main
   ```

### 第 2 步：云端编译出 .ipa
1. 进仓库 → **Actions** → 找到 `Build iOS IPA (no codesign)` → **Run workflow**。
2. 等几分钟，编译完在 **Artifacts** 里下载 `mqtt-controller-unsigned-ipa`（一个 `.ipa` 文件）。
   - 这个 `.ipa` 是**未签名**的，下一步本地签名。

### 第 3 步：Windows 上自签安装（Sideloadly）
1. 下载安装 [Sideloadly](https://sideloadly.io/)（Windows 软件）。
2. 打开 Sideloadly：选你的 iPhone、拖入下载的 `.ipa`、填你的 **Apple ID**（免费账号即可）。
3. 点 **Start**，按提示在 iPhone 上信任证书（设置 → 通用 → VPN与设备管理 → 信任）。
4. 装好了。**免费 Apple ID 签名有效期 7 天**，到期用 Sideloadly 再点一次 Start 刷新即可。

> 想换 App 图标名 / Bundle ID：本地用 `flutter create .` 生成 `ios/` 后，用 Xcode 打开 `ios/Runner.xcworkspace` 改（但你不需要编译，只改配置后重新走 Actions 即可）。默认 Bundle ID 是 `com.example.mqttController`，免费签名建议改成你自己的唯一值（如 `com.你的名字.mqtt`）。

### 本地开发（可选）
- Windows 上可 `flutter create .` 生成平台目录、`flutter pub get`、`flutter run` 跑安卓或模拟器调试 UI。
- iOS 真机编译只能在 Mac / 云 Mac 完成。

---

## 四、怎么扩展（不改大架构）

| 想加什么 | 怎么做 |
|---|---|
| 多一块继电器 | App 内「设备」→ `+` → ID 填 `relay2`，节点固件 `NODE_ID` 也改成 `relay2` |
| 新传感器 | 「传感器」→ `+` → 填主题（如 `sensors/room1/temp`），可选 JSON 路径和单位 |
| 自定义按钮（发指定参数） | 「自定义」→ `+` → 填主题 + 内容，比如主题 `cmd/ir1` 内容 `NEC:1234` 给红外节点 |
| 改默认 Broker | 「设置」里填地址/端口/账号，或导出的 JSON 里改 |
| 加新继电器命令 | 改 `lib/app_store.dart` 的 `_chCmd` 与 `toggleChannel/groupOn` 等 |

---

## 五、以后接 NAS 带认证的 Broker（公网映射）

你规划里要在 NAS 上跑带账号的 MQTT 并公网映射，到时：
1. 「设置」里填 NAS 的**域名/公网 IP + 端口 + 用户名 + 密码**（App 已支持 `authenticateAs`）。
2. 端口若走 TLS(8883) 需要在 iOS 工程里加证书，普通 TCP(1883) 直连即可（建议用 VPN/Tailscale 进内网，别把 1883 裸露公网）。
3. **架构不用改**——App 只认 Broker 地址，本地网关和 NAS 对它来说只是“换个地址”。

> 注意：iPhone 必须和 Broker 在同一可达网络（家里 WiFi，或通过 Tailscale/VPN）。纯蜂窝网络连不到家里 `192.168.x.x`。

---

## 六、目录结构

```
lib/
  main.dart              # 入口
  models.dart            # 数据模型 + JSON 提取
  storage.dart           # 本地持久化
  mqtt_service.dart      # MQTT 通信（3.1.1）
  app_store.dart         # 全局状态 + 继电器命令逻辑 + 导入导出
  screens/
    home_screen.dart     # 底部导航 + 连接状态
    relay_screen.dart    # 设备开关
    sensors_screen.dart  # 传感器显示
    custom_screen.dart   # 自定义按钮
    settings_screen.dart # Broker 配置 + 导入导出
    edit_*_screen.dart   # 各类增删改页
.github/workflows/build-ios.yml   # 云端出未签名 .ipa
```
