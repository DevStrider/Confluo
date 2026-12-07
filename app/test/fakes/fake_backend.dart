import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/backend_client.dart';

/// A [Backend] whose answers the test sets. Set an `*Error` field to make
/// that call throw instead.
class FakeBackend implements Backend {
  List<LinkedAccount> accounts = [];
  RefreshResult refreshResult = const RefreshResult(inserted: 0, updated: 0, added: 0);
  List<Post> posts = [];

  Object? sessionError;
  Object? meError;
  Object? refreshError;
  Object? feedError;

  int sessionCalls = 0;
  int meCalls = 0;
  int refreshCalls = 0;
  int feedCalls = 0;
  final disconnected = <SocialPlatform>[];

  @override
  Future<String> ensureSession() async {
    sessionCalls++;
    if (sessionError != null) throw sessionError!;
    return 'tok';
  }

  @override
  Future<List<LinkedAccount>> me() async {
    meCalls++;
    if (meError != null) throw meError!;
    return accounts;
  }

  @override
  Uri authStartUri(SocialPlatform p, String token) =>
      Uri.parse('http://localhost:3000/auth/${p.name}/start?session=$token');

  @override
  Future<void> disconnect(SocialPlatform p) async {
    disconnected.add(p);
    accounts = accounts.where((a) => a.platform != p).toList();
  }

  @override
  Future<RefreshResult> refresh() async {
    refreshCalls++;
    if (refreshError != null) throw refreshError!;
    return refreshResult;
  }

  @override
  Future<List<Post>> feed({int limit = 300}) async {
    feedCalls++;
    if (feedError != null) throw feedError!;
    return posts;
  }
}
