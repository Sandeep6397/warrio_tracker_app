import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'providers/theme_provider.dart';
import 'screens/auth/google_signin_gate_screen.dart';
import 'screens/product/product_details_screen.dart';
import 'services/auto_backup_service.dart';
import 'services/notification_service.dart';
import 'services/product_service_v2.dart';
import 'services/rating_service.dart';
import 'services/storage_manager.dart';
import 'utils/app_colors.dart';
import 'utils/app_logger.dart';
import 'utils/app_text_styles.dart';

// Global navigator key for handling notification taps
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() {
  runZonedGuarded<Future<void>>(
    () async {
      // Keep the native launch splash up until the sign-in gate knows
      // where to go (see GoogleSignInGateScreen).
      FlutterNativeSplash.preserve(
        widgetsBinding: WidgetsFlutterBinding.ensureInitialized(),
      );

      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);

      FlutterError.onError = (details) {
        AppLogger.error(
          'Flutter Error',
          error: details.exception,
          stackTrace: details.stack,
        );
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        AppLogger.error('Uncaught Error', error: error, stackTrace: stack);
        return true;
      };

      final themeProvider = ThemeProvider();
      await themeProvider.loadTheme();

      final prefs = await SharedPreferences.getInstance();
      final storageManager = StorageManager(prefs);
      final productService = ProductServiceV2(storageManager);

      // Opportunistically backs up to Google Drive after data changes when
      // the user has chosen "After every change" in Google Drive Backup
      // settings. No-op (cheap stream listener) otherwise.
      AutoBackupService(
        storageManager: storageManager,
        productService: productService,
      ).start();

      final notifications = NotificationService.instance;
      notifications.onProductTap = (productId) async {
        final product = await productService.getProduct(productId);
        if (product != null) {
          navigatorKey.currentState?.push(
            MaterialPageRoute(
              builder: (_) => ProductDetailsScreen(product: product),
            ),
          );
        }
      };
      await notifications.initialize();
      // Rebuild local reminders from persisted data on every launch.
      unawaited(productService.rescheduleReminders());

      runApp(
        MyApp(
          themeProvider: themeProvider,
          storageManager: storageManager,
          productService: productService,
        ),
      );
    },
    (error, stack) {
      AppLogger.error('Zone Error', error: error, stackTrace: stack);
    },
  );
}

class MyApp extends StatelessWidget {
  final ThemeProvider themeProvider;
  final StorageManager storageManager;
  final ProductServiceV2 productService;

  const MyApp({
    super.key,
    required this.themeProvider,
    required this.storageManager,
    required this.productService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<StorageManager>.value(value: storageManager),
        Provider<ProductServiceV2>.value(value: productService),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) => MaterialApp(
          title: 'Warrio Tracker',
          debugShowCheckedModeBanner: false,
          navigatorKey: navigatorKey,
          themeMode: themeProvider.themeMode,

          // Light Theme
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppColors.primary,
              primary: AppColors.primary,
              secondary: AppColors.secondary,
              surface: AppColors.surface,
              onSurface: AppColors.textPrimary,
              onSurfaceVariant: AppColors.textSecondary,
              surfaceContainerLowest: AppColors.surface,
              surfaceContainerLow: AppColors.background,
              surfaceContainer: AppColors.surfaceVariant,
              surfaceContainerHigh: AppColors.surfaceVariant,
              surfaceContainerHighest: AppColors.border,
              outlineVariant: AppColors.border,
              error: AppColors.error,
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: AppColors.background,
            cardColor: AppColors.surface,
            dividerColor: AppColors.border,
            textTheme: const TextTheme(
              displayLarge: TextStyle(fontFamily: 'Poppins'),
              displayMedium: TextStyle(fontFamily: 'Poppins'),
              displaySmall: TextStyle(fontFamily: 'Poppins'),
              headlineLarge: TextStyle(fontFamily: 'Poppins'),
              headlineMedium: TextStyle(fontFamily: 'Poppins'),
              headlineSmall: TextStyle(fontFamily: 'Poppins'),
              titleLarge: TextStyle(fontFamily: 'Poppins'),
              titleMedium: TextStyle(fontFamily: 'Poppins'),
              titleSmall: TextStyle(fontFamily: 'Poppins'),
              bodyLarge: TextStyle(fontFamily: 'Poppins'),
              bodyMedium: TextStyle(fontFamily: 'Poppins'),
              bodySmall: TextStyle(fontFamily: 'Poppins'),
              labelLarge: TextStyle(fontFamily: 'Poppins'),
              labelMedium: TextStyle(fontFamily: 'Poppins'),
              labelSmall: TextStyle(fontFamily: 'Poppins'),
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              centerTitle: true,
              titleTextStyle: AppTextStyles.h3.copyWith(color: Colors.white),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: AppColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          // Dark Theme
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppColors.primary,
              primary: AppColors.primaryOnDark,
              onPrimary: Colors.white,
              secondary: AppColors.accentOnDark,
              surface: AppColors.surfaceDark,
              onSurface: AppColors.textPrimaryDark,
              onSurfaceVariant: AppColors.textSecondaryDark,
              surfaceContainerLowest: AppColors.backgroundDark,
              surfaceContainerLow: AppColors.surfaceDark,
              surfaceContainer: AppColors.surfaceDark,
              surfaceContainerHigh: AppColors.surfaceVariantDark,
              surfaceContainerHighest: AppColors.surfaceVariantDark,
              outlineVariant: AppColors.borderDark,
              error: AppColors.errorDark,
              brightness: Brightness.dark,
            ),
            scaffoldBackgroundColor: AppColors.backgroundDark,
            cardColor: AppColors.surfaceDark,
            dividerColor: AppColors.borderDark,
            textTheme: const TextTheme(
              displayLarge: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              displayMedium: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              displaySmall: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              headlineLarge: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              headlineMedium: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              headlineSmall: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              titleLarge: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              titleMedium: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              titleSmall: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              bodyLarge: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              bodyMedium: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              bodySmall: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textSecondaryDark,
              ),
              labelLarge: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              labelMedium: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textPrimaryDark,
              ),
              labelSmall: TextStyle(
                fontFamily: 'Poppins',
                color: AppColors.textSecondaryDark,
              ),
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: AppColors.surfaceDark,
              foregroundColor: AppColors.textPrimaryDark,
              elevation: 0,
              centerTitle: true,
              titleTextStyle: AppTextStyles.h3.copyWith(
                color: AppColors.textPrimaryDark,
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: AppColors.surfaceDark,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryOnDark,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          home: const AppInitializer(),
        ),
      ),
    );
  }
}

/// App entry point: always starts with the mandatory Google Sign-In gate.
/// (The feature walkthrough now lives after sign-in — see
/// GoogleSignInGateScreen / OnboardingScreen.)
class AppInitializer extends StatefulWidget {
  const AppInitializer({super.key});

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  @override
  void initState() {
    super.initState();
    _checkAndShowRatingPrompt();
  }

  Future<void> _checkAndShowRatingPrompt() async {
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    final ratingService = RatingService();
    if (await ratingService.shouldShowPrompt(currentVersion: '1.0.0')) {
      await ratingService.requestRating(currentVersion: '1.0.0');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const GoogleSignInGateScreen();
  }
}
