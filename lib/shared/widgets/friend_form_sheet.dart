import 'package:material_ui/material_ui.dart';

import '../../core/constants/avatar_colors.dart';
import '../../data/database/app_database.dart';
import 'friend_avatar.dart';

class FriendFormResult {
  const FriendFormResult({
    required this.name,
    this.handle,
    this.note,
    required this.avatarColor,
    this.emoji,
  });

  final String name;
  final String? handle;
  final String? note;
  final int avatarColor;
  final String? emoji;
}

Future<FriendFormResult?> showFriendFormSheet(
  BuildContext context, {
  Friend? existing,
}) {
  return showModalBottomSheet<FriendFormResult>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    builder: (ctx) => _FriendFormSheetBody(existing: existing),
  );
}

class _FriendFormSheetBody extends StatefulWidget {
  const _FriendFormSheetBody({this.existing});

  final Friend? existing;

  @override
  State<_FriendFormSheetBody> createState() => _FriendFormSheetBodyState();
}

class _FriendFormSheetBodyState extends State<_FriendFormSheetBody> {
  final _nameFocus = FocusNode();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _handleCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _emojiCtrl;
  late int _selectedColor;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final f = widget.existing;
    _nameCtrl = TextEditingController(text: f?.name ?? '');
    _handleCtrl = TextEditingController(text: f?.handle ?? '');
    _noteCtrl = TextEditingController(text: f?.note ?? '');
    _emojiCtrl = TextEditingController(text: f?.emoji ?? '');
    _selectedColor = f?.avatarColor ?? kAvatarColorValues.first;
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    _noteCtrl.dispose();
    _emojiCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Please enter a name.');
      _nameFocus.requestFocus();
      return;
    }
    Navigator.of(context).pop(
      FriendFormResult(
        name: name,
        handle: _handleCtrl.text.trim().isEmpty
            ? null
            : _handleCtrl.text.trim(),
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        avatarColor: _selectedColor,
        emoji: _emojiCtrl.text.trim().isEmpty ? null : _emojiCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEditing = widget.existing != null;
    final previewName = _nameCtrl.text.trim();

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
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
                  FriendAvatar(
                    name: previewName,
                    colorValue: _selectedColor,
                    emoji: _emojiCtrl.text,
                    radius: 26,
                    showBorder: true,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing ? 'Edit Friend' : 'Add Friend',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          'Only a name is required.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _nameCtrl,
                focusNode: _nameFocus,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Name *',
                  hintText: 'First name or nickname',
                  errorText: _nameError,
                ),
                onChanged: (_) => setState(() => _nameError = null),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth < 310 ||
                      MediaQuery.textScalerOf(context).scale(14) > 18;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: stacked
                            ? constraints.maxWidth
                            : constraints.maxWidth - 102,
                        child: TextField(
                          controller: _handleCtrl,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Phone or handle',
                          ),
                        ),
                      ),
                      SizedBox(
                        width: stacked ? constraints.maxWidth : 92,
                        child: TextField(
                          controller: _emojiCtrl,
                          textInputAction: TextInputAction.next,
                          textAlign: TextAlign.center,
                          maxLength: 2,
                          decoration: const InputDecoration(
                            labelText: 'Emoji',
                            hintText: '😎',
                            counterText: '',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. Prefers BLIK or Revolut',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Avatar color',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              Wrap(
                children: kAvatarColorValues.map((c) {
                  final selected = c == _selectedColor;
                  return Semantics(
                    selected: selected,
                    button: true,
                    label: 'Avatar color ${kAvatarColorValues.indexOf(c) + 1}',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _selectedColor = c),
                      child: Padding(
                        padding: const EdgeInsets.all(7),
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
                              ? const Icon(
                                  Icons.check,
                                  size: 18,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submit,
                  child: Text(isEditing ? 'Save Changes' : 'Add Friend'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
