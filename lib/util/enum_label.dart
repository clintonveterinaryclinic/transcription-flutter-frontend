import 'package:protobuf/protobuf.dart';

/// Name of a proto enum value that can be shown to the user, so
/// PENDING_APPROVAL is Pending approval
String enumLabel(ProtobufEnum value) {
  final words = value.name.replaceAll('_', ' ');
  return words[0] + words.substring(1).toLowerCase();
}
