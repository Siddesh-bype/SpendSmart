import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../models/split_group.dart';
import '../models/group_expense.dart';
import '../providers/group_provider.dart';
import '../providers/group_expense_provider.dart';
import '../providers/app_settings_provider.dart';
import '../utils/constants.dart';
import '../utils/theme.dart';
import '../utils/design.dart';
import '../utils/participant_display.dart';
import '../widgets/empty_state.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/app_card.dart';
import '../widgets/ui/app_stat.dart';
import 'add_group_sheet.dart';
import 'group_detail_screen.dart';

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(splitGroupProvider);
    final allExpenses = ref.watch(groupExpenseProvider);
    final settings = ref.watch(appSettingsProvider);
    final currency = settings.currency;
    final scheme = SchemeTheme.of(context);

    // Summary totals across all groups
    double totalOwedToYou = 0;
    double totalYouOwe = 0;

    for (final group in groups) {
      final balances = _computeBalances(group, allExpenses);
      final netMe = _myNetBalance(group, balances);
      if (netMe > 0) totalOwedToYou += netMe;
      if (netMe < 0) totalYouOwe += netMe.abs();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Split Bills',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Center(
              child: AppButton(
                label: 'New Group',
                icon: Icons.add_rounded,
                height: 40,
                onPressed: () {
                  HapticFeedback.lightImpact();
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    isDismissible: false,
                    enableDrag: false,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.sheetTop,
                    ),
                    builder: (_) => const AddGroupSheet(),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Summary banner (solid surface + 1px border, compact)
          AppCard(
            margin: const EdgeInsets.all(AppSpacing.lg),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: AppStatStrip(
              stats: [
                AppStat(
                  label: 'Owed to You',
                  value:
                      '$currency${NumberFormat('#,##0').format(totalOwedToYou)}',
                  color: scheme.success,
                ),
                AppStat(
                  label: 'You Owe',
                  value:
                      '$currency${NumberFormat('#,##0').format(totalYouOwe)}',
                  color: scheme.error,
                ),
              ],
            ),
          ),

          if (groups.isEmpty)
            Expanded(
              child: EmptyState(
                icon: Icons.group_add_outlined,
                title: 'No groups yet',
                subtitle: 'Create a group to start splitting expenses',
                action: AppButton(
                  label: 'Create group',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      isDismissible: false,
                      enableDrag: false,
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.sheetTop,
                      ),
                      builder: (_) => const AddGroupSheet(),
                    );
                  },
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: groups.length,
                itemBuilder: (context, i) {
                  final group = groups[i];
                  final balances = _computeBalances(group, allExpenses);
                  final netYou = _myNetBalance(group, balances);
                  final settled = netYou.abs() < 0.01;
                  final recentExpenses = allExpenses
                      .where((e) => e.groupId == group.id)
                      .take(3)
                      .toList();

                  return AppCard(
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => GroupDetailScreen(group: group),
                        ),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            // Participant avatars
                            SizedBox(
                              width: 70,
                              height: 36,
                              child: Stack(
                                children: [
                                  for (
                                    int j = 0;
                                    j < group.participants.length.clamp(0, 3);
                                    j++
                                  )
                                    Positioned(
                                      left: j * 18.0,
                                      child: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: Color(
                                          group
                                              .participants[j]
                                              .avatarColorValue,
                                        ),
                                        child: Text(
                                          participantInitial(
                                            group.participants[j].name,
                                          ),
                                          style: TextStyle(
                                            color: Scheme.onAvatar(
                                              Color(
                                                group
                                                    .participants[j]
                                                    .avatarColorValue,
                                              ),
                                            ),
                                            fontWeight: FontWeight.bold,
                                            fontSize: AppType.caption,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (group.participants.length > 3)
                                    Positioned(
                                      left: 3 * 18.0,
                                      child: CircleAvatar(
                                        radius: 16,
                                        backgroundColor: scheme.muted,
                                        child: Text(
                                          '+${group.participants.length - 3}',
                                          style: TextStyle(
                                            color: scheme.surface,
                                            fontWeight: FontWeight.bold,
                                            fontSize: AppType.micro,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    group.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: AppType.headline,
                                      color: scheme.ink,
                                    ),
                                  ),
                                  Text(
                                    '${group.participants.length} members',
                                    style: TextStyle(
                                      color: scheme.muted,
                                      fontSize: AppType.caption,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: settled
                                    ? Text(
                                        'All settled',
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: AppType.headline,
                                          color: scheme.muted,
                                        ),
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            netYou > 0
                                                ? '+$currency${NumberFormat('#,##0.##').format(netYou)}'
                                                : '-$currency${NumberFormat('#,##0.##').format(netYou.abs())}',
                                            maxLines: 1,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: AppType.headline,
                                              color: netYou > 0
                                                  ? scheme.success
                                                  : scheme.error,
                                              fontFeatures: AppType.tabular,
                                            ),
                                          ),
                                          Text(
                                            netYou > 0
                                                ? 'you are owed'
                                                : 'you owe',
                                            maxLines: 1,
                                            style: TextStyle(
                                              color: scheme.muted,
                                              fontSize: AppType.caption,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ],
                        ),
                        if (recentExpenses.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.md),
                          Divider(
                            height: AppStroke.hairline,
                            thickness: AppStroke.hairline,
                            color: scheme.border,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          ...recentExpenses.map(
                            (e) => Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.xs,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.receipt_outlined,
                                    size: 14,
                                    color: scheme.muted,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      e.description,
                                      style: TextStyle(
                                        fontSize: AppType.caption,
                                        color: scheme.muted,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    '$currency${NumberFormat('#,##0.##').format(e.totalAmount)}',
                                    style: TextStyle(
                                      fontSize: AppType.caption,
                                      fontWeight: FontWeight.w600,
                                      color: e.isSettled
                                          ? scheme.muted
                                          : scheme.primary,
                                      fontFeatures: AppType.tabular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Map<String, double> _computeBalances(
    SplitGroup group,
    List<GroupExpense> allExpenses,
  ) {
    final Map<String, double> totalPaid = {};
    final Map<String, double> totalOwed = {};

    for (final p in group.participants) {
      totalPaid[p.id] = 0;
      totalOwed[p.id] = 0;
    }

    final expenses = allExpenses.where(
      (e) => e.groupId == group.id && !e.isSettled,
    );
    for (final expense in expenses) {
      totalPaid[expense.paidBy] =
          (totalPaid[expense.paidBy] ?? 0) + expense.totalAmount;
      for (final share in expense.shares) {
        totalOwed[share.participantId] =
            (totalOwed[share.participantId] ?? 0) + share.amount;
      }
    }

    return {
      for (final p in group.participants)
        p.id: (totalPaid[p.id] ?? 0) - (totalOwed[p.id] ?? 0),
    };
  }

  double _myNetBalance(SplitGroup group, Map<String, double> balances) {
    // Whoever the group marks as "me" (default: first participant).
    final me = group.meParticipantId;
    if (me == null) return 0;
    return balances[me] ?? 0;
  }
}
