import 'dart:async';
import 'package:flutter/material.dart';
import 'package:unity_levelplay_mediation/unity_levelplay_mediation.dart';
import 'ads.dart';
import 'log.dart';
import 'house_ads/house_ad_widgets.dart';
import 'house_ads/house_ads.dart';

/// Banner slot. If nothing has been shown after 30 s (e.g. the first banner
/// created at app launch got stuck), it rebuilds the banner from scratch,
/// as if the screen had been opened again.
class AdBanner extends StatefulWidget {
  const AdBanner({super.key, this.adaptive = true, this.square = false});

  /// Adaptive banners can be 50-90 dp tall. Set false for a fixed 320x50
  /// banner where vertical space is tight (game screens).
  final bool adaptive;

  /// 300x250 medium rectangle (LevelPlay MREC, house ads 'square'
  /// placement), for screens with free space. Ignores [adaptive].
  final bool square;

  @override
  State<AdBanner> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<AdBanner> {
  int _generation = 0;
  bool _shown = false;
  Timer? _healthCheck;

  @override
  void initState() {
    super.initState();
    _healthCheck = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || _shown) return;
      adLog('🔄 Banner still empty after 30s, rebuilding it');
      setState(() => _generation++);
    });
  }

  @override
  void dispose() {
    _healthCheck?.cancel();
    super.dispose();
  }

  void _onShown() {
    _shown = true;
    _healthCheck?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    return _BannerAdCore(
      key: ValueKey(_generation),
      onShown: _onShown,
      adaptive: widget.adaptive,
      square: widget.square,
    );
  }
}

/// Normal users: LevelPlay banner first, house banner if LevelPlay has no ad.
/// Family devices: house banner only (LevelPlay never starts for them).
class _BannerAdCore extends StatefulWidget {
  const _BannerAdCore({
    super.key,
    required this.onShown,
    required this.adaptive,
    required this.square,
  });

  final VoidCallback onShown;
  final bool adaptive;
  final bool square;

  @override
  State<_BannerAdCore> createState() => _BannerAdCoreState();
}

class _BannerAdCoreState extends State<_BannerAdCore> implements LevelPlayBannerAdViewListener {
  final GlobalKey<LevelPlayBannerAdViewState> _bannerKey = GlobalKey<LevelPlayBannerAdViewState>();

  LevelPlayAdSize? _adSize; // set once LevelPlay is ready: the banner view is built
  bool _levelPlayStarted = false;
  bool _levelPlayLoaded = false;
  bool _useHouseAd = false;
  Timer? _levelPlayWatchdog;
  Timer? _levelPlayRetry;

  // House ad retry: a new key remounts HouseAdBanner so it fetches again.
  int _houseAttempt = 0;
  Timer? _houseRetryTimer;
  static const Duration _houseRetryDelay = Duration(seconds: 15);

  @override
  void initState() {
    super.initState();
    adLog('📺 Banner created (house ads first: ${Ads.houseAdsFirst})');
    if (Ads.houseAdsFirst) {
      _useHouseAd = true;
      return;
    }
    _startLevelPlay();
    // Safety net: if LevelPlay neither loads nor fails in time, show a house ad.
    _levelPlayWatchdog = Timer(const Duration(seconds: 8), () {
      if (mounted && !_levelPlayLoaded && !_useHouseAd) {
        adLog('⏱️ LevelPlay banner silent after 8s, showing house ad');
        setState(() => _useHouseAd = true);
      }
    });
  }

  @override
  void dispose() {
    _levelPlayWatchdog?.cancel();
    _levelPlayRetry?.cancel();
    _houseRetryTimer?.cancel();
    super.dispose();
  }

