import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'style.dart';

class WindowControls extends StatefulWidget {
  const WindowControls({super.key});
  @override
  State<WindowControls> createState() => _WindowControlsState();
}

class _WindowControlsState extends State<WindowControls> with WindowListener {
  bool? maximized;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((value) {
      if (mounted && maximized == null) setState(() => maximized = value);
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => maximized = true);
  @override
  void onWindowUnmaximize() => setState(() => maximized = false);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final colors = context.colors;
    Widget button(IconData icon, String name, VoidCallback tap) => IconButton(
      onPressed: tap,
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(ContinuousRectangleBorder()),
        visualDensity: VisualDensity.standard,
        minimumSize: const WidgetStatePropertyAll(
          Size(46, kWindowCaptionHeight),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: WidgetStatePropertyAll(colors.onSurface),
      ).fadeHover(Theme.of(context).hoverColor, radius: 0),
      icon: Icon(icon, size: 16, semanticLabel: name),
    );
    return Row(
      key: const ValueKey('window-controls'),
      children: [
        button(
          Icons.horizontal_rule,
          t('最小化', 'Minimize'),
          windowManager.minimize,
        ),
        if (maximized == true)
          button(
            Icons.filter_none,
            t('还原', 'Restore', '還原'),
            windowManager.unmaximize,
          )
        else
          button(
            Icons.crop_square,
            t('最大化', 'Maximize'),
            windowManager.maximize,
          ),
        button(Icons.close, t('关闭', 'Close', '關閉'), windowManager.close),
      ],
    );
  }
}
