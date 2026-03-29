import 'package:flutter/material.dart';

class L10n {
  final Locale locale;
  L10n(this.locale);

  static L10n of(BuildContext context) => L10n(Localizations.localeOf(context));

  bool get isVi => locale.languageCode == 'vi';
  String get localeName => locale.languageCode;

  String get appTitle => 'Pickleball Pro';
  String get login => isVi ? 'Đăng nhập' : 'Login';
  String get signup => isVi ? 'Đăng ký' : 'Sign Up';
  String get email => isVi ? 'Email' : 'Email';
  String get password => isVi ? 'Mật khẩu' : 'Password';
  String get forgotPassword => isVi ? 'Quên mật khẩu?' : 'Forgot Password?';
  String get dontHaveAccount => isVi ? 'Chưa có tài khoản?' : "Don't have an account?";
  String get loginWith => isVi ? 'HOẶC ĐĂNG NHẬP VỚI' : 'OR LOGIN WITH';
  String get signInWithGoogle => isVi ? 'Đăng nhập với Google' : 'Sign in with Google';
  String get findCourtsPlayers => isVi ? 'Tìm sân, đối thủ và chơi!' : 'Find courts, players, and play!';
  String get loginFailed => isVi ? 'Đăng nhập thất bại' : 'Login failed';
  String get pleaseEnterEmail => isVi ? 'Vui lòng nhập email' : 'Please enter your email';
  String get pleaseEnterPassword => isVi ? 'Vui lòng nhập mật khẩu' : 'Please enter your password';
  String get map => isVi ? 'Bản đồ' : 'Map';
  String get profile => isVi ? 'Hồ sơ' : 'Profile';
  String get leaderboard => isVi ? 'Bảng xếp hạng' : 'Leaderboard';
  String get wins => isVi ? 'Thắng' : 'Wins';
  String get winRate => isVi ? 'Tỉ lệ thắng' : 'Win Rate';
  String get notifications => isVi ? 'Thông báo' : 'Notifications';
}
