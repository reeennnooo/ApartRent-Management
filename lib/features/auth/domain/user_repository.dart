import 'app_user.dart';

abstract class UserRepository {
  Future<List<AppUser>> getAllUsers();
  Future<AppUser?> getById(String id);
  Future<AppUser?> authenticate({required String email, required String pin});
  Future<void> updateUser(AppUser user);
}
