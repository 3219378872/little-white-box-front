import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_toast.dart';
import '../application/auth_notifier.dart';
import 'auth_form_state.dart';

/// 登录页：密码登录与手机验证码登录两个标签页，成功后进入首页。
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends AuthFormState<LoginPage> {
  // 校验必填后以用户名密码登录。
  Future<void> _loginWithPassword() async {
    if (username.text.isEmpty || password.text.isEmpty) {
      showAppError(context, '请填写用户名和密码');
      return;
    }
    await submit(
      (auth, isCurrent) => auth.loginWithPassword(
        username.text,
        password.text,
        isCurrent: isCurrent,
      ),
    );
  }

  // 校验必填后以手机验证码登录。
  Future<void> _loginWithCode() async {
    if (phone.text.isEmpty || code.text.isEmpty) {
      showAppError(context, '请填写手机号和验证码');
      return;
    }
    await submit(
      (auth, isCurrent) =>
          auth.loginWithVerifyCode(phone.text, code.text, isCurrent: isCurrent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    return FScaffold(
      childPad: false,
      // 返回：从受保护入口压入时回到原页，直接打开时回首页。
      header: FHeader.nested(
        title: const SizedBox.shrink(),
        prefixes: [
          FHeaderAction.back(
            onPress: () =>
                context.canPop() ? context.pop() : context.go(AppRoutes.feed),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              // 品牌标识。
              const SizedBox(height: 16),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: theme.colors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  FLucideIcons.box,
                  size: 38,
                  color: theme.colors.primaryForeground,
                ),
              ),
              const SizedBox(height: 12),
              Text('小白盒', style: theme.typography.display.xl2),
              const SizedBox(height: 24),
              // 两种登录方式的标签页。
              Expanded(
                child: FTabs(
                  expands: true,
                  children: [
                    FTabEntry(
                      label: const Text('密码登录'),
                      child: buildForm(
                        fields: passwordFields(),
                        onSubmit: _loginWithPassword,
                      ),
                    ),
                    FTabEntry(
                      label: const Text('验证码登录'),
                      child: buildForm(
                        fields: verificationFields(VerifyCodePurpose.login),
                        onSubmit: _loginWithCode,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
