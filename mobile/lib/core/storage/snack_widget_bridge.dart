import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract class SnackWidgetBridge {
  Future<String?> read();
  Future<void> write(String snapshot);
  Future<void> clear();
}

class IosSnackWidgetBridge implements SnackWidgetBridge {
  const IosSnackWidgetBridge();

  static const _channel = MethodChannel(
    'com.morethanhuman.curitalk/snack_widget',
  );

  bool get _supported => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<String?> read() => _supported
      ? _channel.invokeMethod<String>('read')
      : Future<String?>.value();

  @override
  Future<void> write(String snapshot) => _supported
      ? _channel.invokeMethod<void>('write', snapshot)
      : Future<void>.value();

  @override
  Future<void> clear() =>
      _supported ? _channel.invokeMethod<void>('clear') : Future<void>.value();
}

class AndroidSnackWidgetBridge implements SnackWidgetBridge {
  const AndroidSnackWidgetBridge();
  static const channel = MethodChannel(
    'com.morethanhuman.curitalk/snack_widget',
  );
  @override
  Future<String?> read() => channel.invokeMethod<String>('read');
  @override
  Future<void> write(String snapshot) =>
      throw UnsupportedError('Use native commands');
  @override
  Future<void> clear() => channel.invokeMethod<void>('clear');
  Future<Map<String, dynamic>> command(
    Map<String, dynamic> current,
    String type, [
    Map<String, dynamic> fields = const {},
  ]) async {
    final id = List.generate(24, (_) => Random.secure().nextInt(256)).join('-');
    final raw = await channel.invokeMethod<String>(
      'command',
      jsonEncode({
        'type': type,
        'generation': current['generation'],
        'revision': current['revision'],
        'command_id': id,
        ...fields,
      }),
    );
    final snapshot = jsonDecode(raw!) as Map<String, dynamic>;
    return {...snapshot, '_applied': snapshot['last_command'] == id};
  }
}

final snackWidgetBridgeProvider = Provider<SnackWidgetBridge>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const AndroidSnackWidgetBridge()
      : const IosSnackWidgetBridge(),
);
