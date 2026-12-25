import 'package:grpc/grpc.dart';

/// Port used when the host doesn't include one, unless it's https
const defaultPort = 8081;

/// Parses `host`, `host:port` or a URL. Null if it isn't a valid host.
Uri? parseHost(String host) {
  // Uri drops the port if it's the default of the scheme, so http would lose
  // an explicit port 80
  host = host.trim().replaceFirst(RegExp('^http://'), '');
  final uri = Uri.tryParse(host.contains('://') ? host : 'grpc://$host');
  if (uri == null || uri.host.isEmpty || uri.host.contains('%')) return null;
  if (!uri.isScheme('grpc') && !uri.isScheme('https')) return null;
  return uri;
}

/// Makes a channel to [host], which can be anything [parseHost] accepts.
///
/// TLS is only used for https, the server doesn't support it by itself. The
/// caller has to shut the channel down. Throws a [FormatException] if [host]
/// isn't valid.
ClientChannel makeChannel(String host) {
  final uri = parseHost(host);
  if (uri == null) throw FormatException('Not a valid host', host);

  final secure = uri.isScheme('https');
  return ClientChannel(
    uri.host,
    port: uri.hasPort || secure ? uri.port : defaultPort,
    options: ChannelOptions(
      credentials: secure
          ? const ChannelCredentials.secure()
          : const ChannelCredentials.insecure(),
    ),
  );
}
