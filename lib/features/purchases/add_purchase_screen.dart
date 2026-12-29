import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/constants/categories.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/money_formatter.dart';
import '../../core/utils/split_calculator.dart';
import '../../data/database/app_database.dart' show Friend;
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/animated_money_text.dart';
import '../../shared/widgets/friend_form_sheet.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/status_badge.dart';

class AddPurchaseScreen extends ConsumerStatefulWidget {
  const AddPurchaseScreen({
    super.key,
    this.purchaseId,
    this.preselectedSquadId,
    this.preselectedFriendId,
  });
  final String? purchaseId;
  final String? preselectedSquadId;
  final String? preselectedFriendId;
  @override
  ConsumerState<AddPurchaseScreen> createState() => _AddPurchaseScreenState();
}

class _Line {
  _Line(this.name, this.amount, this.ids);
  String name, amount;
  final Set<String> ids;
  ItemizedLineInput get input => ItemizedLineInput(
    name: name.trim(),
    amountMinor: _parse(amount) ?? 0,
    assigneeIds: ids.toList(),
  );
}

int? _parse(String raw) =>
    raw.trim().length > 15 ? null : MoneyFormatter.parseToMinorUnits(raw);

class _AddPurchaseScreenState extends ConsumerState<AddPurchaseScreen> {
  bool _ready = false, _saving = false, _includeSelf = true, _dirty = false;
  String _title = '', _amount = '', _location = '', _notes = '';
  PurchaseCategory _category = PurchaseCategory.other;
  DateTime _date = DateTime.now();
  DateTime? _due;
  SplitMode _mode = SplitMode.equal;
  final _selected = <String>{};
  final _weights = <String, double>{};
  double _initialSelfWeight = 1;
  late Map<String, int> _paid;
  final _exact = <String, String>{};
  final _items = <_Line>[];
  int _revision = 0;
  late CurrencyConfig _currency;
  late Map<String, String> _names;
  bool get _itemized => _mode == SplitMode.itemized;
  List<String> get _people => [
    if (_includeSelf) kSelfParticipantId,
    ..._selected,
  ];
  int get _total => _parse(_amount) ?? 0;
  bool get _exactComplete =>
      _people.every((id) => _parse(_exact[id] ?? '') != null);
  int get _receiptTotal =>
      _items.fold<int>(0, (sum, line) => sum + line.input.amountMinor);
  String _money(int n) => MoneyFormatter.format(n, _currency);
  String _input(int n) => MoneyFormatter.formatInput(
    n,
    decimalSeparator: _currency.decimalSeparator,
  );
  double _weight(String id) => _weights[id] ?? 1;
  String _name(String id) => _names[id] ?? 'Unknown friend';
  void _change(VoidCallback update) => setState(() {
    _dirty = true;
    update();
  });

  void _select(VoidCallback update) {
    HapticFeedback.selectionClick();
    _change(update);
  }

  void _initialize(PurchaseDetail? p, List<SquadWithMembers> squads) {
    _ready = true;
    if (p == null) {
      _includeSelf = ref.read(settingsProvider).defaultIncludeSelf;
      if (widget.preselectedFriendId case final id?) {
        if (_names.containsKey(id)) _selected.add(id);
      }
      for (final group in squads) {
        if (group.squad.id == widget.preselectedSquadId) {
          _selected.addAll(group.members.map((f) => f.id));
        }
      }
      return;
    }
    _title = p.title;
    _amount = _input(p.totalMinor);
    _category = p.category;
    _date = p.purchaseDate;
    _due = p.dueDate;
    _location = p.location ?? '';
    _notes = p.notes ?? '';
    _mode = p.splitMode;
    _includeSelf = p.includeSelf;
    _exact[kSelfParticipantId] = _input(p.myShareMinor);
    for (final s in p.shares) {
      _selected.add(s.friend.id);
      _exact[s.friend.id] = _input(s.shareMinor);
      _weights[s.friend.id] = s.weight ?? 1;
    }
    // Restore persisted self weight, falling back to ratio inference for legacy rows.
    if (_mode == SplitMode.shares && p.includeSelf) {
      if (p.myWeight != null && p.myWeight! > 0) {
        _weights[kSelfParticipantId] = p.myWeight!;
      } else if (p.totalOwedByFriendsMinor > 0) {
        final sum = _weights.values.fold<double>(0, (a, b) => a + b);
        final units = (2 * sum * p.myShareMinor / p.totalOwedByFriendsMinor)
            .round();
        _weights[kSelfParticipantId] = units < 1 ? 0.5 : units / 2;
      }
      _initialSelfWeight = _weight(kSelfParticipantId);
    }
    for (final item in p.items) {
      _items.add(
        _Line(item.name, _input(item.amountMinor), item.assigneeIds.toSet()),
      );
    }
  }

