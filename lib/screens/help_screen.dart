// 指令帮助页：全屋 MQTT / ESP-NOW 指令集，可搜索、点条目复制。
// 内容来源：D:\esp32\apk_share\全屋指令集.md（改指令时两边一起改）。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CmdItem {
  final String cmd;
  final String usage;
  final String note;
  const CmdItem(this.cmd, this.usage, {this.note = ''});
}

class CmdGroup {
  final String title;
  final String hint;
  final List<CmdItem> items;
  const CmdGroup(this.title, {this.hint = '', required this.items});
}

const List<CmdGroup> kCmdGroups = [
  CmdGroup('继电器 · 天问板 4 路',
      hint: '发到 cmd/<设备id> 或由八键节点本地发串口。纯文本，不加引号/换行',
      items: [
        CmdItem('JDQaon / JDQaoff', 'A 路 开 / 关', note: '早期实测有效'),
        CmdItem('JDQbon / JDQboff', 'B 路 开 / 关', note: '早期实测有效'),
        CmdItem('JDQcon / JDQcoff', 'C 路 开 / 关', note: 'JDQcon 早期试过无效，需现场复核'),
        CmdItem('JDQdon / JDQdoff', 'D 路 开 / 关', note: 'JDQdon 早期试过无效，需现场复核'),
        CmdItem('JDQallon / JDQalloff', '四路全开 / 全关', note: '实测有效，最稳'),
        CmdItem('JDQsw', '四路整体翻转'),
        CmdItem('JDQabon / JDQaboff / JDQabsw', 'AB 两路 开 / 关 / 翻转', note: '旧版 App 用'),
        CmdItem('JDQcdon / JDQcdoff / JDQcdsw', 'CD 两路 开 / 关 / 翻转', note: '旧版 App 用'),
        CmdItem('nodes/relay1/state|{...}', '状态回报（上行）', note: '状态不变时天问不回报，别误判断线'),
      ]),
  CmdGroup('八键节点 · 物理按键映射',
      hint: 'COM14 板，PCB 绕圈布线，实测键号 0,7,1,6,2,5,3,4',
      items: [
        CmdItem('第1行 左 / 右', 'P0 JDQaon / P7 JDQaoff'),
        CmdItem('第2行 左 / 右', 'P1 JDQbon / P6 JDQboff'),
        CmdItem('第3行 左 / 右', 'P2 JDQcon / P5 JDQcoff'),
        CmdItem('第4行 左 / 右', 'P3 JDQdon / P4 JDQdoff'),
        CmdItem('ir/living/key', '按键上报主题（键号 0~15）'),
      ]),
  CmdGroup('MQTT 主题总表',
      hint: 'Broker 192.168.71.89:1883 · 网关 192.168.71.114 · ESP-NOW 信道 13',
      items: [
        CmdItem('ir/living/cmd', 'App → 网关：JSON 红外指令'),
        CmdItem('ir/living/status', '网关 → App：中文阶段播报 / 上线 / info'),
        CmdItem('ir/living/code', '网关 → App：学到的编码 NEC: / RAW:'),
        CmdItem('ir/living/uart', '天问/节点 → 网关 → App：TXT: / HEX: 上行'),
        CmdItem('ir/living/uart_tx', 'App → 网关 → ESP-NOW 广播：纯文本指令'),
        CmdItem('ir/living/key', '八键节点 → App：键号'),
        CmdItem('ir/living/state', '网关 → App：红外状态'),
        CmdItem('home/devices/announce', '模块 → App：设备上线 JSON（新）'),
        CmdItem('home/devices/cmd', 'App → 模块：改名等指令（新）'),
      ]),
  CmdGroup('ESP-01 透传桥 · OTA 指令',
      hint: '全部发到 ir/living/uart_tx，纯文本。广播无 ACK，同一条连发 3 次',
      items: [
        CmdItem('OTA:REBOOT', '重启 → 连 WiFi + 开 /ir 网页 5 分钟 + 报 IP', note: '主用；平时不联网，只有这条才联网'),
        CmdItem('OTA:ON', '直接进 5 分钟升级窗口（不重启，双保险）', note: '窗口内重复发可续期'),
        CmdItem('OTA:OFF', '立即重启回纯透传'),
        CmdItem('OTA:PING', '探活，回 OTA:PONG:<id>:ota/transparent'),
        CmdItem('WIFI|<ssid>|<pass>', '存 EEPROM → 重启用新凭据连接', note: 'SSID≤32、密码≤64，别含 |；密码明文'),
        CmdItem('WIFI?', '查当前 SSID 与连接状态（不回传密码）'),
        CmdItem('NAME|<deviceId>|<新名字>', '给指定模块改名（新）', note: '广播指令，必须带 ID'),
      ]),
  CmdGroup('ESP-01 · 回报格式',
      hint: '出现在 ir/living/uart，带 TXT: 前缀',
      items: [
        CmdItem('OTA:READY:<id>:0.0.0.0:<ver>', '普通上电，纯透传（不连 WiFi）'),
        CmdItem('OTA:ANNOUNCE:<id>:<ip>:<ver>', '进升级窗口，网页 http://<ip>/ir'),
        CmdItem('OTA:REBOOTING', '收到重启指令'),
        CmdItem('OTA:OFFLINE:<id>:<ip>:<ver>', '退出升级窗口'),
        CmdItem('OTA:WIFIFAIL:<id>:<ip>:<ver>', 'WiFi 连不上，自动重启回透传'),
        CmdItem('OTA:WIFICFG:<id>:<ssid>:connected', 'WIFI? 的答复'),
        CmdItem('OTA:WIFISAVED / OTA:WIFIBAD', '改 WiFi 指令结果'),
      ]),
  CmdGroup('8266 红外网关 · ir/living/cmd（JSON）',
      hint: '网页 OTA：http://192.168.71.114/ir （根路径 404，无密码）',
      items: [
        CmdItem('{"cmd":"learn","timeout":20}', '开学习窗口，20 秒内按遥控器'),
        CmdItem('{"cmd":"send","code":"NEC:0x805"}', '发一个码，支持 RAW:'),
        CmdItem('{"cmd":"hold","code":"...","ms":5000,"interval":108}', '本地阻塞连发', note: '长按 5 秒可开关投影'),
        CmdItem('{"cmd":"start","code":"...","interval":110,"ms":3000}', '按住连发 / 信标'),
        CmdItem('{"cmd":"stop"}', '停连发'),
        CmdItem('{"cmd":"replay","times":3}', '重放最近学到的码'),
        CmdItem('{"cmd":"lastcode"}', '把最近编码回发到 code 主题'),
        CmdItem('{"cmd":"info"}', '回报信道 / RSSI / IP / 内存'),
        CmdItem('{"cmd":"ac","power":1,"mode":"cool","temp":26}', '按状态生成空调码'),
        CmdItem('{"cmd":"acstate"}', '查询当前空调状态'),
        CmdItem('{"cmd":"acprobe"}', '全协议探测'),
        CmdItem('{"cmd":"actry","proto":"KELON","temp":26}', '盲试指定协议'),
      ]),
  CmdGroup('常用流程 · 现场备注',
      hint: '踩过的坑，忘了先看这里',
      items: [
        CmdItem('升级 ESP-01', '发 OTA:REBOOT → 看 ANNOUNCE 里的 IP → 浏览器 http://<IP>/ir 传 bin → 自动回透传',
            note: '窗口 5 分钟；bin ≤470KB，分区 1MB(FS:64KB OTA:~470KB)'),
        CmdItem('断电重插', '永远回纯透传（RTC 标志被清），不会莫名联网'),
        CmdItem('ESP-01 接线', 'EN→3.3V、IO0 悬空/3.3V、VCC 3.3V≥300mA、共地、TX↔RX 交叉',
            note: 'IO0 拉 GND 是下载模式；座子上的烧写口是给天问板的'),
        CmdItem('别用 WiFi.disconnect() 回透传', '实测会弄坏 ESP-NOW 接收，再也唤不醒 → 用 ESP.restart()'),
        CmdItem('红外发射板', '原板 5V 有问题；换天问 5V 板直供 IN 口后灯光明显、发热快，注意散热'),
        CmdItem('Basic Auth 坑', 'ESP8266WebServer 认证失败返回空响应 → 所有网页无密码 + 隐藏路径'),
        CmdItem('PC 工具', 'ESP_IR_Debug.exe（MQTT+串口）、ota_cmd.py（指令）、mqtt_watch.py（监听）'),
      ]),
];

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final q = _q.trim().toLowerCase();
    final groups = kCmdGroups.map((g) {
      if (q.isEmpty) return g;
      final items = g.items
          .where((i) =>
              i.cmd.toLowerCase().contains(q) ||
              i.usage.toLowerCase().contains(q) ||
              i.note.toLowerCase().contains(q) ||
              g.title.toLowerCase().contains(q))
          .toList();
      return CmdGroup(g.title, hint: g.hint, items: items);
    }).where((g) => g.items.isNotEmpty).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('指令帮助')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: TextField(
              decoration: InputDecoration(
                hintText: '搜指令 / 主题 / 备注，如 JDQ、OTA、hold',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              itemCount: groups.length,
              itemBuilder: (ctx, gi) {
                final g = groups[gi];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.title,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: cs.primary)),
                        if (g.hint.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 8),
                            child: Text(g.hint,
                                style: TextStyle(
                                    fontSize: 11,
                                    height: 1.5,
                                    color: cs.onSurface.withOpacity(0.6))),
                          ),
                        ...g.items.map((i) => _row(context, i, cs)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, CmdItem i, ColorScheme cs) {
    return InkWell(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: i.cmd));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('已复制：${i.cmd}', maxLines: 1),
                duration: const Duration(seconds: 1)),
          );
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
            border: Border(
                top: BorderSide(color: cs.outline.withOpacity(0.15)))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(i.cmd,
                      style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600)),
                ),
                Icon(Icons.copy_all_outlined,
                    size: 13, color: cs.onSurface.withOpacity(0.35)),
              ],
            ),
            const SizedBox(height: 2),
            Text(i.usage,
                style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: cs.onSurface.withOpacity(0.85))),
            if (i.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(i.note,
                    style: TextStyle(
                        fontSize: 10.5,
                        height: 1.4,
                        color: Colors.orange.withOpacity(0.9))),
              ),
          ],
        ),
      ),
    );
  }
}
