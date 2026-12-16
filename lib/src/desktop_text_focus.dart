import 'dart:io';

import 'package:flutter/services.dart';

/// An opaque identity for a focused, non-password text control and its window.
///
/// Capturing a new target invalidates the previous one. These calls never
/// activate a window, change the selection, or request the text of the field.
/// Moving the caret within the same control does not change its identity.
final class DesktopTextFocus {
  const DesktopTextFocus._(this._token);

  static const _channel = MethodChannel('multiview_desktop');
  final int _token;

  /// Returns null on unsupported platforms or when access is unavailable.
  static Future<DesktopTextFocus?> capture() async {
    if (!Platform.isMacOS && !Platform.isWindows) return null;
    final token = await _channel.invokeMethod<int>('captureTextFocus');
    return token == null ? null : DesktopTextFocus._(token);
  }

  /// Whether this window and control still have keyboard focus.
  Future<bool> matches() async =>
      await _channel.invokeMethod<bool>('matchesTextFocus', {
        'token': _token,
      }) ==
      true;
}
