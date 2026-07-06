import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main.dart' show C;

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.parchment,
      appBar: AppBar(
        title: Text('Réglages',
            style: GoogleFonts.cinzelDecorative(
                color: C.goldLight, fontSize: 17,
                fontWeight: FontWeight.w700)),
        backgroundColor: C.darkBg,
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        _SettingsTile(
            icon: Icons.info_outline,
            label: 'Version',
            value: '1.0.0 (MVP)'),
        _SettingsTile(
            icon: Icons.bug_report_outlined,
            label: 'Signaler un bug',
            value: '',
            onTap: () {}),
      ]),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  const _SettingsTile(
      {required this.icon,
      required this.label,
      required this.value,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: C.parchmentDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.parchmentBorder),
      ),
      child: ListTile(
        leading: Icon(icon, color: C.textSecondary, size: 20),
        title: Text(label,
            style: GoogleFonts.lato(
                color: C.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 14)),
        trailing: value.isNotEmpty
            ? Text(value,
                style:
                    GoogleFonts.lato(color: C.textSecondary, fontSize: 13))
            : (onTap != null
                ? const Icon(Icons.chevron_right, color: C.textSecondary)
                : null),
        onTap: onTap,
      ),
    );
  }
}