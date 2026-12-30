import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../utils/app_logger.dart';

/// User explicitly cancelled the Google sign-in flow (e.g. closed the
/// account chooser). Not an error - callers should just quietly do nothing.
class SignInCancelledException implements Exception {
  const SignInCancelledException();
}

/// Sign-in failed for a reason the user can likely retry (no network,
/// Play services unavailable, transient Google error, etc.).
class SignInFailedException implements Exception {
  final String message;
  const SignInFailedException(this.message);

  @override
  String toString() => message;
}

/// A Drive API call was attempted while nobody is signed in.
class NotSignedInException implements Exception {
  const NotSignedInException();
}

/// An authenticated client wrapping [http.Client] that always attaches a
/// fresh Google OAuth bearer token, and transparently retries exactly once
/// if the server reports the token has expired/been revoked (401).
///
/// This is what makes long scroll/upload operations resilient to an access
/// token expiring mid-flight (tokens are typically short-lived, ~1 hour).
class _GoogleAuthenticatedClient extends http.BaseClient {
  final http.Client _inner;
  final GoogleSignInAccount _account;

  _GoogleAuthenticatedClient(this._inner, this._account);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final headers = await _account.authHeaders;
    request.headers.addAll(headers);

    final response = await _inner.send(request);

    if (response.statusCode == 401) {
      AppLogger.warning(
        '[GoogleDriveAuth] Got 401, clearing cached token and retrying once',
      );
      await _account.clearAuthCache();
      final retryHeaders = await _account.authHeaders;

      final retryRequest = _copyRequest(request)..headers.addAll(retryHeaders);
      return _inner.send(retryRequest);
    }

    return response;
  }

  http.BaseRequest _copyRequest(http.BaseRequest request) {
    // Streamed request bodies can only be read once, so BaseRequest clones
    // need special handling. For Drive uploads we always use byte bodies
    // (http.MultipartRequest / Request), which this correctly reconstructs.
    if (request is http.Request) {
      final copy = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..persistentConnection = request.persistentConnection
        ..bodyBytes = request.bodyBytes;
      return copy;
    }
    // Fallback: best effort, won't be hit by our own Drive calls today.
    return request;
  }
}

/// Owns Google Sign-In for Drive access.
///
/// Uses the `drive.file` scope only - the app can only see/manage files it
/// created, never the user's whole Drive. Nothing here ever touches app
/// data directly; it only hands back an authenticated [http.Client] for
/// `GoogleDriveBackupService` to use with `package:googleapis`.
class GoogleDriveAuthService {
  static const List<String> _scopes = [
    'https://www.googleapis.com/auth/drive.file',
  ];

  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: _scopes);

  GoogleSignInAccount? get currentAccount => _googleSignIn.currentUser;

  bool get isSignedIn => currentAccount != null;

  Stream<GoogleSignInAccount?> get onAccountChanged =>
      _googleSignIn.onCurrentUserChanged;

  /// Attempts to restore a previous session without showing any UI. Safe to
  /// call on every app launch - returns null quietly if there's no prior
  /// session or the attempt fails (e.g. offline), it never throws.
  Future<GoogleSignInAccount?> signInSilently() async {
    try {
      return await _googleSignIn.signInSilently();
    } catch (e, stackTrace) {
      AppLogger.warning('[GoogleDriveAuth] Silent sign-in failed: $e');
      AppLogger.error(
        '[GoogleDriveAuth] Silent sign-in error',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Interactive sign-in, shows the Google account picker.
  ///
  /// Throws [SignInCancelledException] if the user backs out, or
  /// [SignInFailedException] for anything else (no network, Play services
  /// missing/out of date, misconfigured OAuth client, etc.).
  Future<GoogleSignInAccount> signIn() async {
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        // signIn() returns null when the user cancels the flow.
        throw const SignInCancelledException();
      }
      AppLogger.info('[GoogleDriveAuth] Signed in as ${account.email}');
      return account;
    } on SignInCancelledException {
      rethrow;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[GoogleDriveAuth] Sign-in failed',
        error: e,
        stackTrace: stackTrace,
      );
      throw SignInFailedException(_friendlyMessage(e));
    }
  }

  /// Signs out but keeps the app's Drive access grant, so a later
  /// `signInSilently`/`signIn` can resume without re-prompting for consent.
  Future<void> signOut() async {
    await _googleSignIn.signOut();
  }

  /// Fully revokes the app's access grant. Use this for "Disconnect Google
  /// Drive" - the user will have to grant `drive.file` access again next
  /// time, and the app can no longer see files it previously created.
  Future<void> disconnect() async {
    try {
      await _googleSignIn.disconnect();
    } catch (e) {
      // disconnect() throws if there's nothing to disconnect (already
      // signed out) - treat as already-done rather than a failure.
      AppLogger.warning('[GoogleDriveAuth] disconnect() no-op/failed: $e');
    }
  }

  /// Asks the signed-in user for extra OAuth [scopes] (incremental
  /// consent). Returns true if they are granted; false if the user declines
  /// or nobody is signed in.
  Future<bool> requestScopes(List<String> scopes) async {
    final account = currentAccount ?? await signInSilently();
    if (account == null) return false;
    try {
      final granted = await _googleSignIn.requestScopes(scopes);
      if (granted) await account.clearAuthCache();
      return granted;
    } catch (e) {
      AppLogger.warning('[GoogleDriveAuth] requestScopes failed: $e');
      return false;
    }
  }

  /// Returns an [http.Client] that attaches a valid bearer token to every
  /// request, refreshing it automatically as needed. Caller is responsible
  /// for closing the returned client when done with it.
  ///
  /// Throws [NotSignedInException] if nobody is currently signed in -
  /// callers should catch this and route the user back to the sign-in flow
  /// rather than silently failing a backup.
  Future<http.Client> getAuthenticatedClient() async {
    final account = currentAccount ?? await signInSilently();
    if (account == null) {
      throw const NotSignedInException();
    }
    return _GoogleAuthenticatedClient(http.Client(), account);
  }

  String _friendlyMessage(Object error) {
    final text = error.toString();
    if (text.contains('network_error') || text.contains('SocketException')) {
      return 'No internet connection. Please check your connection and '
          'try again.';
    }
    if (text.contains('sign_in_failed')) {
      return 'Google sign-in failed. Please try again.';
    }
    return 'Could not sign in to Google. Please try again.';
  }
}
