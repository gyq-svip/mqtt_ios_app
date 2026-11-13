// 控件库：每种控件的默认尺寸 + 默认示例参数 + 填写提示。
// 新增控件时直接给一份能看效果的样例，用户不用从空白开始摸。
import 'models.dart';

/// 新建控件时用的默认（示例）控件
PanelWidget sampleWidget(PanelWidgetType t, String id) {
  switch (t) {
    case PanelWidgetType.group:
      return PanelWidget(
        id: id,
        type: t,
        title: '分组标题',
        text: '副标题：点编辑可改文字',
        w: 336,
        h: 38,
        heightLevel: 0,
        colSpan: 4,
        span: 2,
      );
    case PanelWidgetType.switcher:
      return PanelWidget(
        id: id,
        type: t,
        title: '开关',
        topic: 'demo/light/state',
        pubTopic: 'demo/light/set',
        payloadOn: 'ON',
        payloadOff: 'OFF',
        valueOn: '1',
        w: 104,
        h: 64,
        heightLevel: 2,
        colSpan: 2,
      );
    case PanelWidgetType.button:
      return PanelWidget(
        id: id,
        type: t,
        title: '按键',
        pubTopic: 'demo/light/set',
        payload: 'TOGGLE',
        textOn: '',
        textOff: '',
        w: 104,
        h: 52,
        heightLevel: 1,
        colSpan: 2,
      );
    case PanelWidgetType.value:
      return PanelWidget(
        id: id,
        type: t,
        title: '温度',
        topic: 'demo/sensor/temp',
        unit: '°C',
        decimals: 1,
        w: 104,
        h: 84,
        color: 0xFFFFA726,
        colSpan: 2,
      );
    case PanelWidgetType.chart:
      return PanelWidget(
        id: id,
        type: t,
        title: '温湿度曲线',
        w: 336,
        h: 190,
        heightLevel: 3,
        colSpan: 4,
        span: 2,
        decimals: 1,
        series: [
          ChartSeries(
              label: '温度',
              topic: 'demo/sensor/temp',
              unit: '°C',
              color: 0xFFFFA726),
          ChartSeries(
              label: '湿度',
              topic: 'demo/sensor/humi',
              unit: '%',
              color: 0xFF42A5F5),
        ],
      );
    case PanelWidgetType.log:
      return PanelWidget(
        id: id,
        type: t,
        title: '消息日志',
        w: 336,
        h: 180,
        heightLevel: 3,
        colSpan: 4,
        span: 2,
      );
    case PanelWidgetType.slider:
      return PanelWidget(
        id: id,
        type: t,
        title: '速度',
        pubTopic: 'demo/car/speed',
        payload: 'SPD_{v}',
        min: 0,
        max: 100,
        unit: '%',
        decimals: 0,
        w: 336,
        h: 62,
        colSpan: 4,
        span: 2,
      );
    case PanelWidgetType.indicator:
      return PanelWidget(
        id: id,
        type: t,
        title: '状态',
        topic: 'demo/light/state',
        valueOn: '1',
        w: 104,
        h: 56,
        heightLevel: 1,
        colSpan: 2,
      );
    case PanelWidgetType.joystick:
      return PanelWidget(
        id: id,
        type: t,
        title: '摇杆',
        pubTopic: 'demo/car/joy',
        payload: '{"x":{x},"y":{y}}',
        w: 336,
        h: 184,
        heightLevel: 4,
        colSpan: 4,
        span: 2,
        color: 0xFFAB47BC,
      );
    case PanelWidgetType.dpad:
      return PanelWidget(
        id: id,
        type: t,
        title: '方向',
        pubTopic: 'demo/car/cmd',
        payload: 'UP|DOWN|LEFT|RIGHT|OK',
        payloadOff: 'STOP',
        w: 176,
        h: 180,
        heightLevel: 4,
        colSpan: 2,
        color: 0xFF26C6DA,
      );
    case PanelWidgetType.text:
      return PanelWidget(
        id: id,
        type: t,
        title: '',
        // 多数据拼接示例：直接引用两个主题
        text: '温度 {demo/sensor/temp}°C · 湿度 {demo/sensor/humi}%',
        fontSize: 14,
        w: 336,
        h: 44,
        heightLevel: 0,
        colSpan: 4,
        span: 2,
        color: 0xFF26C6DA,
      );
    case PanelWidgetType.gauge:
      return PanelWidget(
        id: id,
        type: t,
        title: '车速',
        topic: 'demo/car/speed',
        min: 0,
        max: 120,
        unit: 'km/h',
        decimals: 0,
        w: 168,
        h: 168,
        heightLevel: 4,
        colSpan: 2,
        color: 0xFF26C6DA,
      );
    case PanelWidgetType.camera:
      return PanelWidget(
        id: id,
        type: t,
        title: '前视摄像头',
        url: 'http://192.168.71.50/stream',
        w: 336,
        h: 200,
        heightLevel: 4,
        colSpan: 4,
        span: 2,
      );
    case PanelWidgetType.console:
      return PanelWidget(
        id: id,
        type: t,
        title: '调试台',
        w: 336,
        h: 200,
        heightLevel: 3,
        colSpan: 4,
        span: 2,
        color: 0xFFFFA726,
      );
    case PanelWidgetType.remote:
      return PanelWidget(
        id: id,
        type: t,
        title: '电视遥控',
        // 按键发到 ir/<节点>/cmd，payload 模板里 {code} 会被按键的红外编码替换
        pubTopic: 'ir/living/cmd',
        payload: '{"cmd":"send","code":"{code}"}',
        remoteCols: 3,
        remoteButtons: defaultRemoteButtons(),
        w: 336,
        h: 264,
        heightLevel: 4,
        colSpan: 4,
        span: 2,
        color: 0xFF26C6DA,
      );
    case PanelWidgetType.irBtn:
      return PanelWidget(
        id: id,
        type: t,
        title: '红外按钮',
        // 点一下把 irCode 发到 ir/<节点>/cmd；长按去学习并把码写回 irCode
        pubTopic: 'ir/living/cmd',
        payload: '{"cmd":"send","code":"{code}"}',
        irCode: '',
        w: 104,
        h: 76,
        heightLevel: 2,
        colSpan: 2,
        color: 0xFF26C6DA,
      );
  }
}

