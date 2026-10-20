# Patient frontend integration

`OrganisationScreen(service: yourPatientService)` accepts a `PatientService`
implementation from `launcher/lib/patient_service.dart`. Implement
`listPatients()` and `authenticate(patientId, pin)` using the agreed API.
Patient IDs must be unique and stable. Authentication returns the verified patient,
returns null for a rejected PIN, and throws for a service failure. The frontend
stores the authenticated ID and name in memory and clears them when returning
from the profile. API token handling belongs in the eventual service implementation.

The default service is unavailable: it never supplies demo patients or accepts a
PIN. Login therefore remains unavailable until the service is connected.
Care cards intentionally show unavailable data until the care API is integrated.
They do not infer that unavailable routines are empty or incomplete.

The existing physio service is unchanged. The UI distinguishes submission from
confirmation and prevents repeat submissions of an accepted request while that
screen remains open. This is a UI guard, not backend idempotency. An unconfirmed
submission asks the patient to check with the care team before retrying.

New status text currently falls back to English in the other supported locales;
translations are still needed. The old named physiotherapist was removed.

Run `flutter test test/patient_flows_test.dart` with a complete Flutter SDK.
