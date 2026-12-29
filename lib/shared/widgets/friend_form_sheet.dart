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
      return;
    }
    Navigator.of(context).pop(
      FriendFormResult(
        name: name,
        handle: _handleCtrl.text.trim().isEmpty ? null : _handleCtrl.text.trim(),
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
    final previewName = _nameCtrl.text.trim().isEmpty ? 'Alex' : _nameCtrl.text;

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
                        'Track shared purchases & paybacks',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Name *',
                hintText: 'e.g. Maja Kowalska',
                errorText: _nameError,
              ),
              onChanged: (_) => setState(() => _nameError = null),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _handleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Phone / Handle (optional)',
                      hintText: '@maja or +48...',
                    ),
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
                      labelText: 'Emoji',
                      hintText: '😎',
                      counterText: '',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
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
              spacing: 10,
              runSpacing: 10,
              children: kAvatarColorValues.map((c) {
                final selected = c == _selectedColor;
                return GestureDetector(
                  onTap: () => setState(() => _selectedColor = c),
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
    );
  }
}