  SplitCalculationResult _equal() => SplitCalculator.calculateEqual(
    totalMinor: _total,
    friendIds: _selected.toList(),
    includeSelf: _includeSelf,
  );

  bool _matchesSavedSplit(PurchaseDetail original) {
    if (original.splitMode != _mode ||
        _total != original.totalMinor ||
        _includeSelf != original.includeSelf ||
        _selected.length != original.shares.length ||
        !original.shares.every((s) => _selected.contains(s.friend.id))) {
      return false;
    }
    if (_mode == SplitMode.equal) return true;
    return _mode == SplitMode.shares &&
        (!_includeSelf || _weight(kSelfParticipantId) == _initialSelfWeight) &&
        original.shares.every((s) => _weight(s.friend.id) == (s.weight ?? 1));
  }

  SplitCalculationResult _calculate(PurchaseDetail? original) {
    // The repository sorts by name, which can change who gets a remainder
    // cent. Keep the saved allocations even after a change is reverted.
    if (original != null && _matchesSavedSplit(original)) {
      return SplitCalculationResult(
        totalMinor: original.totalMinor,
        myShareMinor: original.myShareMinor,
        friendSharesMinor: {
          for (final s in original.shares) s.friend.id: s.shareMinor,
        },
        isValid: true,
      );
    }
    return switch (_mode) {
      SplitMode.equal => _equal(),
      SplitMode.exact => SplitCalculator.calculateExact(
        totalMinor: _total,
        friendAmountsMinor: {
          for (final id in _selected) id: _parse(_exact[id] ?? '') ?? 0,
        },
        myAmountMinor: _parse(_exact[kSelfParticipantId] ?? '') ?? 0,
        includeSelf: _includeSelf,
      ),
      SplitMode.shares => SplitCalculator.calculateShares(
        totalMinor: _total,
        friendWeights: {for (final id in _selected) id: _weight(id)},
        myWeight: _weight(kSelfParticipantId),
        includeSelf: _includeSelf,
      ),
      SplitMode.itemized => SplitCalculator.calculateItemized(
        items: _items.map((i) => i.input).toList(),
      ),
    };
  }

