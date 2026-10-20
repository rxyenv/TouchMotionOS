import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../physio_service.dart';
import '../session.dart';
import '../widgets/focusable_tap.dart';
import '../widgets/power_button.dart';

/// Contact-my-physio screen: consult a physio or book an appointment.
class PhysioScreen extends StatefulWidget {
  const PhysioScreen({super.key, this.service});
  final PhysioService? service;

  @override
  State<PhysioScreen> createState() => _PhysioScreenState();
}

class _PhysioScreenState extends State<PhysioScreen> {
  late final PhysioService _service = widget.service ?? PhysioService();
  PhysioRequestType? _submitting;
  final _submitted = <PhysioRequestType>{};

  static const _ink = Color(0xFF1C1C1E);
  static const _lavender = Color(0xFFF2E7FA);
  static const _lavenderDeep = Color(0xFFE3CDF6);

  Future<void> _submit(PhysioRequestType type) async {
    if (_submitting != null || _submitted.contains(type)) return;
    final l10n = AppLocalizations.of(context)!;
    final patientName = Session.patientName;
    if (patientName == null || patientName.trim().isEmpty) {
      _showMessage(l10n.physioPatientRequired);
      return;
    }
    setState(() => _submitting = type);
    try {
      await _service.submit(patientName, type);
      if (!mounted) return;
      setState(() => _submitted.add(type));
      final currentL10n = AppLocalizations.of(context)!;
      _showMessage(
        type == PhysioRequestType.consultation
            ? currentL10n.consultRequested
            : currentL10n.appointmentRequested,
      );
    } catch (_) {
      if (mounted)
        _showMessage(AppLocalizations.of(context)!.physioRequestFailed);
    } finally {
      if (mounted) setState(() => _submitting = null);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: _ink,
        content: Text(message),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final screenH = MediaQuery.of(context).size.height;
    double sx(double val) => val * (screenW / 1920.0);
    double sy(double val) => val * (screenH / 1080.0);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned(top: 16, right: 16, child: const PowerButton()),
          Positioned(
            top: sy(56),
            left: sx(72),
            child: IconButton(
              icon: Icon(Icons.chevron_left, size: sy(44), color: _ink),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: sx(900)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: sy(64),
                    backgroundColor: _lavenderDeep,
                    child: Icon(Icons.support_agent, color: _ink, size: sy(64)),
                  ),
                  SizedBox(height: sy(32)),
                  Text(
                    l10n.contactPhysio,
                    style: TextStyle(
                      color: _ink,
                      fontSize: sy(56),
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                  SizedBox(height: sy(12)),
                  Text(
                    l10n.physioAssigned,
                    style: TextStyle(
                      color: _ink.withValues(alpha: 0.55),
                      fontSize: sy(24),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(height: sy(64)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _actionCard(
                        context,
                        sx,
                        sy,
                        icon: Icons.videocam_outlined,
                        title:
                            _submitted.contains(PhysioRequestType.consultation)
                            ? l10n.consultRequested
                            : l10n.consultNow,
                        subtitle: l10n.consultNowSub,
                        loading: _submitting == PhysioRequestType.consultation,
                        onTap:
                            _submitting == null &&
                                !_submitted.contains(
                                  PhysioRequestType.consultation,
                                )
                            ? () => _submit(PhysioRequestType.consultation)
                            : null,
                      ),
                      SizedBox(width: sx(40)),
                      _actionCard(
                        context,
                        sx,
                        sy,
                        icon: Icons.calendar_month_outlined,
                        title:
                            _submitted.contains(PhysioRequestType.appointment)
                            ? l10n.appointmentRequested
                            : l10n.bookAppointment,
                        subtitle: l10n.bookAppointmentSub,
                        loading: _submitting == PhysioRequestType.appointment,
                        onTap:
                            _submitting == null &&
                                !_submitted.contains(
                                  PhysioRequestType.appointment,
                                )
                            ? () => _submit(PhysioRequestType.appointment)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionCard(
    BuildContext context,
    double Function(double) sx,
    double Function(double) sy, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
    required bool loading,
  }) {
    return FocusableTap(
      onTap: onTap,
      borderRadius: BorderRadius.circular(sy(28)),
      child: Container(
        width: sx(380),
        padding: EdgeInsets.all(sy(36)),
        decoration: BoxDecoration(
          color: _lavender,
          borderRadius: BorderRadius.circular(sy(28)),
          border: Border.all(color: _ink.withValues(alpha: 0.12), width: 1.3),
        ),
        child: Column(
          children: [
            if (loading)
              SizedBox(
                width: sy(56),
                height: sy(56),
                child: const CircularProgressIndicator(),
              )
            else
              Icon(icon, color: _ink, size: sy(56)),
            SizedBox(height: sy(20)),
            Text(
              title,
              style: TextStyle(
                color: _ink,
                fontSize: sy(30),
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: sy(8)),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _ink.withValues(alpha: 0.55),
                fontSize: sy(20),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
