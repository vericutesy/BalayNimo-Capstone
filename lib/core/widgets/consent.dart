import 'package:flutter/material.dart';

const _terms = '''
TERMS AND CONDITIONS
1. Give true and accurate information.
2. Do not post fake listings, scam or harass other users.
3. Rental agreements are between the tenant and landlord. BalayNimo does not enforce them legally.
4. Accounts that break these terms may be suspended.

DATA PRIVACY NOTICE (Republic Act No. 10173)
We collect your name, email, mobile number, ID details, ID photos and selfie to create your account, verify your identity and manage rentals. Your data is stored using Firebase and Supabase. Administrators review it for verification.

You may ask to see, correct or delete your data by contacting the BalayNimo team.
''';

class ConsentBox extends StatelessWidget {
  const ConsentBox(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Column(children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(label),
          value: value,
          onChanged: (v) => onChanged(v ?? false),
        ),
        TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Terms and Privacy'),
              content: const SingleChildScrollView(child: Text(_terms)),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close')),
              ],
            ),
          ),
          child: const Text('Read Terms and Privacy Notice'),
        ),
      ]);
}