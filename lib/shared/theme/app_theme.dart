import 'package:field_orders/shared/theme/app_colors.dart';
import 'package:field_orders/shared/theme/app_tokens.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// ThemeData M3 do app. Layout de campos, botões e fontes fica aqui, não nas telas.
abstract final class AppTheme {
  // Mesma montagem para os dois temas; muda só a paleta.
  static ThemeData get light => _build(Brightness.light, AppColors.light);

  static ThemeData get dark => _build(Brightness.dark, AppColors.dark);

  /// Estilo de código curto/ID (token `code`, Roboto Mono).
  static TextStyle code(Color color) => GoogleFonts.robotoMono(
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: color,
  );

  /// Fonte de código sobre outro estilo (mantém tamanho e cor de [base]).
  /// Peso w500: só o RobotoMono-Medium vem nos assets.
  static TextStyle codeOf(TextStyle? base) =>
      GoogleFonts.robotoMono(textStyle: base, fontWeight: FontWeight.w500);

  /// Mapeia os tokens para os papéis de cor do Material 3.
  static ColorScheme _colorScheme(Brightness brightness, AppColors c) =>
      ColorScheme(
        brightness: brightness,
        primary: c.primary,
        onPrimary: c.onPrimary,
        primaryContainer: c.brandSoft,
        onPrimaryContainer: c.brandText,
        secondary: c.brandText,
        onSecondary: c.surface,
        secondaryContainer: c.brandSoft,
        onSecondaryContainer: c.brandText,
        tertiary: c.accent,
        onTertiary: c.surface,
        tertiaryContainer: c.accentSoft,
        onTertiaryContainer: c.ink,
        error: c.danger,
        onError: c.surface,
        errorContainer: c.dangerSoft,
        onErrorContainer: c.danger,
        surface: c.surface,
        onSurface: c.ink,
        onSurfaceVariant: c.inkMuted,
        surfaceContainerLowest: c.surface,
        surfaceContainerLow: c.surface,
        surfaceContainer: c.surface,
        surfaceContainerHigh: c.surfaceSunken,
        surfaceContainerHighest: c.surfaceSunken,
        outline: c.borderStrong,
        outlineVariant: c.border,
        scrim: c.scrim,
        shadow: c.scrim,
      );

