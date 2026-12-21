import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../domain/app_user.dart';

class AuthState {
  const AuthState({
    this.currentUser,
    this.availableUsers = const [],
    this.isLoading = true,
    this.errorMessage,
  });

  final AppUser? currentUser;
  final List<AppUser> availableUsers;
  final bool isLoading;
  final String? errorMessage;

  bool get isAuthenticated => currentUser != null;

  AuthState copyWith({
    AppUser? currentUser,
    bool clearCurrentUser = false,
    List<AppUser>? availableUsers,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      currentUser: clearCurrentUser ? null : (currentUser ?? this.currentUser),
      availableUsers: availableUsers ?? this.availableUsers,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._ref) : super(const AuthState()) {
    loadAccounts();
  }

  final Ref _ref;

  Future<void> loadAccounts() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = _ref.read(userRepositoryProvider);
      final users = await repo.getAllUsers();
      AppUser? refreshedCurrent;
      if (state.currentUser != null) {
        refreshedCurrent = users.firstWhere(
          (u) => u.id == state.currentUser!.id,
          orElse: () => state.currentUser!,
        );
      }
      state = state.copyWith(
        availableUsers: users,
        currentUser: refreshedCurrent,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat daftar akun: $e',
      );
    }
  }

  Future<bool> loginWithCredentials({
    required String email,
    required String pin,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = _ref.read(userRepositoryProvider);
      final user = await repo.authenticate(email: email, pin: pin);
      if (user == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Email atau PIN tidak cocok. PIN bawaan adalah 123456.',
        );
        return false;
      }

      await _ref
          .read(auditLogRepositoryProvider)
          .record(
            actor: user,
            action: 'LOGIN',
            entityType: 'auth',
            entityId: user.id,
            details: 'Masuk sebagai ${user.role.label} (${user.email})',
          );
      notifyDataChanged(_ref);

      final users = await repo.getAllUsers();
      state = state.copyWith(
        currentUser: user,
        availableUsers: users,
        isLoading: false,
        clearError: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Terjadi kesalahan saat masuk: $e',
      );
      return false;
    }
  }

  /// Instant role/account switch for testing Admin vs Finance Staff RBAC.
  Future<void> switchAccount(AppUser targetUser) async {
    final previous = state.currentUser;
    state = state.copyWith(currentUser: targetUser, clearError: true);

    await _ref
        .read(auditLogRepositoryProvider)
        .record(
          actor: targetUser,
          action: previous == null ? 'QUICK_LOGIN' : 'SWITCH_ROLE',
          entityType: 'auth',
          entityId: targetUser.id,
          details: previous == null
              ? 'Login cepat sebagai ${targetUser.name} (${targetUser.role.label})'
              : 'Beralih peran dari ${previous.name} (${previous.role.label}) ke ${targetUser.name} (${targetUser.role.label})',
        );
    notifyDataChanged(_ref);
  }

  Future<void> logout() async {
    final current = state.currentUser;
    if (current != null) {
      await _ref
          .read(auditLogRepositoryProvider)
          .record(
            actor: current,
            action: 'LOGOUT',
            entityType: 'auth',
            entityId: current.id,
            details: 'Keluar dari sesi ${current.role.label}',
          );
      notifyDataChanged(_ref);
    }
    state = state.copyWith(clearCurrentUser: true, clearError: true);
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
  (ref) {
    return AuthController(ref);
  },
);

final currentUserProvider = Provider<AppUser?>((ref) {
  return ref.watch(authControllerProvider).currentUser;
});
