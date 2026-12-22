import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:receive_sms/receive_sms.dart';

import 'api_client.dart';

class SmsMonitoringService {
  static const MethodChannel _permissionChannel =
      MethodChannel('com.paysentry.mobile/sms_permissions');

  final ReceiveSms _receiveSms = ReceiveSms();
  StreamSubscription<SmsMessage>? _subscription;

  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) {
      return false;
    }
    final result = await _receiveSms.requestPermission();
    return result.granted;
  }

  Future<bool> hasPermission() async {
    if (!Platform.isAndroid) {
      return false;
    }
    return await _permissionChannel.invokeMethod<bool>(
          'hasReceiveSmsPermission',
        ) ??
        false;
  }

  Future<bool> _requestNotificationPermission() async {
    if (!Platform.isAndroid) {
      return false;
    }
    return await _permissionChannel.invokeMethod<bool>(
          'requestNotificationPermission',
        ) ??
        false;
  }

  Future<bool> _hasNotificationPermission() async {
    if (!Platform.isAndroid) {
      return false;
    }
    return await _permissionChannel.invokeMethod<bool>(
          'hasNotificationPermission',
        ) ??
        false;
  }

  Future<void> start({
    required ApiClient apiClient,
    required void Function(Object error) onError,
    bool requestNotificationPermission = true,
  }) async {
    await stop();
    final notificationPermissionGranted = requestNotificationPermission
        ? await _requestNotificationPermission()
        : await _hasNotificationPermission();
    if (!notificationPermissionGranted) {
      throw StateError(
        'Allow notifications to keep SMS monitoring active in the background.',
      );
    }
    _subscription = _receiveSms.incomingSmsStream.listen(
      (message) {
        final content = message.body.trim();
        if (content.isEmpty) {
          return;
        }
        unawaited(_analyzeMessage(content, apiClient, onError));
      },
      onError: (Object error) => onError(error),
    );
    try {
      await _permissionChannel.invokeMethod<void>(
        'startSmsMonitoringService',
      );
    } on PlatformException {
      await _subscription?.cancel();
      _subscription = null;
      rethrow;
    } on MissingPluginException {
      await _subscription?.cancel();
      _subscription = null;
      rethrow;
    }
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    if (Platform.isAndroid) {
      await _permissionChannel.invokeMethod<void>(
        'stopSmsMonitoringService',
      );
    }
  }

  Future<void> _analyzeMessage(
    String content,
    ApiClient apiClient,
    void Function(Object error) onError,
  ) async {
    try {
      await apiClient.postMap(
        '/detections/sms',
        data: <String, dynamic>{'content': content, 'consentConfirmed': true},
      );
      for (final url in _extractUrls(content)) {
        await apiClient.postMap(
          '/detections/url',
          data: <String, dynamic>{'content': url},
        );
      }
    } catch (error) {
      onError(error);
    }
  }

  Iterable<String> _extractUrls(String content) {
    final matches = RegExp(
      r'\b(?:https?://|www\.)[^\s<>"\x27]+',
      caseSensitive: false,
    ).allMatches(content);
    return matches
        .map((match) => match.group(0)!)
        .map((url) => url.replaceFirst(RegExp(r'[.,!?;:)\]]+$'), ''))
        .where((url) => url.isNotEmpty)
        .map((url) =>
            url.toLowerCase().startsWith('www.') ? 'https://$url' : url);
  }
}
