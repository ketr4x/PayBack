import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/constants/currencies.dart';
import '../../core/utils/reminder_formatter.dart';
import '../../data/models/domain_models.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/adaptive_body.dart';
import '../../shared/widgets/payback_logo.dart';
import '../../shared/widgets/section_header.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _paymentDetailsCtrl = TextEditingController();
  bool _paymentDetailsInitialized = false;
  bool _busy = false;

  @override
  void dispose() {
    _paymentDetailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _savePaymentDetails() async {
    HapticFeedback.mediumImpact();
    await ref.read(repositoryProvider).updateSettings(
          paymentDetails: _paymentDetailsCtrl.text.trim(),
        );
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Payment details saved for chat reminders.')),
    );
  }

  Future<void> _exportBackupCopy() async {
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final json = await ref.read(repositoryProvider).exportBackupJson();
      await Clipboard.setData(ClipboardData(text: json));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Full JSON backup copied to clipboard.'),
        ),
      );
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
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not share backup file: $e')),
      );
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
      await ref.read(repositoryProvider).importBackupJson(raw.trim());
      _paymentDetailsInitialized = false;
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup restored successfully!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectCurrency(String code, String currentCode) async {
    if (code == currentCode) return;
    HapticFeedback.selectionClick();
    final hasPurchases =
        (ref.read(purchasesProvider).value ?? const []).isNotEmpty;
    if (hasPurchases) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Switch display currency to $code?'),
          content: const Text(
            'This changes the currency symbol and formatting across all existing purchases and balances without converting numerical amounts.',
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
    await ref.read(repositoryProvider).updateSettings(currencyCode: code);
  }

  Future<void> _confirmSeedDemoData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Load Demo Data?'),
        content: const Text(
          'This replaces current data with realistic sample friends, squads, cinema/pizza/concert purchases, partial payments, and history so you can explore every feature.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Load Demo Data'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).seedDemoData();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demo data loaded!')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Data?'),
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
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(repositoryProvider).clearAllData();
      _paymentDetailsCtrl.clear();
      _paymentDetailsInitialized = true;
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All local data cleared.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(settingsStreamProvider);
    final settings = settingsAsync.value ?? const AppSettingsData();
    if (!_paymentDetailsInitialized && settingsAsync.hasValue) {
      _paymentDetailsCtrl.text = settings.paymentDetails;
      _paymentDetailsInitialized = true;
    }
    final repo = ref.read(repositoryProvider);
    final scheme = Theme.of(context).colorScheme;
    final samplePreview = ReminderFormatter.formatFriendReminder(
      friendName: 'Kuba',
      unpaidItems: [
        ReminderItemLine(
          purchaseTitle: 'Cinema Tickets',
          date: DateTime.now().subtract(const Duration(days: 2)),
          remainingMinor: 4200,
          totalShareMinor: 4200,
        ),
      ],
      currency: settings.currency,
      paymentDetails: _paymentDetailsCtrl.text,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: AdaptivePageBody(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          children: [
            const SectionHeader(
              title: 'Appearance & Currency',
              subtitle: 'Customize look, feel, and default formatting',
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Theme Mode',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('System'),
                            icon: Icon(Icons.brightness_auto_rounded, size: 17),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_rounded, size: 17),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_rounded, size: 17),
                          ),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (selected) {
                          HapticFeedback.selectionClick();
                          repo.updateSettings(themeMode: selected.first);
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Display Currency',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Formats all amounts using this symbol (no FX conversion).',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: CurrencyConfig.presets.map((c) {
                        final selected = c.code == settings.currencyCode;
                        return ChoiceChip(
                          selected: selected,
                          label: Text('${c.code} (${c.symbol})'),
                          onSelected: (_) =>
                              _selectCurrency(c.code, settings.currencyCode),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Include myself in splits by default'),
                      subtitle: const Text(
                        'Your own share is marked covered automatically',
                      ),
                      value: settings.defaultIncludeSelf,
                      onChanged: (v) {
                        HapticFeedback.selectionClick();
                        repo.updateSettings(defaultIncludeSelf: v);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Your Payment Details',
              subtitle: 'Appended automatically when copying chat reminders',
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _paymentDetailsCtrl,
                      maxLines: 3,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'BLIK / IBAN / Revolut / Handle',
                        hintText:
                            'e.g.\nBLIK: +48 500 000 000\nRevolut: @yourname',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest
                            .withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: scheme.outline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 14,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Live reminder preview',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontSize: 11.5,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            samplePreview,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(height: 1.38),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: _savePaymentDetails,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Save Details'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Backup & Data',
              subtitle: 'All data stays offline on your device in SQLite',
            ),
            const SizedBox(height: 10),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _SettingsActionTile(
                    icon: Icons.ios_share_rounded,
                    iconColor: PayBackColors.sky,
                    title: 'Export & Share JSON Backup',
                    subtitle: 'Save or send a portable backup file',
                    enabled: !_busy,
                    onTap: _exportBackupShareFile,
                  ),
                  const Divider(height: 1, indent: 64),
                  _SettingsActionTile(
                    icon: Icons.copy_all_rounded,
                    iconColor: const Color(0xFF4F46E5),
                    title: 'Copy JSON Backup to Clipboard',
                    subtitle: 'Quick text export of all records',
                    enabled: !_busy,
                    onTap: _exportBackupCopy,
                  ),
                  const Divider(height: 1, indent: 64),
                  _SettingsActionTile(
                    icon: Icons.restore_rounded,
                    iconColor: PayBackColors.amber,
                    title: 'Import JSON Backup',
                    subtitle: 'Restore from a previously exported JSON',
                    enabled: !_busy,
                    onTap: _showImportDialog,
                  ),
                  const Divider(height: 1, indent: 64),
                  _SettingsActionTile(
                    icon: Icons.auto_awesome_rounded,
                    iconColor: PayBackColors.emerald,
                    title: 'Load Demo Data',
                    subtitle:
                        'Populate sample friends, squads & cinema/dinner splits',
                    enabled: !_busy,
                    onTap: _confirmSeedDemoData,
                  ),
                  const Divider(height: 1, indent: 64),
                  _SettingsActionTile(
                    icon: Icons.delete_forever_outlined,
                    iconColor: PayBackColors.rose,
                    title: 'Clear All Local Data',
                    titleColor: PayBackColors.rose,
                    subtitle: 'Start completely fresh',
                    enabled: !_busy,
                    onTap: _confirmClearAll,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const PayBackLogo(size: 40),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PayBack',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Offline-first group payback tracker · dev.ketr4x.payback',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
    this.titleColor,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      enabled: enabled,
      onTap: onTap,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, size: 20, color: iconColor),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: titleColor,
        ),
      ),
      subtitle: Text(subtitle),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: Theme.of(context).textTheme.bodySmall?.color,
      ),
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
      _controller.text = clip!.text!;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import JSON Backup'),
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
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Restore Backup'),
        ),
      ],
    );
  }
}
