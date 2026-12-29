import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/constants/currencies.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import 'theme_picker.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  Future<void> _update({
    ThemeMode? theme,
    bool? includeSelf,
    String? details,
    String? currency,
  }) async {
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(repositoryProvider)
          .updateSettings(
            themeMode: theme,
            defaultIncludeSelf: includeSelf,
            paymentDetails: details,
            currencyCode: currency,
          );
    } catch (_) {
      if (mounted) _showError('Couldn’t save your changes. Please try again.');
    }
  }

  Future<void> _chooseCurrency(CurrencyConfig current) async {
    final code = await _sheet<String>(context, 'Display currency', [
      for (final c in CurrencyConfig.presets)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: SizedBox(
            width: 44,
            child: Center(
              child: Text(
                c.symbol,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          title: Text(c.name),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Text(c.code),
              Icon(
                c == current
                    ? Icons.check_circle_rounded
                    : Icons.circle_outlined,
                color: c == current
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
            ],
          ),
          selected: c == current,
          onTap: () => Navigator.pop(context, c.code),
        ),
      const SizedBox(height: 8),
      Text(
        'This changes how amounts look. It doesn’t convert currencies.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ]);
    if (code != null && mounted) await _selectCurrency(code, current.code);
  }

  Future<void> _editDetails(String current) async {
    final result = await _sheet<String>(context, 'Payment details', [
      Text(
        'These details appear at the end of reminders you copy or share.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 18),
      _PaymentEditor(initial: current),
    ]);
    if (!mounted || result == null || result == current) return;
    await _update(details: result);
  }

  Future<void> _exportOptions() async {
    final action = await _sheet<_Export>(context, 'Export backup', [
      Text(
        'The backup includes contacts and payment details. Keep it private.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 12),
      _SettingsTile(
        icon: Icons.ios_share_rounded,
        title: 'Share JSON file',
        onTap: () => Navigator.pop(context, _Export.share),
      ),
      _SettingsTile(
        icon: Icons.copy_rounded,
        title: 'Copy JSON to clipboard',
        onTap: () => Navigator.pop(context, _Export.copy),
      ),
    ]);
    if (!mounted || action == null) return;
    if (action == _Export.share) {
      await _exportBackupShareFile();
    } else {
      await _exportBackupCopy();
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _exportBackupCopy() async {
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final json = await ref.read(repositoryProvider).exportBackupJson();
      await Clipboard.setData(ClipboardData(text: json));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Full JSON backup copied to clipboard.')),
      );
    } catch (_) {
      if (mounted) {
        _showError('Couldn’t copy the backup. Try sharing the file instead.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportBackupShareFile() async {
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final json = await ref.read(repositoryProvider).exportBackupJson();
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final file = File('${dir.path}/payback_backup_$stamp.json');
      await file.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'PayBack Backup',
          text: 'PayBack JSON backup',
        ),
      );
    } catch (_) {
      if (mounted) _showError('Couldn’t share the backup. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showImportDialog() async {
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportBackupDialog(),
    );
    if (raw == null || raw.trim().isEmpty || !mounted) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(repositoryProvider);
      await repo.importBackupJson(raw.trim());
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup restored successfully!')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Couldn’t restore this backup. Check that you pasted the full PayBack JSON file.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectCurrency(String code, String currentCode) async {
    if (code == currentCode) return;
    final hasPurchases = ref.read(purchasesProvider).value?.isNotEmpty ?? true;
    if (hasPurchases) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Switch display currency to $code?'),
          content: const Text(
            'All existing amounts will use the new currency symbol. Their values will stay the same.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Switch Currency'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _update(currency: code);
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear local data?'),
        content: const Text(
          'This permanently deletes all friends, squads, purchases, payment records, and saved payment details on this device.',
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
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).clearAllData();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('All local data cleared.')));
    } catch (_) {
      if (mounted) _showError('Couldn’t clear your data. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsStreamProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: settings.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton.icon(
              onPressed: () => ref.invalidate(settingsStreamProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry loading settings'),
            ),
          ),
          data: (value) => AdaptivePageBody(
            maxWidth: 920,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 710;
                final preferences = _preferences(value);
                final data = _dataSection();
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 26 : 18,
                    8,
                    wide ? 26 : 18,
                    28,
                  ),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 24,
                          children: [
                            Expanded(child: preferences),
                            Expanded(child: data),
                          ],
                        )
                      : Column(spacing: 24, children: [preferences, data]),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _preferences(AppSettingsData settings) {
    final currency = settings.currency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: 'Appearance',
          child: ThemePicker(
            selected: settings.themeMode,
            onChanged: _busy ? null : (mode) => _update(theme: mode),
          ),
        ),
        const SizedBox(height: 24),
        _Section(
          title: 'Preferences',
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.currency_exchange_rounded,
                  title: 'Currency',
                  value: '${currency.code}  ${currency.symbol}',
                  onTap: _busy ? null : () => _chooseCurrency(currency),
                ),
                const Divider(indent: 66),
                _SettingsTile(
                  icon: Icons.person_outline_rounded,
                  title: 'Include me in splits',
                  subtitle: 'Applies to new purchases',
                  trailing: Switch(
                    value: settings.defaultIncludeSelf,
                    onChanged: _busy ? null : (v) => _update(includeSelf: v),
                  ),
                  onTap: _busy
                      ? null
                      : () =>
                            _update(includeSelf: !settings.defaultIncludeSelf),
                ),
                const Divider(indent: 66),
                _SettingsTile(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Payment details',
                  subtitle: settings.paymentDetails.isEmpty
                      ? 'Add to reminders'
                      : 'Included in reminders',
                  onTap: _busy
                      ? null
                      : () => _editDetails(settings.paymentDetails),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _dataSection() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: 'Backup & data',
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (_busy) const LinearProgressIndicator(),
                _SettingsTile(
                  icon: Icons.file_upload_outlined,
                  title: 'Export backup',
                  onTap: _busy ? null : _exportOptions,
                ),
                const Divider(indent: 66),
                _SettingsTile(
                  icon: Icons.restore_rounded,
                  title: 'Restore backup',
                  onTap: _busy ? null : _showImportDialog,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: theme.textTheme.bodySmall?.color,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Records stay on this device. Export a backup before switching phones.',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            onPressed: _busy ? null : _confirmClearAll,
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            label: const Text('Clear local data'),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 10),
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      child,
    ],
  );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.value,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final String? subtitle;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
    final caption = subtitle ?? (largeText ? value : null);
    return ListTile(
      enabled: onTap != null,
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 21, color: scheme.onPrimaryContainer),
      ),
      title: Text(
        title,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: caption == null
          ? null
          : Text(caption, style: theme.textTheme.bodySmall),
      trailing:
          trailing ??
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              if (!largeText && value != null)
                Text(
                  value!,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              Icon(
                Icons.chevron_right_rounded,
                size: 21,
                color: theme.textTheme.bodySmall?.color,
              ),
            ],
          ),
    );
  }
}

enum _Export { share, copy }

Future<T?> _sheet<T>(
  BuildContext context,
  String title,
  List<Widget> children,
) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    ),
  ),
);

