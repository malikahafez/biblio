import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../services/auth_firestore_service.dart';
import '../../services/database_seeder_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_header.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/labeled_text_field.dart';
import '../../widgets/primary_button.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback onNavigateToSignUp;
  const LoginScreen({super.key, required this.onNavigateToSignUp});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _identifierFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    _identifierFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<String?> _resolveEmail(String input) async {
    final trimmed = input.trim();
    if (trimmed.contains('@')) return trimmed;
    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('usernameLower', isEqualTo: trimmed.toLowerCase())
        .limit(1)
        .get();
    if (query.docs.isEmpty) return null;
    return query.docs.first.get('email') as String?;
  }

  Future<void> _handleLogin() async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      final authService = context.read<AuthFirestoreService>();
      await authService.signInWithIdentifier(
        identifier: _identifierController.text,
        password: _passwordController.text,
      );
      if (mounted) {
        context.go('/home');
      }
    } on FirebaseAuthException catch (e) {
      setState(() {
        if (e.code == 'user-not-found' ||
            e.code == 'wrong-password' ||
            e.code == 'invalid-credential') {
          _errorMessage = 'Incorrect email/username or password.';
        } else if (e.code == 'too-many-requests') {
          _errorMessage = 'Too many failed attempts. Please try again later.';
        } else {
          _errorMessage = 'Login failed. Please check your credentials.';
        }
      });
    } catch (_) {
      setState(() => _errorMessage = 'An unexpected error occurred.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = context.appColors.textMuted;
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;

            final isCompactPhone = width < 380;
            final isTablet = width >= 600 && width < 900;
            final isDesktop = width >= 900;
            final isShortViewport = height < 640 || isKeyboardOpen;

            final horizontalPadding = isDesktop
                ? 64.0
                : isTablet
                    ? 48.0
                    : isCompactPhone
                        ? 20.0
                        : 32.0;
            final verticalPadding = isShortViewport ? 16.0 : 28.0;

            final headerGap = isShortViewport ? 20.0 : 36.0;
            final fieldGap = isShortViewport ? 16.0 : 22.0;
            final buttonGap = isShortViewport ? 32.0 : 56.0;

            final formMaxWidth = isDesktop
                ? 680.0
                : isTablet
                    ? 580.0
                    : double.infinity;

            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (height - (verticalPadding * 2))
                      .clamp(0.0, double.infinity),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: formMaxWidth),
                    child: FocusTraversalGroup(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AuthHeader(
                              title: 'Login',
                              subtitlePrefix: "Don't have an account? ",
                              subtitleActionText: 'Sign up here',
                              onSubtitleTap: widget.onNavigateToSignUp,
                            ),
                            SizedBox(height: headerGap),
                            ErrorBanner(message: _errorMessage),
                            LabeledTextField(
                              label: 'Email/Username',
                              hintText: 'hello@reallygreatsite.com',
                              controller: _identifierController,
                              keyboardType: TextInputType.emailAddress,
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return 'Please enter your email or username';
                                }
                                return null;
                              },
                            ),
                            SizedBox(height: fieldGap),
                            LabeledTextField(
                              label: 'Password',
                              hintText: '••••••',
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                  color: muted,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                              validator: (val) {
                                if (val == null || val.isEmpty) {
                                  return 'Please enter your password';
                                }
                                return null;
                              },
                            ),
                            SizedBox(height: buttonGap),
                            PrimaryButton(
                              text: 'Log in',
                              isLoading: _isLoading,
                              onPressed: _handleLogin,
                            ),
                            // if (kDebugMode) ...[
                            //   const SizedBox(height: 12),
                            //   TextButton.icon(
                            //     onPressed: () async {
                            //       ScaffoldMessenger.of(context).showSnackBar(
                            //         const SnackBar(
                            //           content: Text(
                            //             'Seeding test accounts & Firestore data...',
                            //           ),
                            //         ),
                            //       );
                            //       try {
                            //         await DatabaseSeederService()
                            //             .seedAllTestData();
                            //         if (context.mounted) {
                            //           ScaffoldMessenger.of(context)
                            //               .showSnackBar(
                            //             const SnackBar(
                            //               content: Text(
                            //                 'Seeded! Login with premium@biblio.app or free@biblio.app (Biblio123!)',
                            //               ),
                            //             ),
                            //           );
                            //         }
                            //       } catch (e) {
                            //         if (context.mounted) {
                            //           ScaffoldMessenger.of(context)
                            //               .showSnackBar(
                            //             SnackBar(
                            //               content: Text('Seeding failed: $e'),
                            //             ),
                            //           );
                            //         }
                            //       }
                            //     },
                            //     icon: const Icon(
                            //       Icons.dataset_outlined,
                            //       size: 18,
                            //     ),
                            //     label: const Text('Seed Test Data (Debug)'),
                            //   ),
                            // ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}