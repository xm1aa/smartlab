import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/ui.dart';

// Sheet to edit the user's personal info
Future<void> showPersonalInfoSheet(BuildContext context) {
  return showAppSheet(
    context,
    title: 'Personal Information',
    subtitle: 'Update your profile details',
    builder: (_) => const _PersonalInfoForm(),
  );
}

class _PersonalInfoForm extends StatefulWidget {
  const _PersonalInfoForm();

  @override
  State<_PersonalInfoForm> createState() => _PersonalInfoFormState();
}

class _PersonalInfoFormState extends State<_PersonalInfoForm> {
  // Fill the fields with the current info
  late final UserModel _user = context.read<AuthProvider>().currentUser!;
  late final _first = TextEditingController(
      text: _user.firstName.isEmpty ? _user.username : _user.firstName);
  late final _last = TextEditingController(text: _user.lastName);
  late final _phone = TextEditingController(text: _user.phone);
  late final _age = TextEditingController(text: '${_user.age}');
  late final _city = TextEditingController(text: _user.city);
  late final _country = TextEditingController(text: _user.country);
  bool _saved = false;

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _age, _city, _country]) {
      c.dispose();
    }
    super.dispose();
  }

  // phone must be 10 digits if it's written
  bool get _phoneInvalid => _phone.text.isNotEmpty && _phone.text.length != 10;

  // Check the inputs and save them to the profile
  Future<void> _save() async {
    final age = int.tryParse(_age.text);
    if (_phoneInvalid || age == null || age <= 0 || age > 120) return;
    final auth = context.read<AuthProvider>();
    final ok = await auth.updateUserData(_user.copyWith(
      firstName: _first.text.trim(),
      lastName: _last.text.trim(),
      phone: _phone.text,
      age: age,
      city: _city.text.trim(),
      country: _country.text.trim(),
    ));
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(auth.error ?? 'Could not save')));
      return;
    }
    setState(() => _saved = true);
    // show "Saved!" for a moment then close
    await Future.delayed(const Duration(milliseconds: 800));
    if (mounted) Navigator.of(context).pop();
  }

  // Text field with a small label, the border turns red if the phone is wrong
  Widget _input(String label, TextEditingController c, IconData icon,
      {bool enabled = true,
      TextInputType? type,
      List<TextInputFormatter>? formatters,
      String? hint,
      Widget? labelExtra}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label, small: true, trailing: labelExtra),
        TextField(
          controller: c,
          enabled: enabled,
          keyboardType: type,
          inputFormatters: formatters,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 16),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                  color: c == _phone && _phoneInvalid ? Tw.red400 : Tw.gray200),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Tw.gray200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                  color: c == _phone && _phoneInvalid ? Tw.red400 : Tw.blue500,
                  width: 2),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final saving = context.watch<AuthProvider>().isLoading;
    final initial =
        _first.text.isNotEmpty ? _first.text[0].toUpperCase() : _user.initial;
    const gap = SizedBox(height: 16);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Avatar with the first letter of the name
        Center(
          child: Container(
            width: 80,
            height: 80,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Tw.blue500, Tw.indigo600]),
            ),
            child: Text(initial,
                style: const TextStyle(fontSize: 24, color: Colors.white)),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: _input('First Name', _first, Icons.person_outline)),
            const SizedBox(width: 12),
            Expanded(child: _input('Last Name', _last, Icons.person_outline)),
          ],
        ),
        gap,
        // email can't be changed here
        _input('Email Address', TextEditingController(text: _user.email),
            Icons.mail_outline,
            enabled: false),
        gap,
        _input(
          'Phone Number',
          _phone,
          Icons.phone_outlined,
          type: TextInputType.phone,
          formatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10)
          ],
          hint: '0000000000',
          labelExtra: _phoneInvalid
              ? const Text('— must be exactly 10 digits',
                  style: TextStyle(fontSize: 12, color: Tw.red500))
              : null,
        ),
        gap,
        _input('Age', _age, Icons.tag,
            type: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly],
            hint: 'e.g. 25'),
        gap,
        Row(
          children: [
            Expanded(child: _input('City', _city, Icons.place_outlined)),
            const SizedBox(width: 12),
            Expanded(child: _input('Country', _country, Icons.place_outlined)),
          ],
        ),
        const SizedBox(height: 24),
        BigButton(
          label: _saved ? 'Saved!' : 'Save Changes',
          icon: _saved ? Icons.check : null,
          loading: saving && !_saved,
          onPressed: _phoneInvalid ? null : _save,
        ),
      ],
    );
  }
}
