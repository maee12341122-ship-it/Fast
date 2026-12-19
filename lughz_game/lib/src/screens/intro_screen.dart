import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'shell_screen.dart';

/// Animated brand intro shown before the player enters the game.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with TickerProviderStateMixin {
  late final AnimationController _orbitController;
  late final AnimationController _introController;
  late final Animation<double> _logoScale;
  late final Animation<double> _fade;
  Timer? _exitTimer;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _logoScale = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0, .42, curve: Curves.easeOutBack),
    );
    _fade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(.10, .85, curve: Curves.easeOut),
    );
    _introController.forward();
    _exitTimer = Timer(const Duration(milliseconds: 2700), _enterGame);
  }

  void _enterGame() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => const ShellScreen(),
        transitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: .985, end: 1).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _exitTimer?.cancel();
    _orbitController.dispose();
    _introController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFF191B3A), Color(0xFF101326), Color(0xFF0B1725)],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -95,
              right: -80,
              child: _glow(260, LughzTheme.violet.withOpacity(.15)),
            ),
            Positioned(
              bottom: -110,
              left: -85,
              child: _glow(290, LughzTheme.mint.withOpacity(.12)),
            ),
            Center(
              child: AnimatedBuilder(
                animation: Listenable.merge([_orbitController, _introController]),
                builder: (context, _) {
                  final rotation = _orbitController.value * 2 * 3.141592653589793;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 224,
                        height: 224,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Transform.rotate(
                              angle: rotation,
                              child: Container(
                                width: 210,
                                height: 210,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: LughzTheme.mint.withOpacity(.28),
                                    width: 1.4,
                                  ),
                                ),
                                child: Stack(
                                  children: [
                                    Align(
                                      alignment: Alignment.topCenter,
                                      child: _orbitDot(LughzTheme.gold),
                                    ),
                                    Align(
                                      alignment: Alignment.bottomCenter,
                                      child: _orbitDot(LughzTheme.violet),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Transform.rotate(
                              angle: -rotation * .65,
                              child: Container(
                                width: 174,
                                height: 174,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: LughzTheme.violet.withOpacity(.35),
                                    width: 1.2,
                                  ),
                                ),
                              ),
                            ),
                            Transform.scale(
                              scale: .78 + (_logoScale.value * .22),
                              child: Container(
                                width: 132,
                                height: 132,
                                padding: const EdgeInsets.all(17),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(38),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [LughzTheme.mint, LughzTheme.violet],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: LughzTheme.mint.withOpacity(.24),
                                      blurRadius: 36,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                                child: Image.asset(
                                  'assets/images/lughz_icon_512.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),
                      FadeTransition(
                        opacity: _fade,
                        child: Column(
                          children: [
                            const Text(
                              'لُغــز',
                              style: TextStyle(
                                fontSize: 42,
                                letterSpacing: 2,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'فكّر • اكتشف • تقدّم',
                              style: TextStyle(
                                color: LughzTheme.mint.withOpacity(.92),
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.3,
                              ),
                            ),
                            const SizedBox(height: 36),
                            SizedBox(
                              width: 94,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: const LinearProgressIndicator(
                                  minHeight: 4,
                                  backgroundColor: Colors.white12,
                                  color: LughzTheme.gold,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'نجهّز لك رحلة مليئة بالألغاز...',
                              style: TextStyle(
                                color: LughzTheme.muted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Positioned(
              bottom: 25,
              left: 0,
              right: 0,
              child: Text(
                'LUGHZ  •  PUZZLE ADVENTURE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withOpacity(.28),
                  fontSize: 9,
                  letterSpacing: 2.1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _glow(double size, Color color) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: color, blurRadius: 90, spreadRadius: 36)],
        ),
      );

  Widget _orbitDot(Color color) => Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: color.withOpacity(.55), blurRadius: 10)],
        ),
      );
}
