import 'package:curitalk/core/storage/snack_widget_bridge.dart';

class NoSnackWidgetBridge extends SnackWidgetBridge {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String snapshot) async {}
  @override
  Future<void> clear() async {}
}
