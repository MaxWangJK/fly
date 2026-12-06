import 'package:flutter/material.dart';

abstract final class FlyColors {
  static const canvasLight = Color(0xFFF4F6F8);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const primaryRailLight = Color(0xFF203631);
  static const sidebarLight = Color(0xFFF0F4F5);
  static const hoverLight = Color(0xFFF0F4F5);
  static const selectedLight = Color(0xFFDFEEE9);
  static const completedLight = Color(0xFFF0F4F5);
  static const inkLight = Color(0xFF202C36);
  static const inkMutedLight = Color(0xFF5F6F78);
  static const borderLight = Color(0xFFE1E7EB);

  static const canvasDark = Color(0xFF151E22);
  static const surfaceDark = Color(0xFF202C33);
  static const primaryRailDark = Color(0xFF101C20);
  static const sidebarDark = Color(0xFF202C33);
  static const hoverDark = Color(0xFF29373D);
  static const selectedDark = Color(0xFF2E4846);
  static const completedDark = Color(0xFF29373D);
  static const inkDark = Color(0xFFEFF4F5);
  static const inkMutedDark = Color(0xFFAFBEC5);
  static const borderDark = Color(0xFF3A4B52);

  static const accent = Color(0xFF23685D);
  static const accentSoft = Color(0xFFDFEEE9);
  static const success = Color(0xFF23685D);
  static const warning = Color(0xFF9C651F);
  static const danger = Color(0xFFB15348);

  static const importantUrgent = Color(0xFFB15348);
  static const importantCalm = Color(0xFFA77B36);
  static const urgentLight = Color(0xFF617E8B);
  static const someday = Color(0xFF66816B);

  static const calendarBlue = Color(0xFFE8EFF2);
  static const calendarGreen = Color(0xFFE5F0DF);
  static const calendarPink = Color(0xFFF6E3E1);
  static const calendarYellow = Color(0xFFF7E5CD);
  static const calendarPurple = Color(0xFFECE7F5);
}

abstract final class FlySpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double section = 20;
}

abstract final class FlyRadius {
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double dashboard = 20;
  static const double hero = 24;
  static const double capsule = 32;
}

abstract final class FlyElevation {
  static const double popup = 8;
  static const double dialog = 12;
}

abstract final class FlyType {
  static const double pageTitle = 26;
  static const double section = 18;
  static const double task = 14;
  static const double body = 14;
  static const double meta = 12;
}

abstract final class FlyMetrics {
  static const double primaryRailWidth = 64;
  static const double taskSidebarWidth = 208;
  static const double taskListWidth = 380;
  static const double detailMinWidth = 420;
  static const double detailSideWidth = 420;
  static const double taskRowHeight = 44;
  static const double compactTaskRowHeight = 38;
  static const double iconSm = 16;
  static const double iconMd = 19;
  static const double iconLg = 22;
}

abstract final class FlyBreakpoints {
  static const double medium = 600;
  static const double expanded = 1024;
  static const double splitPane = 1024;
}

abstract final class FlyMotion {
  static const Duration fast = Duration(milliseconds: 100);
  static const Duration press = Duration(milliseconds: 100);
  static const Duration selection = Duration(milliseconds: 200);
  static const Duration detail = Duration(milliseconds: 170);
  static const Duration expand = Duration(milliseconds: 240);
  static const Duration drawer = Duration(milliseconds: 290);
  static const Curve curve = Curves.easeOutCubic;
  static const Duration standard = Duration(milliseconds: 180);
  static const Duration deliberate = Duration(milliseconds: 300);
  static Duration duration(BuildContext context, [Duration value = standard]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;
  static const Duration autoSave = Duration(milliseconds: 450);
}
