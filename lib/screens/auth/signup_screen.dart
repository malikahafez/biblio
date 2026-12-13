import 'package:flutter/material.dart';
// import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../services/auth_firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_header.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/labeled_text_field.dart';
import '../../widgets/primary_button.dart';

class SignUpScreen extends StatefulWidget {
  final VoidCallback onNavigateToLogin;
  const SignUpScreen({super.key, required this.onNavigateToLogin});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _dobController = TextEditingController();

  DateTime? _selectedDob;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (picked != null) {
      setState(() {
        _selectedDob = picked;
        _dobController.text =
            '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      });
    }
  }

  bool _isAtLeast13(DateTime dob) {
    final now = DateTime.now();
    int age = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age >= 13;
  }

  Future<void> _handleSignUp() async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDob == null || !_isAtLeast13(_selectedDob!)) {
      setState(() {
        _errorMessage =
            'You must be at least 13 years old to create an account.';
      });
      return;
    }

    setState(() => _isLoading = true);
    try {
      final authService = context.read<AuthFirestoreService>();
      await authService.signUpWithEmail(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        username: _usernameController.text.trim(),
        dob: _selectedDob!,
      );
      if (mounted) {
        context.go('/home');
      }
    } on FirebaseAuthException catch (e) {
      setState(() {
        if (e.code == 'username-already-in-use') {
          _errorMessage =
              'That username is already taken. Please choose another.';
        } else if (e.code == 'email-already-in-use') {
          _errorMessage = 'An account already exists with that email address.';
        } else if (e.code == 'weak-password') {
          _errorMessage = 'Password is too weak. Use at least 6 characters.';
        } else if (e.code == 'invalid-email') {
          _errorMessage = 'Please enter a valid email address.';
        } else {
          _errorMessage = e.message ?? 'Sign up failed. Please try again.';
        }
      });
    } catch (_) {
      setState(() {
        _errorMessage = 'An unexpected error occurred. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildFormContent({
    required Color muted,
    required double headerGap,
    required double fieldGap,
    required double buttonGap,
  }) {
    return FocusTraversalGroup(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthHeader(
              title: 'Create New\nAccount',
              subtitlePrefix: 'Already Registered? ',
              subtitleActionText: 'Log in here.',
              onSubtitleTap: widget.onNavigateToLogin,
            ),
            SizedBox(height: headerGap),
            ErrorBanner(message: _errorMessage),
            LabeledTextField(
              label: 'Username',
              hintText: 'JiaraMartins',
              controller: _usernameController,
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'Username is required';
                }
                if (val.trim().length < 3) {
                  return 'Must be at least 3 characters';
                }
                return null;
              },
            ),
            SizedBox(height: fieldGap),
            LabeledTextField(
              label: 'Email',
              hintText: 'hello@reallygreatsite.com',
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              validator: (val) {
                if (val == null || !val.contains('@')) {
                  return 'Enter a valid email';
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
                  _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  color: muted,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
              validator: (val) {
                if (val == null || val.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
            ),
            SizedBox(height: fieldGap),
            LabeledTextField(
              label: 'Date of Birth',
              hintText: 'DD/MM/YYYY',
              controller: _dobController,
              readOnly: true,
              onTap: _pickDateOfBirth,
              validator: (val) {
                if (val == null || val.isEmpty) {
                  return 'Date of birth is required';
                }
                return null;
              },
            ),
            SizedBox(height: buttonGap),
            PrimaryButton(
              text: 'Sign up',
              isLoading: _isLoading,
              onPressed: _handleSignUp,
            ),
          ],
        ),
      ),
    );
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

            // Breakpoints: compact phone (<380), phone (<600), tablet (<900), desktop (>=900)
            final isCompactPhone = width < 380;
            final isTablet = width >= 600 && width < 900;
            final isDesktop = width >= 900;
            final isShortViewport = height < 680 || isKeyboardOpen;

            final horizontalPadding = isDesktop
                ? 48.0
                : isTablet
                    ? 40.0
                    : isCompactPhone
                        ? 20.0
                        : 32.0;
            final verticalPadding = isShortViewport ? 16.0 : 24.0;

            final headerGap = isShortViewport ? 18.0 : 28.0;
            final fieldGap = isShortViewport ? 12.0 : 18.0;
            final buttonGap = isShortViewport ? 22.0 : 32.0;

            final formWidget = _buildFormContent(
              muted: muted,
              headerGap: headerGap,
              fieldGap: fieldGap,
              buttonGap: buttonGap,
            );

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
                  child: isDesktop
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 48),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.auto_stories_rounded,
                                        size: 44,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                      const SizedBox(height: 20),
                                      Text(
                                        'Biblio',
                                        style: Theme.of(context)
                                            .textTheme
                                            .displaySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Read classic literature and your own serialized EPUBs issue by issue, and discuss every chapter with your book clubs.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyLarge
                                            ?.copyWith(
                                              color: muted,
                                              height: 1.5,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 5,
                                child: Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: BorderSide(
                                      color: Theme.of(context)
                                          .dividerColor
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(36),
                                    child: formWidget,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isTablet ? 460 : 420,
                          ),
                          child: isTablet
                              ? Card(
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: BorderSide(
                                      color: Theme.of(context)
                                          .dividerColor
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(32),
                                    child: formWidget,
                                  ),
                                )
                              : formWidget,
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