import 'package:dio/dio.dart';
import 'dart:async';
import 'package:curitalk/core/network/network.dart';
import 'package:curitalk/features/auth/auth.dart';
import 'package:curitalk/features/billing/billing_controller.dart';
import 'package:curitalk/features/billing/billing_repository.dart';
import 'package:curitalk/features/billing/store_purchase_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

class TestAuth extends AuthController {
  @override
  Future<AuthSession> build() async => session('member');
  void switchTo(String id, {bool guest = false}) =>
      state = AsyncData(session(id, guest: guest));
}

AuthSession session(String id, {bool guest = false}) => AuthSession.fromProfile(
  UserProfile(
    id: id,
    email: guest ? null : '$id@example.com',
    name: id,
    isActive: true,
    isGuest: guest,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  ),
);

class TestRepository extends BillingRepository {
  TestRepository() : super(ApiClient(Dio()));
  final verified = <String>[];
  GoogleDelivery delivery = const GoogleDelivery(
    terminal: true,
    consumed: true,
    status: 'granted',
  );
  Completer<String>? account;
  @override
  Future<String> googleAccountId() async =>
      account == null ? 'opaque-account' : account!.future;
  @override
  Future<GoogleDelivery> verifyGoogle(String token) async {
    verified.add(token);
    return delivery;
  }
}

class TestStore implements StorePurchaseService {
  final events = StreamController<List<PurchaseDetails>>.broadcast();
  final pending = <PurchaseDetails>[];
  final accounts = <String>[];
  var completes = 0;
  @override
  bool get isGooglePlay => true;
  @override
  Stream<List<PurchaseDetails>> get purchases => events.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> products(Set<String> ids) async =>
      ProductDetailsResponse(productDetails: [], notFoundIDs: []);
  @override
  Future<bool> buy(ProductDetails product, String account) async {
    accounts.add(account);
    return true;
  }

  @override
  Future<List<PurchaseDetails>> pendingPurchases() async => pending;
  @override
  Future<void> complete(PurchaseDetails purchase) async {
    completes++;
  }
}

PurchaseDetails purchase(PurchaseStatus status) => PurchaseDetails(
  productID: BillingController.productIds.first,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: 'play-token',
    source: 'google_play',
  ),
  transactionDate: null,
  status: status,
)..pendingCompletePurchase = true;
void main() {
  late ProviderContainer container;
  late TestRepository repository;
  late TestStore store;
  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    repository = TestRepository();
    store = TestStore();
    container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(TestAuth.new),
        billingRepositoryProvider.overrideWithValue(repository),
        storePurchaseServiceProvider.overrideWithValue(store),
      ],
    );
    await container.read(authControllerProvider.future);
    container.read(billingControllerProvider);
    await Future<void>.delayed(Duration.zero);
  });
  tearDown(() async {
    container.dispose();
    await store.events.close();
    debugDefaultTargetPlatformOverride = null;
  });
  test(
    'pending does not verify or complete; approved uses backend only',
    () async {
      store.events.add([purchase(PurchaseStatus.pending)]);
      await Future<void>.delayed(Duration.zero);
      expect(repository.verified, isEmpty);
      expect(container.read(billingControllerProvider).isProcessing, false);
      store.events.add([purchase(PurchaseStatus.purchased)]);
      await Future<void>.delayed(Duration.zero);
      expect(repository.verified, ['play-token']);
      expect(store.completes, 0);
    },
  );
  test(
    'recovery queries unconsumed purchases and retries backend consume failure',
    () async {
      repository.delivery = const GoogleDelivery(
        terminal: true,
        consumed: false,
        status: 'granted',
      );
      store.pending.add(purchase(PurchaseStatus.restored));
      await container
          .read(billingControllerProvider.notifier)
          .retryPendingPurchases();
      repository.delivery = const GoogleDelivery(
        terminal: true,
        consumed: true,
        status: 'granted',
      );
      store.pending.clear();
      await container
          .read(billingControllerProvider.notifier)
          .retryPendingPurchases();
      await container
          .read(billingControllerProvider.notifier)
          .retryPendingPurchases();
      expect(repository.verified, ['play-token', 'play-token']);
      expect(store.completes, 0);
    },
  );
  test(
    'account switch during account binding never launches purchase',
    () async {
      repository.account = Completer<String>();
      final pending = container
          .read(billingControllerProvider.notifier)
          .purchase(
            ProductDetails(
              id: BillingController.productIds.first,
              title: 'Slot',
              description: '',
              price: '1',
              rawPrice: 1,
              currencyCode: 'USD',
            ),
          );
      (container.read(authControllerProvider.notifier) as TestAuth).switchTo(
        'other',
      );
      repository.account!.complete('original-account');
      await pending;
      expect(store.accounts, isEmpty);
    },
  );
  test('guest leaves approved purchase for its original account', () async {
    (container.read(authControllerProvider.notifier) as TestAuth).switchTo(
      'guest',
      guest: true,
    );
    store.events.add([purchase(PurchaseStatus.purchased)]);
    await Future<void>.delayed(Duration.zero);
    expect(repository.verified, isEmpty);
    expect(store.completes, 0);
    (container.read(authControllerProvider.notifier) as TestAuth).switchTo(
      'member',
    );
    await Future<void>.delayed(Duration.zero);
    expect(repository.verified, ['play-token']);
  });
}
