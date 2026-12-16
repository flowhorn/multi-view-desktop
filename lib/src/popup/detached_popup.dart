import 'dart:io';
import 'dart:ui';

import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/services.dart';
import 'package:multiview_desktop/src/lifecycle/view_animator.dart';
import 'package:multiview_desktop/src/view_animation_config.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:multiview_desktop/src/multi_view_desktop.dart';
import 'package:multiview_desktop/src/view_root.dart' show globalRootState;

/// A non-activating floating popup independent of its owner's visibility.
///
/// Mount [view] with ViewAnchor, then call [present] after layout. The owner
/// still owns the popup's lifetime. Call [destroy] when removing the anchor.
final class DetachedPopup {
  DetachedPopup._(this.view, this.window, this._inset, this._radius);

  static const _channel = MethodChannel('multiview_desktop');

  /// Flutter view to mount in the application widget tree.
  final FlutterView view;

  /// Window operations such as dragging and querying the current display.
  final MultiViewDesktop window;
  final double _inset;
  final double _radius;
  int _revision = 0;
  bool _destroyed = false;
  bool _visible = false;
  bool _hidden = true;
  Brightness? _backdrop;
  Brightness? _windowsAcrylic;
  bool _windowsBlur = false;

  /// Create a hidden popup owned by the main window. The optional shape
  /// controls the macOS material and the X11 window mask in logical pixels.
  static Future<DetachedPopup> create({
    required Size size,
    double inset = 0,
    double cornerRadius = 0,
  }) async {
    if (!size.isFinite ||
        size.isEmpty ||
        !inset.isFinite ||
        inset < 0 ||
        !cornerRadius.isFinite ||
        cornerRadius < 0) {
      throw ArgumentError('Invalid popup dimensions');
    }
    final manager = globalRootState.manager;
    final id = await manager.createPopup(
      parentRealId: manager.mainRealViewId,
      detached: true,
      size: size,
    );
    try {
      final view = WidgetsBinding.instance.platformDispatcher.view(id: id);
      if (view == null) throw StateError('Popup view $id was not registered');
      final window = MultiViewDesktop.fromId(manager.realToShiftedId(id));
      window.setHasShadow(false);
      if (!Platform.isWindows) window.setAlwaysOnTop(true);
      return DetachedPopup._(view, window, inset, cornerRadius);
    } catch (_) {
      await manager.destroyPopup(id);
      rethrow;
    }
  }

  /// Show or resize without taking focus. Uses the same coordinates as
  /// setPhysicalBounds. Pass a brightness to enable a macOS desktop material.
  /// [windowsAcrylic] opts into a light or dark acrylic backdrop on Windows.
  /// [windowsBlur] requests untinted desktop blur for a Flutter-painted panel.
  /// Acrylic takes precedence. Unsupported systems retain a transparent host.
  /// [animation] animates changes to an already visible popup. Initial shows,
  /// reopens and platforms requesting reduced motion always position immediately.
  Future<void> present(
    Rect bounds, {
    Brightness? macOSBackdrop,
    Brightness? windowsAcrylic,
    bool windowsBlur = false,
    AnimationSettings? animation,
  }) async {
    if (_destroyed) throw StateError('Popup already destroyed');
    if (!bounds.isFinite || bounds.isEmpty) {
      throw ArgumentError.value(bounds, 'bounds');
    }
    _hidden = false;
    final revision = ++_revision;
    final id = view.viewId;
    final manager = globalRootState.manager;
    final wasVisible = _visible;
    if (!_visible ||
        (Platform.isMacOS && _backdrop != macOSBackdrop) ||
        (Platform.isWindows &&
            (_windowsAcrylic != windowsAcrylic || _windowsBlur != windowsBlur))) {
      _visible = false;
      await _channel.invokeMethod<void>(
        'configureDetachedPopup',
        <String, Object>{
          'viewId': id,
          'inset': _inset,
          'radius': _radius,
          if (Platform.isWindows) ...{
            'acrylic': windowsAcrylic != null,
            'blur': windowsBlur,
            'dark': windowsAcrylic == Brightness.dark,
          } else if (macOSBackdrop != null)
            'dark': macOSBackdrop == Brightness.dark,
        },
      );
      if (revision != _revision) {
        if (_hidden && !_destroyed) manager.hidePopup(id);
        return;
      }
      _backdrop = macOSBackdrop;
      _windowsAcrylic = windowsAcrylic;
      _windowsBlur = windowsBlur;
    }
    void apply(Rect frame) {
      if (Platform.isMacOS) {
        globalRootState.proxies.position.setPopupBounds(id, frame);
      } else {
        window.setPhysicalBounds(frame);
      }
    }

    final duration = animation?.duration ?? const Duration(milliseconds: 180);
    if (wasVisible &&
        animation != null &&
        duration > Duration.zero &&
        !WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations) {
      final start = Platform.isMacOS
          ? window.getBounds()
          : window.getPhysicalBounds();
      if (start != bounds && !start.isEmpty) {
        await ViewAnimator().animate(
          duration: duration,
          curve: animation.curve ?? Curves.easeOutCubic,
          fps: animation.fps,
          isCurrent: () => revision == _revision,
          onValue: (t) => apply(Rect.lerp(start, bounds, t)!),
        );
      }
    }
    if (revision != _revision) return;
    apply(bounds);
    if (!_visible) {
      if (Platform.isLinux) await manager.showPopup(id, animate: false);
      if (Platform.isMacOS) window.setOpacity(1);
    }
    if (revision == _revision) _visible = true;
  }

  /// Hide without losing the mounted view.
  void hide() {
    if (_destroyed) return;
    _revision++;
    _hidden = true;
    _visible = false;
    globalRootState.manager.hidePopup(view.viewId);
  }

  /// Release the native popup and its view. Safe to call more than once.
  Future<void> destroy() async {
    if (_destroyed) return;
    _destroyed = true;
    _revision++;
    await globalRootState.manager.destroyPopup(view.viewId);
  }
}
