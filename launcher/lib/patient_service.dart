/// Frontend contract for the patient API. No demo authentication fallback.
class Patient {
  const Patient({required this.id, required this.name});
  final String id;
  final String name;
}

abstract class PatientService {
  Future<List<Patient>> listPatients();

  /// Returns the authenticated patient, or null for an invalid PIN.
  /// Throws when authentication cannot be completed.
  Future<Patient?> authenticate(String patientId, String pin);
}

class UnavailablePatientService implements PatientService {
  const UnavailablePatientService();

  @override
  Future<List<Patient>> listPatients() async =>
      throw StateError('Patient service unavailable');

  @override
  Future<Patient?> authenticate(String patientId, String pin) async =>
      throw StateError('Patient service unavailable');
}
