// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Telugu (`te`).
class AppLocalizationsTe extends AppLocalizations {
  AppLocalizationsTe([String locale = 'te']) : super(locale);

  @override
  String get power => 'పవర్';

  @override
  String get powerQuestion => 'మీరు ఏమి చేయాలనుకుంటున్నారు?';

  @override
  String get restart => 'రీస్టార్ట్';

  @override
  String get powerOff => 'ఆఫ్ చేయండి';

  @override
  String get cancel => 'రద్దు';

  @override
  String get close => 'మూసివేయి';

  @override
  String get continueLabel => 'కొనసాగించండి';

  @override
  String get goodMorning => 'శుభోదయం!';

  @override
  String get goodAfternoon => 'నమస్కారం!';

  @override
  String get goodEvening => 'శుభ సాయంత్రం!';

  @override
  String get pickAGame => 'ఒక ఆట ఎంచుకుని కదలడం మొదలుపెట్టండి';

  @override
  String get library => 'లైబ్రరీ';

  @override
  String get tapCardToPlay => 'ఆడటానికి కార్డుపై నొక్కండి';

  @override
  String notInstalled(String gameTitle) {
    return '$gameTitle ఇంకా ఇన్‌స్టాల్ కాలేదు';
  }

  @override
  String get contactPhysio => 'నా ఫిజియోను సంప్రదించండి';

  @override
  String get settings => 'సెట్టింగ్‌లు';

  @override
  String get taglineSkyHopper => 'నగరం మీదుగా ఎగరండి — ఒక్కో గెంతుతో';

  @override
  String get taglineCatNap => 'మీ కదలికలతో పిల్లిని మేల్కొని ఉంచండి';

  @override
  String get whoIsPlaying => 'ఈరోజు ఎవరు ఆడుతున్నారు?';

  @override
  String get chooseYourName =>
      'మీ పేరు ఎంచుకుని, సంరక్షకుడు ఇచ్చిన కోడ్ నమోదు చేయండి';

  @override
  String get selectPatient => 'రోగిని ఎంచుకోండి';

  @override
  String get otpError => 'కోడ్ సరిపోలలేదు. మళ్లీ ప్రయత్నించండి.';

  @override
  String get chooseLanguage => 'మీ భాషను ఎంచుకోండి';

  @override
  String get voiceGuideHint => 'వాయిస్ గైడ్ ఈ భాషలో మీతో మాట్లాడుతుంది';

  @override
  String goodMorningName(String name) {
    return 'శుభోదయం, $name!';
  }

  @override
  String goodAfternoonName(String name) {
    return 'నమస్కారం, $name!';
  }

  @override
  String goodEveningName(String name) {
    return 'శుభ సాయంత్రం, $name!';
  }

  @override
  String get somethingBeautiful => 'ఈరోజు అందమైనది ఒకటి మీ కోసం ఎదురుచూస్తోంది';

  @override
  String get yourWeek => 'మీ వారం';

  @override
  String get todaysRoutine => 'ఈరోజు దినచర్య';

  @override
  String get suggestions => 'సూచనలు';

  @override
  String get startToday => 'ఈరోజు మొదలుపెట్టండి';

  @override
  String get mon => 'సోమ';

  @override
  String get tue => 'మంగళ';

  @override
  String get wed => 'బుధ';

  @override
  String get thu => 'గురు';

  @override
  String get fri => 'శుక్ర';

  @override
  String get sat => 'శని';

  @override
  String get sun => 'ఆది';

  @override
  String get presSkyHopper => '10 నిమిషాలు — చేతులు పైకెత్తడం';

  @override
  String get presCatNap => '5 నిమిషాలు — సమతుల్యత మరియు అందుకోవడం';

  @override
  String get sugg1 => 'అద్భుతం! వరుసగా రెండు రోజులు.';

  @override
  String get sugg2 => 'ఈరోజు నెమ్మదిగా, పూర్తిగా చేతులు పైకెత్తండి.';