  // Escala tipográfica do tokens.json: altura = lineHeight / fontSize.
  static TextTheme _textTheme(Color ink) => GoogleFonts.robotoTextTheme(
    TextTheme(
      headlineMedium: TextStyle(
        fontSize: 32,
        height: 40 / 32,
        fontWeight: FontWeight.w400,
        color: ink,
      ),
      titleLarge: TextStyle(
        fontSize: 22,
        height: 28 / 22,
        fontWeight: FontWeight.w400,
        color: ink,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w400,
        color: ink,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w400,
        color: ink,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w400,
        color: ink,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      // value-lg / value-md (totais): usar com FontFeature.tabularFigures().
      displaySmall: TextStyle(
        fontSize: 22,
        height: 28 / 22,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
      headlineSmall: TextStyle(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w500,
        color: ink,
      ),
    ),
  );

  /// Monta o ThemeData com os estilos padrão de cada componente.
  static ThemeData _build(Brightness brightness, AppColors c) {
    final scheme = _colorScheme(brightness, c);
    final isDark = brightness == Brightness.dark;
    final text = _textTheme(c.ink);
    const pill = StadiumBorder();
    const buttonSize = Size.fromHeight(AppSizes.controlHeight);
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpacing.xxl);
    OutlineInputBorder fieldBorder(
      Color color, [
      double width = AppSizes.borderWidth,
    ]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      borderSide: BorderSide(color: color, width: width),
    );

    // Botões em pílula, campos com borda e cores dos tokens em tudo.
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      textTheme: text,
      dividerColor: c.border,
      extensions: [c],
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        foregroundColor: c.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: AppSizes.appBarHeight,
        titleTextStyle: text.titleLarge,
      ),
      // Campo preenchido em surface: destaca do fundo sem pesar no escuro.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        hoverColor: c.surfaceSunken,
        constraints: const BoxConstraints(minHeight: AppSizes.fieldHeight),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
        labelStyle: text.bodyLarge?.copyWith(color: c.inkMuted),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => text.bodySmall!.copyWith(
            color: states.contains(WidgetState.error)
                ? c.danger
                : states.contains(WidgetState.focused)
                ? c.focusRing
                : c.inkMuted,
          ),
        ),
        hintStyle: text.bodyLarge?.copyWith(color: c.inkMuted),
        helperStyle: text.bodySmall?.copyWith(color: c.inkMuted),
        errorStyle: text.bodySmall?.copyWith(color: c.danger),
        prefixIconColor: c.inkMuted,
        suffixIconColor: c.inkMuted,
        border: fieldBorder(c.borderStrong),
        enabledBorder: fieldBorder(c.borderStrong),
        focusedBorder: fieldBorder(c.focusRing, AppSizes.focusRingWidth),
        errorBorder: fieldBorder(c.danger),
        focusedErrorBorder: fieldBorder(c.danger, AppSizes.focusRingWidth),
        disabledBorder: fieldBorder(c.offBorder),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          disabledBackgroundColor: c.offBg,
          disabledForegroundColor: c.offInk,
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: pill,
          textStyle: text.labelLarge,
        ).copyWith(overlayColor: WidgetStatePropertyAll(c.primaryHover)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.brandText,
          disabledForegroundColor: c.offInk,
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: pill,
          side: BorderSide(color: c.borderStrong),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.brandText,
          disabledForegroundColor: c.offInk,
          minimumSize: const Size.square(AppSizes.controlHeight),
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: c.ink,
          minimumSize: const Size.square(AppSizes.iconButton),
        ),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: c.cardShadow,
        elevation: AppSizes.cardElevation,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: c.border),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.brandSoft,
        disabledColor: c.offBg,
        labelStyle: text.labelMedium,
        side: BorderSide(color: c.border),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        labelPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        iconTheme: IconThemeData(color: c.brandText, size: AppSizes.iconSmall),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: AppSizes.navBarHeight,
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        // Escuro: brandSoft some na surface (~1,1:1); primary dá ~5,9:1
        // contra surface e onPrimary no ícone ~8,2:1.
        indicatorColor: isDark ? c.primary : c.brandSoft,
        indicatorShape: pill,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelMedium!.copyWith(
            color: states.contains(WidgetState.selected)
                ? c.brandText
                : c.inkMuted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: AppSizes.icon,
            color: states.contains(WidgetState.selected)
                ? (isDark ? c.onPrimary : c.brandText)
                : c.inkMuted,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: c.scrim,
        showDragHandle: true,
        dragHandleColor: c.borderStrong,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        barrierColor: c.scrim,
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
        insetPadding: const EdgeInsets.all(AppSpacing.xxl),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.bg),
        actionTextColor: c.brandSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
      // Componente SearchBar do DS: 56 px, pílula, fundo surface-sunken.
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(c.surfaceSunken),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: const WidgetStatePropertyAll(pill),
        // Contorno só no foco, como os campos.
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: c.focusRing, width: AppSizes.focusRingWidth)
              : BorderSide.none,
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        ),
        textStyle: WidgetStatePropertyAll(text.bodyLarge),
        hintStyle: WidgetStatePropertyAll(
          text.bodyLarge?.copyWith(color: c.inkMuted),
        ),
        constraints: const BoxConstraints(
          minHeight: AppSizes.fieldHeight,
          maxHeight: AppSizes.fieldHeight,
        ),
      ),
      // Listas longas (UF) rolam em vez de ocupar a tela inteira.
      dropdownMenuTheme: const DropdownMenuThemeData(
        menuStyle: MenuStyle(
          maximumSize: WidgetStatePropertyAll(
            Size(double.infinity, AppSizes.dropdownMenuMaxHeight),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.brand : c.surface,
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.surface
              : c.borderStrong,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.brand : c.borderStrong,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.brand,
        linearTrackColor: c.brandSoft,
        circularTrackColor: Colors.transparent,
      ),
      focusColor: c.focusRing.withValues(alpha: _focusOverlayOpacity),
    );
  }

  static const double _focusOverlayOpacity = 0.12;
}
