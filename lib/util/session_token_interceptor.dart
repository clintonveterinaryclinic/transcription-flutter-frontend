import 'package:grpc/grpc.dart';

/// Adds the session token to every request made by the clients that use it.
///
/// The token is looked up on each request, so clients keep working after
/// logging in or out. Requests are sent without one if there isn't a token.
class SessionTokenInterceptor extends ClientInterceptor {
  SessionTokenInterceptor(this._getToken);

  static const metadataKey = 'x-session-token';

  final String? Function() _getToken;

  @override
  ResponseFuture<R> interceptUnary<Q, R>(
    ClientMethod<Q, R> method,
    Q request,
    CallOptions options,
    ClientUnaryInvoker<Q, R> invoker,
  ) => invoker(method, request, _addToken(options));

  @override
  ResponseStream<R> interceptStreaming<Q, R>(
    ClientMethod<Q, R> method,
    Stream<Q> requests,
    CallOptions options,
    ClientStreamingInvoker<Q, R> invoker,
  ) => invoker(method, requests, _addToken(options));

  CallOptions _addToken(CallOptions options) {
    final token = _getToken();
    if (token == null) return options;
    return options.mergedWith(CallOptions(metadata: {metadataKey: token}));
  }
}
