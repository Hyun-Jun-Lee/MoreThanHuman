import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';

bool get supportsStorePurchases =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

abstract interface class StorePurchaseService {
  bool get isGooglePlay;
  Stream<List<PurchaseDetails>> get purchases;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> products(Set<String> ids);
  Future<bool> buy(ProductDetails product, String account);
  Future<List<PurchaseDetails>> pendingPurchases();
  Future<void> complete(PurchaseDetails purchase);
}

class NativeStorePurchaseService implements StorePurchaseService {
  final InAppPurchase _store = InAppPurchase.instance;
  @override
  bool get isGooglePlay => defaultTargetPlatform == TargetPlatform.android;
  @override
  Stream<List<PurchaseDetails>> get purchases => _store.purchaseStream;
  @override
  Future<bool> isAvailable() => _store.isAvailable();
  @override
  Future<ProductDetailsResponse> products(Set<String> ids) =>
      _store.queryProductDetails(ids);
  @override
  Future<bool> buy(ProductDetails product, String account) =>
      _store.buyConsumable(
        purchaseParam: isGooglePlay
            ? GooglePlayPurchaseParam(
                productDetails: product,
                applicationUserName: account,
              )
            : Sk2PurchaseParam(
                productDetails: product,
                applicationUserName: account,
              ),
        autoConsume: !isGooglePlay,
      );
  @override
  Future<List<PurchaseDetails>> pendingPurchases() async {
    if (!isGooglePlay) return [];
    final result = await _store
        .getPlatformAddition<InAppPurchaseAndroidPlatformAddition>()
        .queryPastPurchases();
    if (result.error != null) throw StateError('Pending purchases unavailable');
    return result.pastPurchases;
  }

  @override
  Future<void> complete(PurchaseDetails purchase) async {
    // Play consume은 지급 이후 서버의 영속 작업만 실행해요.
    if (!isGooglePlay) await _store.completePurchase(purchase);
  }
}

final storePurchaseServiceProvider = Provider<StorePurchaseService>(
  (ref) => NativeStorePurchaseService(),
);
