import 'package:flutter/material.dart';

import '../../utils/app_colors.dart';
import '../settings/data_ui.dart';
import 'policy_content.dart';

const String policyEffectiveDate = 'December 6, 2026';
const String policyLastUpdated = 'December 6, 2026';
const String policyContactEmail = 'warrio.warrantytracker@gmail.com';
const String policyDeveloperName = 'Sandeep Nayak';

/// A labelled point such as "Camera: To take photos of ...".
class PolicyPoint {
  final String? label;
  final String text;
  const PolicyPoint(this.text, {this.label});
}

/// A block of paragraphs and points (optionally under a sub-heading).
class PolicyBlock {
  final String? heading;
  final List<String> paragraphs;
  final List<PolicyPoint> points;
  final List<String> trailing;
  const PolicyBlock({
    this.heading,
    this.paragraphs = const [],
    this.points = const [],
    this.trailing = const [],
  });
}

class PolicySection {
  final String title;
  final List<PolicyBlock> blocks;
  final String? callout;
  const PolicySection(this.title, this.blocks, {this.callout});
}

enum PolicyDocument { privacy, terms }

/// Shared layout for the Privacy Policy and Terms of Service screens.
class PolicyDocumentView extends StatefulWidget {
  final PolicyDocument document;

  const PolicyDocumentView({super.key, required this.document});

  @override
  State<PolicyDocumentView> createState() => _PolicyDocumentViewState();
}

class _PolicyDocumentViewState extends State<PolicyDocumentView> {
  final _scrollController = ScrollController();

  bool get _isPrivacy => widget.document == PolicyDocument.privacy;
  List<PolicySection> get _sections =>
      _isPrivacy ? privacyPolicySections : termsOfServiceSections;
  String get _docName => _isPrivacy ? 'Privacy Policy' : 'Terms of Service';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = DataUi(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(ui),
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  for (var i = 0; i < _sections.length; i++) ...[
                    _buildSection(ui, i),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(DataUi ui) {
    final scheme = ui.scheme;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Material(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.maybePop(context),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(
                      Icons.arrow_back_rounded,
                      size: 18,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _docName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Last updated: $policyLastUpdated',
                      style: ui.caption(11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSection(DataUi ui, int index) {
    final section = _sections[index];
    final body = TextStyle(fontSize: 13, height: 1.55, color: ui.sub);
    final strong = body.copyWith(
      fontWeight: FontWeight.w700,
      color: ui.scheme.onSurface,
    );

    Widget bullet(PolicyPoint p) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 8, right: 10),
            decoration: BoxDecoration(color: ui.brand, shape: BoxShape.circle),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  if (p.label != null)
                    TextSpan(text: '${p.label}: ', style: strong),
                  TextSpan(text: p.text),
                ],
              ),
              style: body,
            ),
          ),
        ],
      ),
    );

    final children = <Widget>[];
    for (final block in section.blocks) {
      if (block.heading != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(block.heading!, style: ui.title(12.5)),
          ),
        );
      }
      for (final p in block.paragraphs) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(p, style: body),
          ),
        );
      }
      children.addAll(block.points.map(bullet));
      for (final p in block.trailing) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(p, style: body),
          ),
        );
      }
    }
    if (section.callout != null) {
      children.add(
        Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ui.emerald.withValues(alpha: ui.isDark ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ui.emerald.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 16, color: ui.emerald),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  section.callout!,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: ui.isDark
                        ? AppColors.successDark
                        : const Color(0xFF064E3B),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ui.card(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: ui.accentBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: ui.accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(section.title, style: ui.title(15))),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}
