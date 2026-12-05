import 'social_platform.dart';

/// A connected account on one platform.
///
/// Tokens are kept in secure storage, not with the rest of the metadata;
/// see [AccountStore].
class SocialAccount {
  const SocialAccount({
    required this.id,
    required this.platform,
    required this.handle,
    required this.displayName,
    this.avatarUrl,
    this.accessToken,
    this.refreshToken,
    this.tokenExpiresAt,
    this.instanceUrl,
    this.platformUserId,
    this.isDemo = false,
    required this.connectedAt,
  });

  /// Local id: `<platform>:<platformUserId or handle>`.
  final String id;
  final SocialPlatform platform;
  final String handle;
  final String displayName;
  final String? avatarUrl;
  final String? accessToken;
  final String? refreshToken;
  final DateTime? tokenExpiresAt;

  /// Base URL for federated networks (Mastodon instance, Bluesky PDS).
  final String? instanceUrl;

  /// The network's own user id (X user id, Bluesky DID, ...).
  final String? platformUserId;
  final bool isDemo;
  final DateTime connectedAt;

  static String makeId(SocialPlatform platform, String key) =>
      '${platform.name}:$key';

  SocialAccount copyWith({
    String? handle,
    String? displayName,
    String? avatarUrl,
    String? accessToken,
    String? refreshToken,
    DateTime? tokenExpiresAt,
  }) {
    return SocialAccount(
      id: id,
      platform: platform,
      handle: handle ?? this.handle,
      displayName: displayName ?? this.displayName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      tokenExpiresAt: tokenExpiresAt ?? this.tokenExpiresAt,
      instanceUrl: instanceUrl,
      platformUserId: platformUserId,
      isDemo: isDemo,
      connectedAt: connectedAt,
    );
  }

  SocialAccount withoutSecrets() => SocialAccount(
        id: id,
        platform: platform,
        handle: handle,
        displayName: displayName,
        avatarUrl: avatarUrl,
        tokenExpiresAt: tokenExpiresAt,
        instanceUrl: instanceUrl,
        platformUserId: platformUserId,
        isDemo: isDemo,
        connectedAt: connectedAt,
      );

  /// Metadata only. Secrets are serialised separately by [secretsToJson].
  Map<String, dynamic> toJson() => {
        'id': id,
        'platform': platform.name,
        'handle': handle,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'tokenExpiresAt': tokenExpiresAt?.toIso8601String(),
        'instanceUrl': instanceUrl,
        'platformUserId': platformUserId,
        'isDemo': isDemo,
        'connectedAt': connectedAt.toIso8601String(),
      };

  Map<String, String?> secretsToJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
      };

  factory SocialAccount.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? secrets,
  }) {
    return SocialAccount(
      id: json['id'] as String,
      platform: SocialPlatform.fromName(json['platform'] as String),
      handle: json['handle'] as String,
      displayName: json['displayName'] as String,
      avatarUrl: json['avatarUrl'] as String?,
      accessToken: secrets?['accessToken'] as String?,
      refreshToken: secrets?['refreshToken'] as String?,
      tokenExpiresAt: _date(json['tokenExpiresAt']),
      instanceUrl: json['instanceUrl'] as String?,
      platformUserId: json['platformUserId'] as String?,
      isDemo: json['isDemo'] as bool? ?? false,
      connectedAt: _date(json['connectedAt']) ?? DateTime.now(),
    );
  }

  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;
}
