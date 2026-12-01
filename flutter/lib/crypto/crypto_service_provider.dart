import 'crypto_service.dart';
import 'native_crypto_service.dart';

class CryptoServiceProvider {
  static CryptoService? _instance;

  static CryptoService get instance {
    _instance ??= _create();
    return _instance!;
  }

  static CryptoService _create() {
    final native = NativeCryptoService();
    return native;
  }

  static void setInstance(CryptoService service) {
    _instance = service;
  }
}