  String? _error(SplitCalculationResult result, PurchaseDetail? original) {
    if (!_itemized && _amount.trim().isEmpty && _title.trim().isEmpty) {
      return 'Enter the total and give your purchase a title.';
    }
    if (_title.trim().isEmpty) return 'Enter a purchase title.';
    if (!_itemized && _total <= 0) {
      return 'Enter a valid total greater than zero.';
    }
    if (_selected.isEmpty) {
      return _names.length == 1
          ? 'Add a friend to split this purchase.'
          : 'Select at least one friend.';
    }
    if (_due != null && _due!.isBefore(DateUtils.dateOnly(_date))) {
      return 'Choose a due date on or after the purchase date.';
    }
    if (_mode == SplitMode.exact && !_exactComplete) {
      return 'Enter each amount, including zero shares.';
    }
    if (_itemized && _items.any((i) => i.name.trim().isEmpty)) {
      return 'Name each receipt item.';
    }
    if (_itemized && _receiptTotal ~/ 100 > MoneyFormatter.kMaxMajorUnits) {
      return 'The receipt total is too large.';
    }
    if (!result.isValid) {
      if (_mode == SplitMode.exact) {
        final difference =
            _total - result.totalFriendsOwedMinor - result.myShareMinor;
        return difference > 0
            ? 'Assign the remaining ${_money(difference)}.'
            : 'Reduce the shares by ${_money(-difference)}.';
      }
      return result.errorMessage ?? 'Check your split.';
    }
    if (_itemized) {
      for (final id in _selected) {
        if (!result.friendSharesMinor.containsKey(id)) {
          return 'Assign an item to ${_name(id)} or remove them from the split.';
        }
      }
    }
    if (original != null) {
      for (final s in original.shares) {
        if (s.paidMinor > (result.friendSharesMinor[s.friend.id] ?? 0)) {
          return '${s.friend.name} already paid ${_money(s.paidMinor)}. Increase their share or adjust the payment.';
        }
      }
    }
    return null;
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your changes to this purchase will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/purchases');
      }
    }
  }

  Future<void> _save(SplitCalculationResult result) async {
    if (_saving) return;
    HapticFeedback.mediumImpact();
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await ref
          .read(repositoryProvider)
          .savePurchase(
            PurchaseSaveInput(
              id: widget.purchaseId,
              title: _title.trim(),
              totalMinor: result.totalMinor,
              myShareMinor: result.myShareMinor,
              myWeight: _mode == SplitMode.shares && _includeSelf
                  ? _weight(kSelfParticipantId)
                  : null,
              includeSelf: _includeSelf,
              category: _category,
              splitMode: _mode,
              purchaseDate: _date,
              dueDate: _due,
              location: _location,
              notes: _notes,
              friendSharesMinor: result.friendSharesMinor,
              friendWeights: {
                if (_mode == SplitMode.shares)
                  for (final id in _selected) id: _weight(id),
              },
              items: _itemized ? _items.map((i) => i.input).toList() : const [],
            ),
          );
      if (!mounted) return;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/purchases/$id');
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.purchaseId == null ? 'Purchase added' : 'Purchase updated',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Couldn’t save your purchase. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _addFriend() async {
    final form = await showFriendFormSheet(context);
    if (form == null || !mounted) return;
    try {
      final id = await ref
          .read(repositoryProvider)
          .createFriend(
            name: form.name,
            handle: form.handle,
            note: form.note,
            avatarColor: form.avatarColor,
            emoji: form.emoji,
          );
      if (mounted) _select(() => _selected.add(id));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t add friend. Try again.')),
        );
      }
    }
  }

  Future<void> _pickDate(bool due) async {
    final first = due ? DateUtils.dateOnly(_date) : DateTime(1900);
    final preferred = due ? (_due ?? _date) : _date;
    final initial = preferred.isBefore(first) ? first : preferred;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: initial.isAfter(DateTime(2200)) ? initial : DateTime(2200),
      helpText: due ? 'Select due date' : 'Select purchase date',
    );
    if (date == null || !mounted) return;
    _change(() {
      if (due) {
        _due = date;
      } else {
        _date = date;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final friends = ref.watch(friendsProvider);
    final squads = ref.watch(squadsProvider);
    final settings = ref.watch(settingsStreamProvider);
    _currency = ref.watch(currencyProvider);
    final purchase = widget.purchaseId == null
        ? null
        : ref.watch(purchaseByIdProvider(widget.purchaseId!));
    final appBar = AppBar(
      title: Text(widget.purchaseId == null ? 'New Purchase' : 'Edit Purchase'),
    );
    final sources = [friends, squads, settings, ?purchase];
    if (sources.any((s) => s.hasError)) {
      return Scaffold(
        appBar: appBar,
        body: const Center(child: Text('Couldn’t load purchase data.')),
      );
    }
    if (sources.any((s) => !s.hasValue)) {
      return Scaffold(
        appBar: appBar,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final original = purchase?.value;
    if (purchase != null && original == null) {
      return Scaffold(
        appBar: appBar,
        body: const Center(child: Text('Purchase unavailable')),
      );
    }
    _names = {
      kSelfParticipantId: 'Me',
      for (final f in friends.value!) f.id: f.name,
    };
    _paid = {
      if (original != null)
        for (final s in original.shares)
          if (s.paidMinor > 0) s.friend.id: s.paidMinor,
    };
    if (!_ready) _initialize(original, squads.value!);
    final result = _calculate(original);
    final error = _error(result, original);
    final paid = original?.totalCollectedMinor ?? 0;
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmDiscard();
      },
      child: Scaffold(
        appBar: appBar,
        body: SafeArea(
          child: AdaptivePageBody(
            maxWidth: 720,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Let the save action scroll with the fields when the keyboard
                // leaves too little room for a pinned summary in landscape.
                final pinFooter = constraints.maxHeight >= 260;
                final footer = _footer(result, error, paid);
                final form = SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      _amountCard(),
                      _section(
                        Icons.people_outline_rounded,
                        'Participants',
                        _participants(friends.value!, squads.value!),
                      ),
                      _section(
                        Icons.call_split_rounded,
                        'Split Breakdown',
                        _split(result),
                      ),
                      _section(
                        Icons.receipt_long_outlined,
                        'Details',
                        _basics(),
                      ),
                      if (!pinFooter) footer,
                    ],
                  ),
                );
                return Column(
                  children: [
                    Expanded(child: form),
                    if (pinFooter) footer,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(SplitCalculationResult result, String? error, int paid) {
    final theme = Theme.of(context);
    final compact = MediaQuery.viewInsetsOf(context).bottom > 0;
    Widget balance(String label, int amount) => Expanded(
      child: Column(
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: MoneyText(
              amount,
              currency: _currency,
              style: theme.textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
    return Material(
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (error != null)
              Text(
                error,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
                maxLines: compact ? 2 : 3,
                overflow: TextOverflow.ellipsis,
              )
            else if (!compact)
              Row(
                children: [
                  balance(
                    paid > 0 ? 'Still owed' : 'Friends owe',
                    result.totalFriendsOwedMinor - paid,
                  ),
                  balance('Your share', result.myShareMinor),
                ],
              ),
            FilledButton(
              onPressed: _saving || error != null ? null : () => _save(result),
              child: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(IconData icon, String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 10,
            children: [
              Icon(
                icon,
                size: 21,
                color: Theme.of(context).colorScheme.primary,
              ),
              Expanded(child: SectionHeader(title: title)),
            ],
          ),
          ...children,
        ],
      ),
    ),
  );

  Widget _horizontal(List<Widget> children) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(spacing: 8, children: children),
  );

  Widget _field(
    String label,
    String value,
    ValueChanged<String> changed, {
    bool money = false,
    Key? key,
    int lines = 1,
  }) => TextFormField(
    key: key,
    initialValue: value,
    onChanged: changed,
    maxLines: lines,
    keyboardType: money
        ? const TextInputType.numberWithOptions(decimal: true)
        : lines > 1
        ? TextInputType.multiline
        : TextInputType.text,
    textCapitalization: money
        ? TextCapitalization.none
        : TextCapitalization.sentences,
    decoration: InputDecoration(
      labelText: label,
      suffixText: money ? _currency.code : null,
      errorText: money && value.isNotEmpty && _parse(value) == null
          ? 'Invalid amount'
          : null,
    ),
  );

  Widget _amountCard() {
    final theme = Theme.of(context);
    final style = theme.textTheme.displaySmall?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -1,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              PayBackColors.emerald.withValues(alpha: .13),
              theme.colorScheme.surface,
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (_itemized) ...[
              Text(
                'Total from receipt',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge,
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedMoneyText(
                  _receiptTotal,
                  currency: _currency,
                  style: style,
                ),
              ),
            ] else
              TextFormField(
                key: const ValueKey('purchaseAmount'),
                initialValue: _amount,
                onChanged: (v) => _change(() => _amount = v),
                textInputAction: TextInputAction.next,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textAlign: TextAlign.center,
                style: style,
                decoration: InputDecoration(
                  filled: false,
                  labelText: 'Total amount',
                  floatingLabelAlignment: FloatingLabelAlignment.center,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  floatingLabelStyle: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                  hintText: _input(0),
                  hintStyle: style?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: .55,
                    ),
                  ),
                  suffixText: _currency.code,
                  suffixStyle: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  errorText: _amount.isNotEmpty && _parse(_amount) == null
                      ? 'Invalid amount'
                      : null,
                ),
              ),
            _field(
              'Title',
              _title,
              (v) => _change(() => _title = v),
              key: const ValueKey('purchaseTitle'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _basics() => [
    Wrap(
      spacing: 6,
      children: [
        for (final c in PurchaseCategory.values)
          ChoiceChip(
            avatar: Icon(c.icon, color: c.color, size: 18),
            label: Text(c.label),
            selected: c == _category,
            onSelected: (selected) {
              if (selected) _change(() => _category = c);
            },
          ),
      ],
    ),
    Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          onPressed: () => _pickDate(false),
          label: Text(DateHelpers.shortDate(_date)),
        ),
        TextButton.icon(
          icon: const Icon(Icons.event_outlined, size: 18),
          onPressed: () => _pickDate(true),
          label: Text(
            _due == null
                ? 'Add due date'
                : 'Due ${DateHelpers.shortDate(_due!)}',
          ),
        ),
        if (_due != null)
          IconButton(
            tooltip: 'Clear due date',
            onPressed: () => _change(() => _due = null),
            icon: const Icon(Icons.close),
          ),
      ],
    ),
    _field(
      'Location (optional)',
      _location,
      (v) => _change(() => _location = v),
    ),
    _field(
      'Notes (optional)',
      _notes,
      (v) => _change(() => _notes = v),
      lines: 2,
    ),
  ];

  void _remove(String id) {
    _selected.remove(id);
    for (final line in _items) {
      line.ids.remove(id);
    }
  }

  List<Widget> _participants(
    List<Friend> friends,
    List<SquadWithMembers> squads,
  ) => [
    if (friends.isEmpty) ...[
      const Text(
        'Add your first friend here. They’ll be selected for this purchase.',
      ),
      OutlinedButton.icon(
        onPressed: _addFriend,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add Friend'),
      ),
    ],
    if (squads.isNotEmpty) ...[
      const Text('Add a squad'),
      _horizontal([
        for (final g in squads)
          ActionChip(
            label: Text('${g.squad.emoji} ${g.squad.name}'),
            onPressed: () =>
                _select(() => _selected.addAll(g.members.map((f) => f.id))),
          ),
      ]),
    ],
    if (friends.isNotEmpty) ...[
      Text('Friends · ${_selected.length} selected'),
      Wrap(
        spacing: 6,
        children: [
          for (final f in friends)
            FilterChip(
              label: Text(f.name),
              selected: _selected.contains(f.id),
              onSelected: _paid.containsKey(f.id)
                  ? null
                  : (v) => _select(() {
                      if (v) {
                        _selected.add(f.id);
                      } else {
                        _remove(f.id);
                      }
                    }),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('Add Friend'),
            onPressed: _addFriend,
          ),
        ],
      ),
      if (_paid.isNotEmpty)
        Text(
          'Friends with payments stay in this split. Remove their payments first to exclude them.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
    ],
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Include myself in split'),
      value: _includeSelf,
      onChanged: (v) => _select(() {
        _includeSelf = v;
        if (!v) _remove(kSelfParticipantId);
      }),
    ),
  ];

  void _fill() {
    final equal = _equal();
    _change(() {
      _revision++;
      _exact[kSelfParticipantId] = _input(equal.myShareMinor);
      for (final entry in equal.friendSharesMinor.entries) {
        _exact[entry.key] = _input(entry.value);
      }
    });
  }

  int _portion(SplitCalculationResult r, String id) =>
      id == kSelfParticipantId ? r.myShareMinor : r.friendSharesMinor[id] ?? 0;

  void _changeMode(SplitMode mode) {
    if (mode == _mode) return;
    _select(() {
      if (_itemized && _receiptTotal > 0) _amount = _input(_receiptTotal);
      _mode = mode;
      if (_itemized && _items.isEmpty) {
        _items.add(_Line('', '', _people.toSet()));
      }
    });
  }

  List<Widget> _split(SplitCalculationResult r) {
    final people = _people;
    final diff = _total - r.totalFriendsOwedMinor - r.myShareMinor;
    return [
      Wrap(
        spacing: 6,
        children: [
          for (final mode in SplitMode.values)
            ChoiceChip(
              showCheckmark: false,
              selected: mode == _mode,
              label: Text(mode.label),
              onSelected: (_) => _changeMode(mode),
            ),
        ],
      ),
      if (_mode == SplitMode.shares)
        const Text(
          'Use more shares for someone who bought more. Each step adds or removes half a share.',
        ),
      if (_itemized)
        const Text('Enter each item’s full price, then choose who shared it.'),
      if (_mode == SplitMode.exact) ...[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              onPressed: _equal().isValid ? _fill : null,
              child: const Text('Split equally'),
            ),
            if (_total > 0 && _selected.isNotEmpty)
              StatusBadge(
                label: diff == 0
                    ? _exactComplete
                          ? 'Balanced'
                          : 'Incomplete'
                    : '${_money(diff.abs())} ${diff > 0 ? 'remaining' : 'over'}',
                tone: r.isValid && _exactComplete
                    ? BadgeTone.emerald
                    : BadgeTone.amber,
              ),
          ],
        ),
        for (final id in people)
          _field(
            _paid.containsKey(id)
                ? '${_name(id)} · paid ${_money(_paid[id]!)}'
                : _name(id),
            _exact[id] ?? '',
            (v) => _change(() => _exact[id] = v),
            money: true,
            key: ValueKey((id, _revision)),
          ),
      ],
      if (_itemized) ...[
        for (final line in _items) _item(line, people),
        OutlinedButton.icon(
          onPressed: () =>
              _change(() => _items.add(_Line('', '', people.toSet()))),
          icon: const Icon(Icons.add),
          label: const Text('Add Item'),
        ),
        Text(
          'Receipt total · ${_money(_receiptTotal)}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
      if (_mode != SplitMode.exact && _selected.isNotEmpty)
        for (final id in people)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(_name(id))),
                  if (_mode == SplitMode.equal &&
                      r.isValid &&
                      _portion(r, id) > _total ~/ people.length)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: StatusBadge(
                        label: '+${_money(1)}',
                        tone: BadgeTone.emerald,
                      ),
                    ),
                  Flexible(
                    child: MoneyText(
                      _portion(r, id),
                      currency: _currency,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (_paid[id] case final paid?)
                Text(
                  'Paid ${_money(paid)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (_mode == SplitMode.shares)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Decrease shares',
                      onPressed: _weight(id) <= .5
                          ? null
                          : () =>
                                _select(() => _weights[id] = _weight(id) - .5),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text(
                      '${_weight(id).toStringAsFixed(_weight(id) % 1 == 0 ? 0 : 1)}×',
                    ),
                    IconButton(
                      tooltip: 'Increase shares',
                      onPressed: () =>
                          _select(() => _weights[id] = _weight(id) + .5),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
            ],
          ),
    ];
  }

  Widget _item(_Line line, List<String> people) => Column(
    key: ObjectKey(line),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      const Divider(),
      Row(
        children: [
          Expanded(
            child: _field(
              'Item name',
              line.name,
              (v) => _change(() => line.name = v),
            ),
          ),
          IconButton(
            tooltip: 'Delete item',
            onPressed: () => _change(() => _items.remove(line)),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      _field(
        'Price',
        line.amount,
        (v) => _change(() => line.amount = v),
        money: true,
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final id in people)
            FilterChip(
              label: Text(_name(id)),
              selected: line.ids.contains(id),
              onSelected: (v) => _select(() {
                if (v) {
                  line.ids.add(id);
                } else {
                  line.ids.remove(id);
                }
              }),
            ),
        ],
      ),
    ],
  );
}
