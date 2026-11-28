import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'icons.dart';

/// Design tokens. Colors are getters so the whole UI can switch between the
/// light (default) and dark palettes; the app tree is rebuilt on change.
class AppColors {
  static bool dark = false;
  static Color _p(int light, int darkV) => Color(dark ? darkV : light);

  static Color get bg => _p(0xFFF6F6F3, 0xFF0F0F10);
  static Color get surface => _p(0xFFFFFFFF, 0xFF18181A);
  static Color get surface2 => _p(0xFFF0F0EC, 0xFF232326);
  static Color get border => _p(0xFFE7E7E2, 0xFF2B2B2F);
  static Color get ink => _p(0xFF141414, 0xFFF4F4F5);
  static Color get onInk => _p(0xFFFFFFFF, 0xFF141414);
  static Color get text => _p(0xFF1A1A1A, 0xFFEDEDEF);
  static Color get muted => _p(0xFF6B6B68, 0xFF9C9CA3);
  static Color get faint => _p(0xFFA6A6A1, 0xFF5E5E66);
  static Color get codeBg => const Color(0xFF16161A);

  static const accent = Color(0xFFFF5A1F);
  static Color get accentSoft => _p(0xFFFFEFE7, 0xFF3A2015);
  static const success = Color(0xFF16A35A);
  static const warning = Color(0xFFE0A019);
  static const danger = Color(0xFFE5484D);
  static const info = Color(0xFF2F7CF6);
  static const blue = Color(0xFF2F7CF6);
  static const green = Color(0xFF16A35A);
  static const purple = Color(0xFF8B5CF6);
  static const pink = Color(0xFFE5508C);
  static const teal = Color(0xFF0E9F9F);
  static const amber = Color(0xFFE0A019);

  static const projectPalette = [
    0xFF2F7CF6, 0xFFFF5A1F, 0xFF16A35A, 0xFF8B5CF6, 0xFFE5508C,
    0xFF0E9F9F, 0xFFE0A019, 0xFF6B6B68, 0xFF141414, 0xFFE5484D,
  ];

  static Color priority(int p) => switch (p) {
        1 => danger,
        2 => accent,
        3 => blue,
        _ => faint,
      };

  static String priorityLabel(int p) => const ['Urgent', 'High', 'Normal', 'Low'][(p - 1).clamp(0, 3)];
}

TextTheme _text(Brightness b) {
  final base = GoogleFonts.geistTextTheme(ThemeData(brightness: b).textTheme);
  final c = AppColors.text;
  return base.copyWith(
    displaySmall: base.displaySmall?.copyWith(fontSize: 34, fontWeight: FontWeight.w600, letterSpacing: -1.2, color: c),
    headlineMedium: base.headlineMedium?.copyWith(fontSize: 28, fontWeight: FontWeight.w600, letterSpacing: -0.9, color: c),
    headlineSmall: base.headlineSmall?.copyWith(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: c),
    titleLarge: base.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: c),
    titleMedium: base.titleMedium?.copyWith(fontSize: 15.5, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: c),
    titleSmall: base.titleSmall?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600, color: c),
    bodyLarge: base.bodyLarge?.copyWith(fontSize: 15.5, height: 1.45, color: c),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: 14.5, height: 1.45, color: c),
    bodySmall: base.bodySmall?.copyWith(fontSize: 12.5, color: AppColors.muted),
    labelLarge: base.labelLarge?.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600, letterSpacing: -0.1),
    labelMedium: base.labelMedium?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
  );
}

TextStyle mono({double size = 13, Color? color, double height = 1.45}) =>
    GoogleFonts.geistMono(fontSize: size, color: color ?? AppColors.text, height: height);

