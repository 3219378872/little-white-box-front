import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_toast.dart';
import '../application/auth_notifier.dart';
import 'auth_form_state.dart';

/// 注册页：用户名、密码、手机号与短信验证码，注册成功后直接登录并进入首页。
class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends AuthFormState<RegisterPage> {
  final _confirmPasswordCtrl = TextEditingController();

  @override
  void dispose() {
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  // 本地校验必填与两次密码一致后提交注册。
  Future<void> _register() async {
    if (username.text.isEmpty ||
        password.text.isEmpty ||
        phone.text.isEmpty ||
        code.text.isEmpty) {
      showAppError(context, '请填写所有字段');
      return;
    }
    if (password.text != _confirmPasswordCtrl.text) {
      showAppError(context, '两次密码输入不一致');
      return;
    }

    await submit(
      (auth, isCurrent) => auth.register(
        username: username.text,
        password: password.text,
        phone: phone.text,
        verifyCode: code.text,
        isCurrent: isCurrent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FScaffold(
      childPad: false,
      // 提交中禁用返回，避免离开页面后才收到注册结果。
      header: FHeader.nested(
        title: const Text('注册'),
        prefixes: [
          FHeaderAction.back(
            onPress: isSubmitting
                ? null
                : () => context.canPop()
                      ? context.pop()
                      : context.go(AppRoutes.login),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: buildForm(
            register: true,
            onSubmit: _register,
            fields: [
              const SizedBox(height: 12),
              ...passwordFields(confirmation: _confirmPasswordCtrl),
              const SizedBox(height: 16),
              ...verificationFields(VerifyCodePurpose.register),
            ],
          ),
        ),
      ),
    );
  }
}
