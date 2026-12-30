import 'package:shared_preferences/shared_preferences.dart';
import 'package:in_app_review/in_app_review.dart';
import '../utils/app_logger.dart';

/// Service to manage app rating prompts for Android Play Store
///
/// Strategy:
/// - Show prompt after 3rd app launch OR after adding 5 products
/// - Don't show more than once per version
/// - Don't show again if user dismissed or rated
/// - Wait at least 7 days between prompts (if user said "later")
class RatingService {
  static const String _keyLaunchCount = 'app_launch_count';
  static const String _keyFirstLaunchDate = 'first_launch_date';
  static const String _keyLastPromptDate = 'last_rating_prompt_date';
  static const String _keyRatedVersion = 'rated_app_version';
  static const String _keyProductCount = 'product_count_for_rating';
  static const String _keyUserDecision = 'rating_user_decision';
  static const String _keyNeverAskAgain = 'rating_never_ask_again';

  // Thresholds
  static const int _minLaunchesBeforePrompt = 3;
  static const int _minProductsBeforePrompt = 5;
  static const int _daysBetweenPrompts = 7;
  static const int _daysBeforeFirstPrompt = 3; // Wait 3 days after first launch

  final InAppReview _inAppReview = InAppReview.instance;

  /// Call this on every app launch to increment launch count
  Future<void> recordAppLaunch() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Increment launch count
      final launchCount = (prefs.getInt(_keyLaunchCount) ?? 0) + 1;
      await prefs.setInt(_keyLaunchCount, launchCount);

      // Record first launch date if not set
      if (!prefs.containsKey(_keyFirstLaunchDate)) {
        await prefs.setInt(
          _keyFirstLaunchDate,
          DateTime.now().millisecondsSinceEpoch,
        );
        AppLogger.info('[RatingService] First app launch recorded');
      }

      AppLogger.info('[RatingService] App launch count: $launchCount');
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to record app launch',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Call this when user adds a new product
  Future<void> recordProductAdded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final productCount = (prefs.getInt(_keyProductCount) ?? 0) + 1;
      await prefs.setInt(_keyProductCount, productCount);

      AppLogger.info('[RatingService] Product count: $productCount');
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to record product added',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Check if we should show the rating prompt
  /// Call this at strategic moments (after app launch, after adding product)
  Future<bool> shouldShowPrompt({String currentVersion = '1.0.0'}) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Check if user said "Never ask again"
      final neverAskAgain = prefs.getBool(_keyNeverAskAgain) ?? false;
      if (neverAskAgain) {
        AppLogger.info('[RatingService] User opted out of rating prompts');
        return false;
      }

      // 2. Check if user already rated this version
      final ratedVersion = prefs.getString(_keyRatedVersion);
      if (ratedVersion == currentVersion) {
        AppLogger.info(
          '[RatingService] User already rated version $currentVersion',
        );
        return false;
      }

      // 3. Check if we've prompted too recently
      final lastPromptTimestamp = prefs.getInt(_keyLastPromptDate);
      if (lastPromptTimestamp != null) {
        final daysSinceLastPrompt = DateTime.now()
            .difference(
              DateTime.fromMillisecondsSinceEpoch(lastPromptTimestamp),
            )
            .inDays;
        if (daysSinceLastPrompt < _daysBetweenPrompts) {
          AppLogger.info(
            '[RatingService] Too soon since last prompt ($daysSinceLastPrompt days)',
          );
          return false;
        }
      }

      // 4. Check if app is new (less than 3 days since first launch)
      final firstLaunchTimestamp = prefs.getInt(_keyFirstLaunchDate);
      if (firstLaunchTimestamp != null) {
        final daysSinceFirstLaunch = DateTime.now()
            .difference(
              DateTime.fromMillisecondsSinceEpoch(firstLaunchTimestamp),
            )
            .inDays;
        if (daysSinceFirstLaunch < _daysBeforeFirstPrompt) {
          AppLogger.info(
            '[RatingService] App too new ($daysSinceFirstLaunch days)',
          );
          return false;
        }
      }

