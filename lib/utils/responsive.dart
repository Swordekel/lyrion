import 'package:flutter/material.dart';

class Responsive {
  // Tablet jika shortestSide >= 600dp (umum untuk semua tablet)
  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.shortestSide >= 600;

  // Sidebar full (220px + label) jika lebar layar memungkinkan
  // (≥800dp width) — biasanya tablet landscape atau tablet besar
  static bool isLargeTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= 800;

  // Lebar sidebar: kecil = 72px (icon only), besar = 220px (full)
  static double sidebarWidth(BuildContext context) =>
      isLargeTablet(context) ? 220 : 72;

  static bool showSidebarLabels(BuildContext context) =>
      isLargeTablet(context);

  static double contentMaxWidth(BuildContext context) =>
      isTablet(context) ? double.infinity : double.infinity;

  static int albumCrossAxisCount(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    if (w >= 1200) return 5;
    if (w >= 900)  return 4;
    if (w >= 600)  return 3;
    return 2;
  }

  static int playlistCrossAxisCount(BuildContext context) {
    final w = MediaQuery.of(context).size.width;
    if (w >= 900) return 3;
    if (w >= 600) return 2;
    return 1;
  }

  static double recentCardSize(BuildContext context) =>
      isTablet(context) ? 160 : 120;

  static double horizontalPadding(BuildContext context) =>
      isTablet(context) ? 24 : 16;
}
