import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/court_provider.dart';

class MatchFilter {
  final String status;     // 'all', 'open', 'full', 'completed'
  final String? courtId;
  final DateTime? dateFrom;
  final DateTime? dateTo;

  const MatchFilter({
    this.status = 'all',
    this.courtId,
    this.dateFrom,
    this.dateTo,
  });

  bool get isActive => status != 'all' || courtId != null || dateFrom != null;

  MatchFilter copyWith({
    String? status, String? courtId,
    DateTime? dateFrom, DateTime? dateTo, bool clearCourtId = false,
  }) => MatchFilter(
        status: status ?? this.status,
        courtId: clearCourtId ? null : (courtId ?? this.courtId),
        dateFrom: dateFrom ?? this.dateFrom,
        dateTo: dateTo ?? this.dateTo,
      );
}

class MatchFilterSheet extends StatefulWidget {
  final MatchFilter current;
  const MatchFilterSheet({super.key, required this.current});
  @override
  State<MatchFilterSheet> createState() => _MatchFilterSheetState();
}

class _MatchFilterSheetState extends State<MatchFilterSheet> {
  late MatchFilter _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.current;
    context.read<CourtProvider>().loadCourts();
  }

  @override
  Widget build(BuildContext context) {
    final courts = context.watch<CourtProvider>().courts;
    final fmt = DateFormat('d MMM yyyy');

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        Row(children: [
          const Text('Filter Matches',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                  color: ModernTheme.textPremiumDark)),
          const Spacer(),
          if (_filter.isActive)
            TextButton(
              onPressed: () {
                setState(() => _filter = const MatchFilter());
              },
              child: const Text('Clear all',
                  style: TextStyle(color: Colors.red, fontSize: 12)),
            ),
        ]),
        const SizedBox(height: 20),

        // Status filter
        const Text('Status', style: TextStyle(fontWeight: FontWeight.bold,
            color: ModernTheme.textPremiumDark, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final s in ['all', 'open', 'full', 'completed'])
            ChoiceChip(
              label: Text(s == 'all' ? 'All' : s[0].toUpperCase() + s.substring(1)),
              selected: _filter.status == s,
              selectedColor: ModernTheme.accentGreen.withValues(alpha: 0.2),
              onSelected: (_) => setState(() => _filter = _filter.copyWith(status: s)),
            ),
        ]),
        const SizedBox(height: 16),

        // Court filter
        const Text('Court', style: TextStyle(fontWeight: FontWeight.bold,
            color: ModernTheme.textPremiumDark, fontSize: 13)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          value: _filter.courtId,
          hint: const Text('Any court'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Any court')),
            ...courts.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name))),
          ],
          onChanged: (v) => setState(() =>
              _filter = v == null ? _filter.copyWith(clearCourtId: true) : _filter.copyWith(courtId: v)),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
        ),
        const SizedBox(height: 16),

        // Date filter
        const Text('Date', style: TextStyle(fontWeight: FontWeight.bold,
            color: ModernTheme.textPremiumDark, fontSize: 13)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _DateButton(
            label: _filter.dateFrom != null ? fmt.format(_filter.dateFrom!) : 'From',
            onTap: () async {
              final d = await showDatePicker(
                context: context, initialDate: _filter.dateFrom ?? DateTime.now(),
                firstDate: DateTime.now().subtract(const Duration(days: 30)),
                lastDate: DateTime.now().add(const Duration(days: 60)),
              );
              if (d != null) setState(() => _filter = _filter.copyWith(dateFrom: d));
            },
          )),
          const SizedBox(width: 10),
          Expanded(child: _DateButton(
            label: _filter.dateTo != null ? fmt.format(_filter.dateTo!) : 'To',
            onTap: () async {
              final d = await showDatePicker(
                context: context, initialDate: _filter.dateTo ?? DateTime.now(),
                firstDate: _filter.dateFrom ?? DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 60)),
              );
              if (d != null) setState(() => _filter = _filter.copyWith(dateTo: d));
            },
          )),
        ]),
        const SizedBox(height: 24),

        ElevatedButton(
          onPressed: () => Navigator.pop(context, _filter),
          child: const Text('APPLY FILTER',
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
        ),
      ]),
    );
  }
}

class _DateButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _DateButton({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.calendar_today, size: 14),
        label: Text(label, style: const TextStyle(fontSize: 12)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: Colors.grey.shade300),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        ),
      );
}
