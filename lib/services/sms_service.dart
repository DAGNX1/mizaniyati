import 'package:flutter/services.dart';

class SmsMessage {
  final int id;
  final String address;
  final String body;
  final DateTime date;

  const SmsMessage({
    required this.id,
    required this.address,
    required this.body,
    required this.date,
  });

  String get key => 'sms-$id';
}

class SmsService {
  static const _channel = MethodChannel('mizaniyati/sms');

  Future<bool> checkPermission() async {
    try {
      return await _channel.invokeMethod<bool>('checkPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Permission to be woken when a message arrives (instant notices).
  Future<bool> checkReceive() async {
    try {
      return await _channel.invokeMethod<bool>('checkReceive') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<List<SmsMessage>> getInbox({
    int maxCount = 800,
    int sinceDays = 365,
  }) async {
    final since = DateTime.now()
        .subtract(Duration(days: sinceDays))
        .millisecondsSinceEpoch;
    final raw = await _channel.invokeMethod<List<dynamic>>('getSms', {
      'sinceMillis': since,
      'maxCount': maxCount,
    });
    final list = raw ?? const [];
    return list.map((e) {
      final m = Map<dynamic, dynamic>.from(e as Map);
      return SmsMessage(
        id: (m['id'] as num?)?.toInt() ?? 0,
        address: (m['address'] as String?) ?? '',
        body: (m['body'] as String?) ?? '',
        date: DateTime.fromMillisecondsSinceEpoch(
            (m['date'] as num?)?.toInt() ?? 0),
      );
    }).toList();
  }
}
