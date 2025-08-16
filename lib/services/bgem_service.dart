import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class BgemService {
  static const MethodChannel _bt = MethodChannel('bluetooth_service');

  // Server endpoints
  static const String _host = 'https://linktop.ltd';

  Future<String?> getDeviceSn() async {
    try {
      final sn = await _bt.invokeMethod<String>('getDeviceSN');
      return sn;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _getCachedLtk(String sn) async {
    final prefs = await SharedPreferences.getInstance();
    final ltk = prefs.getString('bgem_ltk_$sn');
    final leaseMs = prefs.getInt('bgem_lease_$sn');
    if (ltk != null && leaseMs != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now < leaseMs) return ltk;
    }
    return null;
  }

  Future<void> _cacheLtk(String sn, String ltk, int leaseSeconds) async {
    final prefs = await SharedPreferences.getInstance();
    final leaseMs = leaseSeconds * 1000;
    await prefs.setString('bgem_ltk_$sn', ltk);
    await prefs.setInt(
      'bgem_lease_$sn',
      DateTime.now().millisecondsSinceEpoch + leaseMs,
    );
  }

  // Register SN to obtain ltk
  Future<String?> ensureRegistered({
    required String sn,
    required String gender,
    required int age,
    required int height,
    required int weight,
    required bool familyHistory,
    required bool highCholesterol,
  }) async {
    final cached = await _getCachedLtk(sn);
    if (cached != null) return cached;

    final uri = Uri.parse('$_host/ppg/reg_psn').replace(
      queryParameters: {
        'sn': sn,
        // Clamp to demo ranges: age 1-115, height 120-300 cm, weight 30-200 kg
        'age': age.clamp(1, 115).toString(),
        'gender': gender == 'F' ? 'F' : 'M',
        'weight': weight.clamp(30, 200).toInt().toString(),
        'height': height.clamp(120, 300).toInt().toString(),
        'family_history': familyHistory ? '1' : '0',
        'high_cholesterol': highCholesterol ? '1' : '0',
      },
    );

    final headers = {
      'Content-Type': 'application/x-www-form-urlencoded',
      'Connection': 'close',
    };

    // Debug URL for verification
    // ignore: avoid_print
    print('BgemService.ensureRegistered URL: ${uri.toString()}');

    var resp = await http.post(uri, headers: headers, body: '');
    // ignore: avoid_print
    print(
      'BgemService.ensureRegistered: status=${resp.statusCode} body=${resp.body}',
    );
    if (resp.statusCode == 400 || resp.statusCode == 404) {
      // Fallback: some deployments require GET instead of POST
      try {
        final getResp = await http.get(uri, headers: headers);
        // ignore: avoid_print
        print(
          'BgemService.ensureRegistered (GET fallback): status=${getResp.statusCode} body=${getResp.body}',
        );
        resp = getResp;
      } catch (_) {}
    }

    if ((resp.statusCode == 400 || resp.statusCode == 405) &&
        uri.scheme == 'https') {
      // Second fallback: try HTTP instead of HTTPS (some staging gateways)
      final httpUri = Uri(
        scheme: 'http',
        host: 'linktop.ltd',
        path: '/ppg/reg_psn',
        queryParameters: {
          'sn': sn,
          'age': age.clamp(1, 115).toString(),
          'gender': gender == 'F' ? 'F' : 'M',
          'weight': weight.clamp(30, 200).toInt().toString(),
          'height': height.clamp(120, 300).toInt().toString(),
          'family_history': familyHistory ? '1' : '0',
          'high_cholesterol': highCholesterol ? '1' : '0',
        },
      );
      // ignore: avoid_print
      print('BgemService.ensureRegistered HTTP URL: ${httpUri.toString()}');
      try {
        final httpResp = await http.post(httpUri, headers: headers, body: '');
        // ignore: avoid_print
        print(
          'BgemService.ensureRegistered (HTTP): status=${httpResp.statusCode} body=${httpResp.body}',
        );
        resp = httpResp;
      } catch (_) {}
    }

    if (resp.statusCode == 400 || resp.statusCode == 405) {
      // Third fallback: send form-encoded fields in body instead of query
      final formUri = Uri.parse('$_host/ppg/reg_psn');
      final formHeaders = {
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'Connection': 'close',
      };
      final formBody =
          'sn=${Uri.encodeQueryComponent(sn)}'
          '&age=${Uri.encodeQueryComponent(age.clamp(1, 115).toString())}'
          '&gender=${Uri.encodeQueryComponent(gender == 'F' ? 'F' : 'M')}'
          '&weight=${Uri.encodeQueryComponent(weight.clamp(30, 200).toInt().toString())}'
          '&height=${Uri.encodeQueryComponent(height.clamp(120, 300).toInt().toString())}'
          '&family_history=${Uri.encodeQueryComponent(familyHistory ? '1' : '0')}'
          '&high_cholesterol=${Uri.encodeQueryComponent(highCholesterol ? '1' : '0')}';
      // ignore: avoid_print
      print('BgemService.ensureRegistered (FORM) URL: ${formUri.toString()}');
      // ignore: avoid_print
      print('BgemService.ensureRegistered (FORM) BODY: $formBody');
      try {
        final formResp = await http.post(
          formUri,
          headers: formHeaders,
          body: formBody,
        );
        // ignore: avoid_print
        print(
          'BgemService.ensureRegistered (FORM): status=${formResp.statusCode} body=${formResp.body}',
        );
        resp = formResp;
      } catch (_) {}
    }

    if (resp.statusCode == 200 && resp.body.isNotEmpty) {
      try {
        final jo = jsonDecode(resp.body) as Map<String, dynamic>;
        final state = (jo['state'] as num?)?.toInt();
        if (state == 0) {
          final ltk = jo['ltk'] as String?;
          final lease = (jo['lease'] as num?)?.toInt() ?? 0; // seconds
          if (ltk != null) {
            await _cacheLtk(sn, ltk, lease);
            return ltk;
          }
        } else {
          // ignore: avoid_print
          print('BgemService.ensureRegistered: server state=$state');
        }
      } catch (e) {
        // ignore: avoid_print
        print('BgemService.ensureRegistered: parse error $e');
      }
    }
    return null;
  }

  // Upload BGEM PPG
  Future<String?> uploadPpg({
    required String ltk,
    required bool fasting,
    required bool within2HrsMeal,
    required int start,
    required int end,
    required List<Map<String, dynamic>>
    packets, // {ppg: List<int>, timestamp: int}
    String? deviceModel,
    String? firmwareVersion,
  }) async {
    final uri = Uri.parse(
      '$_host/ppg/new_smp',
    ).replace(queryParameters: {'ltk': ltk});
    // Server expects timestamps as formatted seconds (like demo), not ms
    String fmtSec(int ms) => DateTime.fromMillisecondsSinceEpoch(
      ms,
    ).toIso8601String().split('T').last.split('.').first;
    final fmtStart = DateTime.fromMillisecondsSinceEpoch(
      start,
    ).toIso8601String().replaceFirst('T', ' ').split('.').first;
    final fmtEnd = DateTime.fromMillisecondsSinceEpoch(
      end,
    ).toIso8601String().replaceFirst('T', ' ').split('.').first;
    final body = {
      'fasting': fasting,
      'within2HrsMeal': within2HrsMeal,
      'start': fmtStart,
      'end': fmtEnd,
      'ppgData': packets
          .map(
            (p) => {
              'ppg': (p['ppg'] as List).map((e) => (e as num).toInt()).toList(),
              'timestamp': fmtSec((p['timestamp'] as num).toInt()),
            },
          )
          .toList(),
      if (deviceModel != null) 'deviceModel': deviceModel,
      if (deviceModel != null) 'firmwareVersion': firmwareVersion ?? 'unknown',
    };
    final jsonString = jsonEncode(body);
    final bytes = utf8.encode(jsonString);
    final resp = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Content-Length': bytes.length.toString(),
      },
      body: jsonString,
    );
    // Debug log
    // ignore: avoid_print
    print('BgemService.uploadPpg: status=${resp.statusCode} body=${resp.body}');
    if (resp.statusCode == 200 && resp.body.isNotEmpty) {
      final jo = jsonDecode(resp.body) as Map<String, dynamic>;
      final state = jo['state'] as int?;
      if (state == 0) {
        return jo['mid'] as String?;
      }
    }
    return null;
  }

  // Request computed result
  Future<Map<String, dynamic>?> requestResult(String mid) async {
    final uri = Uri.parse(
      '$_host/ppg/anr_smp',
    ).replace(queryParameters: {'mid': mid});
    final resp = await http.get(
      uri,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
    );
    // ignore: avoid_print
    print(
      'BgemService.requestResult: status=${resp.statusCode} body=${resp.body}',
    );
    if (resp.statusCode == 200 && resp.body.isNotEmpty) {
      try {
        final jo = jsonDecode(resp.body) as Map<String, dynamic>;
        if (jo.containsKey('data') && jo['data'] is Map) {
          return Map<String, dynamic>.from(jo['data'] as Map);
        }
        return jo;
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
