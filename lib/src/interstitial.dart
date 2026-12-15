import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import 'ads.dart';
import 'house_ads/house_ad_widgets.dart';
import 'log.dart';

/// Full-screen ad every [AdsConfig.interstitialEvery] completed levels.
///
///   await Ads.interstitial.onLevelComplete(context); // count + show if due
///
/// Or in two steps, when the ad should wait for the next navigation:
///   await Ads.interstitial.countLevel();             // level finished
///   await Ads.interstitial.showIfDue(context);       // e.g. on "next level"
class InterstitialAds implements LevelPlayInterstitialAdListener {
  InterstitialAds._();
  static final InterstitialAds instance = InterstitialAds._();

  static const _counterKey = 'galerne_ads_interstitial_counter';

  LevelPlayInterstitialAd? _ad;
  Completer<void>? _showing;
  int _counter = 0;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _counter = prefs.getInt(_counterKey) ?? 0;
    await load();
  }

  Future<void> load() async {
    if (Ads.config.interstitialId.isEmpty) return; // app without interstitials
    if (!await Ads.whenReady) return;
    _ad ??= LevelPlayInterstitialAd(adUnitId: Ads.config.interstitialId)..setListener(this);
    _ad!.loadAd();
  }

  /// Counts a completed level and shows an ad when it's due.
  /// Returns when the ad (if any) is closed.
  Future<void> onLevelComplete(BuildContext context) async {
    await countLevel();
    if (context.mounted) await showIfDue(context);
  }

  /// Counts a completed level, without showing anything.
  Future<void> countLevel() async {
    _counter++;
    await _saveCounter();
  }

  /// Shows an ad if enough levels were completed since the last one.
  /// Returns when the ad (if any) is closed.
  Future<void> showIfDue(BuildContext context) async {
    if (_counter < Ads.config.interstitialEvery || !context.mounted) {
      adLog('interstitial: $_counter/${Ads.config.interstitialEvery}');
      return;
    }
    if (await _show(context)) {
      _counter = 0;
      await _saveCounter();
    }
  }

  Future<bool> _show(BuildContext context) async {
    // Family devices: house ads only (LevelPlay never starts for them).
    if (Ads.houseAdsFirst && context.mounted && await showHouseInterstitial(context)) return true;

    if (await _isReady()) {
      _showing = Completer<void>();
      _ad!.showAd();
      await _showing!.future.timeout(const Duration(minutes: 2), onTimeout: () {});
      return true;
    }

    unawaited(load());
    // Normal users: LevelPlay has no ad, show one of ours instead.
    if (!Ads.houseAdsFirst && context.mounted) return showHouseInterstitial(context);
    return false;
  }

  Future<bool> _isReady() async {
    final ad = _ad;
    if (ad == null) return false;
    try {
      return await ad.isAdReady();
    } catch (_) {
      return false;
    }
  }

  Future<void> _saveCounter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_counterKey, _counter);
  }

  void _finish() {
    final c = _showing;
    if (c != null && !c.isCompleted) c.complete();
  }

  // ── LevelPlay listener ────────────────────────────────
  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) => adLog('interstitial loaded');

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    adLog('interstitial failed to load: $error');
    Future.delayed(const Duration(seconds: 30), load);
  }

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) {
    adLog('interstitial failed to show: $error');
    _finish();
    load();
  }

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) {
    _finish();
    load();
  }

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) {}

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}
}
