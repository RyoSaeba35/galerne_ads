# galerne_ads

Shared ads for Galerne Studio apps (Kotoba, Fidèle, Mots Fléchés...).
UMP consent, LevelPlay mediation, house ads as fallback, and family devices
(Papa, Ryo) that get house ads only (LevelPlay never starts) under the `test` key.

## Use

`pubspec.yaml` of the app (repo next to the app in `~/code/RyoSaeba35/`):

```yaml
dependencies:
  galerne_ads:
    path: ../galerne_ads
    # or, once pushed to GitHub:
    # git: { url: git@github.com:RyoSaeba35/galerne_ads.git, ref: main }
```

```dart
import 'package:galerne_ads/galerne_ads.dart';

// Startup (shows the consent form if needed)
await Ads.init(const AdsConfig(
  houseAdsAppKey: 'motsfleches',
  androidAppKey: '...',
  androidBannerId: '...',
  androidInterstitialId: '...',
  androidRewardedId: '...',
));

// Banner
const AdBanner()                 // adaptive (50-90 dp)
const AdBanner(adaptive: false)  // fixed 320x50, for game screens
const AdBanner(square: true)     // 300x250 (LevelPlay MREC, house 'square' ads)

// Level finished (shows an interstitial every `interstitialEvery` levels)
await Ads.interstitial.onLevelComplete(context);
// or in two steps: countLevel() when the level ends, showIfDue(context) later

// Rewarded
if (await Ads.rewarded.show(context)) giveHint();

// Settings
if (await Ads.privacyOptionsRequired) Ads.showPrivacyOptions();
```

Family devices: Android uses the advertising ID, iOS the vendor ID (IDFV).
Read it with `Ads.deviceId` (each app shows it somewhere hidden), then add it
to `AdsConfig.defaultFamilyIds`.

iOS tracking prompt (App Tracking Transparency): pass
`requestTracking: true` in AdsConfig and add NSUserTrackingUsageDescription to
the app's Info.plist. The prompt shows after the consent form, on every iPhone.

Testing house ads only on any device:

```bash
flutter run --dart-define=FORCE_HOUSE_ADS=true
```

## Moving Kotoba to it

1. Add the dependency, delete `lib/services/ad_helper.dart`, `interstitial_ad_service.dart`,
   `rewarded_ad_service.dart`, `lib/widgets/banner_ad_widget.dart`, `lib/house_ads/`.
2. In the splash: replace `_initializeConsent()` + `AdHelper.initialize()` + `loadAd()` calls
   with `await Ads.init(AdsConfig(houseAdsAppKey: 'kotoba', androidAppKey: '28fdc0255', ...))`.
3. `BannerAdWidget()` → `AdBanner()`.
4. `InterstitialAdService().incrementCounter()` → `Ads.interstitial.countLevel()`,
   `showAdIfReady()` → `Ads.interstitial.showIfDue(context)` (`interstitialEvery: 5`).
5. `RewardedAdService().showAdForHint()` → `Ads.rewarded.show(context)`.

The interstitial counter key changes, so each player's count restarts once.
