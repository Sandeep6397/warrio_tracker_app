import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../models/product_model.dart';
import '../../models/warranty_model.dart';
import '../../models/warranty_status.dart';
import '../../services/product_service_v2.dart';
import '../../utils/app_colors.dart';
import '../../widgets/app_image.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../product/product_details_screen.dart';

/// A product's primary warranty placed on its end date.
class _Expiry {
  final Product product;
  final Warranty warranty;
  final DateTime day;

  _Expiry(this.product, this.warranty)
    : day = DateTime(
        warranty.endDate.year,
        warranty.endDate.month,
        warranty.endDate.day,
      );

  WarrantyStatus get status => warranty.status;
}

/// Warranty calendar - visual monthly view of warranty expiration dates.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const _filters = <(String, WarrantyStatus?)>[
    ('All', null),
    ('Critical', WarrantyStatus.critical),
    ('Expiring', WarrantyStatus.expiring),
    ('Active', WarrantyStatus.active),
    ('Expired', WarrantyStatus.expired),
  ];

  static const _formats = <(CalendarFormat, String)>[
    (CalendarFormat.month, 'Month'),
    (CalendarFormat.twoWeeks, '2 Weeks'),
    (CalendarFormat.week, 'Week'),
  ];

  late DateTime _focusedDay;
  late DateTime _selectedDay;
  CalendarFormat _calendarFormat = CalendarFormat.month;
  WarrantyStatus? _statusFilter;
  List<_Expiry> _expiries = [];
  bool _isLoading = true;
  StreamSubscription<List<Product>>? _subscription;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedDay = now;
    _selectedDay = DateTime(now.year, now.month, now.day);
    _subscription = context.read<ProductServiceV2>().getProducts().listen((
      products,
    ) {
      final expiries = <_Expiry>[];
      for (final product in products) {
        // Show every warranty on this product, not just the single most
        // urgent one - a product can have several (e.g. manufacturer +
        // extended), and each has its own expiry date that belongs on
        // the calendar, matching what Notifications/Dashboard consider.
        for (final warranty in product.warranties) {
          if (warranty.isActive) {
            expiries.add(_Expiry(product, warranty));
          }
        }
      }
      expiries.sort((a, b) => a.day.compareTo(b.day));
      if (mounted) {
        setState(() {
          _expiries = expiries;
          _isLoading = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _brand => _isDark ? AppColors.primaryOnDark : AppColors.primary;
  Color get _accentText => _isDark ? AppColors.accentOnDark : AppColors.primary;
  Color get _subText =>
      _isDark ? AppColors.textSecondaryDark : AppColors.textSecondary;
  Color get _mutedText => AppColors.textMuted;

  List<_Expiry> get _filtered => _statusFilter == null
      ? _expiries
      : _expiries.where((e) => e.status == _statusFilter).toList();

  List<_Expiry> _expiriesOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return _filtered.where((e) => e.day == d).toList();
  }

  void _goToToday() {
    final now = DateTime.now();
    setState(() {
      _focusedDay = now;
      _selectedDay = DateTime(now.year, now.month, now.day);
    });
  }

  void _jumpTo(DateTime day) {
    setState(() {
      _focusedDay = day;
      _selectedDay = day;
    });
  }

  void _openProduct(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductDetailsScreen(product: product),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: _isLoading
            ? ShimmerLoading.list(
                itemCount: 5,
                itemBuilder: () => ShimmerLoading.productCard(context),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _buildTopBar(),
                  const SizedBox(height: 14),
                  _buildTitle(),
                  const SizedBox(height: 16),
                  _buildFilterChips(),
                  const SizedBox(height: 14),
                  _buildCalendarCard(),
                  const SizedBox(height: 20),
                  _buildSelectedDaySection(),
                  const SizedBox(height: 22),
                  _buildScheduledSection(),
                ],
              ),
      ),
    );
  }

  Widget _buildTopBar() {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Material(
          color: scheme.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.maybePop(context),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
        const Spacer(),
        Tooltip(
          message: 'Go to Today',
          child: Material(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _goToToday,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.today_rounded, size: 16, color: _accentText),
                    const SizedBox(width: 6),
                    Text(
                      'Today',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTitle() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EXPIRY SCHEDULE',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: _accentText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Warranty Calendar',
            style: TextStyle(
              fontSize: 26,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (label, status) in _filters) ...[
            Material(
              color: _statusFilter == status
                  ? _brand
                  : Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _statusFilter = status),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _statusFilter == status
                          ? Colors.transparent
                          : scheme.outlineVariant,
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _statusFilter == status ? Colors.white : _subText,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _buildCalendarCard() {
    final scheme = Theme.of(context).colorScheme;
    final monthCount = _filtered
        .where(
          (e) =>
              e.day.year == _focusedDay.year &&
              e.day.month == _focusedDay.month,
        )
        .length;
    final formatLabel = _formats.firstWhere((f) => f.$1 == _calendarFormat).$2;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: _isDark ? 0.2 : 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _monthArrow(Icons.chevron_left_rounded, 'Previous month', () {
                setState(() {
                  _focusedDay = _shift(-1);
                });
              }),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      DateFormat('MMMM yyyy').format(_focusedDay),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$monthCount expiring this month',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              _monthArrow(Icons.chevron_right_rounded, 'Next month', () {
                setState(() {
                  _focusedDay = _shift(1);
                });
              }),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            child: Material(
              color: _accentText.withValues(alpha: _isDark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  final i = _formats.indexWhere((f) => f.$1 == _calendarFormat);
                  setState(() {
                    _calendarFormat = _formats[(i + 1) % _formats.length].$1;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.view_agenda_outlined,
                        size: 12,
                        color: _accentText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$formatLabel view',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _accentText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TableCalendar<_Expiry>(
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: DateTime.utc(2035, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            calendarFormat: _calendarFormat,
            availableCalendarFormats: const {
              CalendarFormat.month: 'Month',
              CalendarFormat.twoWeeks: '2 Weeks',
              CalendarFormat.week: 'Week',
            },
            availableGestures: AvailableGestures.horizontalSwipe,
            headerVisible: false,
            rowHeight: 50,
            daysOfWeekHeight: 22,
            eventLoader: _expiriesOn,
            daysOfWeekStyle: DaysOfWeekStyle(
              dowTextFormatter: (date, locale) =>
                  DateFormat.E(locale).format(date).toUpperCase(),
              weekdayStyle: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: _mutedText,
              ),
              weekendStyle: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: _mutedText,
              ),
            ),
            calendarBuilders: CalendarBuilders<_Expiry>(
              defaultBuilder: (context, day, _) => _dayCell(day),
              todayBuilder: (context, day, _) => _dayCell(day, isToday: true),
              selectedBuilder: (context, day, _) =>
                  _dayCell(day, isSelected: true),
              outsideBuilder: (context, day, _) => _dayCell(day, outside: true),
              disabledBuilder: (context, day, _) =>
                  _dayCell(day, outside: true),
              markerBuilder: (context, day, events) => const SizedBox.shrink(),
            ),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = DateTime(
                  selectedDay.year,
                  selectedDay.month,
                  selectedDay.day,
                );
                _focusedDay = focusedDay;
              });
            },
            onFormatChanged: (format) {
              setState(() => _calendarFormat = format);
            },
            onPageChanged: (focusedDay) {
              setState(() => _focusedDay = focusedDay);
            },
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 6,
            children: [
              _legend(WarrantyStatus.critical, 'Critical (≤30d)'),
              _legend(WarrantyStatus.expiring, 'Expiring'),
              _legend(WarrantyStatus.active, 'Active'),
              _legend(WarrantyStatus.expired, 'Expired'),
            ],
          ),
        ],
      ),
    );
  }

  DateTime _shift(int delta) {
    final days = switch (_calendarFormat) {
      CalendarFormat.month => 0,
      CalendarFormat.twoWeeks => 14,
      CalendarFormat.week => 7,
    };
    if (days == 0) {
      return DateTime(_focusedDay.year, _focusedDay.month + delta, 1);
    }
    return _focusedDay.add(Duration(days: days * delta));
  }

  Widget _monthArrow(IconData icon, String label, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Icon(icon, size: 20, color: scheme.onSurface),
          ),
        ),
      ),
    );
  }

  Widget _dayCell(
    DateTime day, {
    bool isToday = false,
    bool isSelected = false,
    bool outside = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final items = _expiriesOn(day);
    final hasExpiry = items.isNotEmpty;
    final today = isToday || isSameDay(day, DateTime.now());

    final Color textColor;
    final FontWeight weight;
    if (isSelected) {
      textColor = Colors.white;
      weight = FontWeight.w800;
    } else if (outside) {
      textColor = _mutedText.withValues(alpha: 0.5);
      weight = FontWeight.w500;
    } else if (hasExpiry) {
      textColor = scheme.onSurface;
      weight = FontWeight.w700;
    } else {
      textColor = _subText;
      weight = FontWeight.w600;
    }

    return Container(
      margin: const EdgeInsets.all(2),
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        color: isSelected
            ? _brand
            : hasExpiry && !outside
            ? scheme.surfaceContainerHigh
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: isSelected
            ? null
            : today
            ? Border.all(color: _accentText.withValues(alpha: 0.6), width: 1.2)
            : hasExpiry && !outside
            ? Border.all(color: scheme.outlineVariant)
            : null,
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: _brand.withValues(alpha: 0.3),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${day.day}',
            style: TextStyle(
              fontSize: 12,
              height: 1,
              fontWeight: weight,
              color: textColor,
            ),
          ),
          if (today && !isSelected)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'TODAY',
                style: TextStyle(
                  fontSize: 7,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: _accentText,
                ),
              ),
            ),
          if (hasExpiry)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in items.take(3))
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white
                            : e.status.colorOf(context),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _legend(WarrantyStatus status, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: status.colorOf(context),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: _subText,
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, Widget trailing) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: _mutedText,
              ),
            ),
          ),
          trailing,
        ],
      ),
    );
  }

  Widget _buildSelectedDaySection() {
    final scheme = Theme.of(context).colorScheme;
    final items = _expiriesOn(_selectedDay);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(
          DateFormat('EEE, MMM d, y').format(_selectedDay),
          Text(
            '${items.length} ${items.length == 1 ? 'expiry' : 'expiries'}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _accentText,
            ),
          ),
        ),
        if (items.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: [
                Text(
                  'No warranty expiries on this date.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _subText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tap any highlighted date above to inspect scheduled expiries.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: _mutedText),
                ),
              ],
            ),
          )
        else
          for (final e in items) ...[
            _expiryCard(e),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _expiryCard(_Expiry e) {
    final scheme = Theme.of(context).colorScheme;
    final color = e.status.colorOf(context);
    final subtitle = [
      e.warranty.type,
      if ((e.warranty.provider ?? '').trim().isNotEmpty) e.warranty.provider!,
      if ((e.product.brand ?? '').trim().isNotEmpty) e.product.brand!,
    ].join(' · ');

    return Material(
      color: Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openProduct(e.product),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: color.withValues(alpha: 0.42),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.15),
                blurRadius: 18,
                spreadRadius: -4,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              _thumb(e.product, scheme),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            e.product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _badge(e),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$subtitle · Expires ${DateFormat('MMM d, y').format(e.day)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: _subText),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: _mutedText, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumb(Product product, ColorScheme scheme) {
    final fallback = Icon(product.category.icon, size: 22, color: _accentText);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 46,
        height: 46,
        color: _accentText.withValues(alpha: _isDark ? 0.14 : 0.08),
        alignment: Alignment.center,
        child: product.productImageUrl != null
            ? AppImage(
                imageUrl: product.productImageUrl!,
                width: 46,
                height: 46,
                fit: BoxFit.cover,
                placeholder: (context, url) => ShimmerLoading.shimmer(
                  context: context,
                  child: Container(
                    width: 46,
                    height: 46,
                    color: scheme.surfaceContainerHigh,
                  ),
                ),
                errorWidget: (context, url, error) => fallback,
              )
            : fallback,
      ),
    );
  }

  Widget _badge(_Expiry e) {
    final status = e.status;
    final color = status.colorOf(context);
    final days = e.warranty.daysRemaining;
    final text = days < 0
        ? 'EXPIRED'
        : days == 0
        ? 'TODAY'
        : '${days}D LEFT';
    final Color textColor = _isDark
        ? color
        : switch (status) {
            WarrantyStatus.critical => const Color(0xFFBE123C),
            WarrantyStatus.expiring => const Color(0xFFB45309),
            WarrantyStatus.active => const Color(0xFF047857),
            WarrantyStatus.expired => AppColors.textSecondary,
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: _isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildScheduledSection() {
    final scheme = Theme.of(context).colorScheme;
    final items = _filtered;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(
          'All Scheduled Expiries',
          Text(
            'Tap to jump',
            style: TextStyle(fontSize: 10, color: _mutedText),
          ),
        ),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _statusFilter == null
                  ? 'No warranties to show yet.'
                  : 'No warranties match this filter.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: _mutedText),
            ),
          ),
        for (final e in items) ...[
          Material(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _jumpTo(e.day),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSameDay(e.day, _selectedDay)
                        ? _accentText.withValues(alpha: 0.5)
                        : scheme.outlineVariant,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: e.status.colorOf(context),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          Text(
                            '${DateFormat('MMM d, y').format(e.day)} · ${e.warranty.type}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10, color: _subText),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _badge(e),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
