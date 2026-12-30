import 'package:flutter/material.dart';

import 'policy_document_view.dart';

/// Terms of Service screen.
class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PolicyDocumentView(document: PolicyDocument.terms);
  }
}
