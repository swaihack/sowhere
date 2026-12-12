import 'package:material_ui/material_ui.dart';

import 'app_type.dart';
import 'tokens.dart';

/// 라이트 모드 하나만 만들어요.
ThemeData buildTheme() {
  const c = AppColors.light;
  const base = ColorScheme.light();
  final scheme = base.copyWith(
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.inkBtn,
    onSecondary: c.onInkBtn,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.text2,
    outline: c.muteLine,
    outlineVariant: c.rule,
    error: c.primary,
    surfaceTint: Colors.transparent,
  );

  // 넓은 입력칸은 카드와 같은 14px. 채팅 입력칸만 알약형으로 따로 덮어써요.
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.card),
    borderSide: BorderSide(color: c.muteLine, width: 1),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.canvas,
    canvasColor: c.canvas,
    fontFamily: AppType.body,
    textTheme: TextTheme(
      bodyMedium: AppType.text.copyWith(color: c.text),
      bodyLarge: AppType.input.copyWith(color: c.text),
      bodySmall: AppType.sub.copyWith(color: c.text2),
      titleMedium: AppType.input.copyWith(color: c.text),
      labelLarge: AppType.button.copyWith(color: c.text),
    ),
    extensions: const [c],
    // 눌림은 물결 대신 살짝 작아지고 옅어지는 것으로 보여 줘요(Pressable).
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.primaryLine,
      selectionColor: c.primary.withValues(alpha: 0.3),
      selectionHandleColor: c.primaryLine,
    ),
    // 입력칸만 테두리. 포커스 때 2px 잉크색.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: c.text, width: 2)),
      hintStyle: AppType.input.copyWith(color: c.text2),
      suffixStyle: AppType.sub.copyWith(color: c.text2),
    ),
    // 시트는 뒤를 흐리게 덮지 않고 그림자로만 떼어 냄
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      modalBackgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: Colors.transparent,
      elevation: 16,
      modalElevation: 16,
      shadowColor: c.sheetShadow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.inkBtn,
      contentTextStyle: AppType.text.copyWith(color: c.onInkBtn),
      shape: const StadiumBorder(),
      elevation: 0,
    ),
    dividerColor: c.rule,
  );
}
