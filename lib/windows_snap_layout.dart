import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Exposes a custom maximize/restore control to Windows Snap Layouts.
/// [buttonRect] selects the button in the child's logical coordinates.
/// Without it the entire child is the maximize control.
class WindowsSnapLayout extends SingleChildRenderObjectWidget {
  const WindowsSnapLayout({super.key, required super.child, this.buttonRect});

  final Rect Function(Size size)? buttonRect;

  @override
  RenderProxyBox createRenderObject(BuildContext context) =>
      _SnapRegion(View.of(context), buttonRect);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderProxyBox renderObject,
  ) {
    final region = renderObject as _SnapRegion;
    region.buttonRect = buttonRect;
    region.markNeedsPaint();
  }
}

class _SnapRegion extends RenderProxyBox {
  _SnapRegion(this.view, this.buttonRect);

  static const _channel = OptionalMethodChannel('multiview_desktop');
  static int _nextOwner = 0;
  final int _owner = ++_nextOwner;
  final FlutterView view;
  Rect Function(Size size)? buttonRect;
  Rect? _sent;

  void _report(Rect? rect) {
    if (_sent == rect) return;
    _sent = rect;
    _channel.invokeMethod<void>('setMaximizeButton', <String, Object>{
      'viewId': view.viewId,
      'owner': _owner,
      if (rect == null)
        'clear': true
      else ...{
        'left': rect.left.round(),
        'top': rect.top.round(),
        'right': rect.right.round(),
        'bottom': rect.bottom.round(),
      },
    });
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;
    final local = buttonRect?.call(size) ?? Offset.zero & size;
    final ratio = view.devicePixelRatio;
    _report(
      Rect.fromPoints(
        localToGlobal(local.topLeft) * ratio,
        localToGlobal(local.bottomRight) * ratio,
      ),
    );
  }

  @override
  void detach() {
    _report(null);
    super.detach();
  }
}
