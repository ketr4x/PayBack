import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/currencies.dart';
import '../data/database/app_database.dart';
import '../data/models/domain_models.dart';
import '../data/repositories/payback_repository.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final repositoryProvider = Provider<PaybackRepository>((ref) {
  return PaybackRepository(ref.watch(databaseProvider));
});

final settingsStreamProvider = StreamProvider<AppSettingsData>((ref) {
  return ref.watch(repositoryProvider).watchSettings();
});

/// Synchronous convenience accessor with safe defaults while loading.
final settingsProvider = Provider<AppSettingsData>((ref) {
  return ref.watch(settingsStreamProvider).value ?? const AppSettingsData();
});

final currencyProvider = Provider<CurrencyConfig>((ref) {
  return ref.watch(settingsProvider).currency;
});

final friendsProvider = StreamProvider<List<Friend>>((ref) {
  return ref.watch(repositoryProvider).watchFriends();
});

final purchasesProvider = StreamProvider<List<PurchaseDetail>>((ref) {
  return ref.watch(repositoryProvider).watchPurchases();
});

final squadsProvider = StreamProvider<List<SquadWithMembers>>((ref) {
  return ref.watch(repositoryProvider).watchSquads();
});

final friendSummariesProvider = Provider<AsyncValue<List<FriendSummary>>>((ref) {
  final friendsAsync = ref.watch(friendsProvider);
  final purchasesAsync = ref.watch(purchasesProvider);

  if (friendsAsync.isLoading || purchasesAsync.isLoading) {
    if (friendsAsync.hasValue && purchasesAsync.hasValue) {
      return AsyncData(
        PaybackRepository.computeFriendSummaries(
          friendsAsync.value!,
          purchasesAsync.value!,
        ),
      );
    }
    return const AsyncLoading();
  }
  if (friendsAsync.hasError) {
    return AsyncError(friendsAsync.error!, friendsAsync.stackTrace!);
  }
  if (purchasesAsync.hasError) {
    return AsyncError(purchasesAsync.error!, purchasesAsync.stackTrace!);
  }
  return AsyncData(
    PaybackRepository.computeFriendSummaries(
      friendsAsync.value ?? const [],
      purchasesAsync.value ?? const [],
    ),
  );
});

final purchaseByIdProvider =
    Provider.family<AsyncValue<PurchaseDetail?>, String>((ref, purchaseId) {
  final purchasesAsync = ref.watch(purchasesProvider);
  return purchasesAsync.whenData(
    (list) => list.where((p) => p.id == purchaseId).firstOrNull,
  );
});

final friendDetailProvider =
    Provider.family<AsyncValue<FriendDetailData?>, String>((ref, friendId) {
  final friendsAsync = ref.watch(friendsProvider);
  final purchasesAsync = ref.watch(purchasesProvider);

  if (friendsAsync.isLoading || purchasesAsync.isLoading) {
    if (friendsAsync.hasValue && purchasesAsync.hasValue) {
      return AsyncData(
        PaybackRepository.computeFriendDetail(
          friendId,
          friendsAsync.value!,
          purchasesAsync.value!,
        ),
      );
    }
    return const AsyncLoading();
  }
  if (friendsAsync.hasError) {
    return AsyncError(friendsAsync.error!, friendsAsync.stackTrace!);
  }
  if (purchasesAsync.hasError) {
    return AsyncError(purchasesAsync.error!, purchasesAsync.stackTrace!);
  }
  return AsyncData(
    PaybackRepository.computeFriendDetail(
      friendId,
      friendsAsync.value ?? const [],
      purchasesAsync.value ?? const [],
    ),
  );
});

final insightsProvider = Provider<AsyncValue<InsightsData>>((ref) {
  final friendsAsync = ref.watch(friendsProvider);
  final purchasesAsync = ref.watch(purchasesProvider);

  if (friendsAsync.isLoading || purchasesAsync.isLoading) {
    if (friendsAsync.hasValue && purchasesAsync.hasValue) {
      return AsyncData(
        PaybackRepository.computeInsights(
          friendsAsync.value!,
          purchasesAsync.value!,
        ),
      );
    }
    return const AsyncLoading();
  }
  if (friendsAsync.hasError) {
    return AsyncError(friendsAsync.error!, friendsAsync.stackTrace!);
  }
  if (purchasesAsync.hasError) {
    return AsyncError(purchasesAsync.error!, purchasesAsync.stackTrace!);
  }
  return AsyncData(
    PaybackRepository.computeInsights(
      friendsAsync.value ?? const [],
      purchasesAsync.value ?? const [],
    ),
  );
});
