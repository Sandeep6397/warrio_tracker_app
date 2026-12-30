import 'package:flutter/material.dart';

import 'policy_document_view.dart';

/// Privacy Policy screen.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PolicyDocumentView(document: PolicyDocument.privacy);
  }
}
