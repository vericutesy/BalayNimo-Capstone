import 'package:flutter/material.dart';

class LandlordApplyPage extends StatelessWidget {
  const LandlordApplyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Apply as Landlord')),
      body: const Center(child: Text('Application form (next step)')),
    );
  }
}
