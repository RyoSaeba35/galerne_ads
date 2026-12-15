import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';

import 'ads.dart';
import 'house_ads/house_ad_widgets.dart';
import 'log.dart';

/// Rewarded video (hints, extra lives...).
///
///   if (await Ads.rewarded.show(context)) grantReward();
class RewardedAds implements LevelPlayRewardedAdListener {
  RewardedAds._();
  static final RewardedAds instance = RewardedAds._();

  LevelPlayRewardedAd? _ad;
  Completer<bool>? _result;
  bool _earned = false;

  Future<void> load() async {
    if (Ads.config.rewardedId.isEmpty) return; // app without rewarded ads
    if (!await Ads.whenReady) return;
    _ad ??= LevelPlayRewardedAd(adUnitId: Ads.config.rewardedId)..setListener(this);
    _ad!.loadAd();
  }

  /// Shows an ad. Returns true if the user earned the reward.
  /// When no video is available a house ad is shown and the reward granted,
  /// so players are never stuck.
  Future<bool> show(BuildContext context) async {
    if (Ads.houseAdsFirst && context.mounted && await showHouseInterstitial(context)) return true;

    if (!await _isReady()) {
      unawaited(load());
      if (Ads.houseAdsFirst || !context.mounted) return false; // house ad already failed
      return showHouseInterstitial(context);
    }

    _result = Completer<bool>();
    _earned = false;
    _ad!.showAd();
    return _result!.future.timeout(const Duration(minutes: 3), onTimeout: () => _earned);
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

  void _finish(bool rewarded) {
    final r = _result;
    if (r != null && !r.isCompleted) r.complete(rewarded);
  }

  // ── LevelPlay listener ────────────────────────────────
  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) => adLog('rewarded loaded');

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    adLog('rewarded failed to load: $error');
    Future.delayed(const Duration(seconds: 30), load);
  }

  @override
  void onAdRewarded(LevelPlayReward reward, LevelPlayAdInfo adInfo) => _earned = true;

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdDisplayFailed(LevelPlayAdError error, LevelPlayAdInfo adInfo) {
    adLog('rewarded failed to show: $error');
    _finish(false);
    load();
  }

  @override
  void onAdClosed(LevelPlayAdInfo adInfo) {
    // Some networks send the reward just after closing: wait a moment.
    Future.delayed(const Duration(milliseconds: 500), () => _finish(_earned));
    load();
  }

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) {}

  @override
  void onAdInfoChanged(LevelPlayAdInfo adInfo) {}
}
