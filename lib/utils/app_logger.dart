import 'package:logger/logger.dart';

/// Centralized logging utility for the application
/// Provides consistent logging across the app with proper formatting
/// Logs to the local console only
class AppLogger {
  static final Logger _logger = Logger(
    filter: ProductionFilter(), // Only log in debug mode by default
    printer: PrettyPrinter(
      methodCount: 2, // Number of method calls to be displayed
      errorMethodCount: 8, // Number of method calls if stacktrace is provided
      lineLength: 120, // Width of the output
      colors: true, // Colorful log messages
      printEmojis: true, // Print an emoji for each log message
      dateTimeFormat: DateTimeFormat
          .onlyTimeAndSinceStart, // Should each log print contain a timestamp
    ),
    level: Level.debug,
  );

  // Simple logger without stack trace for general use
  static final Logger _simpleLogger = Logger(
    printer: PrettyPrinter(
      methodCount: 0,
      printEmojis: true,
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
    ),
  );

  /// Log debug messages
  static void debug(String message, {dynamic data}) {
    _simpleLogger.d(message);
  }

  /// Log info messages
  static void info(String message, {dynamic data}) {
    _simpleLogger.i(message);
  }

  /// Log warning messages
  static void warning(String message, {dynamic data}) {
    _simpleLogger.w(message);
  }

  /// Log error messages with optional error object and stack trace
  static void error(
    String message, {
    dynamic error,
    StackTrace? stackTrace,
    dynamic data,
    bool fatal = false,
  }) {
    if (error != null && stackTrace != null) {
      _logger.e(message, error: error, stackTrace: stackTrace);
    } else if (error != null) {
      _logger.e(message, error: error);
    } else {
      _logger.e(message);
    }
  }

  /// Log fatal/critical errors
  static void fatal(String message, {dynamic error, StackTrace? stackTrace}) {
    if (error != null && stackTrace != null) {
      _logger.f(message, error: error, stackTrace: stackTrace);
    } else if (error != null) {
      _logger.f(message, error: error);
    } else {
      _logger.f(message);
    }
  }

  /// Log database related events
  static void database(String message, {dynamic data}) {
    _simpleLogger.i('💾 DATABASE: $message');
  }

  /// Log navigation events
  static void navigation(String message, {dynamic data}) {
    _simpleLogger.i('🧭 NAVIGATION: $message');
  }
}

/// Custom filter that only logs in debug mode
class ProductionFilter extends LogFilter {
  @override
  bool shouldLog(LogEvent event) {
    // In production, only log warnings and errors
    return event.level.index >= Level.warning.index;
  }
}
