// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;

import 'services/firebase_service.dart';
import 'core/theme.dart';
import 'core/constants.dart';
import 'features/auth/screens/welcome_screen.dart';
import 'features/auth/screens/chef_identity_screen.dart';
import 'navigation/main_navigation_host.dart';
import 'providers/pantry_provider.dart';
import 'providers/user_profile_provider.dart';
import 'providers/review_provider.dart';
import 'package:provider/provider.dart';

// ================= ROOT APP (entry + auth routing) =================
/// Root widget: MaterialApp and auth-state-based routing (splash, chef identity,
/// welcome, or main app).
class PotluckApp extends StatefulWidget {
  const PotluckApp({super.key});

  @override
  State<PotluckApp> createState() => _PotluckAppState();
}

class _PotluckAppState extends State<PotluckApp> {
  bool _isAuthenticated = false;
  bool _needsChefIdentity = false;
  bool _checkingSession = true;
  late final StreamSubscription<User?> _authSub;

  @override
  void initState() {
    super.initState();
    _isAuthenticated = FirebaseService.isSignedIn;
    _checkingSession = false;
    _authSub = FirebaseService.authStateChanges.listen((user) {
      setState(() {
        _isAuthenticated = user != null;
      });
    });
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PantryProvider()..loadPantry()),
        ChangeNotifierProvider(
          create: (_) => UserProfileProvider()..loadProfile(),
        ),
        ChangeNotifierProvider(create: (_) => CommunityReviewProvider()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Potluck',
        theme: ThemeData(
          useMaterial3: true,
          scaffoldBackgroundColor: kBoneCreame,
          pageTransitionsTheme: const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: ZeroTransitionsBuilder(),
              TargetPlatform.iOS: ZeroTransitionsBuilder(),
            },
          ),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color.fromARGB(255, 90, 131, 120),
          ),
          textTheme: AppTextTheme.theme,
          appBarTheme: const AppBarTheme(
            backgroundColor: kBoneCreame,
            foregroundColor: kDeepForestGreen,
            elevation: 0,
            centerTitle: true,
          ),
        ),
        home: _checkingSession
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : _isAuthenticated && _needsChefIdentity
            ? ChefIdentityScreen(
                onComplete: () {
                  setState(() => _needsChefIdentity = false);
                },
              )
            : _isAuthenticated
            ? const MainNavigationHost()
            : WelcomeScreen(
                onSignUpSuccess: () {
                  setState(() {
                    _isAuthenticated = true;
                    _needsChefIdentity = true;
                  });
                },
                onSignInSuccess: () {
                  setState(() => _isAuthenticated = true);
                },
              ),
      ),
    );
  }
}
