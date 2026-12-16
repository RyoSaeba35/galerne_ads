import 'dart:async';
import 'dart:io';

import 'package:advertising_id/advertising_id.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import 'ads_config.dart';
import 'house_ads/house_ads.dart';
import 'interstitial.dart';
import 'log.dart';
import 'rewarded.dart';

/// Entry point. Normal users: LevelPlay first, house ads when LevelPlay has
/// no ad. Family devices, debug builds and FORCE_HOUSE_ADS: house ads only,
/// LevelPlay is never started (no AdMob, Unity or other paid ad).
class Ads {
  Ads._();

  static AdsConfig? _config;
  static AdsConfig get config {
    final c = _config;
    if (c == null) throw StateError('Call Ads.init() first');
    return c;
  }

  static bool _isFamilyDevice = false;
  static bool get isFamilyDevice => _isFamilyDevice;

  static String? _deviceId;

  /// The ID compared with [AdsConfig.familyAdvertisingIds]: the advertising
  /// ID on Android, the vendor ID (IDFV) on iOS. Show it somewhere hidden in
  /// the app (e.g. long press on the version) to add a new family device.
  static String? get deviceId => _deviceId;

  /// House ads only (family devices, debug builds, FORCE_HOUSE_ADS).
  static bool get houseAdsFirst => config.forceHouseAds || _isFamilyDevice || kDebugMode;

  static final Completer<bool> _ready = Completer<bool>();
  static final Completer<void> _started = Completer<void>();

  /// Completes as soon as the family check is done and house ads are set up,
  /// before the consent form and LevelPlay. House ads can show from here on.
  static Future<void> get whenStarted => _started.future;

  /// True once LevelPlay is initialized, false if it failed or isn't set up.
  static Future<bool> get whenReady => _ready.future;

  static final InterstitialAds interstitial = InterstitialAds.instance;
  static final RewardedAds rewarded = RewardedAds.instance;

  /// Call once at startup, before the first screen with ads.
  /// Shows the UMP consent form when required (max [consentTimeout]).
  static Future<void> init(
    AdsConfig config, {
    Duration consentTimeout = const Duration(seconds: 10),
  }) async {
    if (_config != null) return; // already started (e.g. splash retried)
    _config = config;
    // Local check only (the ID is compared on the device, never sent).
    await _detectFamilyDevice();

    // House ads first: they need no consent, so they can show right away
    // while the consent form and LevelPlay are still starting.
    HouseAds.instance.init(
      baseUrl: config.houseAdsBaseUrl,
      // Keep tester traffic out of the real house-ads stats.
      appKey: houseAdsFirst ? 'test' : config.houseAdsAppKey,
    );
    if (!_started.isCompleted) _started.complete();

    await _requestConsent().timeout(consentTimeout, onTimeout: () {});
    await _requestTracking();

    unawaited(_startLevelPlay());
    unawaited(interstitial.init());
    unawaited(rewarded.load());
    // ignore: avoid_print
    print('[ads] init (family device: $_isFamilyDevice, house ads only: $houseAdsFirst)');
  }

  /// Downloads house ad images so the first banner shows instantly.
  static Future<void> prefetchHouseAds(BuildContext context) async {
    for (final placement in const ['banner', 'interstitial']) {
      final ads = await HouseAds.instance.fetch(placement);
      for (final ad in ads) {
        if (!context.mounted) return;
        await precacheImage(NetworkImage(ad.imageUrl), context, onError: (_, _) {});
      }
    }
  }

  /// "Manage privacy choices" button in settings.
  static Future<void> showPrivacyOptions() {
    final done = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((_) => done.complete());
    return done.future;
  }

  /// Whether the settings screen must offer [showPrivacyOptions] (GDPR).
  static Future<bool> get privacyOptionsRequired async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  // ── Internals ──────────────────────────────────────────

  /// Apple's tracking prompt (iOS). Personalized ads only if the user allows.
  static Future<void> _requestTracking() async {
    if (!Platform.isIOS || !config.requestTracking) return;
    try {
      // iOS ignores the request unless the app is in the foreground.
      await _whenResumed();
      // Shows the prompt once; later calls return the saved choice at once.
      await AdvertisingId.id(true);
    } catch (e) {
      adLog('Tracking prompt failed: $e');
    }
  }

  static Future<void> _whenResumed() async {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      // Let the consent form finish closing before the system prompt.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      return;
    }
    final done = Completer<void>();
    final listener = AppLifecycleListener(onResume: () {
      if (!done.isCompleted) done.complete();
    });
    await done.future.timeout(const Duration(seconds: 30), onTimeout: () {});
    listener.dispose();
  }

  static Future<void> _requestConsent() {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        if (await ConsentInformation.instance.isConsentFormAvailable()) {
          ConsentForm.loadAndShowConsentFormIfRequired((_) {
            if (!done.isCompleted) done.complete();
          });
        } else if (!done.isCompleted) {
          done.complete();
        }
      },
      (error) {
        adLog('UMP error: ${error.message}');
        if (!done.isCompleted) done.complete();
      },
    );
    return done.future;
  }

  static Future<void> _detectFamilyDevice() async {
    try {
      // Android: advertising ID. iOS: vendor ID (IDFV), readable without the
      // tracking prompt and shared by all Galerne Studio apps on the device.
      final id = Platform.isAndroid
          ? await AdvertisingId.id(false)
          : Platform.isIOS
              ? (await DeviceInfoPlugin().iosInfo).identifierForVendor
              : null;
      if (id != null) {
        _deviceId = id.toLowerCase();
        _isFamilyDevice = config.familyAdvertisingIds.contains(_deviceId);
      }
    } catch (e) {
      adLog('Device ID lookup failed: $e');
    }
  }

  static Future<void> _startLevelPlay() async {
    if (houseAdsFirst) {
      adLog('LevelPlay skipped: family device or debug, house ads only');
      _complete(false);
      return;
    }
    final appKey = config.appKey;
    if (appKey == null || appKey.isEmpty) {
      adLog('LevelPlay: no app key for this platform, house ads only');
      _complete(false);
      return;
    }
    // Don't let ads wait forever if LevelPlay never answers.
    Future.delayed(const Duration(seconds: 15), () => _complete(false));
    try {
      final request = LevelPlayInitRequest.builder(appKey).build();
      await LevelPlay.init(initRequest: request, initListener: _InitListener());
    } catch (e) {
      adLog('LevelPlay init error: $e');
      _complete(false);
    }
  }

  static void _complete(bool ok) {
    if (!_ready.isCompleted) _ready.complete(ok);
  }
}

class _InitListener implements LevelPlayInitListener {
  @override
  void onInitSuccess(LevelPlayConfiguration configuration) {
    adLog('LevelPlay initialized');
    // Debug only: logcat lists each network adapter as VERIFIED or not.
    if (kDebugMode) LevelPlay.validateIntegration();
    Ads._complete(true);
  }

  @override
  void onInitFailed(LevelPlayInitError error) {
    adLog('LevelPlay init failed: $error');
    Ads._complete(false);
  }
}