class _PaymentEditor extends StatefulWidget {
  const _PaymentEditor({required this.initial});
  final String initial;

  @override
  State<_PaymentEditor> createState() => _PaymentEditorState();
}

class _PaymentEditorState extends State<_PaymentEditor> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          autofocus: true,
          controller: _controller,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'BLIK number, IBAN or Revolut handle',
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ValueListenableBuilder(
              valueListenable: _controller,
              builder: (context, value, _) {
                final details = value.text.trim();
                return FilledButton(
                  onPressed: details == widget.initial
                      ? null
                      : () => Navigator.pop(context, details),
                  child: const Text('Save'),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _ImportBackupDialog extends StatefulWidget {
  const _ImportBackupDialog();

  @override
  State<_ImportBackupDialog> createState() => _ImportBackupDialogState();
}

class _ImportBackupDialogState extends State<_ImportBackupDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    if (clip?.text != null) {
      setState(() => _controller.text = clip!.text!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Restore backup'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Paste a PayBack JSON backup below. This will replace your current local data.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                onChanged: (_) => setState(() {}),
                maxLines: 6,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: const InputDecoration(
                  hintText:
                      '{\n  "schemaVersion": 1,\n  "app": "PayBack",\n  ...\n}',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _pasteFromClipboard,
                  icon: const Icon(Icons.content_paste_rounded, size: 16),
                  label: const Text('Paste from clipboard'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _controller.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_controller.text),
          child: const Text('Restore backup'),
        ),
      ],
    );
  }
}
