import 'package:flutter/material.dart';

// ─── Supabase Configuration ──────────────────────────────────────────────────
const String supabaseUrl = 'https://meyfqiuebfayhuxfnmns.supabase.co';

// ─── Gemini API ───────────────────────────────────────────────────────────────
// Gemini credentials are held only by the server-side ai-gateway.
const String supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im1leWZxaXVlYmZheWh1eGZubW5zIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzMyNzkyNDEsImV4cCI6MjA4ODg1NTI0MX0.PK5-XFf6dB96PAhipM19lh24XhNuZ-ZTawCWGMuCpDo';

// ─── App Theme IDs ────────────────────────────────────────────────────────────

// ─── Color Palette ────────────────────────────────────────────────────────────
class AppColors {
  AppColors._();

  // ── Brand — Kharchu violet ──
  static const Color setupSeed = Color(0xFF7652D2);
  static const Color primaryStart = Color(0xFFB18AFF);
  static const Color primaryMid = Color(0xFF8B3DFF);
  static const Color primaryEnd = Color(0xFFD1B8FF);

  // ── Accent ────────────────────────────────────────────────────────────────
  static const Color accent = Color(0xFFFF6B78);
  static const Color accentAlt = Color(0xFFFFB86B);

  // ── V4B Dark surfaces  (from "Synthetic Prestige" DESIGN.md + mockup) ────
  // bg: #15121b  surface-low: #1d1a24  surface: #221e28  surface-high: #2c2833
  static const Color background = Color(0xFF000000);
  static const Color brandNavy = Color(0xFF071436);
  static const Color surface = Color(0xFF101010);
  static const Color surfaceCard = Color(0xFF151515);
  static const Color surfaceHigh = Color(0xFF28272B);
  static const Color surfaceLight = Color(0xFF0D0D0E);
  static const Color surfaceBorder = Color(0xFF343238);
  static const Color divider = Color(0xFF29272D);

  // ── V4B Light surfaces (from "ExpenseAI Light Fidelity" DESIGN.md) ───────
  static const Color lightBackground = Color(0xFFF6F8FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceLow = Color(0xFFEEF2F8);
  static const Color lightSurfaceCard = Color(0xFFE8EDF5);
  static const Color lightBorder = Color(0xFFCBD5E1);
  static const Color lightText = Color(0xFF111827);
  static const Color lightTextMuted = Color(0xFF475569);
  static const Color lightOutline = Color(0xFF64748B);

  // ── Text (dark mode) ──────────────────────────────────────────────────────
  static const Color textPrimary = Color(0xFFFAF9FC);
  static const Color textSecondary = Color(0xFFB0B0B0);
  static const Color textMuted = Color(0xFF8F8F8F);

  // ── Category colors (unchanged — all screens use these) ──────────────────
  static const Color food = Color(0xFFFF8A7A);
  static const Color transport = Color(0xFF70A7FF);
  static const Color entertainment = Color(0xFFFFC56F);
  static const Color shopping = Color(0xFFA6A0FF);
  static const Color bills = Color(0xFFFFA36C);
  static const Color health = Color(0xFF66D2B0);
  static const Color education = Color(0xFFB18AFF);
  static const Color income = Color(0xFF35C58A);
  static const Color other = Color(0xFF8793A5);

  // ── Semantic ──────────────────────────────────────────────────────────────
  static const Color success = Color(0xFF35C58A);
  static const Color warning = Color(0xFFFFB86B);
  static const Color error = Color(0xFFFF6B78);

  // ── AI Chat background (darkest — from mockup #050510) ───────────────────
  static const Color chatBackground = Color(0xFF09070D);

  // ── Gradient presets ──────────────────────────────────────────────────────
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryStart, primaryMid],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient goldGradient = LinearGradient(
    colors: [Color(0xFFFFC77B), Color(0xFFFFB86B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [accent, Color(0xFFFF8791)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Hero card mesh gradient colors (used as radial overlay on hero card)
  static const Color meshViolet = Color(0xFF7430DC);
  static const Color meshCyan = Color(0xFF8B3DFF);

  // ── AMOLED theme ──────────────────────────────────────────────────────────
  static const Color amoledBg = Color(0xFF000000);
  static const Color amoledSurface = Color(0xFF0A0A0A);
  static const Color amoledCard = Color(0xFF111111);
  static const Color amoledBorder = Color(0xFF2A2A2A);

  // ── Purple theme ──────────────────────────────────────────────────────────
  static const Color purpleBg = background;
  static const Color purpleSurface = surface;
  static const Color purpleCard = surfaceCard;
  static const Color purpleBorder = surfaceBorder;

  // ── Ocean theme ───────────────────────────────────────────────────────────
  static const Color oceanBg = background;
  static const Color oceanSurface = surface;
  static const Color oceanCard = surfaceCard;
  static const Color oceanBorder = surfaceBorder;

  // ── Forest theme ──────────────────────────────────────────────────────────
  static const Color forestBg = background;
  static const Color forestSurface = surface;
  static const Color forestCard = surfaceCard;
  static const Color forestBorder = surfaceBorder;
}

// ─── Typography Scale (Inter — from DESIGN.md) ───────────────────────────────
class AppTextStyles {
  AppTextStyles._();

  // 48px ExtraBold -0.04em — financial amounts
  static const TextStyle displayNumber = TextStyle(
    fontFamily: 'Outfit',
    fontSize: 48,
    fontWeight: FontWeight.w800,
    height: 1.0,
    letterSpacing: -1.92, // -0.04em of 48px
  );

  // 24px Bold -0.02em — screen headlines
  static const TextStyle headlineMain = TextStyle(
    fontFamily: 'Outfit',
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.48,
  );

  // 16px Bold -0.02em — data points / stat values
  static const TextStyle dataPoint = TextStyle(
    fontFamily: 'Outfit',
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.0,
    letterSpacing: -0.32,
  );

  // 14px Regular — body copy
  static const TextStyle bodyStandard = TextStyle(
    fontFamily: 'Outfit',
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.6,
    letterSpacing: 0,
  );

  // 12px Medium ALL CAPS 1.5px tracking — section labels
  static const TextStyle labelCaps = TextStyle(
    fontFamily: 'Outfit',
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.5,
    letterSpacing: 1.5,
  );
}

// ─── Spacing ─────────────────────────────────────────────────────────────────
class AppSpacing {
  AppSpacing._();

  static const double xs = 8;
  static const double sm = 16;
  static const double md = 24;
  static const double lg = 40;
  static const double xl = 64;
  static const double gutter = 16;
  static const double margin = 24;
}

// ─── Strings ─────────────────────────────────────────────────────────────────
class AppStrings {
  AppStrings._();

  static const String appName = 'Kharchu';
  static const String appMarkAsset =
      'assets/icon/kharchu_mark.png';
  static const String tagline = 'Smart spending, smarter saving';
  static const String currency = '₹';
}
