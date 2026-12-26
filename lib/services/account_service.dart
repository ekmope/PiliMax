import 'dart:async';

import 'package:PiliMax/pilimax/forks/utils/accounts.dart';

import 'package:PiliMax/models/user/info.dart';
import 'package:PiliMax/utils/storage_pref.dart';
import 'package:get/get.dart';

class AccountService extends GetxService {
  final RxString face = ''.obs;
  final RxBool isLogin = false.obs;

  @override
  void onInit() {
    super.onInit();
    unawaited(Future<void>(_refreshTokens));
    _refreshTimer = Timer.periodic(const Duration(hours: 1), (_) {
      unawaited(_refreshTokens());
    });
    UserInfoData? userInfo = Pref.userInfoCache;
    if (userInfo != null) {
      face.value = userInfo.face ?? '';
      isLogin.value = true;
    } else {
      face.value = '';
      isLogin.value = false;
    }
  }

  Timer? _refreshTimer;

  Future<void> _refreshTokens() async {
    try {
      for (final account in Accounts.account.values.toList()) {
        await account.refreshTokenIfNeeded();
      }
    } catch (_) {
      // Storage may be closing. Retry later without logging credentials.
    }
  }

  @override
  void onClose() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    super.onClose();
  }
}

mixin AccountMixin on GetLifeCycleBase {
  StreamSubscription<bool>? _listener;

  AccountService get accountService => Get.find<AccountService>();

  void onChangeAccount(bool isLogin);

  @override
  void onInit() {
    super.onInit();
    _listener = accountService.isLogin.listen(onChangeAccount);
  }

  @override
  void onClose() {
    _listener?.cancel();
    _listener = null;
    super.onClose();
  }
}
