import 'dart:convert';

import 'package:googleapis/gmail/v1.dart' as gmail;

import 'google_drive_auth_service.dart';

/// Thrown when the user doesn't grant the Gmail "send" permission.
class FeedbackPermissionDeniedException implements Exception {
  const FeedbackPermissionDeniedException();
  @override
  String toString() => 'Permission to send email was not granted.';
}

/// Sends feedback emails from the signed-in user's Gmail account using the
/// Gmail API (`gmail.send` scope - send only, no access to the inbox).
class FeedbackService {
  static const recipient = 'warrio.warrantytracker@gmail.com';

  final GoogleDriveAuthService _authService;

  FeedbackService({GoogleDriveAuthService? authService})
    : _authService = authService ?? GoogleDriveAuthService();

  Future<void> send({required String subject, required String body}) async {
    final granted = await _authService.requestScopes([
      gmail.GmailApi.gmailSendScope,
    ]);
    if (!granted) throw const FeedbackPermissionDeniedException();

    final client = await _authService.getAuthenticatedClient();
    try {
      final api = gmail.GmailApi(client);
      final raw = buildRawMessage(to: recipient, subject: subject, body: body);
      await api.users.messages.send(gmail.Message(raw: raw), 'me');
    } finally {
      client.close();
    }
  }

  /// Builds a base64url-encoded RFC 2822 message as required by the Gmail
  /// API. Subject and body are UTF-8 encoded so emoji/non-ASCII text survive.
  static String buildRawMessage({
    required String to,
    required String subject,
    required String body,
  }) {
    final encodedSubject = '=?UTF-8?B?${base64.encode(utf8.encode(subject))}?=';
    final bodyB64 = base64
        .encode(utf8.encode(body))
        .replaceAllMapped(RegExp('.{1,76}'), (m) => '${m[0]}\r\n');
    final mime = [
      'To: $to',
      'Subject: $encodedSubject',
      'MIME-Version: 1.0',
      'Content-Type: text/plain; charset=UTF-8',
      'Content-Transfer-Encoding: base64',
      '',
      bodyB64,
    ].join('\r\n');
    return base64Url.encode(utf8.encode(mime));
  }
}
