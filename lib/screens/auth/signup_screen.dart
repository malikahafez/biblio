import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../widgets/auth_header.dart';
import '../../widgets/labeled_text_field.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/error_banner.dart';

//13+ Age Verification via Date of Birth picker (matching your target audience requirement).
//Existing Username & Email Handling via Firestore uniqueness check and Firebase Auth email-already-in-use catch.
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

  Future<bool> _isUsernameTaken(String username) async {
    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('usernameLower', isEqualTo: username.trim().toLowerCase())
        .limit(1)
        .get();
    return query.docs.isNotEmpty;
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
      final username = _usernameController.text.trim();
      final email = _emailController.text.trim();
      final password = _passwordController.text;

      // 1. Check if username already exists in Firestore
      if (await _isUsernameTaken(username)) {
        setState(() {
          _errorMessage =
              'That username is already taken. Please choose another.';
          _isLoading = false;
        });
        return;
      }

      // 2. Create user in Firebase Authentication
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // 3. Save user document in Firestore
      await FirebaseFirestore.instance
          .collection('users')
          .doc(cred.user!.uid)
          .set({
            'uid': cred.user!.uid,
            'username': username,
            'usernameLower': username.toLowerCase(),
            'email': email,
            'dob': Timestamp.fromDate(_selectedDob!),
            'subscriptionStatus': 'free',
            'profileImageUrl': '',
            'createdAt': FieldValue.serverTimestamp(),
          });

      // GoRouter auth listener will automatically redirect to /home
    } on FirebaseAuthException catch (e) {
      setState(() {
        if (e.code == 'email-already-in-use') {
          _errorMessage = 'An account already exists with that email address.';
        } else if (e.code == 'weak-password') {
          _errorMessage = 'Password is too weak. Use at least 6 characters.';
        } else if (e.code == 'invalid-email') {
          _errorMessage = 'Please enter a valid email address.';
        } else {
          _errorMessage = e.message ?? 'Sign up failed. Please try again.';
        }
      });
    } catch (e) {
      setState(
        () => _errorMessage = 'An unexpected error occurred. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    AuthHeader(
                      title: 'Create New\nAccount',
                      subtitlePrefix: 'Already Registered? ',
                      subtitleActionText: 'Log in here.',
                      onSubtitleTap: widget.onNavigateToLogin,
                    ),
                    const SizedBox(height: 28),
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
                    const SizedBox(height: 18),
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
                    const SizedBox(height: 18),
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
                          color: Colors.grey,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.length < 6) {
                          return 'Password must be at least 6 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),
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
                    const SizedBox(height: 32),
                    PrimaryButton(
                      text: 'Sign up',
                      isLoading: _isLoading,
                      onPressed: _handleSignUp,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
