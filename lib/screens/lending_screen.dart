import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:uuid/uuid.dart';
import '../models/lending.dart';
import '../providers/app_settings_provider.dart';
import '../providers/lending_provider.dart';
import '../services/lending_pdf_service.dart';
import '../utils/design.dart';
import '../utils/date_extension.dart';
import '../utils/participant_display.dart';
import '../utils/theme.dart';
import '../utils/validation.dart';
import '../widgets/empty_state.dart';
import '../widgets/money_text.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';
import '../widgets/ui/app_list_row.dart';
import '../widgets/ui/app_pill.dart';
import '../widgets/ui/app_sheet.dart';
import '../widgets/ui/app_stat.dart';
import '../widgets/unsaved_changes.dart';

enum _LendingFilter { active, settled, all }

class LendingScreen extends ConsumerStatefulWidget {
  const LendingScreen({super.key});

  @override
  ConsumerState<LendingScreen> createState() => _LendingScreenState();
}

class _LendingScreenState extends ConsumerState<LendingScreen> {
  final _searchController = TextEditingController();
  final _settlingIds = <String>{};
  bool _settlingAll = false;
  bool _exporting = false;
  _LendingFilter _filter = _LendingFilter.active;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _exportPDF(List<Lending> lendings, String currency) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Generating PDF…'),
        duration: Duration(seconds: 3),
      ),
    );
    try {
      final path = await LendingPdfService.exportToPDF(
        lendings,
        currency: currency,
        filterDescription: _exportFilterDescription,
      );
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('PDF exported successfully'),
          action: SnackBarAction(
            label: 'OPEN',
            textColor: SchemeTheme.of(context).primary,
            onPressed: () => OpenFilex.open(path),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to generate PDF')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lendings = ref.watch(lendingProvider);
    final currency = ref.watch(appSettingsProvider).currency;
    final visible = lendings.where(_matchesCurrentView).toList();
    // Outstanding money follows the search text but never the status filter:
    // selecting "Settled" must not read as if nothing is owed.
    final outstanding = lendings
        .where((entry) => !entry.isSettled && _matchesSearch(entry))
        .toList();
    final byFriend = _groupByFriend(visible);
    final outstandingByFriend = _groupByFriend(outstanding);
    final scheme = SchemeTheme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lend & Borrow'),
        actions: [
          if (_exporting)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_rounded),
              tooltip: 'Export PDF',
              // The PDF gets exactly what the screen shows; an empty view has
              // nothing honest to export.
              onPressed: visible.isEmpty
                  ? null
                  : () => _exportPDF(visible, currency),
            ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Record lending',
            onPressed: () => _showLendingSheet(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              0,
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search friends or notes',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              0,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  AppPill(
                    label: 'Active',
                    selected: _filter == _LendingFilter.active,
                    onTap: () =>
                        setState(() => _filter = _LendingFilter.active),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppPill(
                    label: 'Settled',
                    selected: _filter == _LendingFilter.settled,
                    onTap: () =>
                        setState(() => _filter = _LendingFilter.settled),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppPill(
                    label: 'All',
                    selected: _filter == _LendingFilter.all,
                    onTap: () => setState(() => _filter = _LendingFilter.all),
                  ),
                ],
              ),
            ),
          ),
          if (visible.isEmpty) _summary(outstandingByFriend, currency, scheme),
          Expanded(
            child: visible.isEmpty
                ? _emptyState(
                    hasRecords: lendings.isNotEmpty,
                    hasSearch: _searchController.text.trim().isNotEmpty,
                    scheme: scheme,
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(0, 0, 0, AppSpacing.xxl),
                    children: [
                      _summary(outstandingByFriend, currency, scheme),
                      ...byFriend.entries.map(
                        (entry) => _friendCard(
                          entry.key,
                          entry.value,
                          currency,
                          scheme,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  bool _matchesSearch(Lending lending) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    return lending.friendName.toLowerCase().contains(query) ||
        lending.note.toLowerCase().contains(query);
  }

  bool _matchesCurrentView(Lending lending) {
    final statusMatches = switch (_filter) {
      _LendingFilter.active => !lending.isSettled,
      _LendingFilter.settled => lending.isSettled,
      _LendingFilter.all => true,
    };
    return statusMatches && _matchesSearch(lending);
  }

  /// Describes the set [visible] actually holds at export time. Inactive parts
  /// are omitted so the PDF header never claims a filter that is not applied.
  String get _exportFilterDescription {
    final parts = <String>[];
    switch (_filter) {
      case _LendingFilter.active:
        parts.add('Active');
      case _LendingFilter.settled:
        parts.add('Settled');
      case _LendingFilter.all:
        break;
    }
    final query = _searchController.text.trim();
    if (query.isNotEmpty) parts.add('Search: "$query"');
    return parts.isEmpty ? 'All entries' : parts.join(' · ');
  }

  Map<String, List<Lending>> _groupByFriend(Iterable<Lending> entries) {
    final grouped = <String, List<Lending>>{};
    for (final entry in entries) {
      grouped.putIfAbsent(entry.friendName, () => []).add(entry);
    }
    return grouped;
  }

  Widget _summary(
    Map<String, List<Lending>> outstandingByFriend,
    String currency,
    SchemeTheme scheme,
  ) {
    var owedToYou = 0.0;
    var youOwe = 0.0;
    for (final entries in outstandingByFriend.values) {
      final net = entries.fold<double>(
        0,
        (total, entry) =>
            total + (entry.isIGave ? entry.amount : -entry.amount),
      );
      if (net >= 0) {
        owedToYou += net;
      } else {
        youOwe += net.abs();
      }
    }
    return AppCard(
      margin: const EdgeInsets.all(AppSpacing.lg),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Names the scope: the status filter below does not narrow these
          // figures, only the search box does.
          Text(
            'Outstanding balances · follows search, not the status filter',
            style: TextStyle(color: scheme.muted, fontSize: AppType.caption),
          ),
          const SizedBox(height: AppSpacing.md),
          AppStatStrip(
            stats: [
              AppStat(
                label: 'Owed to you',
                value: '$currency${NumberFormat('#,##0').format(owedToYou)}',
                color: scheme.success,
              ),
              AppStat(
                label: 'You owe',
                value: '$currency${NumberFormat('#,##0').format(youOwe)}',
                color: scheme.error,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _friendCard(
    String friendName,
    List<Lending> entries,
    String currency,
    SchemeTheme scheme,
  ) {
    final activeEntries = entries.where((entry) => !entry.isSettled).toList();
    final net = activeEntries.fold<double>(
      0,
      (total, entry) => total + (entry.isIGave ? entry.amount : -entry.amount),
    );
    final isOwed = net >= 0;
    final balanceLabel = activeEntries.isEmpty
        ? 'Settled'
        : isOwed
        ? 'Owed to you ${formatMoney(net, currency: currency)}'
        : 'You owe ${formatMoney(net.abs(), currency: currency)}';
    final balanceColor = activeEntries.isEmpty
        ? scheme.muted
        : isOwed
        ? scheme.success
        : scheme.error;

    return AppCard(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        initiallyExpanded: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        childrenPadding: const EdgeInsets.only(bottom: AppSpacing.xs),
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: balanceColor.withValues(alpha: 0.15),
          child: Text(
            participantInitial(friendName),
            style: TextStyle(fontWeight: FontWeight.bold, color: balanceColor),
          ),
        ),
        title: Text(
          friendName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.ink,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              balanceLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: balanceColor,
                fontWeight: FontWeight.w600,
                fontSize: AppType.label,
              ),
            ),
            if (activeEntries.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _settlingAll
                      ? null
                      : () => _settleFriend(friendName, activeEntries),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: EdgeInsets.zero,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_settlingAll) ...[
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                      ],
                      const Flexible(
                        child: Text(
                          'Settle all',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        children: entries
            .map((entry) => _lendingTile(entry, currency, scheme))
            .toList(),
      ),
    );
  }

  Widget _lendingTile(Lending lending, String currency, SchemeTheme scheme) {
    final entryColor = lending.isIGave ? scheme.success : scheme.error;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      leading: AppIconTile(
        icon: lending.isIGave
            ? Icons.arrow_upward_rounded
            : Icons.arrow_downward_rounded,
        color: entryColor,
      ),
      title: Text(
        lending.isIGave
            ? 'You gave ${formatMoney(lending.amount, currency: currency)}'
            : 'You owe ${formatMoney(lending.amount, currency: currency)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: entryColor,
          fontWeight: FontWeight.w600,
          fontSize: AppType.label,
        ),
      ),
      subtitle: Text(
        '${DateFormat('d MMM y').format(lending.date)}'
        '${lending.note.isNotEmpty ? ' · ${lending.note}' : ''}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: AppType.caption, color: scheme.muted),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!lending.isSettled)
            TextButton(
              onPressed: _settlingIds.contains(lending.id)
                  ? null
                  : () => _settle(lending),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              ),
              child: Text(
                _settlingIds.contains(lending.id) ? 'Saving…' : 'Settle',
                style: const TextStyle(fontSize: AppType.caption),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text(
                'Settled',
                style: TextStyle(
                  color: scheme.muted,
                  fontSize: AppType.caption,
                ),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Entry actions',
            onSelected: (action) {
              if (action == 'edit') _showLendingSheet(context, lending);
              if (action == 'unsettle') _unsettle(lending);
              if (action == 'delete') _delete(lending);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              if (lending.isSettled)
                const PopupMenuItem(value: 'unsettle', child: Text('Unsettle')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyState({
    required bool hasRecords,
    required bool hasSearch,
    required SchemeTheme scheme,
  }) {
    final title = hasSearch
        ? 'No matching lending entries'
        : hasRecords
        ? _filter == _LendingFilter.settled
              ? 'No settled entries'
              : 'No active lendings'
        : 'No lending entries yet';
    final message = hasSearch
        ? 'Try a different friend name or note.'
        : hasRecords
        ? 'Switch filters or record a new lending entry.'
        : 'Track money you gave or owe so every balance stays clear.';
    return EmptyState(
      icon: hasSearch ? Icons.search_off_rounded : Icons.people_alt_outlined,
      iconColor: scheme.muted.withValues(alpha: 0.55),
      title: title,
      subtitle: message,
      action: !hasRecords && !hasSearch
          ? AppButton(
              label: 'Record lending',
              icon: Icons.add_rounded,
              onPressed: () => _showLendingSheet(context),
            )
          : null,
    );
  }

  Future<void> _settle(Lending lending) async {
    if (_settlingIds.contains(lending.id)) return;
    setState(() => _settlingIds.add(lending.id));
    HapticFeedback.lightImpact();
    try {
      await ref.read(lendingProvider.notifier).settle(lending.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Marked as settled')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not settle this entry. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _settlingIds.remove(lending.id));
    }
  }

  Future<void> _unsettle(Lending lending) async {
    if (_settlingIds.contains(lending.id)) return;
    setState(() => _settlingIds.add(lending.id));
    HapticFeedback.lightImpact();
    try {
      // Settlement stores no extra state, so undoing it is the same write with
      // the flag cleared; every balance and summary recomputes from it.
      await ref
          .read(lendingProvider.notifier)
          .updateLending(lending.copyWith(isSettled: false));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Marked as unsettled')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not unsettle this entry. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _settlingIds.remove(lending.id));
    }
  }

  Future<void> _settleFriend(
    String friendName,
    List<Lending> activeEntries,
  ) async {
    if (_settlingAll) return;
    setState(() => _settlingAll = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Settle all with $friendName?'),
          content: Text(
            'This will mark ${activeEntries.length} active '
            '${activeEntries.length == 1 ? 'entry' : 'entries'} as settled.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            AppButton(
              label: 'Settle all',
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        final count = await ref
            .read(lendingProvider.notifier)
            .settleAllForFriend(friendName);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count entries marked as settled')),
        );
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not settle these entries. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _settlingAll = false);
    }
  }

  /// Deletes immediately, matching expenses/income: the Undo banner is the
  /// confirmation, so a second "are you sure?" dialog would ask twice.
  Future<void> _delete(Lending lending) async {
    try {
      final deleted = await ref
          .read(lendingProvider.notifier)
          .deleteLending(lending.id);
      if (deleted == null || !mounted) return;
      HapticFeedback.mediumImpact();
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearMaterialBanners();
      messenger.showMaterialBanner(
        MaterialBanner(
          content: Text('${lending.friendName} entry deleted'),
          leading: Icon(
            Icons.delete_outline,
            color: SchemeTheme.of(context).error,
          ),
          forceActionsBelow: true,
          actions: [
            TextButton(
              onPressed: () async {
                HapticFeedback.lightImpact();
                messenger.hideCurrentMaterialBanner();
                try {
                  await ref
                      .read(lendingProvider.notifier)
                      .restoreLending(deleted);
                } catch (_) {
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Could not restore entry.')),
                    );
                  }
                }
              },
              child: const Text('UNDO'),
            ),
            TextButton(
              onPressed: messenger.hideCurrentMaterialBanner,
              child: const Text('DISMISS'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete this entry. Try again.'),
        ),
      );
    }
  }

  void _showLendingSheet(BuildContext context, [Lending? lending]) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.sheetTop),
      builder: (_) => _LendingSheet(initial: lending),
    );
  }
}

class _LendingSheet extends ConsumerStatefulWidget {
  const _LendingSheet({this.initial});

  final Lending? initial;

  @override
  ConsumerState<_LendingSheet> createState() => _LendingSheetState();
}

class _LendingSheetState extends ConsumerState<_LendingSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late bool _iGave;
  // Both date-only: lending entries are grouped/displayed by day, and the
  // guard diff must not fire on a time-of-day the user never touched.
  late DateTime _date;
  late final DateTime _initialDate;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.initial != null;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _date = dateOnly(picked));
    }
  }

  /// Edits diff against the stored entry; a new entry is dirty once anything
  /// is typed, the direction moves off its default, or the date leaves today.
  bool _hasInput() {
    final initial = widget.initial;
    final dateChanged = !isSameDay(_date, _initialDate);
    if (initial == null) {
      return _nameController.text.trim().isNotEmpty ||
          _amountController.text.trim().isNotEmpty ||
          _noteController.text.trim().isNotEmpty ||
          !_iGave ||
          dateChanged;
    }
    if (_nameController.text.trim() != initial.friendName) return true;
    if (parsePositiveAmount(_amountController.text) != initial.amount) {
      return true;
    }
    if (_noteController.text.trim() != initial.note.trim()) return true;
    return _iGave != initial.isIGave || dateChanged;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _nameController = TextEditingController(text: initial?.friendName ?? '');
    _amountController = TextEditingController(
      text: initial == null ? '' : initial.amount.toString(),
    );
    _noteController = TextEditingController(text: initial?.note ?? '');
    _iGave = initial?.isIGave ?? true;
    _initialDate = dateOnly(initial?.date ?? DateTime.now());
    _date = _initialDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    final amount = parsePositiveAmount(_amountController.text);
    if (name.isEmpty || amount == null) {
      setState(() => _error = 'Please enter a valid name and amount.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final initial = widget.initial;
    final lending = Lending(
      id: initial?.id ?? const Uuid().v4(),
      friendName: name,
      amount: amount,
      isIGave: _iGave,
      date: _date,
      note: _noteController.text.trim(),
      isSettled: initial?.isSettled ?? false,
    );
    try {
      final notifier = ref.read(lendingProvider.notifier);
      if (_editing) {
        await notifier.updateLending(lending);
      } else {
        await notifier.addLending(lending);
      }
      if (!mounted) return;
      Navigator.pop(context);
      HapticFeedback.mediumImpact();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _editing
                ? 'Could not update this entry. Try again.'
                : 'Could not save this entry. Try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);
    final currency = ref.read(appSettingsProvider).currency;
    final sheet = Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSheetHeader(
              title: _editing ? 'Edit Lending' : 'Record Lending',
              showGrabber: true,
              padding: EdgeInsets.zero,
              trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Close',
                color: scheme.muted,
                onPressed: _saving
                    ? null
                    : () => Navigator.of(context).maybePop(),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                AppPill(
                  label: 'I gave',
                  selected: _iGave,
                  onTap: () => setState(() => _iGave = true),
                ),
                const SizedBox(width: AppSpacing.sm),
                AppPill(
                  label: 'I owe',
                  selected: !_iGave,
                  onTap: () => setState(() => _iGave = false),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: "Friend's name",
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Amount ($currency)',
                prefixIcon: const Icon(Icons.payments_outlined),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            // Date — mirrors the expense pickers (calendar icon + formatted
            // day); on edit it starts from the stored entry's day.
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: Icon(
                  Icons.calendar_today,
                  size: 16,
                  color: scheme.primary,
                ),
                label: Text(
                  DateFormat('d MMM yyyy').format(_date),
                  style: TextStyle(color: scheme.primary),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: scheme.border,
                    width: AppStroke.hairline,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.buttonAll,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _pickDate,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _noteController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                style: TextStyle(color: scheme.error, fontSize: AppType.label),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: _editing ? 'Update' : 'Save',
              expand: true,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
    return UnsavedChangesGuard(
      hasChanges: _hasInput,
      isBusy: () => _saving,
      child: sheet,
    );
  }
}
