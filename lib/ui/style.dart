import 'package:flutter/material.dart';
import '../media.dart';

const hoverDuration = Duration(milliseconds: 160);
const brandGreen = Color(0xff087d49);
const gap = SizedBox(width: 12, height: 12);
const space = SizedBox(width: 20, height: 20);
const heading = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);
const label = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);

// Fade only the hover layer. Pressed and keyboard-focus feedback stays native.
extension HoverStyle on ButtonStyle {
  ButtonStyle fadeHover(Color tint, {double radius = 10}) => copyWith(
    animationDuration: hoverDuration,
    overlayColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.hovered) ? Colors.transparent : null,
    ),
    backgroundBuilder: (context, states, child) => AnimatedContainer(
      duration: hoverDuration,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color:
            states.contains(WidgetState.hovered) &&
                !states.contains(WidgetState.disabled)
            ? tint
            : tint.withAlpha(0),
      ),
      child: child,
    ),
  );
}

class HoverField extends StatefulWidget {
  final Widget child;
  const HoverField({super.key, required this.child});
  @override
  State<HoverField> createState() => _HoverFieldState();
}

class _HoverFieldState extends State<HoverField> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hovered = true),
    onExit: (_) => setState(() => hovered = false),
    child: AnimatedContainer(
      duration: hoverDuration,
      curve: Curves.easeOut,
      foregroundDecoration: BoxDecoration(
        color: hovered
            ? Theme.of(context).hoverColor
            : Theme.of(context).hoverColor.withAlpha(0),
        borderRadius: BorderRadius.circular(9),
      ),
      child: widget.child,
    ),
  );
}

ThemeData theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors =
      ColorScheme.fromSeed(
        seedColor: brandGreen,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xff66dfa0) : brandGreen,
        onPrimary: dark ? const Color(0xff00381e) : Colors.white,
        surface: dark ? const Color(0xff1c2320) : Colors.white,
        surfaceContainerHigh: dark
            ? const Color(0xff1c2320)
            : Colors.white,
        onSurface: dark ? const Color(0xffeff6f1) : const Color(0xff192c23),
        onSurfaceVariant: dark
            ? const Color(0xffa7b6ae)
            : const Color(0xff607168),
        outlineVariant: dark
            ? const Color(0xff37443c)
            : const Color(0xffdce5df),
        surfaceContainerLow: dark
            ? const Color(0xff131915)
            : const Color(0xfff5f8f6),
      );
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(9),
    borderSide: BorderSide(color: colors.outlineVariant),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  final hover = dark ? const Color(0x0fffffff) : const Color(0x0a000000);
  return ThemeData(
    hoverColor: hover,
    fontFamily: 'PuHui',
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surfaceContainerLow,
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant,
      space: 1,
      thickness: 1,
    ),
    listTileTheme: ListTileThemeData(
      mouseCursor: WidgetStatePropertyAll(SystemMouseCursors.basic),
    ),
    switchTheme: SwitchThemeData(
      mouseCursor: WidgetStatePropertyAll(SystemMouseCursors.basic),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        iconSize: 19,
        foregroundColor: colors.onSurfaceVariant,
      ).fadeHover(hover, radius: 40),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(42, 42),
        textStyle: label,
      ).fadeHover(hover),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: BorderSide(color: colors.outlineVariant),
        foregroundColor: colors.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(40, 40),
        textStyle: label,
      ).fadeHover(hover),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: shape,
        textStyle: label,
      ).fadeHover(hover),
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 400),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      hoverColor: Colors.transparent,
      fillColor: colors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      border: outline,
      enabledBorder: outline,
      disabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
      hintStyle: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
    ),
  );
}

