import 'dart:io';

/// Name of this device, shown to the user in their list of sessions
String deviceName() {
  // The hostname is always localhost on phones
  if (Platform.isAndroid) return 'Android';
  if (Platform.isIOS) return 'iOS';
  return Platform.localHostname;
}
