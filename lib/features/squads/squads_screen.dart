import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/constants/avatar_colors.dart';
import '../../data/database/app_database.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/friend_avatar.dart';
import '../../shared/widgets/friend_form_sheet.dart';

const List<String> _kSquadEmojiPresets = [
  '🎬',
  '🍕',
  '🍻',
  '✈️',
  '🎵',
  '🎳',
  '🎁',
  '🏠',
  '👥',
];

class SquadsScreen extends ConsumerWidget {
  const SquadsScreen({super.key});

  Future<void> _deleteSquad(
    BuildContext context,
    WidgetRef ref,
    SquadWithMembers item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${item.squad.name}"?'),
        content: const Text(
          'This only removes the saved group shortcut. Existing friends and purchases will not be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: PayBackColors.rose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(repositoryProvider).deleteSquad(item.squad.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Deleted ${item.squad.name}.')),
    );
  }

  Future<void> _showSquadFormSheet(
    BuildContext context,
    WidgetRef ref, {
    SquadWithMembers? existing,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _SquadFormSheetBody(existing: existing),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final squadsAsync = ref.watch(squadsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Squads'),
      ),
      floatingActionButton: squadsAsync.value?.isNotEmpty != true ? null : FloatingActionButton.extended(
        onPressed: () {
          HapticFeedback.lightImpact();
          _showSquadFormSheet(context, ref);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Squad'),
      ),
      body: AdaptivePageBody(
        maxWidth: 760,
        child: squadsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load squads: $err'),
            ),
          ),
          data: (squads) {
            if (squads.isEmpty) {
              return Center(child: SingleChildScrollView(child: EmptyState(
                icon: Icons.groups_rounded,
                title: 'No squads yet',
                subtitle:
                    'Save friends you often split bills with. Choose a squad to add everyone to a purchase in one tap.',
                actionLabel: 'New Squad',
                onAction: () {
                  HapticFeedback.lightImpact();
                  _showSquadFormSheet(context, ref);
                },
              )));
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
              itemCount: squads.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final item = squads[index];
                return _SquadCard(
                  item: item,
                  onNewPurchase: () {
                    HapticFeedback.lightImpact();
                    context.push('/purchases/new?squadId=${item.squad.id}');
                  },
                  onEdit: () {
                    HapticFeedback.selectionClick();
                    _showSquadFormSheet(context, ref, existing: item);
                  },
                  onDelete: () {
                    HapticFeedback.lightImpact();
                    _deleteSquad(context, ref, item);
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _SquadCard extends StatelessWidget {
  const _SquadCard({
    required this.item,
    required this.onNewPurchase,
    required this.onEdit,
    required this.onDelete,
  });

  final SquadWithMembers item;
  final VoidCallback onNewPurchase;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final squad = item.squad;
    final members = item.members;
    final accent = avatarColorFromValue(squad.color);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardTheme.color ?? scheme.surface;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 3.5,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accent,
                  accent.withValues(alpha: 0.45),
                ],
              ),
            ),
          ),
          Container(
            color: accent.withValues(alpha: isDark ? 0.10 : 0.055),
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accent.withValues(alpha: isDark ? 0.28 : 0.20),
                        accent.withValues(alpha: isDark ? 0.16 : 0.10),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.35),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    squad.emoji,
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        squad.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        members.length == 1
                            ? '1 member'
                            : '${members.length} members',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit squad',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  tooltip: 'Delete squad',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (members.isEmpty)
                  Text(
                    'No members selected yet — edit this squad to add friends.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else ...[
                  Row(
                    children: [
                      _SquadAvatarStack(
                        members: members,
                        cutoutColor: cardColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          members.map((m) => m.name.split(' ').first).join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: members.map((friend) {
                      final dotColor = avatarColorFromValue(friend.avatarColor);
                      return ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 168),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest
                                .withValues(alpha: isDark ? 0.6 : 0.72),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: scheme.outline.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: dotColor,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  friend.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        fontSize: 12,
                                        color: scheme.onSurface,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(growable: false),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: onNewPurchase,
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('New Purchase'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SquadAvatarStack extends StatelessWidget {
  const _SquadAvatarStack({
    required this.members,
    required this.cutoutColor,
  });

  final List<Friend> members;
  final Color cutoutColor;

  @override
  Widget build(BuildContext context) {
    final visible = members.take(5).toList(growable: false);
    final extra = members.length - visible.length;
    if (visible.isEmpty) return const SizedBox.shrink();

    const radius = 14.0;
    const outerSize = radius * 2 + 3.6;
    const overlap = 20.0;
    final totalWidth = (visible.length - 1) * overlap +
        outerSize +
        (extra > 0 ? overlap : 0);

    return SizedBox(
      width: totalWidth,
      height: outerSize,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * overlap,
              child: FriendAvatar(
                name: visible[i].name,
                colorValue: visible[i].avatarColor,
                emoji: visible[i].emoji,
                radius: radius,
                cutoutColor: cutoutColor,
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visible.length * overlap,
              child: Container(
                width: outerSize,
                height: outerSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  border: Border.all(color: cutoutColor, width: 1.8),
                ),
                alignment: Alignment.center,
                child: Text(
                  '+$extra',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SquadFormSheetBody extends ConsumerStatefulWidget {
  const _SquadFormSheetBody({this.existing});

  final SquadWithMembers? existing;

  @override
  ConsumerState<_SquadFormSheetBody> createState() =>
      _SquadFormSheetBodyState();
}

class _SquadFormSheetBodyState extends ConsumerState<_SquadFormSheetBody> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emojiCtrl;
  late int _selectedColor;
  late Set<String> _selectedMemberIds;
  String? _nameError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameCtrl = TextEditingController(text: existing?.squad.name ?? '');
    _emojiCtrl = TextEditingController(text: existing?.squad.emoji ?? '🎬');
    _selectedColor = existing?.squad.color ?? kAvatarColorValues[2];
    _selectedMemberIds = {
      ...?existing?.members.map((f) => f.id),
    };
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emojiCtrl.dispose();
    super.dispose();
  }

  Future<void> _quickAddFriend() async {
    final result = await showFriendFormSheet(context);
    if (result == null || !mounted) return;
    final newId = await ref.read(repositoryProvider).createFriend(
          name: result.name,
          handle: result.handle,
          note: result.note,
          avatarColor: result.avatarColor,
          emoji: result.emoji,
        );
    if (!mounted) return;
    setState(() => _selectedMemberIds.add(newId));
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Please enter a squad name.');
      return;
    }
    setState(() => _saving = true);
    final emoji =
        _emojiCtrl.text.trim().isEmpty ? '👥' : _emojiCtrl.text.trim();
    try {
      await ref.read(repositoryProvider).saveSquad(
            id: widget.existing?.squad.id,
            name: name,
            emoji: emoji,
            color: _selectedColor,
            memberFriendIds: _selectedMemberIds.toList(),
          );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save squad: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(friendsProvider);
    final friends = friendsAsync.value ?? const [];
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEditing = widget.existing != null;
    final accent = avatarColorFromValue(_selectedColor);
    final currentEmoji =
        _emojiCtrl.text.trim().isEmpty ? '👥' : _emojiCtrl.text.trim();

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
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
                  color: Theme.of(context).colorScheme.outline,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.45),
                      width: 1.6,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    currentEmoji,
                    style: const TextStyle(fontSize: 24),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEditing ? 'Edit Squad' : 'New Squad',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'Reusable group for faster bill splits',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: TextField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Squad name *',
                      hintText: 'e.g. Book club',
                      errorText: _nameError,
                    ),
                    onChanged: (_) {
                      if (_nameError != null) {
                        setState(() => _nameError = null);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 1,
                  child: TextField(
                    controller: _emojiCtrl,
                    textAlign: TextAlign.center,
                    maxLength: 2,
                    decoration: const InputDecoration(
                      labelText: 'Icon',
                      counterText: '',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Pick an emoji',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _kSquadEmojiPresets.map((e) {
                final selected = _emojiCtrl.text.trim() == e;
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  label: Text(e, style: const TextStyle(fontSize: 18)),
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    _emojiCtrl.text = e;
                    setState(() {});
                  },
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 16),
            Text(
              'Squad color',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: kAvatarColorValues.map((c) {
                final selected = c == _selectedColor;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedColor = c);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? Theme.of(context).colorScheme.onSurface
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Text(
                  'Members (${_selectedMemberIds.length})',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _quickAddFriend,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                  label: const Text('Add Friend'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (friends.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'No friends yet. Tap "Add Friend" above to create friends and include them in this squad.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: friends.map((friend) {
                  final selected = _selectedMemberIds.contains(friend.id);
                  return FilterChip(
                    selected: selected,
                    avatar: FriendAvatar(
                      name: friend.name,
                      colorValue: friend.avatarColor,
                      emoji: friend.emoji,
                      radius: 12,
                    ),
                    label: Text(friend.name),
                    onSelected: (checked) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        if (checked) {
                          _selectedMemberIds.add(friend.id);
                        } else {
                          _selectedMemberIds.remove(friend.id);
                        }
                      });
                    },
                  );
                }).toList(growable: false),
              ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(isEditing ? 'Save Changes' : 'Create Squad'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