  Future<void> _startLevelPlay() async {
    if (_levelPlayStarted) return;
    _levelPlayStarted = true;

    final ready = await Ads.whenReady;
    if (!mounted) return;
    if (!ready) {
      adLog('📺 LevelPlay unavailable, house banner only');
      setState(() => _useHouseAd = true);
      return;
    }

    LevelPlayAdSize? size;
    try {
      if (widget.square) {
        size = LevelPlayAdSize.MEDIUM_RECTANGLE;
      } else if (widget.adaptive) {
        size = await LevelPlayAdSize.createAdaptiveAdSize();
      }
    } catch (e) {
      adLog('⚠️ Adaptive banner size failed: $e');
    }
    if (!mounted) return;
    // The view loads its ad in onPlatformViewCreated.
    setState(() => _adSize = size ?? LevelPlayAdSize.BANNER);
  }

  // ── LevelPlay banner listener ─────────────────────────
  @override
  void onAdLoaded(LevelPlayAdInfo adInfo) {
    adLog('✅ LevelPlay banner loaded');
    _levelPlayRetry?.cancel();
    if (!mounted) return;
    setState(() {
      _levelPlayLoaded = true;
      _useHouseAd = false;
    });
    widget.onShown();
  }

  @override
  void onAdLoadFailed(LevelPlayAdError error) {
    adLog('❌ LevelPlay banner failed to load: $error');
    if (!mounted) return;
    setState(() {
      _levelPlayLoaded = false;
      _useHouseAd = true;
    });
    // Try LevelPlay again later; the house banner shows meanwhile.
    _levelPlayRetry?.cancel();
    _levelPlayRetry = Timer(const Duration(seconds: 30), () {
      if (mounted) _bannerKey.currentState?.loadAd();
    });
  }

  @override
  void onAdDisplayed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdDisplayFailed(LevelPlayAdInfo adInfo, LevelPlayAdError error) {
    adLog('❌ LevelPlay banner failed to display: $error');
  }

  @override
  void onAdClicked(LevelPlayAdInfo adInfo) {}

  @override
  void onAdExpanded(LevelPlayAdInfo adInfo) {}

  @override
  void onAdCollapsed(LevelPlayAdInfo adInfo) {}

  @override
  void onAdLeftApplication(LevelPlayAdInfo adInfo) {}

  // ── House banner ──────────────────────────────────────
  // House ad server returned nothing (or its image didn't load).
  void _onHouseNoAd() {
    adLog('🏠 House banner: no ad (attempt $_houseAttempt, app=${HouseAds.instance.appKey})');
    // Family devices never fall back to LevelPlay. Everyone: try the house ad again later instead of staying empty.
    _houseRetryTimer?.cancel();
    _houseRetryTimer = Timer(_houseRetryDelay, () {
      if (mounted) setState(() => _houseAttempt++);
    });
  }

  Widget _placeholder() {
    return Container(
      height: widget.square ? 250 : 50,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: const Text(
        'Publicité',
        style: TextStyle(color: Colors.grey, fontSize: 12),
      ),
    );
  }

  Widget _houseBanner() {
    return HouseAdBanner(
      key: ValueKey(_houseAttempt),
      placement: widget.square ? 'square' : 'banner',
      placeholder: _placeholder(),
      onNoAd: _onHouseNoAd,
      onLoaded: (ad) {
        adLog('🏠 House banner shown: ${ad.name} (#${ad.id})');
        widget.onShown();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = _adSize;

    // LevelPlay not started (or unavailable): house banner or placeholder.
    if (size == null) {
      return _useHouseAd ? _houseBanner() : _placeholder();
    }

    // The LevelPlay view stays in the tree so it can load and refresh;
    // until it has an ad, the house banner (or placeholder) covers it.
    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: size.width.toDouble(),
          height: size.height.toDouble(),
          child: LevelPlayBannerAdView(
            key: _bannerKey,
            adUnitId: Ads.config.bannerId,
            adSize: size,
            listener: this,
            onPlatformViewCreated: () => _bannerKey.currentState?.loadAd(),
          ),
        ),
        if (!_levelPlayLoaded)
          ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: _useHouseAd ? _houseBanner() : _placeholder(),
          ),
      ],
    );
  }
}
