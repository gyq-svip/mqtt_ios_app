// 指令帮助页：全屋 MQTT / ESP-NOW 指令集，可搜索、点条目复制。
// 内容来源：D:\esp32\apk_share\全屋指令集.md（改指令时两边一起改）。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CmdItem {
  final String cmd;
  final String usage;
  final String note;
  /// 发送主题；为空表示这是"回报格式"（App 只读不写）
  final String topic;
  const CmdItem(this.cmd, this.usage, {this.note = '', this.topic = ''});

  /// 点条目复制的内容：有主题就复制「主题|载荷」整条，方便直接粘到 ota_cmd.py
  String get copyText =>
      topic.isNotEmpty ? '$topic|$cmd' : cmd;
}

class CmdGroup {
  final String title;
  final String hint;
  final List<CmdItem> items;
  const CmdGroup(this.title, {this.hint = '', required this.items});
}

const List<CmdGroup> kCmdGroups = [
  CmdGroup('★ 唤醒/升级（最常用）',
      hint: 'Broker 192.168.71.125:1883 · 网关只把 cmd/ 开头的主题转 ESP-NOW。'
            '点条目可复制「主题|指令」整条',
      items: [
        CmdItem('OTA:REBOOT|<设备ID>', '唤醒指定设备进 5 分钟升级窗口（拿 IP）',
            topic: 'cmd/broadcast', note: '★ 唯一有效的唤醒通道；其他设备比对 ID 后忽略'),
        CmdItem('OTA:REBOOT', '唤醒所有旧设备（广播，会惊动一片，慎用）',
            topic: 'cmd/broadcast'),
        CmdItem('OTA:PING|<设备ID>', '探活，回 OTA:PONG:<id>:ota/transparent',
            topic: 'cmd/broadcast'),
        CmdItem('OTA:ON|<设备ID>', '直接进升级窗口（不重启）', topic: 'cmd/broadcast'),
        CmdItem('OTA:OFF|<设备ID>', '立刻重启回纯透传', topic: 'cmd/broadcast'),
        CmdItem('DEV:SCAN', '让所有节点立刻上报一次（刷新 App 设备列表）',
            topic: 'cmd/broadcast'),
      ]),
  CmdGroup('四路继电器 relay-3fd42a',
      hint: '8266 节点，MAC 2C:3A:E8:3F:D4:2A。引脚 A=GPIO14 B=GPIO12 C=GPIO4 D=GPIO5',
      items: [
        CmdItem('JDQaon / JDQaoff', 'A 路 开 / 关', topic: 'cmd/relay1'),
        CmdItem('JDQbon / JDQboff', 'B 路 开 / 关', topic: 'cmd/relay1'),
        CmdItem('JDQcon / JDQcoff', 'C 路 开 / 关', topic: 'cmd/relay1'),
        CmdItem('JDQdon / JDQdoff', 'D 路 开 / 关', topic: 'cmd/relay1'),
        CmdItem('JDQallon / JDQalloff', '四路全开 / 全关（最稳）', topic: 'cmd/relay1'),
        CmdItem('JDQsw', '四路整体翻转', topic: 'cmd/relay1'),
        CmdItem('JDQabon / JDQaboff / JDQabsw', 'AB 两路 开 / 关 / 翻转', topic: 'cmd/relay1'),
        CmdItem('JDQcdon / JDQcdoff / JDQcdsw', 'CD 两路 开 / 关 / 翻转', topic: 'cmd/relay1'),
        CmdItem('{"a":1,"b":0,"c":0,"d":0}', '状态回报（App 只读，30 秒心跳）',
            note: '主题 nodes/relay1/state',
            topic: 'nodes/relay1/state'),
      ]),
  CmdGroup('配网 / 改名',
      hint: '改 WiFi 走 ESP-NOW 广播；NAME| 改名只有 ir/living/uart_tx 会被网关处理',
      items: [
        CmdItem('WIFI|<ssid>|<密码>', '改 WiFi 账号密码：存 EEPROM + 重启验证',
            topic: 'cmd/broadcast',
            note: 'SSID≤32、密码≤64、不能含 |；密码明文，仅自家局域网用'),
        CmdItem('WIFI?', '查当前 SSID 与连接状态（不回传密码）', topic: 'cmd/broadcast'),
        CmdItem('NAME|<设备ID>|<新名字>', '给指定模块改名（支持中文）',
            topic: 'ir/living/uart_tx',
            note: '★ 改名的唯一有效主题；其他指令发这里网关不转 ESP-NOW'),
      ]),
  CmdGroup('DS18B20 温度节点 temp-ce5190',
      hint: 'DQ=GPIO2，需 4.7k 上拉。数据每 5 秒上报',
      items: [
        CmdItem('25.31', '温度值（摄氏度），上行',
            topic: 'sensors/temp1/temperature', note: '网关收到后 publish 到 MQTT 同名主题'),
        CmdItem('OTA:REBOOT|temp-ce5190', '唤醒升级（同第一组）', topic: 'cmd/broadcast'),
      ]),
  CmdGroup('红外网关 · ir/living/cmd（JSON）',
      hint: '设备 gw-05b16c(.89) / gw-9035c2(.4)。网页 OTA：http://<IP>/up',
      items: [
        CmdItem('{"cmd":"learn","timeout":20}', '开学习窗口，20 秒内按遥控器',
            topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"send","code":"NEC:0x805"}', '发一个码，支持 RAW:',
            topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"hold","code":"...","ms":5000}', '长按连发（如投影开关）',
            topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"start","code":"...","interval":110}', '按住连发 / 信标',
            topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"stop"}', '停连发', topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"replay","times":3}', '重放最近学到的码', topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"lastcode"}', '回发最近编码到 code 主题', topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"info"}', '回报信道 / RSSI / IP / 内存', topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"ac","power":1,"temp":26}', '按状态生成空调码（富士通协议）',
            topic: 'ir/living/cmd'),
        CmdItem('{"cmd":"acstate"}', '查询当前空调状态', topic: 'ir/living/cmd'),
      ]),
  CmdGroup('MQTT 主题总表（速查）',
      hint: '发指令前先确认主题。★ 只有 cmd/ 开头才会被网关转成 ESP-NOW 广播',
      items: [
        CmdItem('cmd/broadcast', '★ App/PC → 网关 → ESP-NOW 广播：所有 OTA/WIFI/DEV:SCAN 指令',
            note: '唤醒设备就发这里'),
        CmdItem('cmd/relay1', '★ 四路继电器控制（JDQxxx）', note: '网关直接转给 relay1 节点'),
        CmdItem('ir/living/uart_tx', '⚠ 只有 NAME| 改名有效；其他指令网关不转 ESP-NOW',
            note: '历史遗留主题，别用来发 OTA'),
        CmdItem('home/devices/cmd', 'App → 设备：改名等（直连 MQTT 的设备用）'),
        CmdItem('home/devices/announce', '设备 → App：上线 JSON（网关/红外网关）'),
        CmdItem('espnow/raw', '节点 → App：八键/ESP01/继电器的心跳与 DEV: 上报',
            note: 'App 必须订阅这里，否则设备显示离线'),
        CmdItem('ir/living/uart', '天问/节点 → App：TXT: 前缀的上行'),
        CmdItem('ir/living/cmd', 'App → 红外网关：JSON 指令'),
        CmdItem('ir/living/status', '红外网关 → App：阶段播报 / 上线'),
        CmdItem('ir/living/code', '红外网关 → App：学到的编码'),
        CmdItem('ir/living/key', '八键节点 → App：键号上报'),
        CmdItem('sensors/temp1/temperature', '温度节点 → App：摄氏度'),
        CmdItem('nodes/relay1/state', '继电器 → App：四路状态 JSON'),
      ]),
  CmdGroup('回报格式（App 只读）',
      hint: '这些是设备发出来的，出现在 espnow/raw 或 ir/living/uart（带 TXT: 前缀）',
      items: [
        CmdItem('OTA:READY:<id>:<ip>:<ver>', '普通上电/心跳；ip=0.0.0.0 表示纯透传',
            note: 'ip 非 0 就是在升级窗口，能升级'),
        CmdItem('OTA:ANNOUNCE:<id>:<ip>:<ver>', '进升级窗口，网页 http://<ip>/up'),
        CmdItem('OTA:PONG:<id>:ota/transparent', 'OTA:PING 的答复'),
        CmdItem('OTA:REBOOTING / OTA:OFFLINE', '收到重启 / 退出窗口'),
        CmdItem('OTA:WIFICFG:<id>:<ssid>:connected', 'WIFI? 的答复'),
        CmdItem('OTA:WIFISAVED / OTA:WIFIFAIL', '改 WiFi 结果 / 连不上自动退回'),
        CmdItem('DEV:{...}', '设备身份 JSON；长报文经天问串口会截断，短报文为准'),
      ]),
  CmdGroup('常用流程 · 踩坑',
      hint: '忘了先看这里',
      items: [
        CmdItem('升级任意节点', '① cmd/broadcast 发 OTA:REBOOT|<ID> → ② 等设备报 IP → '
            '③ 点设备卡片「手机升级固件」选 bin → ④ 自动重启回透传',
            note: '窗口 5 分钟；bin ≤470KB，分区 1MB(FS:64KB OTA:~470KB)'),
        CmdItem('唤不醒？', '99% 是主题发错了：必须 cmd/broadcast。'
            'ir/living/uart_tx 除 NAME| 外网关根本不转 ESP-NOW'),
        CmdItem('换 IP 后设备变两台？', '不会。ID 由 MAC 派生，App 按 MAC 归并并自动迁移旧名字'),
        CmdItem('中文名乱码？', 'PC 调试器用 ESP_IR_Debug_v3.exe（已换中文字体）；'
            'Python 端显示正常说明数据没问题'),
        CmdItem('别用 WiFi.disconnect() 回透传', '实测会弄坏 ESP-NOW 接收导致唤不醒 → 用 ESP.restart()'),
        CmdItem('PC 工具', '全屋智能/05_工具脚本/：ESP_IR_Debug_v3.exe、ota_cmd.py、mqtt_watch.py'),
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
        await Clipboard.setData(ClipboardData(text: i.copyText));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('已复制：${i.copyText}', maxLines: 1),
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
            if (i.topic.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('主题：${i.topic}',
                    style: TextStyle(
                        fontSize: 10,
                        fontFamily: 'monospace',
                        color: cs.primary.withOpacity(0.8))),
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