ThemeData buildTheme(bool dark) {
  AppColors.dark = dark;
  final b = dark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.accent, brightness: b).copyWith(
    primary: AppColors.ink,
    onPrimary: AppColors.onInk,
    secondary: AppColors.accent,
    surface: AppColors.surface,
    onSurface: AppColors.text,
    surfaceContainerHighest: AppColors.surface2,
    outline: AppColors.border,
    outlineVariant: AppColors.border,
    error: AppColors.danger,
  );
  final text = _text(b);
  final radius = BorderRadius.circular(14);
  OutlineInputBorder ob(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c, width: w));

  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    textTheme: text,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    iconTheme: IconThemeData(color: AppColors.text, size: 22),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(Ic.back, size: 22),
      closeButtonIconBuilder: (_) => const Icon(Ic.close, size: 22),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 4,
      foregroundColor: AppColors.text,
      iconTheme: IconThemeData(color: AppColors.text, size: 22),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: AppColors.surface,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: AppColors.border)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: ob(AppColors.border),
      enabledBorder: ob(AppColors.border),
      focusedBorder: ob(AppColors.ink, 1.3),
      errorBorder: ob(AppColors.danger),
      hintStyle: TextStyle(color: AppColors.faint, fontWeight: FontWeight.w400),
      labelStyle: TextStyle(color: AppColors.muted),
      floatingLabelStyle: TextStyle(color: AppColors.ink),
      prefixIconColor: AppColors.muted,
      suffixIconColor: AppColors.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.onInk,
        disabledBackgroundColor: AppColors.surface2,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: const StadiumBorder(),
        textStyle: text.labelLarge,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
        side: BorderSide(color: AppColors.border),
        backgroundColor: AppColors.surface,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.text, textStyle: text.labelLarge, shape: const StadiumBorder()),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: AppColors.text)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.ink,
      foregroundColor: AppColors.onInk,
      elevation: 0,
      highlightElevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      shape: const StadiumBorder(),
      extendedTextStyle: text.labelLarge,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.ink,
      disabledColor: AppColors.surface2,
      side: BorderSide(color: AppColors.border),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: AppColors.text),
      secondaryLabelStyle: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: AppColors.onInk),
      checkmarkColor: AppColors.onInk,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: AppColors.border)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ink : AppColors.surface),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.onInk : AppColors.text),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.onInk : AppColors.muted),
        textStyle: WidgetStatePropertyAll(text.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
        visualDensity: VisualDensity.compact,
      ),
      selectedIcon: const SizedBox.shrink(),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: AppColors.border,
      dragHandleSize: const Size(36, 4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.muted),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: AppColors.border)),
      textStyle: text.bodyMedium,
    ),
    dividerTheme: DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      iconColor: AppColors.muted,
      titleTextStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
      subtitleTextStyle: text.bodySmall,
      minLeadingWidth: 24,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.onInk : AppColors.faint),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ink : AppColors.surface2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ink : AppColors.border),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ink : Colors.transparent),
      checkColor: WidgetStatePropertyAll(AppColors.onInk),
      side: BorderSide(color: AppColors.faint, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: AppColors.ink,
      inactiveTrackColor: AppColors.surface2,
      thumbColor: AppColors.ink,
      overlayColor: AppColors.ink.withValues(alpha: 0.08),
      trackHeight: 3,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: AppColors.ink,
      linearTrackColor: AppColors.surface2,
      circularTrackColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFFEDEDEF) : const Color(0xFF1A1A1A),
      contentTextStyle: text.bodyMedium?.copyWith(color: dark ? const Color(0xFF141414) : Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.text,
      unselectedLabelColor: AppColors.muted,
      dividerColor: Colors.transparent,
      indicatorColor: AppColors.ink,
      labelStyle: text.labelLarge,
      unselectedLabelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(8)),
      textStyle: TextStyle(color: AppColors.onInk, fontSize: 12),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: AppColors.surface,
      headerForegroundColor: AppColors.text,
      todayBorder: BorderSide(color: AppColors.accent),
      todayForegroundColor: const WidgetStatePropertyAll(AppColors.accent),
      dayBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ink : null),
      dayForegroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.onInk : AppColors.text),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: AppColors.surface,
      dialBackgroundColor: AppColors.surface2,
      hourMinuteColor: AppColors.surface2,
      dayPeriodColor: AppColors.surface2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(AppColors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}
