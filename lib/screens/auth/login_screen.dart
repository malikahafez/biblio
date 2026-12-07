import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_header.dart';
import '../../widgets/labeled_text_field.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/error_banner.dart';

import 'package:flutter/foundation.dart';

import '../../services/database_seeder_service.dart';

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

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 48).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: FocusTraversalGroup(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AuthHeader(
                              title: 'Login',
                              subtitlePrefix: "Don't have an account? ",
                              subtitleActionText: 'Sign up here',
                              onSubtitleTap: widget.onNavigateToSignUp,
                            ),
                            const SizedBox(height: 36),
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
                            const SizedBox(height: 22),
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
                            const SizedBox(height: 64),
                            PrimaryButton(
                              text: 'Log in',
                              isLoading: _isLoading,
                              onPressed: _handleLogin,
                            ),
                            if (kDebugMode)
                              TextButton.icon(
                                onPressed: () async {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Seeding test accounts & Firestore data...',
                                      ),
                                    ),
                                  );
                                  try {
                                    await DatabaseSeederService()
                                        .seedAllTestData();
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Seeded! Login with premium@biblio.app or free@biblio.app (Biblio123!)',
                                              ),
                                            ),
                                          );
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text('Seeding failed: $e'),
                                        ),
                                      );
                                    }
                                  }
                                },
                                icon: const Icon(
                                  Icons.dataset_outlined,
                                  size: 18,
                                ),
                                label: const Text('Seed Test Data (Debug)'),
                              ),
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
