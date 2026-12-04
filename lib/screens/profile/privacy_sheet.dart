import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/test_provider.dart';
import '../../widgets/ui.dart';

// Sheet for changing the password and deleting the account
Future<void> showPrivacySheet(BuildContext context) {
  return showAppSheet(
    context,
    title: 'Privacy & Security',
    subtitle: 'Manage your account security',
    builder: (_) => const _PrivacyForm(),
  );
}

class _PrivacyForm extends StatefulWidget {
  const _PrivacyForm();

  @override
  State<_PrivacyForm> createState() => _PrivacyFormState();
}

class _PrivacyFormState extends State<_PrivacyForm> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  // show/hide state for each of the 3 password fields
  final _show = [false, false, false];
  bool _updated = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  // all three fields are filled
  bool get _ready =>
      _current.text.isNotEmpty &&
      _new.text.isNotEmpty &&
      _confirm.text.isNotEmpty;

  // Check the new password then change it in Firebase
  Future<void> _updatePassword() async {
    setState(() => _error = null);
    if (_new.text != _confirm.text) {
      setState(() => _error = 'New passwords do not match');
      return;
    }
    if (_new.text.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters');
      return;
    }
    final auth = context.read<AuthProvider>();
    final ok = await auth.changePassword(
        currentPassword: _current.text, newPassword: _new.text);
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = auth.error);
      return;
    }
    _current.clear();
    _new.clear();
    _confirm.clear();
    setState(() => _updated = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _updated = false);
  }

  // Ask for the password to confirm, then delete the account and all its data
  Future<void> _deleteAccount() async {
    final password = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently deletes your profile and all your test results. This cannot be undone.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(
                  hintText: 'Enter your password to confirm'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Tw.red600)),
          ),
        ],
      ),
    );
    final pass = password.text;
    password.dispose();
    if (confirmed != true || pass.isEmpty || !mounted) return;

    final auth = context.read<AuthProvider>();
    final tests = context.read<TestProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await auth.deleteAccount(pass);
    if (ok) {
      tests.clear();
      navigator.pop();
      messenger.showSnackBar(
          const SnackBar(content: Text('Your account has been deleted')));
    } else {
      messenger.showSnackBar(
          SnackBar(content: Text(auth.error ?? 'Could not delete account')));
    }
  }

  // Password field with a show/hide button
  Widget _passwordField(int i, TextEditingController c, String hint) {
    return TextField(
      controller: c,
      obscureText: !_show[i],
      onChanged: (_) => setState(() {}),
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.lock_outline, size: 16),
        suffixIcon: IconButton(
          icon: Icon(
              _show[i]
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 16),
          onPressed: () => setState(() => _show[i] = !_show[i]),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Tw.gray200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Tw.blue500, width: 2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Password strength based on the length
    final strength = _new.text.isEmpty
        ? null
        : _new.text.length < 6
            ? ('Weak', Tw.red400, 0.25)
            : _new.text.length < 10
                ? ('Fair', const Color(0xFFFACC15), 0.5)
                : ('Strong', const Color(0xFF22C55E), 1.0);
    final loading = context.watch<AuthProvider>().isLoading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Change Password'),
        _passwordField(0, _current, 'Current password'),
        const SizedBox(height: 12),
        _passwordField(1, _new, 'New password'),
        if (strength != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: strength.$3,
              minHeight: 6,
              backgroundColor: Tw.gray200,
              valueColor: AlwaysStoppedAnimation(strength.$2),
            ),
          ),
          const SizedBox(height: 4),
          Text('Password strength: ${strength.$1}',
              style: const TextStyle(fontSize: 12, color: Tw.muted)),
        ],
        const SizedBox(height: 12),
        _passwordField(2, _confirm, 'Confirm new password'),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(fontSize: 13, color: Tw.red600)),
        ],
        const SizedBox(height: 12),
        BigButton(
          label: _updated ? 'Password Updated!' : 'Update Password',
          icon: _updated ? Icons.check : null,
          color: _ready ? Tw.blue600 : Tw.gray100,
          textColor: _ready ? Colors.white : Tw.gray400,
          loading: loading && !_updated,
          onPressed: _ready ? _updatePassword : null,
        ),
        const SizedBox(height: 24),
        const SectionLabel('Data & Privacy'),
        GroupBox(
          children: [
            SettingRow(
              icon: Icons.delete_outline,
              label: 'Delete Account',
              description: 'Permanently remove your data',
              iconBackground: Tw.red100,
              iconColor: Tw.red500,
              labelColor: Tw.red600,
              trailing:
                  const Icon(Icons.chevron_right, size: 16, color: Tw.gray400),
              onTap: loading ? null : _deleteAccount,
            ),
          ],
        ),
      ],
    );
  }
}
