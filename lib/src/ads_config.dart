import 'dart:io';

/// Everything that differs between apps.
class AdsConfig {
  const AdsConfig({
    required this.houseAdsAppKey,
    this.houseAdsBaseUrl = 'https://ads.galernestudio.com',
    this.androidAppKey,
    this.androidBannerId = '',
    this.androidInterstitialId = '',
    this.androidRewardedId = '',
    this.iosAppKey,
    this.iosBannerId = '',
    this.iosInterstitialId = '',
    this.iosRewardedId = '',
    this.familyAdvertisingIds = defaultFamilyIds,
    this.interstitialEvery = 3,
    this.forceHouseAds = const bool.fromEnvironment('FORCE_HOUSE_ADS'),
    this.requestTracking = false,
  });

  /// Key of this app on the house ads server. Never change it once live,
  /// or the stats get split.
  final String houseAdsAppKey;
  final String houseAdsBaseUrl;

  /// LevelPlay app key per platform. Null = house ads only on that platform.
  /// Leave a format's ad unit empty if the app doesn't use it (e.g. banner only).
  final String? androidAppKey;
  final String androidBannerId;
  final String androidInterstitialId;
  final String androidRewardedId;
  final String? iosAppKey;
  final String iosBannerId;
  final String iosInterstitialId;
  final String iosRewardedId;

  /// Family devices: they get house ads only (LevelPlay never starts),
  /// counted under the 'test' key. Android: advertising ID (Settings >
  /// Google > Ads). iOS: vendor ID (IDFV), shown by Ads.deviceId. Lowercase.
  final List<String> familyAdvertisingIds;

  /// Show an interstitial after this many completed levels.
  final int interstitialEvery;

  /// Always house ads only (testing):
  ///   flutter run --dart-define=FORCE_HOUSE_ADS=true
  final bool forceHouseAds;

  /// iOS: show Apple's App Tracking Transparency prompt after the consent
  /// form, before LevelPlay starts. The app's Info.plist must contain
  /// NSUserTrackingUsageDescription. Shown on every iPhone, house-ads-only
  /// ones included (App Review installs look like TestFlight ones and must
  /// see the prompt). No effect on Android.
  final bool requestTracking;

  static const defaultFamilyIds = [
    'd871734c-4559-42b9-87ca-47b331736496', // Papa
    '7c48bae8-f2d1-499b-8dd8-f0af0eacf6e5', // Ryo
    '2885a86c-dbc7-4fe3-a1ed-5177e0776900', // Xiaomiao
    // iOS vendor IDs (IDFV): add family iPhones here, e.g. 'xxxxxxxx-...', // Xiaomiao iPhone
  ];

  String? get appKey => Platform.isIOS ? iosAppKey : androidAppKey;
  String get bannerId => Platform.isIOS ? iosBannerId : androidBannerId;
  String get interstitialId => Platform.isIOS ? iosInterstitialId : androidInterstitialId;
  String get rewardedId => Platform.isIOS ? iosRewardedId : androidRewardedId;
}
