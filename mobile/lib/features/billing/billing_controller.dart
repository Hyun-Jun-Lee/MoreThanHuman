import 'dart:async';

import 'package:curitalk/core/network/api_exception.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/billing/billing_repository.dart';
import 'package:curitalk/features/conversation/data/conversation_access_repository.dart';
import 'package:curitalk/features/history/application/conversation_history_controller.dart';
import 'package:curitalk/features/home/application/recent_conversations_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:curitalk/features/billing/store_purchase_service.dart';

class BillingUiState {
  const BillingUiState({
    this.products = const [],
    this.isLoading = false,
    this.isProcessing = false,
    this.message,
  });
  final List<ProductDetails> products;
  final bool isLoading;
  final bool isProcessing;
  final String? message;

  BillingUiState copyWith({
    List<ProductDetails>? products,
    bool? isLoading,
    bool? isProcessing,
    String? message,
  }) => BillingUiState(
    products: products ?? this.products,
    isLoading: isLoading ?? this.isLoading,
    isProcessing: isProcessing ?? this.isProcessing,
    message: message,
  );
}

class BillingController extends Notifier<BillingUiState> {
  late StorePurchaseService _store;
  late BillingRepository _repository;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  final Set<String> _processing = {};
  final Map<String, PurchaseDetails> _pendingVerification = {};
  static const productIds = {
    'com.morethanhuman.curitalk.slots.plus.1',
    'com.morethanhuman.curitalk.slots.plus.3',
    'com.morethanhuman.curitalk.turns.5',
    'com.morethanhuman.curitalk.turns.10',
    'com.morethanhuman.curitalk.turns.20',
  };

  @override
  BillingUiState build() {
    _store = ref.read(storePurchaseServiceProvider);
    _repository = ref.read(billingRepositoryProvider);
    if (supportsStorePurchases) {
      _subscription = _store.purchases.listen(
        _handlePurchases,
        onError: (Object _) {
          if (ref.mounted) {
            state = state.copyWith(isProcessing: false, message: 'store_error');
          }
        },
      );
    }
    ref.listen(authControllerProvider, (previous, next) {
      if (previous?.value?.user?.id != next.value?.user?.id ||
          previous?.value?.isGuest != next.value?.isGuest) {
        state = state.copyWith(isProcessing: false);
        Future<void>.microtask(retryPendingPurchases);
      }
    });
    ref.onDispose(() => unawaited(_subscription?.cancel()));
    if (supportsStorePurchases) Future<void>.microtask(retryPendingPurchases);
    return const BillingUiState();
  }

  Future<void> retryPendingPurchases() async {
    if (!ref.mounted) return;
    if (_store.isGooglePlay && supportsStorePurchases) {
      try {
        final purchases = await _store.pendingPurchases();
        if (!ref.mounted) return;
        for (final purchase in purchases) {
          if (productIds.contains(purchase.productID) &&
              (purchase.status == PurchaseStatus.purchased ||
                  purchase.status == PurchaseStatus.restored)) {
            _pendingVerification[purchase
                    .verificationData
                    .serverVerificationData] =
                purchase;
          }
        }
      } on Object {
        // 조회 실패는 이미 보관한 미완료 구매의 재검증을 막지 않아요.
      }
    }
    for (final purchase in _pendingVerification.values.toList()) {
      await _verifyPurchase(purchase);
    }
  }

  Future<void> loadProducts() async {
    if (!supportsStorePurchases || state.isLoading) return;
    state = state.copyWith(isLoading: true);
    try {
      if (!await _store.isAvailable()) throw StateError('Store unavailable');
      final result = await _store.products(productIds);
      if (result.error != null ||
          result.productDetails.length != productIds.length) {
        throw StateError('Products unavailable');
      }
      if (ref.mounted) {
        state = state.copyWith(
          products: result.productDetails,
          isLoading: false,
        );
      }
    } on Object {
      if (ref.mounted) {
        state = state.copyWith(
          isLoading: false,
          message: 'products_unavailable',
        );
      }
    }
  }

