import 'package:material_ui/material_ui.dart';

import '../data/dummy_data.dart';
import '../data/models.dart';

/// 앱 전체 상태. 패키지 없이 ChangeNotifier + InheritedNotifier로 나눠 줘요.
/// 저장소(로그인·DB)는 없고, 앱을 끄면 처음으로 돌아가요.
class SowhereState extends ChangeNotifier {
  String language = 'ko';
  bool notifyOn = true;
  bool locationOn = true;
  bool sosConsent = false;
  SosProfile profile = Dummy.profile;
  LocationBasis basis = LocationBasis.venue;

  /// 시연용: 산불 시나리오가 진행 중인지
  bool wildfireActive = false;
  SosReport? lastReport;

  void setLanguage(String code) => _set(() => language = code);
  void setNotify(bool v) => _set(() => notifyOn = v);
  void setLocation(bool v) => _set(() => locationOn = v);
  void setSosConsent(bool v) => _set(() => sosConsent = v);
  void setProfile(SosProfile p) => _set(() => profile = p);
  void setBasis(LocationBasis b) => _set(() => basis = b);
  void setWildfire(bool v) => _set(() => wildfireActive = v);
  void setReport(SosReport r) => _set(() => lastReport = r);

  BasisOption get basisOption => Dummy.basis(basis);
  HomeScenario? get scenario => wildfireActive ? Dummy.wildfire(basis) : null;

  void _set(VoidCallback f) {
    f();
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<SowhereState> {
  const AppScope({super.key, required SowhereState state, required super.child}) : super(notifier: state);

  static SowhereState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// 다시 그리지 않고 읽기만 할 때(버튼 콜백 등)
  static SowhereState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
