import '../../core/theme/flow_ui.dart';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/profile_provider.dart';
import '../../models/app_user.dart';
import '../onboarding/role_selection_screen.dart';
import 'owner_dashboard.dart';
import 'worker_dashboard.dart';
import '../settings/settings_screen.dart';
import '../workers/worker_list_screen.dart';
import 'advance_requests_screen.dart';
import 'project_list_screen.dart';
import '../../core/providers/firebase_provider.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(userProfileProvider);

    return profileAsync.when(
      data: (profile) {
        if (profile == null) return const RoleSelectionScreen();

        final bool isOwner = profile.role == UserRole.owner;

        final count =
            isOwner ? ref.watch(pendingAdvanceRequestsCountProvider) : 0;
        final tabs = isOwner
            ? [
                ('Home', Icons.home_outlined, Icons.home_rounded),
                ('Sites', Icons.apartment_outlined, Icons.apartment_rounded),
                ('Workers', Icons.people_outline, Icons.people),
                ('Requests', Icons.inbox_outlined, Icons.inbox),
                ('Settings', Icons.settings_outlined, Icons.settings)
              ]
            : [
                (
                  'My wages',
                  Icons.account_balance_wallet_outlined,
                  Icons.account_balance_wallet
                ),
                ('Settings', Icons.settings_outlined, Icons.settings)
              ];
        final name = profile.name.trim().split(RegExp(r'\s+')).first;
        return Scaffold(
            body: SafeArea(
                bottom: false,
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 700),
                        child: Column(children: [
                          if (_selectedIndex == 0)
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 16, 20, 8),
                                child: Row(children: [
                                  InkWell(
                                      onTap: () => go(tabs.length - 1),
                                      customBorder: const CircleBorder(),
                                      child: FaceTile(profile.name,
                                          owner: true, size: 46)),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(
                                            DateFormat('EEEE, d MMMM')
                                                .format(DateTime.now()),
                                            style: note()),
                                        const SizedBox(height: 2),
                                        Text(
                                            name.isEmpty
                                                ? 'Welcome back'
                                                : 'Hello, $name',
                                            style: face(23,
                                                weight: FontWeight.w700),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis)
                                      ])),
                                  IconButton.filledTonal(
                                      onPressed: () => go(isOwner ? 3 : 1),
                                      tooltip: isOwner
                                          ? 'Advance requests'
                                          : 'Settings',
                                      style: IconButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: ink,
                                          side: const BorderSide(color: line),
                                          fixedSize: const Size.square(44)),
                                      icon: Badge(
                                          isLabelVisible: count > 0,
                                          child: Icon(isOwner
                                              ? Icons.notifications_none_rounded
                                              : Icons.settings_outlined)))
                                ])),
                          Expanded(child: _getBody(isOwner))
                        ])))),
            bottomNavigationBar: DecoratedBox(
                decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: line))),
                child: SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 8),
                        child: Row(children: [
                          for (final (i, t) in tabs.indexed)
                            Expanded(
                                child: Semantics(
                                    selected: _selectedIndex == i,
                                    button: true,
                                    child: InkWell(
                                        borderRadius: BorderRadius.circular(18),
                                        onTap: () => go(i),
                                        child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              AnimatedContainer(
                                                  duration: const Duration(
                                                      milliseconds: 180),
                                                  width: 52,
                                                  height: 32,
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                      color: i == _selectedIndex
                                                          ? soft
                                                          : Colors.transparent,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              17)),
                                                  child: Badge(
                                                      isLabelVisible:
                                                          i == 3 && count > 0,
                                                      label: Text('$count'),
                                                      backgroundColor: teal,
                                                      child: Icon(
                                                          i == _selectedIndex
                                                              ? t.$3
                                                              : t.$2,
                                                          color: i ==
                                                                  _selectedIndex
                                                              ? teal
                                                              : muted,
                                                          size: 23))),
                                              const SizedBox(height: 3),
                                              FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(t.$1,
                                                      style: face(12,
                                                          color: i ==
                                                                  _selectedIndex
                                                              ? teal
                                                              : muted)))
                                            ]))))
                        ])))));
      },
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, s) => Scaffold(body: Center(child: Text('Error: $e'))),
    );
  }

  void go(int page) {
    HapticFeedback.selectionClick();
    setState(() => _selectedIndex = page);
  }

  Widget _getBody(bool isOwner) {
    if (isOwner) {
      switch (_selectedIndex) {
        case 0:
          return OwnerDashboard(onWorkers: () => go(2));
        case 1:
          return const ProjectListScreen();
        case 2:
          return const WorkerListScreen(embedded: true);
        case 3:
          return const AdvanceRequestsScreen();
        case 4:
          return const SettingsScreen();
        default:
          return const OwnerDashboard();
      }
    } else {
      switch (_selectedIndex) {
        case 0:
          return const WorkerDashboard();
        case 1:
          return const SettingsScreen();
        default:
          return const WorkerDashboard();
      }
    }
  }
}
