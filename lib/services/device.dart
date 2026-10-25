import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';
import 'package:nfc_manager/nfc_manager_ios.dart';

/// NFC tank tags: we only need the tag's hardware UID.
class Nfc {
  static Future<bool> available() async {
    if (kIsWeb) return false;
    try {
      return await NfcManager.instance.checkAvailability() == NfcAvailability.enabled;
    } catch (_) {
      return false;
    }
  }

  /// Waits for one tag tap and returns its UID as upper-case hex, or null on timeout.
  static Future<String?> readTagId({String prompt = 'Hold the phone near the tank tag'}) async {
    final done = Completer<String?>();
    await NfcManager.instance.startSession(
      pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693},
      alertMessageIos: prompt,
      onDiscovered: (tag) async {
        final id = _uid(tag);
        await NfcManager.instance.stopSession(alertMessageIos: id == null ? null : 'Tag read');
        if (!done.isCompleted) done.complete(id);
      },
      onSessionErrorIos: (_) {
        if (!done.isCompleted) done.complete(null);
      },
    );
    return done.future.timeout(const Duration(seconds: 45), onTimeout: () async {
      await NfcManager.instance.stopSession();
      return null;
    });
  }

  static String? _uid(NfcTag tag) {
    final bytes = defaultTargetPlatform == TargetPlatform.android
        ? NfcTagAndroid.from(tag)?.id
        : MiFareIos.from(tag)?.identifier ??
            Iso7816Ios.from(tag)?.identifier ??
            Iso15693Ios.from(tag)?.identifier ??
            FeliCaIos.from(tag)?.currentIDm;
    if (bytes == null) return null;
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':').toUpperCase();
  }
}

class Gps {
  /// Current position, asking for permission if needed. Null when denied/unavailable.
  static Future<Position?> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
      return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
    } catch (_) {
      return null;
    }
  }

  static Stream<Position> track() => Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 50));
}

class MeterPhoto {
  /// Takes a small JPEG of the meter and returns it base64-encoded (≈30–60 KB).
  static Future<String?> take() async {
    final x = await ImagePicker().pickImage(
      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
      maxWidth: 800,
      imageQuality: 45,
    );
    if (x == null) return null;
    return base64Encode(await x.readAsBytes());
  }
}