  @override
  String get sugg3 => 'మొదలుపెట్టే ముందు నీళ్లు తాగండి.';

  @override
  String get physioAssigned =>
      'Contact your care team to confirm your assigned physiotherapist.';

  @override
  String get consultNow => 'ఇప్పుడే సంప్రదించండి';

  @override
  String get consultNowSub => 'ప్రశ్న అడగండి లేదా మీ పరిస్థితి తెలియజేయండి';

  @override
  String get bookAppointment => 'అపాయింట్‌మెంట్ బుక్ చేయండి';

  @override
  String get bookAppointmentSub => 'మీకు అనుకూలమైన సమయం ఎంచుకోండి';

  @override
  String get consultRequested =>
      'Consultation request submitted. Awaiting confirmation.';

  @override
  String get appointmentRequested =>
      'Appointment request submitted. Your appointment is not confirmed yet.';

  @override
  String physioNotified(String action) {
    return '$action — మీ ఫిజియోకు తెలియజేయబడుతుంది';
  }

  @override
  String get language => 'భాష';

  @override
  String get network => 'నెట్‌వర్క్';

  @override
  String get online => 'ఆన్‌లైన్';

  @override
  String get offline => 'ఆఫ్‌లైన్';

  @override
  String get connected => 'కనెక్ట్ అయ్యింది';

  @override
  String get notConnected => 'కనెక్ట్ కాలేదు';

  @override
  String get cableUnplugged => 'కేబుల్ పెట్టలేదు';

  @override
  String get linkUpNoAddress => 'లింక్ ఉంది, చిరునామా లేదు';

  @override
  String get scan => 'స్కాన్';

  @override
  String get scanning => 'నెట్‌వర్క్‌ల కోసం వెతుకుతోంది…';

  @override
  String get noNetworksFound => 'నెట్‌వర్క్‌లు ఏవీ కనబడలేదు';

  @override
  String get noNetworkHardware => 'నెట్‌వర్క్ హార్డ్‌వేర్ కనబడలేదు';

  @override
  String get networkServiceUnavailable => 'నెట్‌వర్క్ సేవ అందుబాటులో లేదు';

  @override
  String get scanFailed => 'స్కాన్ విఫలమైంది — నెట్‌వర్క్ సేవ అందుబాటులో లేదు';

  @override
  String get connectionFailed =>
      'కనెక్షన్ విఫలమైంది — నెట్‌వర్క్ సేవ అందుబాటులో లేదు';

  @override
  String get enterPassword => 'పాస్‌వర్డ్ నమోదు చేయండి';

  @override
  String passwordFor(String ssid) {
    return '\"$ssid\" పాస్‌వర్డ్';
  }

  @override
  String get wifi => 'వై-ఫై';

  @override
  String get ethernet => 'ఈథర్నెట్';

  @override
  String get timeFormat => 'సమయ ఆకృతి';

  @override
  String get hour12 => '12-గంటల';

  @override
  String get hour24 => '24-గంటల';

  @override
  String get changeTimeZone => 'మార్చు';

  @override
  String get selectTimeZone => 'సమయ మండలం ఎంచుకోండి';

  @override
  String get searchTimeZones => 'సమయ మండలాలు వెతకండి…';

  @override
  String get physioPatientRequired =>
      'Please select a patient before submitting a request.';

  @override
  String get physioRequestFailed =>
      'We could not confirm submission. Check with your care team before retrying.';

  @override
  String get patientsUnavailable =>
      'Patient sign-in is unavailable. Please try again later.';

  @override
  String get noPatients => 'No patients are available.';

  @override
  String get signInUnavailable =>
      'Could not complete sign-in. Please try again.';

  @override
  String get retry => 'Retry';

  @override
  String get weekUnavailable => 'Weekly progress is not available yet.';

  @override
  String get routineUnavailable =>
      'Your prescribed routine is not available yet.';

  @override
  String get recommendationsUnavailable =>
      'Your recommendations are not available yet.';
}
