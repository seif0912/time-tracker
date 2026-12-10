import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_tracker/features/authentication/data/auth_providers.dart';
import 'package:firebase_auth/firebase_auth.dart';

final currentUserProvider = Provider<User?>((ref) {
  return ref.watch(authStateChangesProvider).asData?.value;
});

final currentUserIdProvider = Provider<String?>((ref) {
  return ref.watch(currentUserProvider)?.uid;
});
