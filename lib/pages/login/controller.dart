import 'dart:async';
import 'dart:io';

import 'package:PiliMax/common/dial_prefix.dart';
import 'package:PiliMax/common/widgets/button/icon_button.dart';
import 'package:PiliMax/common/widgets/radio_widget.dart';
import 'package:PiliMax/http/api.dart';
import 'package:PiliMax/pilimax/forks/http/init.dart';
import 'package:PiliMax/http/loading_state.dart';
import 'package:PiliMax/http/login.dart';
import 'package:PiliMax/main.dart' show webViewEnvironment;
import 'package:PiliMax/models/common/account_type.dart';
import 'package:PiliMax/models/login/captcha_config.dart';
import 'package:PiliMax/models/login/model.dart';
import 'package:PiliMax/pages/login/geetest/geetest_webview_dialog.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts.dart';
import 'package:PiliMax/pilimax/forks/utils/accounts/account.dart';
import 'package:PiliMax/pilimax/utils/loading_action_mixin.dart';
import 'package:PiliMax/utils/platform_utils.dart';
import 'package:PiliMax/utils/theme_utils.dart';
import 'package:PiliMax/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as web;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

enum LoginAction { cookie, password, sms }

class LoginPageController extends GetxController
    with GetSingleTickerProviderStateMixin, LoadingActionMixin<LoginAction> {
  final TextEditingController telTextController = TextEditingController();
  final TextEditingController usernameTextController = TextEditingController();
  final TextEditingController passwordTextController = TextEditingController();
  final TextEditingController smsCodeTextController = TextEditingController();
  final TextEditingController cookieTextController = TextEditingController();

  late final codeInfo =
      LoadingState<({String authCode, String url})>.loading().obs;

  late final TabController tabController;

  late final CaptchaDataModel captchaData = CaptchaDataModel();
  late final RxInt qrCodeLeftTime = 180.obs;
  late final RxString statusQRCode = ''.obs;

  late var selectedCountryCodeId = Login.dialPrefix.first;
  late String captchaKey = '';
  late final RxInt smsSendCooldown = 0.obs;
  late int smsSendTimestamp = 0;

  // 定时器
  Timer? qrCodeTimer;
  Timer? smsSendCooldownTimer;

  bool _isReq = false;
  bool _isImportingWebLogin = false;
  bool _isVerifyingCaptcha = false;

  @override
  void onInit() {
    super.onInit();
    tabController = TabController(length: 4, vsync: this)
      ..addListener(_handleTabChange);
  }

  @override
  void onClose() {
    tabController
      ..removeListener(_handleTabChange)
      ..dispose();
    qrCodeTimer?.cancel();
    smsSendCooldownTimer?.cancel();
    telTextController.dispose();
    usernameTextController.dispose();
    passwordTextController.dispose();
    smsCodeTextController.dispose();
    cookieTextController.dispose();
    super.onClose();
  }

  Future<void> refreshQRCode() async {
    final res = await LoginHttp.getHDcode();
    if (res case Success(:final response)) {
      qrCodeTimer?.cancel();
      codeInfo.value = res;
      qrCodeTimer = Timer.periodic(const Duration(milliseconds: 1000), (t) {
        final left = 180 - t.tick;
        if (left <= 0) {
          t.cancel();
          statusQRCode.value = '二维码已过期，请刷新';
          qrCodeLeftTime.value = 0;
          return;
        }
        qrCodeLeftTime.value = left;
        if (_isReq || tabController.index != 2) return;

        _isReq = true;
        LoginHttp.codePoll(response.authCode).then((value) async {
          _isReq = false;
          if (value['status']) {
            t.cancel();
            statusQRCode.value = '扫码成功';
            final saved = await setAccount(value['data']);
            if (saved) {
              Get.back();
            }
          } else if (value['code'] == 86038) {
            t.cancel();
            qrCodeLeftTime.value = 0;
          } else {
            statusQRCode.value = value['msg'];
          }
        });
      });
    }
  }

  void _handleTabChange() {
    if (tabController.index == 2) {
      if (qrCodeTimer == null || !qrCodeTimer!.isActive) {
        refreshQRCode();
      }
    }
  }

  // 申请极验验证码
  Future<void> getCaptcha(
    String geeGt,
    String geeChallenge,
    VoidCallback onSuccess, {
    bool canRefreshRegistration = false,
    String? recaptchaType,
  }) async {
    if (_isVerifyingCaptcha || isClosed) return;
    _isVerifyingCaptcha = true;
    var succeeded = false;
    final isV4 = recaptchaType == 'geetest4';
    try {
      captchaData
        ..validate = null
        ..seccode = null
        ..geetest = null;
      LoginCaptcha session = (
        gt: geeGt,
        challenge: geeChallenge,
        token: captchaData.token,
      );
      if (Platform.isIOS && canRefreshRegistration && !isV4) {
        final resolved = await resolveLoginCaptcha(
          session,
          isUnavailable: LoginHttp.isGeetestConfigUnavailable,
          refresh: () async {
            if (isClosed) return null;
            final res = await LoginHttp.preCapture();
            return res['status'] == true
                ? parseLoginCaptcha(res['data'])
                : null;
          },
        );
        if (isClosed) return;
        if (resolved == null) {
          SmartDialog.showToast('验证码服务暂时不可用，请稍后重试或使用扫码登录');
          return;
        }
        session = resolved;
      }

      final res = await GeetestWebviewDialog.geetest(
        session.gt,
        session.challenge,
        isV4: isV4,
      );
      if (res == null || isClosed) return;
      if (isV4) {
        final lotNumber = res['lot_number'];
        final captchaOutput = res['captcha_output'];
        final passToken = res['pass_token'];
        final genTime = res['gen_time'];
        if (lotNumber is! String ||
            lotNumber.isEmpty ||
            captchaOutput is! String ||
            captchaOutput.isEmpty ||
            passToken is! String ||
            passToken.isEmpty ||
            genTime is! String ||
            genTime.isEmpty) {
          SmartDialog.showToast('验证结果不完整，请重试');
          return;
        }
        captchaData
          ..validate = null
          ..seccode = null
          ..token = session.token
          ..lotNumber = lotNumber
          ..captchaOutput = captchaOutput
          ..passToken = passToken
          ..genTime = genTime
          ..geetest = GeetestData(
            challenge: session.challenge,
            gt: session.gt,
          );
      } else {
        final v3Challenge = res['geetest_challenge'];
        final v3Validate = res['geetest_validate'];
        final v3Seccode = res['geetest_seccode'];
        if (v3Validate is! String ||
            v3Validate.isEmpty ||
            v3Seccode is! String ||
            v3Seccode.isEmpty) {
          SmartDialog.showToast('验证结果不完整，请重试');
          return;
        }
        captchaData
          ..lotNumber = null
          ..captchaOutput = null
          ..passToken = null
          ..genTime = null
          ..token = session.token
          ..validate = v3Validate
          ..seccode = v3Seccode
          ..geetest = GeetestData(
            challenge: v3Challenge is String && v3Challenge.isNotEmpty
                ? v3Challenge
                : session.challenge,
            gt: session.gt,
          );
      }
      succeeded = true;
      SmartDialog.showToast('验证成功');
    } catch (error, stackTrace) {
      if (!isClosed) {
        Utils.reportError(error, stackTrace, 'LoginPageController.getCaptcha');
        SmartDialog.showToast('加载验证码失败，请稍后重试或使用扫码登录');
      }
    } finally {
      _isVerifyingCaptcha = false;
    }
    if (succeeded && !isClosed) onSuccess();
  }

  Future<void> _saveCookieAccount(Map<String, String> cookies) async {
    try {
      SmartDialog.showToast('正在保存身份信息');
      await LoginAccount(
        BiliCookieJar.fromJson(cookies),
        null,
        null,
      ).onChange();
      if (!Accounts.main.isLogin) await switchAccountDialog(Get.context!);
      SmartDialog.showToast('登录成功');
      Get.back();
    } catch (error, stackTrace) {
      Utils.reportError(error, stackTrace, 'LoginPageController.saveCookie');
      SmartDialog.showToast('登录失败: $error');
    }
  }

  static String validateCookie(String cookie) {
    return cookie
        .split(';')
        .where((e) {
          try {
            Cookie.fromSetCookieValue(e.trim());
          } catch (_) {
            return false;
          }
          return true;
        })
        .join(';');
  }

  // cookie登录
  Future<void> loginByCookie() async {
    await runWithActionLoading(LoginAction.cookie, _loginByCookie);
  }

  Future<void> _loginByCookie() async {
    if (cookieTextController.text.isEmpty) {
      SmartDialog.showToast('cookie不能为空');
      return;
    }
    final cookieMap = _cookieMapFromText(cookieTextController.text);
    final verified = await _verifyCookieAccount(
      cookieMap,
      invalidToast: '哔哩哔哩登录已失效，请重新登录',
      requestErrorToast: '获取哔哩哔哩用户信息失败，可前往账号管理重试',
    );
    if (!verified) {
      return;
    }
    final saved = await _persistCookieAccount(cookieMap);
    if (saved) {
      await _completeLogin();
      Get.back();
    }
  }

  static Map<String, String> _cookieMapFromText(String cookieText) {
    final map = <String, String>{};
    for (final item in validateCookie(cookieText).split(';')) {
      final trimmed = item.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final cookie = Cookie.fromSetCookieValue(trimmed);
      if (cookie.value.isNotEmpty) {
        map[cookie.name] = cookie.value;
      }
    }
    return map;
  }

  static String _cookieHeader(Map<String, String> cookieMap) {
    return cookieMap.entries
        .map((entry) => '${entry.key}=${entry.value}')
        .join('; ');
  }

  Future<bool> _verifyCookieAccount(
    Map<String, String> cookieMap, {
    required String invalidToast,
    required String requestErrorToast,
    bool showLocalValidationError = true,
  }) async {
    try {
      LoginAccount.fromCookieMap(cookieMap);
    } catch (_) {
      if (showLocalValidationError) {
        SmartDialog.showToast(invalidToast);
      }
      return false;
    }
    try {
      final result = await Request().get(
        Api.memberWebAccount,
        options: Options(
          headers: {"cookie": _cookieHeader(cookieMap)},
          extra: {'account': AnonymousAccount()},
        ),
      );
      if (result.data['code'] == 0) {
        return true;
      }
      SmartDialog.showToast(invalidToast);
    } catch (_) {
      SmartDialog.showToast(requestErrorToast);
    }
    return false;
  }

  Future<bool> _persistCookieAccount(
    Map<String, String> cookieMap, {
    String saveErrorToast = '登录失败',
  }) async {
    try {
      await _saveAccount(LoginAccount.fromCookieMap(cookieMap));
      return true;
    } catch (_) {
      SmartDialog.showToast(saveErrorToast);
      return false;
    }
  }

  Future<bool> importWebLoginAccount({bool showResultToast = false}) async {
    if (!Platform.isAndroid || _isImportingWebLogin) {
      return false;
    }
    _isImportingWebLogin = true;
    try {
      final cookieManager = web.CookieManager.instance(
        webViewEnvironment: webViewEnvironment,
      );
      final cookiesByName = <String, web.Cookie>{};
      for (final url in const [
        'https://www.bilibili.com',
        'https://passport.bilibili.com',
        'https://api.bilibili.com',
      ]) {
        final cookies = await cookieManager.getCookies(url: web.WebUri(url));
        for (final cookie in cookies) {
          if (_webCookieValue(cookie).isNotEmpty) {
            cookiesByName[cookie.name] = cookie;
          }
        }
      }
      return await _importWebLoginAccountFromCookies(
        cookiesByName.values.toList(),
        showResultToast: showResultToast,
      );
    } catch (_) {
      if (showResultToast) {
        SmartDialog.showToast('检测网页登录状态失败，请稍后重试');
      }
      return false;
    } finally {
      _isImportingWebLogin = false;
    }
  }

  Future<bool> _importWebLoginAccountFromCookies(
    List<web.Cookie> cookies, {
    required bool showResultToast,
  }) async {
    final cookieMap = {
      for (final cookie in cookies)
        if (_webCookieValue(cookie).isNotEmpty)
          cookie.name: _webCookieValue(cookie),
    };
    final verified = await _verifyCookieAccount(
      cookieMap,
      invalidToast: '网页登录态未生效，请完成扫码授权后重试',
      requestErrorToast: '登录失败',
      showLocalValidationError: showResultToast,
    );
    if (!verified) {
      return false;
    }
    final saved = await _persistCookieAccount(cookieMap);
    if (saved) {
      await _completeLogin();
      return true;
    }
    return false;
  }

  static String _webCookieValue(web.Cookie cookie) =>
      cookie.value?.toString() ?? '';

  // app端密码登录
  Future<void> loginByPassword() async {
    await runWithActionLoading(LoginAction.password, _loginByPassword);
  }

  Future<void> _loginByPassword() async {
    String username = usernameTextController.text;
    String password = passwordTextController.text;
    if (username.isEmpty || password.isEmpty) {
      SmartDialog.showToast('用户名或密码不能为空');
      return;
    }
    // if ((passwordFormKey.currentState as FormState).validate()) {
    final webKeyRes = await LoginHttp.getWebKey();
    if (!webKeyRes['status']) {
      SmartDialog.showToast(webKeyRes['msg']);
      return;
    }
    String salt = webKeyRes['data']['hash'];
    String key = webKeyRes['data']['key'];
    final res = await LoginHttp.loginByPwd(
      username: username,
      password: password,
      key: key,
      salt: salt,
      geeValidate: captchaData.validate,
      geeSeccode: captchaData.seccode,
      geeChallenge: captchaData.geetest?.challenge,
      recaptchaToken: captchaData.token,
      lotNumber: captchaData.lotNumber,
      captchaOutput: captchaData.captchaOutput,
      passToken: captchaData.passToken,
      genTime: captchaData.genTime,
    );
    if (res['status']) {
      final data = res['data'];
      if (data == null) {
        SmartDialog.showToast('登录异常，接口未返回数据：${res["msg"]}');
        return;
      }
      // 服务端风控二次验证（B 站 2026-11 起）：status=1 + scene=secLogin。
      // 与 status=2 不同：这里走 /x/safecenter/sec/verify 验证短信，再用
      // /x/passport-login/web/exchange_cookie 换登录 cookie（无需 request_id/source）。
      if (data['status'] == 1) {
        final String? riskUrl = data['url'] is String
            ? (data['url'] as String)
            : null;
        if (riskUrl == null || riskUrl.isEmpty) {
          SmartDialog.showToast('风控验证地址为空，请尝试扫码或 Cookie 登录');
          return;
        }
        final Uri riskUri = Uri.parse(riskUrl);
        final String? tmpToken = riskUri.queryParameters['tmp_token'];
        final String scene = riskUri.queryParameters['scene'] ?? 'secLogin';
        final String source = riskUri.queryParameters['source'] ?? 'main_web';
        final String goUrl = riskUri.queryParameters['gourl'] ?? '';
        if (tmpToken == null || tmpToken.isEmpty) {
          SmartDialog.showToast('风控验证参数缺失，请尝试扫码或 Cookie 登录');
          return;
        }
        final safeCenterRes = await LoginHttp.safeCenterGetInfo(
          tmpCode: tmpToken,
        );
        if (!safeCenterRes['status']) {
          SmartDialog.showToast(
            "获取安全验证信息失败，请尝试其它登录方式\n"
            "(${safeCenterRes['code']}) ${safeCenterRes['msg']}",
          );
          return;
        }
        final dynamic accountInfo = safeCenterRes['data']['account_info'];
        if (accountInfo['tel_verify'] != true) {
          SmartDialog.showToast('当前账号未支持手机号验证，请尝试其它登录方式');
          return;
        }
        final String hindTel = "${accountInfo['hide_tel'] ?? '未能获取手机号'}";

        final TextEditingController textFieldController =
            TextEditingController();
        String captchaKey = '';
        showDialog(
          context: Get.context!,
          builder: (context) => AlertDialog(
            titlePadding: const EdgeInsets.only(
              left: 16,
              top: 18,
              right: 16,
              bottom: 12,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            actionsPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            title: const Text("本次登录需要验证您的手机号", textAlign: TextAlign.center),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(hindTel, style: const TextStyle(fontSize: 18)),
                TextField(
                  style: const TextStyle(fontSize: 15),
                  controller: textFieldController,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: "请输入短信验证码",
                    hintStyle: const TextStyle(fontSize: 15),
                    suffixIcon: iconButton(
                      icon: const Icon(Icons.clear),
                      size: 32,
                      onPressed: textFieldController.clear,
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      maxHeight: 32,
                      maxWidth: 32,
                    ),
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                child: const Text("发送验证码"),
                onPressed: () async {
                  // 设备/账号被信任时，风控短信可能不需要极验：先直接发一次
                  final directRes = await LoginHttp.safeCenterSmsCode(
                    smsType: scene,
                    tmpCode: tmpToken,
                    refererUrl: riskUrl,
                  );
                  if (directRes['status']) {
                    SmartDialog.showToast("短信验证码已发送，请查收");
                    captchaKey = directRes['data']['captcha_key'];
                    return;
                  }
                  final preCaptureRes = await LoginHttp.preCapture();
                  if (!preCaptureRes['status'] ||
                      preCaptureRes['data'] == null) {
                    SmartDialog.showToast(
                      "获取验证码失败，请尝试其它登录方式\n"
                      "(${preCaptureRes['code']}) ${preCaptureRes['msg']}",
                    );
                    return;
                  }
                  final String geeGt = preCaptureRes['data']['gee_gt'];
                  final String geeChallenge =
                      preCaptureRes['data']['gee_challenge'];
                  final String? recaptchaType =
                      preCaptureRes['data']['recaptcha_type'];
                  captchaData.token = preCaptureRes['data']['recaptcha_token'];
                  if (!isGeeArgumentValid(geeGt, geeChallenge)) {
                    SmartDialog.showToast("获取极验参数为空，请尝试其它登录方式");
                    return;
                  }
                  getCaptcha(
                    geeGt,
                    geeChallenge,
                    () async {
                      final sendRes = await LoginHttp.safeCenterSmsCode(
                        smsType: scene,
                        tmpCode: tmpToken,
                        geeChallenge: captchaData.geetest?.challenge,
                        geeSeccode: captchaData.seccode,
                        geeValidate: captchaData.validate,
                        recaptchaToken: captchaData.token,
                        lotNumber: captchaData.lotNumber,
                        captchaOutput: captchaData.captchaOutput,
                        passToken: captchaData.passToken,
                        genTime: captchaData.genTime,
                        refererUrl: riskUrl,
                      );
                      if (!sendRes['status']) {
                        SmartDialog.showToast(
                          "发送短信验证码失败，请尝试其它登录方式\n"
                          "(${sendRes['code']}) ${sendRes['msg']}",
                        );
                        return;
                      }
                      SmartDialog.showToast("短信验证码已发送，请查收");
                      captchaKey = sendRes['data']['captcha_key'];
                    },
                    canRefreshRegistration: true,
                    recaptchaType: recaptchaType,
                  );
                },
              ),
              TextButton(
                onPressed: Get.back,
                child: Text(
                  "取消",
                  style: TextStyle(
                    color: ThemeUtils.theme.colorScheme.outline,
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final String? code = textFieldController.text;
                  if (code == null || code.isEmpty) {
                    SmartDialog.showToast("请输入短信验证码");
                    return;
                  }
                  final verifyRes = await LoginHttp.safeCenterSecVerify(
                    verifyType: 'sms',
                    tmpCode: tmpToken,
                    captchaKey: captchaKey,
                    code: code,
                  );
                  if (!verifyRes['status']) {
                    SmartDialog.showToast(
                      "验证短信验证码失败，请尝试其它登录方式\n"
                      "(${verifyRes['code']}) ${verifyRes['msg']}",
                    );
                    return;
                  }
                  final dynamic verifyCode = verifyRes['data']?['code'];
                  if (verifyCode == null) {
                    SmartDialog.showToast('验证未返回登录凭证，请尝试其它登录方式');
                    return;
                  }
                  SmartDialog.showToast("验证成功，正在登录");
                  final cookieRes = await LoginHttp.webExchangeCookie(
                    source: source,
                    code: '$verifyCode',
                    goUrl: goUrl,
                  );
                  if (cookieRes['status'] != true) {
                    SmartDialog.showToast(
                      "换取登录凭证失败，请尝试扫码或 Cookie 登录\n"
                      "${cookieRes['msg'] ?? ''}",
                    );
                    return;
                  }
                  Get.back();
                  await _saveCookieAccount(
                    Map<String, String>.from(cookieRes['cookies'] as Map),
                  );
                },
                child: const Text("确认"),
              ),
            ],
          ),
        ).whenComplete(textFieldController.dispose);
        return;
      }
      if (data['status'] == 2) {
        SmartDialog.showToast(data['message']);
        // return;
        //{"code":0,"message":"0","ttl":1,"data":{"status":2,"message":"本次登录环境存在风险, 需使用手机号进行验证或绑定","url":"https://passport.bilibili.com/h5-app/passport/risk/verify?tmp_token=9e785433940891dfa78f033fb7928181&request_id=e5a6d6480df04097870be56c6e60f7ef&source=risk","token_info":null,"cookie_info":null,"sso":null,"is_new":false,"is_tourist":false}}
        String url = data['url']!;
        Uri currentUri = Uri.parse(url);
        final safeCenterRes = await LoginHttp.safeCenterGetInfo(
          tmpCode: currentUri.queryParameters['tmp_token']!,
        );
        //{"code":0,"message":"0","ttl":1,"data":{"account_info":{"hide_tel":"111*****111","hide_mail":"aaa*****aaaa.aaa","bind_mail":true,"bind_tel":true,"tel_verify":true,"mail_verify":true,"unneeded_check":false,"bind_safe_question":false,"mid":1111111},"member_info":{"nickname":"xxxxxxx","face":"https://i0.hdslb.com/bfs/face/xxxxxxx.jpg","realname_status":false},"sns_info":{"bind_google":false,"bind_fb":false,"bind_apple":false,"bind_qq":true,"bind_weibo":true,"bind_wechat":false},"account_safe":{"score":80}}}
        if (!safeCenterRes['status']) {
          SmartDialog.showToast(
            "获取安全验证信息失败，请尝试其它登录方式\n"
            "(${safeCenterRes['code']}) ${safeCenterRes['msg']}",
          );
          return;
        }
        Map<String, String> accountInfo = {
          "hindTel": safeCenterRes['data']['account_info']!["hide_tel"],
          "hindMail": safeCenterRes['data']['account_info']!["hide_mail"],
        };
        if (!safeCenterRes['data']['account_info']!['tel_verify']) {
          SmartDialog.showToast("当前账号未支持手机号验证，请尝试其它登录方式");
          return;
        }

        TextEditingController textFieldController = TextEditingController();
        String captchaKey = '';
        showDialog(
          context: Get.context!,
          builder: (context) => AlertDialog(
            titlePadding: const .only(left: 16, top: 18, right: 16, bottom: 12),
            contentPadding: const .symmetric(horizontal: 16),
            actionsPadding: const .symmetric(horizontal: 16, vertical: 12),
            title: const Text("本次登录需要验证您的手机号", textAlign: .center),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  accountInfo['hindTel'] ?? '未能获取手机号',
                  style: const TextStyle(fontSize: 18),
                ),
                // 带有清空按钮的输入框
                TextField(
                  style: const TextStyle(fontSize: 15),
                  controller: textFieldController,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: "请输入短信验证码",
                    hintStyle: const TextStyle(fontSize: 15),
                    suffixIcon: iconButton(
                      icon: const Icon(Icons.clear),
                      size: 32,
                      onPressed: textFieldController.clear,
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      maxHeight: 32,
                      maxWidth: 32,
                    ),
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                child: const Text("发送验证码"),
                onPressed: () async {
                  final preCaptureRes = await LoginHttp.preCapture();
                  if (!preCaptureRes['status'] ||
                      preCaptureRes['data'] == null) {
                    SmartDialog.showToast(
                      "获取验证码失败，请尝试其它登录方式\n"
                      "(${preCaptureRes['code']}) ${preCaptureRes['msg']}",
                    );
                    return;
                  }
                  String geeGt = preCaptureRes['data']['gee_gt'];
                  String geeChallenge = preCaptureRes['data']['gee_challenge'];
                  captchaData.token = preCaptureRes['data']['recaptcha_token'];
                  if (!isGeeArgumentValid(geeGt, geeChallenge)) {
                    SmartDialog.showToast(
                      "获取极验参数为空，请尝试其它登录方式\n"
                      "(${preCaptureRes['code']}) ${preCaptureRes['msg']}",
                    );
                    return;
                  }

                  getCaptcha(
                    geeGt,
                    geeChallenge,
                    () async {
                      final safeCenterSendSmsCodeRes =
                          await LoginHttp.safeCenterSmsCode(
                            tmpCode: currentUri.queryParameters['tmp_token']!,
                            geeChallenge: geeChallenge,
                            geeSeccode: captchaData.seccode,
                            geeValidate: captchaData.validate,
                            recaptchaToken: captchaData.token,
                            lotNumber: captchaData.lotNumber,
                            captchaOutput: captchaData.captchaOutput,
                            passToken: captchaData.passToken,
                            genTime: captchaData.genTime,
                            refererUrl: url,
                          );
                      if (!safeCenterSendSmsCodeRes['status']) {
                        SmartDialog.showToast(
                          "发送短信验证码失败，请尝试其它登录方式\n"
                          "(${safeCenterSendSmsCodeRes['code']}) ${safeCenterSendSmsCodeRes['msg']}",
                        );
                        return;
                      }
                      SmartDialog.showToast("短信验证码已发送，请查收");
                      captchaKey =
                          safeCenterSendSmsCodeRes['data']['captcha_key'];
                    },
                  );
                },
              ),
              TextButton(
                onPressed: Get.back,
                child: Text(
                  "取消",
                  style: TextStyle(color: ThemeUtils.theme.colorScheme.outline),
                ),
              ),
              TextButton(
                onPressed: () async {
                  String? code = textFieldController.text;
                  if (code.isEmpty) {
                    SmartDialog.showToast("请输入短信验证码");
                    return;
                  }
                  final safeCenterSmsVerifyRes =
                      await LoginHttp.safeCenterSmsVerify(
                        code: code,
                        tmpCode: currentUri.queryParameters['tmp_token']!,
                        requestId: currentUri.queryParameters['request_id']!,
                        source: currentUri.queryParameters['source']!,
                        captchaKey: captchaKey,
                        refererUrl: url,
                      );
                  if (!safeCenterSmsVerifyRes['status']) {
                    SmartDialog.showToast(
                      "验证短信验证码失败，请尝试其它登录方式\n"
                      "(${safeCenterSmsVerifyRes['code']}) ${safeCenterSmsVerifyRes['msg']}",
                    );
                    return;
                  }
                  SmartDialog.showToast("验证成功，正在登录");
                  final oauth2AccessTokenRes =
                      await LoginHttp.oauth2AccessToken(
                        code: safeCenterSmsVerifyRes['data']['code'],
                      );
                  if (!oauth2AccessTokenRes['status']) {
                    SmartDialog.showToast(
                      "登录失败，请尝试其它登录方式\n"
                      "(${oauth2AccessTokenRes['code']}) ${oauth2AccessTokenRes['msg']}",
                    );
                    return;
                  }
                  final data = oauth2AccessTokenRes['data'];
                  if (data is! Map ||
                      data['token_info'] == null ||
                      data['cookie_info'] == null) {
                    SmartDialog.showToast(
                      '登录异常，接口未返回完整身份信息，请尝试其它登录方式',
                    );
                    return;
                  }
                  Get.back();
                  SmartDialog.showToast('正在保存身份信息');
                  TextInput.finishAutofillContext();
                  final saved = await setAccount(data);
                  if (saved) {
                    Get
                      ..back()
                      ..back();
                  }
                },
                child: const Text("确认"),
              ),
            ],
          ),
        ).whenComplete(textFieldController.dispose);

        return;
      }
      if (data is! Map ||
          data['token_info'] == null ||
          data['cookie_info'] == null) {
        SmartDialog.showToast(
          '登录异常，接口未返回完整身份信息，请尝试其它登录方式',
        );
        return;
      }
      SmartDialog.showToast('正在保存身份信息');
      TextInput.finishAutofillContext();
      final saved = await setAccount(data);
      if (saved) {
        Get.back();
      }
    } else {
      // handle login result
      switch (res['code']) {
        case 0:
          // login success
          break;
        case -105:
          String captureUrl = res['data']['url'];
          Uri captureUri = Uri.parse(captureUrl);
          captchaData.token = captureUri.queryParameters['recaptcha_token']!;
          String geeGt = captureUri.queryParameters['gee_gt']!;
          String geeChallenge = captureUri.queryParameters['gee_challenge']!;

          getCaptcha(
            geeGt,
            geeChallenge,
            loginByPassword,
            recaptchaType: captureUri.queryParameters['recaptcha_type'],
          );
          break;
        default:
          SmartDialog.showToast(res['msg']);
          // login failed
          break;
      }
    }
    // }
  }

  // 短信验证码登录
  Future<void> loginBySmsCode() async {
    await runWithActionLoading(LoginAction.sms, _loginBySmsCode);
  }

  Future<void> _loginBySmsCode() async {
    if (telTextController.text.isEmpty) {
      SmartDialog.showToast('手机号不能为空');
      return;
    }
    if (captchaKey.isEmpty) {
      SmartDialog.showToast('请先点击获取验证码');
      return;
    }
    if (smsCodeTextController.text.isEmpty) {
      SmartDialog.showToast('验证码不能为空');
      return;
    }
    if (DateTime.now().millisecondsSinceEpoch - smsSendTimestamp >
        1000 * 60 * 5) {
      SmartDialog.showToast('验证码已过期，请重新获取');
      return;
    }
    final webKeyRes = await LoginHttp.getWebKey();
    if (!webKeyRes['status']) {
      SmartDialog.showToast(webKeyRes['msg']);
      return;
    }
    String key = webKeyRes['data']['key'];
    final res = await LoginHttp.loginBySms(
      tel: telTextController.text,
      code: smsCodeTextController.text,
      captchaKey: captchaKey,
      cid: selectedCountryCodeId.countryId,
      key: key,
    );
    if (res['status']) {
      SmartDialog.showToast('正在保存身份信息');
      final data = res['data'];
      final saved = await setAccount(data);
      if (saved) {
        Get.back();
      }
    } else {
      SmartDialog.showToast(res['msg']);
    }
  }

  // app端验证码
  Future<void> sendSmsCode() async {
    if (telTextController.text.isEmpty) {
      SmartDialog.showToast('手机号不能为空');
      return;
    }
    // String? guestId;
    // final webKeyRes = await LoginHttp.getWebKey();
    // if (!webKeyRes['status']) {
    //   SmartDialog.showToast(webKeyRes['msg']);
    // } else {
    //   String key = webKeyRes['data']['key'];
    //   final guestIdRes = await LoginHttp.getGuestId(key);
    //   if (!guestIdRes['status']) {
    //     SmartDialog.showToast(guestIdRes['msg']);
    //   } else {
    //     guestId = guestIdRes['data']['guest_id'];
    //   }
    // }
    // final preCaptureRes = await LoginHttp.preCapture();
    // if (!preCaptureRes['status']) {
    //   SmartDialog.showToast("获取验证码失败，请尝试其它登录方式\n"
    //       "(${preCaptureRes['code']}) ${preCaptureRes['msg']}");
    //   return;
    // }
    // String geeGt = preCaptureRes['data']['gee_gt']!;
    // String geeChallenge = preCaptureRes['data']['gee_challenge'];
    // captchaData.token = preCaptureRes['data']['recaptcha_token']!;

    // getCaptcha(geeGt, geeChallenge, () async {

    // final safeCenterSendSmsCodeRes =
    // await LoginHttp.safeCenterSmsCode(
    //   tmpCode: currentUri.queryParameters['tmp_token']!,
    //   geeChallenge: geeChallenge,
    //   geeSeccode: captchaData.seccode!,
    //   geeValidate: captchaData.validate!,
    //   recaptchaToken: captchaData.token!,
    //   refererUrl: url,
    // );
    // if (!safeCenterSendSmsCodeRes['status']) {
    //   SmartDialog.showToast("发送短信验证码失败，请尝试其它登录方式\n"
    //       "(${safeCenterSendSmsCodeRes['code']}) ${safeCenterSendSmsCodeRes['msg']}");
    //   return;
    // }
    // SmartDialog.showToast("短信验证码已发送，请查收");
    // captchaKey = safeCenterSendSmsCodeRes['data']['captcha_key'];

    final res = await LoginHttp.sendSmsCode(
      tel: telTextController.text,
      cid: selectedCountryCodeId.countryId,
      // deviceTouristId: guestId,
      geeValidate: captchaData.validate,
      geeSeccode: captchaData.seccode,
      geeChallenge: captchaData.geetest?.challenge,
      recaptchaToken: captchaData.token,
      lotNumber: captchaData.lotNumber,
      captchaOutput: captchaData.captchaOutput,
      passToken: captchaData.passToken,
      genTime: captchaData.genTime,
    );
    if (res['status']) {
      SmartDialog.showToast('发送成功');
      smsSendTimestamp = DateTime.now().millisecondsSinceEpoch;
      smsSendCooldown.value = 60;
      captchaKey = res['data']['captcha_key'];
      smsSendCooldownTimer = Timer.periodic(const Duration(seconds: 1), (
        timer,
      ) {
        smsSendCooldown.value = 60 - timer.tick;
        if (smsSendCooldown <= 0) {
          smsSendCooldownTimer?.cancel();
          smsSendCooldown.value = 0;
        }
      });
    } else {
      // handle login result
      switch (res['code']) {
        case 0:
        case -105:
          String? captureUrl = res['data']?['recaptcha_url'];
          String? geeGt;
          String? geeChallenge;
          String? recaptchaType;
          if (captureUrl != null && captureUrl.isNotEmpty) {
            Uri captureUri = Uri.parse(captureUrl);
            captchaData.token = captureUri.queryParameters['recaptcha_token'];
            geeGt = captureUri.queryParameters['gee_gt'];
            geeChallenge = captureUri.queryParameters['gee_challenge'];
            recaptchaType = captureUri.queryParameters['recaptcha_type'];
          }

          if (!isGeeArgumentValid(geeGt, geeChallenge)) {
            if (kDebugMode) {
              debugPrint(
                '验证信息错误：${res["msg"]}，尝试另一个验证码接口',
              );
            }
            final preCaptureRes = await LoginHttp.preCapture();
            if (!preCaptureRes['status'] || preCaptureRes['data'] == null) {
              SmartDialog.showToast(
                "获取验证码失败，请尝试其它登录方式\n"
                "(${preCaptureRes['code']}) ${preCaptureRes['msg']}",
              );
              return;
            }
            geeGt = preCaptureRes['data']['gee_gt'];
            geeChallenge = preCaptureRes['data']['gee_challenge'];
            recaptchaType = preCaptureRes['data']['recaptcha_type'];
            captchaData.token = preCaptureRes['data']['recaptcha_token'];
          }

          if (!isGeeArgumentValid(geeGt, geeChallenge)) {
            SmartDialog.showToast("获取验证码失败，请尝试其它登录方式\n");
            return;
          }

          getCaptcha(
            geeGt!,
            geeChallenge!,
            sendSmsCode,
            canRefreshRegistration: true,
            recaptchaType: recaptchaType,
          );
          break;
        default:
          SmartDialog.showToast(res['msg']);
          break;
      }
    }
  }

  bool isGeeArgumentValid(String? geeGt, String? geeChallenge) {
    return geeGt?.isNotEmpty == true &&
        geeChallenge?.isNotEmpty == true &&
        captchaData.token?.isNotEmpty == true;
  }

  Future<bool> setAccount(Object? data) async {
    final LoginAccount account;
    try {
      if (data is! Map ||
          data['token_info'] is! Map ||
          data['cookie_info'] is! Map) {
        throw const FormatException('账号身份信息无效');
      }
      final tokenInfo = data['token_info'] as Map;
      final cookieInfo = data['cookie_info'] as Map;
      account = LoginAccount.fromCookieList(
        cookieInfo['cookies'],
        accessKey: tokenInfo['access_token'],
        refresh: tokenInfo['refresh_token'],
      );
    } catch (_) {
      SmartDialog.showToast('身份信息无效，请重新登录');
      return false;
    }

    try {
      await _saveAccount(account);
      await _completeLogin();
      return true;
    } catch (error, stackTrace) {
      Utils.reportError(error, stackTrace, 'LoginPageController.setAccount');
      SmartDialog.showToast('账号保存失败，请重试');
      return false;
    }
  }

  Future<void> _completeLogin() async {
    if (Accounts.main.isLogin) {
      SmartDialog.showToast('登录成功');
    } else {
      SmartDialog.showToast('登录成功, 请先设置账号模式');
      await switchAccountDialog(Get.context!);
    }
  }

  Future<void> _saveAccount(LoginAccount account) async {
    await Future.wait([account.onChange(), AnonymousAccount().delete()]);
    for (int i = 0; i < AccountType.values.length; i++) {
      if (Accounts.accountMode[i].mid == account.mid) {
        Accounts.accountMode[i] = account;
      }
    }
  }

  static String? accountExpiryLabel(Account account, {DateTime? now}) {
    if (account is! LoginAccount) return null;
    final seconds = account.expiresAt;
    if (seconds == null || seconds <= 0 || seconds > 8640000000000) {
      return null;
    }
    final current = (now ?? DateTime.now()).toLocal();
    final expiry = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    if (!expiry.isAfter(current)) return '已过期';
    // Compare local calendar dates without counting daylight-saving hours.
    DateTime day(DateTime date) =>
        DateTime.utc(date.year, date.month, date.day);
    return switch (day(expiry).difference(day(current)).inDays) {
      0 => '今天到期',
      1 => '明天到期',
      final days => '$days 天后到期',
    };
  }

  static Future<void>? switchAccountDialog(BuildContext parentContext) {
    if (Accounts.account.isEmpty) {
      SmartDialog.showToast('请先登录');
      return Get.toNamed('/loginPage');
    }
    final selectAccount = List.of(Accounts.accountMode);
    final options = {
      AnonymousAccount(): '0',
      ...Accounts.account.toMap().map(
        (k, v) => MapEntry(v, k as String),
      ),
    };
    bool quickSelect = selectAccount.every((e) => e == selectAccount.first);
    return showDialog(
      context: parentContext,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: Row(
            crossAxisAlignment: .start,
            children: [
              Text.rich(
                style: const TextStyle(height: 1.5),
                TextSpan(
                  children: [
                    const TextSpan(text: '账号切换'),
                    TextSpan(
                      text: '\nmid为0时使用匿名',
                      style: TextStyle(
                        fontSize: 14,
                        color: colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: .compact,
                  tapTargetSize: .shrinkWrap,
                ),
                onPressed: () {
                  quickSelect = !quickSelect;
                  (context as Element).markNeedsBuild();
                },
                child: Text(quickSelect ? '详细' : '快速'),
              ),
              IconButton(
                visualDensity: .compact,
                tooltip: '登录',
                onPressed: () async {
                  Get.back();
                  await Get.toNamed('/loginPage');
                  if (parentContext.mounted) {
                    switchAccountDialog(parentContext);
                  }
                },
                iconSize: 18,
                icon: Icon(Icons.login_outlined, color: colorScheme.secondary),
              ),
            ],
          ),
          titlePadding: const .only(left: 22, top: 16, right: 22, bottom: 3),
          contentPadding: const .symmetric(vertical: 5),
          actionsPadding: const .only(left: 16, right: 16, bottom: 10),
          content: SingleChildScrollView(
            child: AnimatedSize(
              curve: Curves.easeIn,
              alignment: .topCenter,
              duration: const Duration(milliseconds: 200),
              child: quickSelect
                  ? Builder(
                      builder: (context) => RadioGroup<Account>(
                        groupValue: selectAccount[0],
                        onChanged: (v) {
                          selectAccount.fillRange(0, selectAccount.length, v);
                          (context as Element).markNeedsBuild();
                        },
                        child: Column(
                          crossAxisAlignment: .start,
                          children: options.entries
                              .map(
                                (entry) => RadioWidget<Account>(
                                  value: entry.key,
                                  title: entry.value,
                                  subtitle: accountExpiryLabel(entry.key),
                                  mainAxisSize: .max,
                                  padding: PlatformUtils.isDesktop
                                      ? const .only(left: 12)
                                      : const .only(
                                          left: 12,
                                          top: 2,
                                          bottom: 2,
                                        ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: .start,
                      children: AccountType.values
                          .map(
                            (e) => Builder(
                              builder: (context) => RadioGroup<Account>(
                                groupValue: selectAccount[e.index],
                                onChanged: (v) {
                                  selectAccount[e.index] = v!;
                                  (context as Element).markNeedsBuild();
                                },
                                child: WrapRadioOptionsGroup<Account>(
                                  groupTitle: e.title,
                                  options: options,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text('取消', style: TextStyle(color: colorScheme.outline)),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                for (final type in AccountType.values) {
                  final index = type.index;
                  final account = quickSelect
                      ? selectAccount.first
                      : selectAccount[index];
                  if (account != Accounts.accountMode[index]) {
                    Accounts.set(type, account);
                  }
                }
              },
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }
}
