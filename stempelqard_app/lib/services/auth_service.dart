import '../models/app_user.dart';

class AuthService {
  Future<AppUser> currentUser() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    return const AppUser(
      id: 'demo-user',
      displayName: 'Sam',
      email: 'sam@example.test',
    );
  }
}
