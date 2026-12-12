import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_exceptions.dart';
import '../../../core/widgets/app_toast.dart';
import '../application/auth_notifier.dart';
import 'widgets/verify_code_button.dart';
import '../../../core/router/app_routes.dart';

/// 认证表单的控件和提交生命周期。验证规则由页面决定，会话写入由 AuthNotifier 负责。
abstract class AuthFormState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  final username = TextEditingController();
  final password = TextEditingController();
  final phone = TextEditingController();
  final code = TextEditingController();
  bool _submitting = false;
  int _attempt = 0;

  bool get isSubmitting => _submitting;

  @override
  void dispose() {
    _attempt++;
    username.dispose();
    password.dispose();
    phone.dispose();
    code.dispose();
    super.dispose();
  }

  /// 两个登录标签共享同一提交状态。离开当前路由或发起新请求后，旧响应不得开启会话。
  Future<void> submit(
    Future<bool> Function(AuthNotifier auth, bool Function() isCurrent) command,
  ) async {
    final attempt = ++_attempt;
    bool active() => mounted && attempt == _attempt;
    bool isCurrent() =>
        active() && (ModalRoute.of(context)?.isCurrent ?? false);

    setState(() => _submitting = true);
    try {
      final started = await command(
        ref.read(authNotifierProvider.notifier),
        isCurrent,
      );
      if (started && mounted && isCurrent()) context.go(AppRoutes.feed);
    } catch (error) {
      if (mounted && attempt == _attempt) {
        showAppError(context, friendlyErrorMessage(error));
      }
    } finally {
      if (active()) setState(() => _submitting = false);
    }
  }

  List<Widget> passwordFields({TextEditingController? confirmation}) => [
    FTextField(
      control: FTextFieldControl.managed(controller: username),
      label: const Text('用户名'),
      prefixBuilder: (context, style, variants) => FTextField.prefixIconBuilder(
        context,
        style,
        variants,
        const Icon(FLucideIcons.userRound),
      ),
    ),
    const SizedBox(height: 16),
    _passwordField(password, '密码'),
    if (confirmation != null) ...[
      const SizedBox(height: 16),
      _passwordField(confirmation, '确认密码'),
    ],
  ];

  Widget _passwordField(TextEditingController controller, String label) =>
      FTextField.password(
        control: FTextFieldControl.managed(controller: controller),
        label: Text(label),
        prefixBuilder: (context, style, _, variants) =>
            FTextField.prefixIconBuilder(
              context,
              style,
              variants,
              const Icon(FLucideIcons.lock),
            ),
      );

  List<Widget> verificationFields(VerifyCodePurpose purpose) => [
    FTextField(
      control: FTextFieldControl.managed(controller: phone),
      keyboardType: TextInputType.phone,
      label: const Text('手机号'),
      prefixBuilder: (context, style, variants) => FTextField.prefixIconBuilder(
        context,
        style,
        variants,
        const Icon(FLucideIcons.phone),
      ),
    ),
    const SizedBox(height: 16),
    VerifyCodeField(
      controller: code,
      onSend: () => ref
          .read(authNotifierProvider.notifier)
          .sendVerifyCode(phone.text, purpose),
    ),
  ];

  Widget buildForm({
    required List<Widget> fields,
    required VoidCallback onSubmit,
    bool register = false,
  }) {
    final alternate = register ? AppRoutes.login : AppRoutes.register;
    return ListView(
      padding: register ? null : const EdgeInsets.only(top: 24),
      children: [
        ...fields,
        const SizedBox(height: 24),
        FButton(
          onPress: isSubmitting ? null : onSubmit,
          child: isSubmitting
              ? const FCircularProgress(size: .sm)
              : Text(register ? '注册' : '登录'),
        ),
        const SizedBox(height: 16),
        FButton(
          variant: .ghost,
          onPress: isSubmitting ? null : () => context.go(alternate),
          child: Text(register ? '已有账号？去登录' : '没有账号？去注册'),
        ),
      ],
    );
  }
}
