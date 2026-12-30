import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:warrio_tracker/services/feedback_service.dart';

void main() {
  test('buildRawMessage encodes headers and UTF-8 body for Gmail', () {
    final raw = FeedbackService.buildRawMessage(
      to: 'a@b.com',
      subject: 'Feedback - Idée 💡',
      body: 'Love it 🤩\nLine two',
    );
    final mime = utf8.decode(base64Url.decode(raw));
    final parts = mime.split('\r\n\r\n');
    expect(parts[0], contains('To: a@b.com'));
    final subject = RegExp(
      r'Subject: =\?UTF-8\?B\?(.+)\?=',
    ).firstMatch(parts[0])!.group(1)!;
    expect(utf8.decode(base64.decode(subject)), 'Feedback - Idée 💡');
    final body = utf8.decode(base64.decode(parts[1].replaceAll('\r\n', '')));
    expect(body, 'Love it 🤩\nLine two');
  });
}
