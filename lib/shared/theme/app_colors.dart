import 'package:material_ui/material_ui.dart';

/// Cores do design system sem equivalente direto no [ColorScheme].
/// Uso: `Theme.of(context).extension<AppColors>()!` ou `context.appColors`.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.surfaceSunken,
    required this.scrim,
    required this.border,
    required this.borderStrong,
    required this.ink,
    required this.inkMuted,
    required this.brand,
    required this.brandSoft,
    required this.brandText,
    required this.primary,
    required this.primaryHover,
    required this.onPrimary,
    required this.focusRing,
    required this.accent,
    required this.accentSoft,
    required this.success,
    required this.successSoft,
    required this.successBorder,
    required this.warning,
    required this.warningSoft,
    required this.warningBorder,
    required this.caution,
    required this.cautionSoft,
    required this.cautionBorder,
    required this.danger,
    required this.dangerSoft,
    required this.dangerBorder,
    required this.info,
    required this.infoSoft,
    required this.infoBorder,
    required this.offInk,
    required this.offBg,
    required this.offBorder,
    required this.cardShadow,
  });

  /// Paleta clara do tokens.json.
  static const light = AppColors(
    bg: Color(0xFFF6F9FA),
    surface: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFEDF3F4),
    scrim: Color(0x8F0A161A),
    border: Color(0xFFD9E5E8),
    borderStrong: Color(0xFF6F8B92),
    ink: Color(0xFF17272C),
    inkMuted: Color(0xFF4A5F65),
    brand: Color(0xFF5B818A),
    brandSoft: Color(0xFFE1EDEF),
    brandText: Color(0xFF3C5C64),
    primary: Color(0xFF456770),
    primaryHover: Color(0xFF38565D),
    onPrimary: Color(0xFFFFFFFF),
    focusRing: Color(0xFF2A6D7C),
    accent: Color(0xFFA3502F),
    accentSoft: Color(0xFFF9E5DC),
    success: Color(0xFF1D6F47),
    successSoft: Color(0xFFDFF2E6),
    successBorder: Color(0xFF86C9A1),
    warning: Color(0xFF8A5200),
    warningSoft: Color(0xFFFCEFD0),
    warningBorder: Color(0xFFE3B04F),
    caution: Color(0xFFA3450C),
    cautionSoft: Color(0xFFFDE6D8),
    cautionBorder: Color(0xFFEA9A6D),
    danger: Color(0xFFA82A2A),
    dangerSoft: Color(0xFFFBE2E1),
    dangerBorder: Color(0xFFE58F8D),
    info: Color(0xFF1D5E99),
    infoSoft: Color(0xFFDFECF8),
    infoBorder: Color(0xFF86B5E0),
    offInk: Color(0xFF586A6F),
    offBg: Color(0xFFECEFF0),
    offBorder: Color(0xFFCFD7DA),
    // shadow-card: tinta ink suave; o Material desenha a sombra pela elevação.
    cardShadow: Color(0x0F17272C),
  );

  /// Paleta escura do tokens.json, com fundos petróleo mais claros que o
  /// original (bg, surface, surface-sunken, border, border-strong) para
  /// conforto; texto mantém ≥ 4,5:1 e contornos ≥ 3:1 (ver README).
  static const dark = AppColors(
    bg: Color(0xFF172B30),
    surface: Color(0xFF1F363C),
    surfaceSunken: Color(0xFF284349),
    scrim: Color(0xB3000000),
    border: Color(0xFF3B5A62),
    borderStrong: Color(0xFF7F9FA7),
    ink: Color(0xFFE8F1F3),
    inkMuted: Color(0xFFA2B7BD),
    brand: Color(0xFF5B818A),
    brandSoft: Color(0xFF1D3A40),
    brandText: Color(0xFF9CC3CC),
    primary: Color(0xFF8DB8C2),
    primaryHover: Color(0xFFA5CBD4),
    onPrimary: Color(0xFF0D1A1D),
    focusRing: Color(0xFFA9D6E0),
    accent: Color(0xFFE59A78),
    accentSoft: Color(0xFF3B2116),
    success: Color(0xFF74D39F),
    successSoft: Color(0xFF143423),
    successBorder: Color(0xFF2F7A52),
    warning: Color(0xFFF0BF5C),
    warningSoft: Color(0xFF3A2C0C),
    warningBorder: Color(0xFF8A6A1F),
    caution: Color(0xFFF4A77C),
    cautionSoft: Color(0xFF3D2213),
    cautionBorder: Color(0xFF9A5530),
    danger: Color(0xFFF59A97),
    dangerSoft: Color(0xFF3E1B1B),
    dangerBorder: Color(0xFFA04646),
    info: Color(0xFF8FC0F0),
    infoSoft: Color(0xFF16304A),
    infoBorder: Color(0xFF3F78B0),
    offInk: Color(0xFF9AA8AC),
    offBg: Color(0xFF1A2528),
    offBorder: Color(0xFF2D3A3E),
    // shadow-card escuro: rgba(0,0,0,0.12); o contorno separa o card do fundo.
    cardShadow: Color(0x1F000000),
  );

  final Color bg;
  final Color surface;
  final Color surfaceSunken;
  final Color scrim;
  final Color border;
  final Color borderStrong;
  final Color ink;
  final Color inkMuted;
  final Color brand;
  final Color brandSoft;
  final Color brandText;
  final Color primary;
  final Color primaryHover;
  final Color onPrimary;
  final Color focusRing;
  final Color accent;
  final Color accentSoft;
  final Color success;
  final Color successSoft;
  final Color successBorder;
  final Color warning;
  final Color warningSoft;
  final Color warningBorder;
  final Color caution;
  final Color cautionSoft;
  final Color cautionBorder;
  final Color danger;
  final Color dangerSoft;
  final Color dangerBorder;
  final Color info;
  final Color infoSoft;
  final Color infoBorder;
  final Color offInk;
  final Color offBg;
  final Color offBorder;
  final Color cardShadow;

  // Tokens são fixos por tema; copyWith só existe por exigência do ThemeExtension.
  @override
  AppColors copyWith() => this;

  /// Transição suave de cores ao trocar o tema.
  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surfaceSunken: l(surfaceSunken, other.surfaceSunken),
      scrim: l(scrim, other.scrim),
      border: l(border, other.border),
      borderStrong: l(borderStrong, other.borderStrong),
      ink: l(ink, other.ink),
      inkMuted: l(inkMuted, other.inkMuted),
      brand: l(brand, other.brand),
      brandSoft: l(brandSoft, other.brandSoft),
      brandText: l(brandText, other.brandText),
      primary: l(primary, other.primary),
      primaryHover: l(primaryHover, other.primaryHover),
      onPrimary: l(onPrimary, other.onPrimary),
      focusRing: l(focusRing, other.focusRing),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      successBorder: l(successBorder, other.successBorder),
      warning: l(warning, other.warning),
      warningSoft: l(warningSoft, other.warningSoft),
      warningBorder: l(warningBorder, other.warningBorder),
      caution: l(caution, other.caution),
      cautionSoft: l(cautionSoft, other.cautionSoft),
      cautionBorder: l(cautionBorder, other.cautionBorder),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      dangerBorder: l(dangerBorder, other.dangerBorder),
      info: l(info, other.info),
      infoSoft: l(infoSoft, other.infoSoft),
      infoBorder: l(infoBorder, other.infoBorder),
      offInk: l(offInk, other.offInk),
      offBg: l(offBg, other.offBg),
      offBorder: l(offBorder, other.offBorder),
      cardShadow: l(cardShadow, other.cardShadow),
    );
  }
}

/// Atalho `context.appColors` nas telas.
extension AppColorsContext on BuildContext {
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;
}
