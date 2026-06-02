class AppUser {
  const AppUser({
    required this.id,
    required this.displayName,
    required this.email,
    this.profile,
  });

  final String id;
  final String displayName;
  final String email;
  final UserProfile? profile;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      displayName: json['displayName'] as String,
      email: json['email'] as String,
      profile:
          json['profile'] == null
              ? null
              : UserProfile.fromJson(json['profile'] as Map<String, dynamic>),
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.userId,
    required this.displayName,
    required this.locale,
    this.avatarUrl,
  });

  final String userId;
  final String displayName;
  final String locale;
  final String? avatarUrl;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: json['userId'] as String,
      displayName: json['displayName'] as String,
      locale: json['locale'] as String,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}
