import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/split_group.dart';
import '../providers/group_provider.dart';
import '../providers/group_expense_provider.dart';
import '../utils/constants.dart';
import '../utils/participant_display.dart';
import '../utils/theme.dart';
import '../utils/design.dart';
import '../widgets/unsaved_changes.dart';

const groupAvatarColors = AppColors.categoryColors;

class AddGroupSheet extends ConsumerStatefulWidget {
  final SplitGroup? existingGroup;

  const AddGroupSheet({super.key, this.existingGroup});

  @override
  ConsumerState<AddGroupSheet> createState() => _AddGroupSheetState();
}

class _AddGroupSheetState extends ConsumerState<AddGroupSheet> {
  final _nameCtrl = TextEditingController();
  late List<_ParticipantEntry> _participants;
  final _uuid = const Uuid();
  String? _errorMessage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.existingGroup != null) {
      _nameCtrl.text = widget.existingGroup!.name;
      _participants = widget.existingGroup!.participants
          .map(
            (p) => _ParticipantEntry(
              id: p.id,
              nameCtrl: TextEditingController(text: p.name),
              colorIndex: groupAvatarColors
                  .indexWhere((c) => c.toARGB32() == p.avatarColorValue)
                  .clamp(0, groupAvatarColors.length - 1),
            ),
          )
          .toList();
    } else {
      _participants = [
        _ParticipantEntry(
          id: _uuid.v4(),
          nameCtrl: TextEditingController(),
          colorIndex: 0,
        ),
        _ParticipantEntry(
          id: _uuid.v4(),
          nameCtrl: TextEditingController(),
          colorIndex: 1,
        ),
      ];
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    for (final p in _participants) {
      p.nameCtrl.dispose();
    }
    super.dispose();
  }

  void _addParticipant() {
    setState(() {
      _participants.add(
        _ParticipantEntry(
          id: _uuid.v4(),
          nameCtrl: TextEditingController(),
          colorIndex: _participants.length % groupAvatarColors.length,
        ),
      );
    });
  }

  void _removeParticipant(int index) {
    if (_participants.length <= 2) return;
    setState(() {
      _participants[index].nameCtrl.dispose();
      _participants.removeAt(index);
    });
  }

  /// Returns the first reason this form cannot be saved, or null.
  ///
  /// Removing a participant who still appears in an expense would orphan that
  /// money (the payer becomes unattributable and their share is dropped), so
  /// it is refused until the expenses are deleted. Settled expenses count too:
  /// settling is reversible, so a settled expense can become active again.
  String? _validate(String name, List<Participant> validParticipants) {
    if (name.isEmpty) return 'Please enter a group name';
    if (validParticipants.length < 2) return 'Add at least 2 participants';
    final participantNames = validParticipants
        .map((participant) => participant.name.toLowerCase())
        .toSet();
    if (participantNames.length != validParticipants.length) {
      return 'Participant names must be unique';
    }

    final existing = widget.existingGroup;
    if (existing != null) {
      final keptIds = validParticipants.map((p) => p.id).toSet();
      final expenses = ref
          .read(groupExpenseProvider)
          .where((e) => e.groupId == existing.id);
      for (final removed in existing.participants) {
        if (keptIds.contains(removed.id)) continue;
        final referenced = expenses.any(
          (e) =>
              e.paidBy == removed.id ||
              e.shares.any((s) => s.participantId == removed.id),
        );
        if (referenced) {
          final label = removed.name.trim().isEmpty ? 'Unknown' : removed.name;
          return "Delete $label's expenses first";
        }
      }
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameCtrl.text.trim();
    final validParticipants = _participants
        .where((p) => p.nameCtrl.text.trim().isNotEmpty)
        .map(
          (p) => Participant(
            id: p.id,
            name: p.nameCtrl.text.trim(),
            avatarColorValue: groupAvatarColors[p.colorIndex].toARGB32(),
          ),
        )
        .toList();

    final error = _validate(name, validParticipants);
    if (error != null) {
      setState(() => _errorMessage = error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }
    setState(() => _errorMessage = null);

    final existing = widget.existingGroup;
    // Preserve the "me" pick across edits; drop it if that participant
    // was removed so the group falls back to first-participant behavior.
    String? myParticipantId = existing?.myParticipantId;
    if (myParticipantId != null &&
        validParticipants.every((p) => p.id != myParticipantId)) {
      myParticipantId = null;
    }
    final group = SplitGroup(
      id: existing?.id ?? _uuid.v4(),
      name: name,
      participants: validParticipants,
      createdAt: existing?.createdAt ?? DateTime.now(),
      myParticipantId: myParticipantId,
    );

    setState(() => _saving = true);
    try {
      if (existing != null) {
        await ref.read(splitGroupProvider.notifier).updateGroup(group);
      } else {
        await ref.read(splitGroupProvider.notifier).addGroup(group);
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        SnackBar(
          content: Text(existing != null ? 'Group updated' : 'Group created'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = 'Could not save the group. Try again.';
      });
    }
  }

  /// New groups start empty, so any name counts as input. Edits are compared
  /// with [widget.existingGroup] or every pre-filled row would read as dirty.
  bool _hasInput() {
    final existing = widget.existingGroup;
    if (existing == null) {
      return _nameCtrl.text.trim().isNotEmpty ||
          _participants.any(
            (p) =>
                p.nameCtrl.text.trim().isNotEmpty ||
                p.colorIndex != p.initialColorIndex,
          );
    }
    if (_nameCtrl.text.trim() != existing.name) return true;
    if (_participants.length != existing.participants.length) return true;
    for (final entry in _participants) {
      final index = existing.participants.indexWhere((p) => p.id == entry.id);
      if (index == -1) return true;
      if (entry.nameCtrl.text.trim() != existing.participants[index].name ||
          entry.colorIndex != entry.initialColorIndex) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = SchemeTheme.of(context);
    final isEditing = widget.existingGroup != null;

    final sheet = Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.muted.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEditing ? 'Edit Group' : 'New Group',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                // The sheet is non-dismissible (barrier/drag cannot bypass the
                // unsaved-changes guard), so it needs its own close control.
                // maybePop routes through the guard like the back button.
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  color: scheme.muted,
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Group Name',
                hintText: 'e.g., Trip to Goa, Room Rent',
                prefixIcon: const Icon(Icons.group_outlined),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Participants',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton.icon(
                  onPressed: _addParticipant,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...List.generate(_participants.length, (i) {
              final p = _participants[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Change avatar color for ${p.nameCtrl.text}',
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            p.colorIndex =
                                (p.colorIndex + 1) % groupAvatarColors.length;
                          });
                        },
                        // Extra padding lifts the 32px avatar to a ~44px
                        // touch target.
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: groupAvatarColors[p.colorIndex],
                            child: Text(
                              participantInitial(p.nameCtrl.text),
                              style: TextStyle(
                                color: Scheme.onAvatar(
                                  groupAvatarColors[p.colorIndex],
                                ),
                                fontWeight: FontWeight.bold,
                                fontSize: AppType.label,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: p.nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Name',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    if (_participants.length > 2)
                      IconButton(
                        tooltip: 'Remove participant',
                        onPressed: () => _removeParticipant(i),
                        icon: Icon(Icons.close, size: 18, color: scheme.muted),
                      ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),
            if (_errorMessage != null) ...[
              Text(
                _errorMessage!,
                style: TextStyle(color: scheme.error, fontSize: AppType.label),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.ctaFill,
                  foregroundColor: scheme.ctaText,
                  shape: RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
                ),
                child: Text(
                  _saving
                      ? 'Saving…'
                      : (isEditing ? 'Save Changes' : 'Create Group'),
                  style: const TextStyle(
                    fontSize: AppType.headline,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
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

class _ParticipantEntry {
  final String id;
  final TextEditingController nameCtrl;
  final int initialColorIndex;
  int colorIndex;

  _ParticipantEntry({
    required this.id,
    required this.nameCtrl,
    required this.colorIndex,
  }) : initialColorIndex = colorIndex;
}
