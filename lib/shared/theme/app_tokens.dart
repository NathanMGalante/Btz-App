abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;
}

abstract final class AppRadius {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 28;
  static const double pill = 999;
}

abstract final class AppSizes {
  static const double controlHeight = 48;
  static const double fieldHeight = 56;
  static const double iconButton = 48;
  static const double appBarHeight = 64;
  static const double navBarHeight = 80;
  static const double icon = 24;
  static const double iconSmall = 16;
  static const double focusRingWidth = 2;
  static const double borderWidth = 1;
  static const double progressStroke = 4;
  static const double progressStrokeSmall = 2;
  static const double logoHeight = 110;
  static const double logoHeightCompact = 64;
  static const double stateIcon = 48;
  static const double quantityFieldWidth = 48;
  static const double cardElevation = 2;
  static const double cardShadowBlur = 2;
  static const double cardShadowOffsetY = 1;
  static const double cardIconBox = 40;
  static const double dropdownMenuMaxHeight = controlHeight * 5.5;
}

abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration snackBar = Duration(seconds: 4);

  static const Duration searchDebounce = Duration(milliseconds: 400);
  static const Duration filterDebounce = Duration(milliseconds: 300);
}