      // 5. Check if user has launched app enough times
      final launchCount = prefs.getInt(_keyLaunchCount) ?? 0;
      final productCount = prefs.getInt(_keyProductCount) ?? 0;

      final hasEnoughLaunches = launchCount >= _minLaunchesBeforePrompt;
      final hasEnoughProducts = productCount >= _minProductsBeforePrompt;

      if (hasEnoughLaunches || hasEnoughProducts) {
        AppLogger.info(
          '[RatingService] Conditions met: launches=$launchCount, products=$productCount',
        );
        return true;
      }

      AppLogger.info(
        '[RatingService] Not ready: launches=$launchCount/$_minLaunchesBeforePrompt, products=$productCount/$_minProductsBeforePrompt',
      );
      return false;
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to check if should show prompt',
        error: e,
        stackTrace: stack,
      );
      return false;
    }
  }

  /// Request the rating dialog
  /// This shows the native Google Play Store rating dialog
  Future<void> requestRating({String currentVersion = '1.0.0'}) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Check if available (Android 5.0+ with Google Play Services)
      final isAvailable = await _inAppReview.isAvailable();

      if (isAvailable) {
        AppLogger.info('[RatingService] Requesting in-app rating dialog');

        // Show native Play Store rating dialog
        await _inAppReview.requestReview();

        // Record that we showed the prompt
        await prefs.setInt(
          _keyLastPromptDate,
          DateTime.now().millisecondsSinceEpoch,
        );

        // Mark as rated (we can't know if they actually rated, but don't ask again this version)
        await prefs.setString(_keyRatedVersion, currentVersion);

        AppLogger.info('[RatingService] Rating dialog shown successfully');
      } else {
        AppLogger.warning(
          '[RatingService] In-app review not available, opening Play Store page',
        );
        // Fallback: Open Play Store page directly
        await openStorePage();
      }
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to request rating',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Open the Play Store page (fallback or manual action)
  /// For Android, the package name is automatically detected
  Future<void> openStorePage() async {
    try {
      AppLogger.info('[RatingService] Opening Play Store page');
      // For Android, appStoreId is optional - it auto-detects the package name
      await _inAppReview.openStoreListing();
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to open Play Store page',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Mark that user never wants to be asked again
  Future<void> setNeverAskAgain() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyNeverAskAgain, true);
      AppLogger.info('[RatingService] User opted out of future rating prompts');
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to set never ask again',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Reset all rating data (useful for testing)
  Future<void> resetRatingData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyLaunchCount);
      await prefs.remove(_keyFirstLaunchDate);
      await prefs.remove(_keyLastPromptDate);
      await prefs.remove(_keyRatedVersion);
      await prefs.remove(_keyProductCount);
      await prefs.remove(_keyUserDecision);
      await prefs.remove(_keyNeverAskAgain);
      AppLogger.info('[RatingService] Rating data reset');
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to reset rating data',
        error: e,
        stackTrace: stack,
      );
    }
  }

  /// Get current statistics (for debugging)
  Future<Map<String, dynamic>> getStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return {
        'launchCount': prefs.getInt(_keyLaunchCount) ?? 0,
        'productCount': prefs.getInt(_keyProductCount) ?? 0,
        'firstLaunchDate': prefs.getInt(_keyFirstLaunchDate) != null
            ? DateTime.fromMillisecondsSinceEpoch(
                prefs.getInt(_keyFirstLaunchDate)!,
              ).toString()
            : 'Not set',
        'lastPromptDate': prefs.getInt(_keyLastPromptDate) != null
            ? DateTime.fromMillisecondsSinceEpoch(
                prefs.getInt(_keyLastPromptDate)!,
              ).toString()
            : 'Never',
        'ratedVersion': prefs.getString(_keyRatedVersion) ?? 'Not rated',
        'neverAskAgain': prefs.getBool(_keyNeverAskAgain) ?? false,
      };
    } catch (e, stack) {
      AppLogger.error(
        '[RatingService] Failed to get stats',
        error: e,
        stackTrace: stack,
      );
      return {};
    }
  }
}