extension Words on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  Color get tint =>
      Color.alphaBlend(colors.primary.withValues(alpha: 0.08), colors.surface);
  TextStyle get small =>
      TextStyle(fontSize: 12, color: colors.onSurfaceVariant);
  String t(String cn, String en, [String? tw]) {
    final locale = Localizations.localeOf(this);
    if (locale.languageCode == 'en') return en;
    return locale.countryCode == 'TW' ? tw ?? cn : cn;
  }

  String actionName(ActionType a) => switch (a) {
    ActionType.convert => t('视频转码', 'Convert', '影片轉碼'),
    ActionType.compress => t('视频压缩', 'Compress', '影片壓縮'),
    ActionType.trim => t('片段剪辑', 'Trim', '片段剪輯'),
    ActionType.remux => t('转封装', 'Remux', '轉封裝'),
    ActionType.audio => t('提取音频', 'Audio', '擷取音訊'),
    ActionType.mute => t('去除声音', 'Mute', '移除聲音'),
    ActionType.gif => t('制作 GIF', 'Make GIF', '製作 GIF'),
    ActionType.frame => t('截取画面', 'Snapshot', '擷取畫面'),
  };
  String status(JobState status) => switch (status) {
    JobState.pending => t('等待中', 'Waiting'),
    JobState.resolving => t('解析中', 'Resolving'),
    JobState.running => t('处理中', 'Running', '處理中'),
    JobState.done => t('已完成', 'Done'),
    JobState.failed => t('失败', 'Failed', '失敗'),
    JobState.cancelled => t('已停止', 'Stopped'),
  };
  String problem(Problem p) => switch (p) {
    Problem.link => t(
      '请输入有效的 HTTP(S) 链接，每行一个。',
      'Enter one valid HTTP(S) URL per line.',
      '請輸入有效的 HTTP(S) 連結，每行一個。',
    ),
    Problem.page => t(
      '未找到可用媒体，请改用音视频直链或播放列表地址。',
      'No playable media found. Use a direct media or playlist URL.',
      '找不到可用媒體，請使用影音直連或播放清單網址。',
    ),
    Problem.network => t(
      '无法访问链接，请检查地址和网络。',
      'Cannot reach this URL. Check the link and network.',
      '無法存取連結，請檢查網址及網路。',
    ),
    Problem.time => t(
      '时间请填写秒数或 HH:MM:SS.sss',
      'Use seconds or HH:MM:SS.sss.',
      '請輸入秒數或 HH:MM:SS.sss',
    ),
    Problem.range => t(
      '请设置剪辑范围，结束时间应晚于开始时间。',
      'Choose a clip range with an end after the start.',
      '請設定剪輯範圍，結束時間應晚於開始時間。',
    ),
    Problem.name => t('文件名为空或包含非法字符。', 'Enter a valid filename.', '請輸入有效的檔名。'),
    Problem.size => t(
      '尺寸应为 2 至 16384 的整数，视频宽高请用偶数。',
      'Use 2–16384 pixels, even numbers for video.',
      '尺寸請輸入 2 至 16384 的整數，影片寬高請用偶數。',
    ),
    Problem.subtitle => t(
      '请检查字幕文件。网络输入仅支持外挂字幕。',
      'Check the subtitle file. Links only support external subtitles.',
      '請檢查字幕檔。網路輸入僅支援外掛字幕。',
    ),
    Problem.executable => t(
      '请在设置中指定可运行的 FFmpeg。',
      'Choose an FFmpeg executable in Settings.',
      '請在設定中選擇可執行的 FFmpeg。',
    ),
    Problem.output => t(
      '请检查输出目录和写入权限。',
      'Check the output folder and write access.',
      '請檢查輸出目錄和寫入權限。',
    ),
    Problem.process => t(
      'FFmpeg 处理失败，请查看日志。',
      'FFmpeg failed. See the log for details.',
      'FFmpeg 處理失敗，請查看日誌。',
    ),
    Problem.empty => t(
      '未输出有效文件，请检查输入和时间范围。',
      'Empty output. Check the input and time range.',
      '未產生有效檔案，請檢查輸入和時間範圍。',
    ),
    Problem.cancelled => status(JobState.cancelled),
  };
}

class Panel extends StatelessWidget {
  final Widget child;
  const Panel({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: context.colors.outlineVariant),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}

class Field extends StatelessWidget {
  final String title;
  final Widget child;
  const Field(this.title, this.child, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: context.small,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 7),
      if (child is TextField || child is TextFormField)
        HoverField(child: child)
      else
        child,
    ],
  );
}

class Choice<T> extends StatelessWidget {
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;
  const Choice(this.value, this.items, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => HoverField(
    child: InputDecorator(
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          menuMaxHeight: 360,
          dropdownColor: context.colors.surface,
          borderRadius: BorderRadius.circular(12),
          icon: Icon(
            Icons.expand_more_rounded,
            size: 18,
            color: context.colors.onSurfaceVariant,
          ),
          style: TextStyle(
            fontFamily: 'PuHui',
            fontSize: 13,
            color: context.colors.onSurface,
          ),
          items: items.entries
              .map(
                (entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(
                    entry.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    ),
  );
}

Widget rowOf(List<Widget> children) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    for (final (i, child) in children.indexed) ...[
      if (i != 0) gap,
      Expanded(child: child),
    ],
  ],
);

void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 430,
        content: Text(text),
        showCloseIcon: true,
      ),
    );
}