/// 每种控件「怎么填」的一句话提示，编辑器顶部显示
String widgetHint(PanelWidgetType t) {
  switch (t) {
    case PanelWidgetType.group:
      return '只是标题条，不订阅也不发送，用来给一组控件起名。';
    case PanelWidgetType.switcher:
      return '订阅状态主题显示开关状态，点一下往「发布主题」发 开启/关闭 内容。';
    case PanelWidgetType.button:
      return '点按发一次「发送内容」。想按住才发就切「按住模式」并填松开发送内容。';
    case PanelWidgetType.value:
      return '订阅一个主题，把内容按小数位显示成数值，可带单位。';
    case PanelWidgetType.chart:
      return '每条线一个主题 + 一个颜色，左边会出现同色的 Y 轴刻度，最多 4 条。';
    case PanelWidgetType.log:
      return '滚动显示收到的消息，可填关键字只显示关心的主题。';
    case PanelWidgetType.slider:
      return '拖动后按模板发消息，{v} 会被替换成当前数值。';
    case PanelWidgetType.indicator:
      return '按订阅值显示亮/灭，适合门磁、开关状态。';
    case PanelWidgetType.joystick:
      return '拖动发 {"x":..,"y":..}，也可以把 X / Y 拆成两个主题单独发。';
    case PanelWidgetType.dpad:
      return '按住方向键一直发对应指令，松手发「松开时发送」（遥控车填 STOP）。';
    case PanelWidgetType.text:
      return '文本里可以拼多个主题：{温度主题}°C、{主题:json路径}、{v.2} 保留两位小数。';
    case PanelWidgetType.gauge:
      return '指针式仪表，订阅一个数值显示车速/转速/电量；红区默认最后 20%。';
    case PanelWidgetType.camera:
      return '填摄像头的 MJPEG 地址（ESP32-CAM 一般是 http://IP/stream 或 :81/stream）。';
    case PanelWidgetType.console:
      return '日志 + 手动发布（原「调试」页功能都在这里）：可过滤、按时清理、直接发一条测试消息。';
    case PanelWidgetType.remote:
      return '红外遥控：按键网格。点一下发射该键已学的编码；**长按任意按键**直接进入学习，遥控器对准接收头按一下即绑定（灰色 = 还没学）。';
    case PanelWidgetType.irBtn:
      return '单个红外按钮：点一下发射已绑定的编码；长按进入学习，把遥控器对准接收头按一下即绑定。绑定/改码在编辑里也能做。';
  }
}