  Future<void> purchase(ProductDetails product) async {
    final userId = ref.read(authControllerProvider).value?.user?.id;
    if (!supportsStorePurchases ||
        userId == null ||
        ref.read(authControllerProvider).value?.isMember != true ||
        state.isProcessing) {
      return;
    }
    state = state.copyWith(isProcessing: true);
    try {
      final account = _store.isGooglePlay
          ? await _repository.googleAccountId()
          : userId;
      if (!ref.mounted ||
          ref.read(authControllerProvider).value?.user?.id != userId) {
        return;
      }
      final started = await _store.buy(product, account);
      if (!started && ref.mounted) {
        state = state.copyWith(isProcessing: false, message: 'purchase_failed');
      }
    } on Object {
      if (ref.mounted) {
        state = state.copyWith(isProcessing: false, message: 'purchase_failed');
      }
    }
  }

  void _handlePurchases(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {
      if (!productIds.contains(purchase.productID)) {
        continue;
      }
      if (purchase.status == PurchaseStatus.pending) {
        state = state.copyWith(
          isProcessing: false,
          message: 'purchase_pending',
        );
      } else if (purchase.status == PurchaseStatus.error) {
        state = state.copyWith(isProcessing: false, message: 'purchase_failed');
      } else if (purchase.status == PurchaseStatus.canceled) {
        state = state.copyWith(
          isProcessing: false,
          message: 'purchase_canceled',
        );
      } else if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        unawaited(_verifyPurchase(purchase));
      }
    }
  }

  Future<void> _verifyPurchase(PurchaseDetails purchase) async {
    if (!ref.mounted) return;
    final id = _store.isGooglePlay
        ? purchase.verificationData.serverVerificationData
        : purchase.purchaseID ??
              purchase.verificationData.serverVerificationData;
    _pendingVerification[id] = purchase;
    if (!_processing.add(id)) return;
    final userId = ref.read(authControllerProvider).value?.user?.id;
    bool canComplete = false;
    bool granted = true;
    bool consumed = false;
    try {
      final signed = purchase.verificationData.serverVerificationData;
      if (signed.isEmpty) throw StateError('Purchase cannot be verified');
      if (ref.mounted) state = state.copyWith(isProcessing: true);
      if (_store.isGooglePlay) {
        if (ref.read(authControllerProvider).value?.isMember != true) return;
        final delivery = await _repository.verifyGoogle(signed);
        canComplete = delivery.terminal;
        consumed = delivery.consumed;
        granted = delivery.status == 'granted';
      } else {
        canComplete = ref.read(authControllerProvider).value?.isMember != true
            ? await _repository.terminalize(signed)
            : await _repository.verify(signed);
      }
      if (!canComplete) throw StateError('Delivery not terminal');
      if (ref.mounted &&
          ref.read(authControllerProvider).value?.user?.id == userId) {
        ref.invalidate(billingEntitlementProvider);
        ref.invalidate(conversationAccessProvider);
        ref.invalidate(conversationTurnAccessProvider);
        ref.invalidate(conversationHistoryControllerProvider);
        ref.invalidate(recentConversationsControllerProvider);
        state = state.copyWith(
          isProcessing: false,
          message: granted ? 'verified' : 'purchase_failed',
        );
      }
    } on ApiException catch (error) {
      canComplete = false;
      if (ref.mounted &&
          ref.read(authControllerProvider).value?.user?.id == userId) {
        state = state.copyWith(
          isProcessing: false,
          message: error.code == 'PURCHASE_ACCOUNT_CONFLICT'
              ? 'account_conflict'
              : 'verification_failed',
        );
      }
    } on Object {
      if (ref.mounted &&
          ref.read(authControllerProvider).value?.user?.id == userId) {
        state = state.copyWith(
          isProcessing: false,
          message: 'verification_failed',
        );
      }
    } finally {
      if (_store.isGooglePlay && canComplete && (consumed || !granted)) {
        _pendingVerification.remove(id);
      }
      if (!_store.isGooglePlay &&
          canComplete &&
          purchase.pendingCompletePurchase) {
        try {
          await _store.complete(purchase);
          _pendingVerification.remove(id);
        } on Object {
          /* 다음 구매 스트림에서 재시도해요. */
        }
      }
      if (!_store.isGooglePlay &&
          canComplete &&
          !purchase.pendingCompletePurchase) {
        _pendingVerification.remove(id);
      }
      _processing.remove(id);
      if (ref.mounted && _processing.isEmpty) {
        state = state.copyWith(isProcessing: false, message: state.message);
      }
    }
  }
}

final billingControllerProvider =
    NotifierProvider<BillingController, BillingUiState>(BillingController.new);
