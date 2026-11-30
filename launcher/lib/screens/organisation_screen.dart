import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../session.dart';
import '../patient_service.dart';
import '../widgets/focusable_tap.dart';
import '../widgets/power_button.dart';
import 'patient_profile_screen.dart';

/// Patient selection and PIN entry backed by an injectable service.
class OrganisationScreen extends StatefulWidget {
  const OrganisationScreen({
    super.key,
    this.service = const UnavailablePatientService(),
  });

  final PatientService service;

  @override
  State<OrganisationScreen> createState() => _OrganisationScreenState();
}

class _OrganisationScreenState extends State<OrganisationScreen> {
  static const _ink = Color(0xFF1C1C1E);
  static const _lavender = Color(0xFFF2E7FA);
  static const _lavenderDeep = Color(0xFFE3CDF6);

  List<Patient> _patients = [];
  String? _selected;
  final _otp = <String>[];
  String? _error;
  bool _loading = true;
  bool _verifying = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _loadPatients();
  }

  Future<void> _loadPatients() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final patients = await widget.service.listPatients();
      if (!mounted) return;
      setState(() {
        _patients = patients;
        _loading = false;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
    }
  }

  void _pressDigit(String d) {
    if (_verifying || _selected == null || _otp.length >= 4) return;
    setState(() {
      _otp.add(d);
      _error = null;
    });
    if (_otp.length == 4) _verify();
  }

  void _backspace() {
    if (_verifying || _otp.isEmpty) return;
    setState(() => _otp.removeLast());
  }

  Future<void> _verify() async {
    final patientId = _selected;
    if (_verifying || patientId == null) return;
    final pin = _otp.join();
    setState(() {
      _verifying = true;
      _otp.clear();
      _error = null;
    });
    try {
      final patient = await widget.service.authenticate(patientId, pin);
      if (!mounted) return;
      if (patient == null || patient.id != patientId) {
        setState(() => _error = AppLocalizations.of(context)!.otpError);
        return;
      }
      Session.patientName = patient.name;
      Session.patientId = patient.id;
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const PatientProfileScreen()));
      Session.patientName = null;
      Session.patientId = null;
    } catch (_) {
      if (mounted)
        setState(
          () => _error = AppLocalizations.of(context)!.signInUnavailable,
        );
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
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
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: sx(720)),
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(vertical: sy(16)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.whoIsPlaying,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _ink,
                        fontSize: sy(56),
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                      ),
                    ),
                    SizedBox(height: sy(12)),
                    Text(
                      l10n.chooseYourName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _ink.withValues(alpha: 0.55),
                        fontSize: sy(24),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    SizedBox(height: sy(48)),

                    if (_loading)
                      const Center(child: CircularProgressIndicator())
                    else if (_loadFailed || _patients.isEmpty) ...[
                      Text(
                        _loadFailed
                            ? l10n.patientsUnavailable
                            : l10n.noPatients,
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        autofocus: true,
                        onPressed: _loadPatients,
                        child: Text(l10n.retry),
                      ),
                    ],
                    // Patient dropdown.
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: sx(28)),
                      decoration: BoxDecoration(
                        color: _lavender,
                        borderRadius: BorderRadius.circular(sy(20)),
                        border: Border.all(
                          color: _ink.withValues(alpha: 0.12),
                          width: 1.3,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          autofocus: _patients.isNotEmpty,
                          value: _selected,
                          isExpanded: true,
                          hint: Text(
                            l10n.selectPatient,
                            style: TextStyle(
                              color: _ink.withValues(alpha: 0.45),
                              fontSize: sy(26),
                            ),
                          ),
                          style: TextStyle(
                            color: _ink,
                            fontSize: sy(26),
                            fontWeight: FontWeight.w600,
                          ),
                          items: [
                            for (final p in _patients)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(p.name),
                              ),
                          ],
                          onChanged: _verifying || _loading
                              ? null
                              : (v) => setState(() {
                                  _selected = v;
                                  _otp.clear();
                                  _error = null;
                                }),
                        ),
                      ),
                    ),

                    if (_selected != null) ...[
                      SizedBox(height: sy(48)),

                      // OTP boxes.
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (i) {
                          final filled = i < _otp.length;
                          return Container(
                            width: sx(88),
                            height: sy(104),
                            margin: EdgeInsets.symmetric(horizontal: sx(10)),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: filled ? _lavenderDeep : _lavender,
                              borderRadius: BorderRadius.circular(sy(18)),
                              border: Border.all(
                                color: _ink.withValues(alpha: 0.12),
                                width: 1.3,
                              ),
                            ),
                            child: Text(
                              filled ? '•' : '',
                              style: TextStyle(
                                color: _ink,
                                fontSize: sy(44),
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          );
                        }),
                      ),

                      if (_error != null) ...[
                        SizedBox(height: sy(16)),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.red.shade400,
                            fontSize: sy(22),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],

                      SizedBox(height: sy(32)),
                      if (_verifying)
                        const Center(child: CircularProgressIndicator())
                      else
                        _keypad(sx, sy),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _keypad(double Function(double) sx, double Function(double) sy) {
    Widget key(String label, {VoidCallback? onTap}) {
      return FocusableTap(
        onTap: onTap ?? () => _pressDigit(label),
        borderRadius: BorderRadius.circular(sy(16)),
        child: Container(
          width: sx(140),
          height: sy(88),
          margin: EdgeInsets.all(sy(6)),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(sy(16)),
            border: Border.all(color: _ink.withValues(alpha: 0.15), width: 1.3),
          ),
          child: label == '<'
              ? Icon(Icons.backspace_outlined, color: _ink, size: sy(30))
              : Text(
                  label,
                  style: TextStyle(
                    color: _ink,
                    fontSize: sy(32),
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      );
    }

    return Column(
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (final d in row) key(d)],
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(width: sx(152)),
            key('0'),
            key('<', onTap: _backspace),
          ],
        ),
      ],
    );
  }
}
