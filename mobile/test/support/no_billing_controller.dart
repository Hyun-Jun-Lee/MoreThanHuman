import 'package:curitalk/features/billing/billing_controller.dart';

/// 스토어와 무관한 앱 테스트에서 실제 플랫폼 채널을 시작하지 않아요.
class NoBillingController extends BillingController {
  @override
  BillingUiState build() => const BillingUiState();
  @override
  Future<void> retryPendingPurchases() async {}
}
