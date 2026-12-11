/// Shared ads for Galerne Studio apps.
///
///   await Ads.init(AdsConfig(...));        // once, at startup (shows UMP form)
///   const AdBanner()                       // banner slot
///   await Ads.interstitial.onLevelComplete(context)
///   final ok = await Ads.rewarded.show(context)
library;

export 'src/ads.dart' show Ads;
export 'src/ads_config.dart';
export 'src/banner.dart' show AdBanner;
export 'src/interstitial.dart' show InterstitialAds;
export 'src/rewarded.dart' show RewardedAds;
export 'src/house_ads/house_ads.dart' show HouseAds, HouseAd;
export 'src/house_ads/house_ad_widgets.dart' show HouseAdBanner, HouseAdLabel, showHouseInterstitial;
