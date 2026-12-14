import 'package:flutter/material.dart';

const offscreenPurple = Color(0xFF7C4DFF);

const movieGradient = [Color(0xFF1A237E), Color(0xFF283593)];
const seriesGradient = [Color(0xFF004D40), Color(0xFF00695C)];
const albumGradient = [Color(0xFF4A148C), Color(0xFF6A1B9A)];
const defaultGradient = [Color(0xFF37474F), Color(0xFF455A64)];

List<Color> gradientForKind(String kind) => switch (kind) {
      'movie' => movieGradient,
      'series' => seriesGradient,
      'album' => albumGradient,
      _ => defaultGradient,
    };

IconData iconForKind(String kind) => switch (kind) {
      'movie' => Icons.movie_rounded,
      'series' => Icons.live_tv_rounded,
      'album' => Icons.album_rounded,
      _ => Icons.perm_media_rounded,
    };

const offscreenFontFamily = 'packages/offscreen_ui/Inter';

ThemeData offscreenDarkTheme() => ThemeData(
      fontFamily: offscreenFontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: offscreenPurple,
        brightness: Brightness.dark,
        surface: const Color(0xFF121212),
        surfaceContainerHigh: const Color(0xFF1E1E2A),
      ),
      scaffoldBackgroundColor: const Color(0xFF0A0A0F),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -0.5),
        headlineMedium: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
        headlineSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
        titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
        titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        bodyLarge: TextStyle(fontSize: 16),
        bodyMedium: TextStyle(fontSize: 14),
        bodySmall: TextStyle(fontSize: 12),
        labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.5),
      ),
    );
