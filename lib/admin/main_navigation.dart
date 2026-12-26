import 'admin_rider_management_screen.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../login_screen.dart';
import '../logistics/logistics_operations_screens.dart';

import 'admin_amana_screen.dart';
import 'admin_dashboard_screen.dart';
import 'admin_delivery_management_screen.dart';
import 'admin_delivery_manager_dashboard_screen.dart';
import 'admin_keke_fare_screen.dart';
import 'admin_manual_funding_screen.dart';
import 'admin_notifications_screen.dart';
import 'admin_announcements_screen.dart';
import 'admin_promo_leaderboard_screen.dart';
import 'admin_customer_leaderboard_screen.dart';
import 'admin_bulk_email_screen.dart';
import 'admin_rider_withdrawals_screen.dart';
import 'admin_customer_withdrawals_screen.dart';
import 'admin_riders_screen.dart';
import 'staff_management_screen.dart';
import 'admin_control_center_screen.dart';
import 'admin_feature_controls_screen.dart';
import 'admin_management_performance_screen.dart';
import 'admin_aggregator_onboarding_screen.dart';
import 'admin_management_access.dart';

import 'admin_airtime_to_cash_screen.dart';

import 'admin_business_withdrawals_screen.dart';
import 'admin_kyc_screen.dart';
import 'admin_empowerment_screen.dart';
import 'admin_partner_screen.dart';
import 'admin_partner_applications_screen.dart';
import 'admin_business_partners_screen.dart';
import 'admin_referrals_screen.dart';
import 'admin_branch_management_screen.dart';

import 'admin_cards_screen.dart';

import 'admin_marketplace_management_screen.dart';
import 'admin_data_pricing_screen.dart';
import 'admin_phone_financing_screen.dart';
import 'admin_solar_screen.dart';
import 'admin_customer_support_screen.dart';
import 'admin_ai_support_center_screen.dart';
import 'admin_staff_workspace_screens.dart';
import 'admin_customer_360_screen.dart';
import 'admin_virtual_account_management_screen.dart';
import 'admin_transactions_screen.dart';
import 'admin_transaction_intelligence_screen.dart';
import 'customer_intelligence_screen.dart';
import 'pending_resolution_screen.dart';
import 'admin_organizations_screen.dart';
import 'admin_permissions.dart';
import 'marketing_department_screen.dart';
import 'marketing_management_screen.dart';
import 'marketing_hub_screen.dart';
import 'admin_roles_permissions_screen.dart';
import 'admin_privacy_requests_screen.dart';
import 'svp_management_screen.dart';
import 'edupay_control_center_screen.dart';
import 'phase1_operations_screen.dart';
import 'hierarchy_management_screen.dart';
import 'provider_management_screen.dart';
import 'admin_data_providers_screen.dart';
import 'admin_sdde_screen.dart';
import 'admin_logistics_partners_api.dart';
import 'admin_logistics_partners_screen.dart';
import 'revenue_account_screen.dart';
import 'profit_analytics_screen.dart';
import 'properties_management_screen.dart';
import 'cash_gift_management_screen.dart';
import 'transaction_performance_screen.dart';
import 'workforce_management_screen.dart';
import 'financial_control_screen.dart';
import 'expense_management/expense_api.dart';
import 'expense_management/expense_management_screen.dart';
import 'executive_control_screen.dart';
import 'admin_executive_dashboard_screen.dart';
import 'staff_control_centre_scoped.dart';
import 'business_network/business_network_screen.dart';
import 'enterprise_devices/enterprise_devices_screen.dart';
import 'office_live/office_live_screen.dart';

const Set<String> fullAccessAdminRoles = <String>{
  'HEAD_OFFICE',
  'ADMIN',
  'SUPER_ADMIN',
  'HEAD_OFFICE_ADMIN',
  'SERVICEPAY_SUPER_ADMIN',
};

@visibleForTesting
bool canAccessAdminNavigationModule({
  required String role,
  required Set<String> permissions,
  required String permission,
}) {
  final String normalizedRole = role.trim().toUpperCase().replaceAll(
        RegExp(r'[\s-]+'),
        '_',
      );
  return fullAccessAdminRoles.contains(normalizedRole) ||
      permissions.contains(permission.toLowerCase());
}

@visibleForTesting
bool canAccessFeatureControlsNavigation({
  required String role,
  required Set<String> permissions,
}) {
  return AdminAccess(
    role: role,
    permissions: permissions,
  ).canViewFeatureControls;
}

@visibleForTesting
bool canAccessEduPayNavigation({
  required String role,
  required Set<String> permissions,
}) {
  // Legacy Head Office accounts are already full-access at the backend
  // boundary, but may not have the newer projected staff permission.
  // Keep ordinary STAFF permission-gated and hidden.
  return AdminAccess(role: role, permissions: permissions).isHeadOffice;
}

@visibleForTesting
bool canAccessPromoLeaderboardNavigation({
  required String role,
  required Set<String> permissions,
}) {
  return AdminAccess(role: role, permissions: permissions).isHeadOffice;
}

@visibleForTesting
bool canAccessProviderManagementNavigation({required String role}) {
  return AdminAccess.normalizeRole(role) == 'HEAD_OFFICE';
}

@visibleForTesting
bool canAccessRevenueAccountNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final AdminAccess access = AdminAccess(role: role, permissions: permissions);
  if (!access.isHeadOffice) return false;
  // Head Office has established broad module access. Scoped STAFF/BRANCH
  // accounts never inherit access here, including via a wildcard.
  return access.has(AdminPermissions.transactionsView) || access.isHeadOffice;
}

@visibleForTesting
bool canAccessFinancialControlNavigation({required String role}) {
  return AdminAccess.normalizeRole(role) == 'HEAD_OFFICE';
}

@visibleForTesting
bool canAccessExpenseManagementNavigation({required Set<String> permissions}) {
  return expenseNavigationPermissions.any(permissions.contains);
}

/// Explicit permissions admitting Financial Management. Wildcards never count.
const Set<String> expenseNavigationPermissions = <String>{
  'expenses.view',
  'expenses.requests.create',
  'expenses.requests.department',
  'expenses.approve',
  'expenses.pay',
};

/// Request-only staff open My Expense Requests rather than the finance
/// dashboard; finance totals stay behind expenses.view.
@visibleForTesting
String initialExpenseSection({required Set<String> permissions}) =>
    permissions.contains('expenses.view') ? 'dashboard' : 'my';

/// Keys a per-person expense grant may add, read only from the module's own
/// GET /readiness. Nothing else from that response affects navigation.
const Set<String> expenseGrantPermissionKeys = <String>{
  'expenses.requests.create',
  'expenses.requests.department',
  'expenses.approve',
  'expenses.view',
  'expenses.pay',
  'expenses.documents',
};

/// Merges only the six allowed expense keys from readiness data.permissions.
@visibleForTesting
Set<String> mergeExpenseGrantPermissions(Set<String> base, Object? readiness) {
  final Set<String> merged = <String>{...base};
  if (readiness is Map && readiness['permissions'] is List) {
    for (final Object? p in readiness['permissions'] as List) {
      final String key = '${p ?? ''}'.trim().toLowerCase();
      if (expenseGrantPermissionKeys.contains(key)) merged.add(key);
    }
  }
  return merged;
}

/// Probes expense readiness for HEAD_OFFICE/STAFF. Any failure (403 = no
/// assigned expense access, network, parse) leaves permissions unchanged.
@visibleForTesting
Future<Set<String>> probeExpenseGrantPermissions(
    {required String role,
    required Set<String> base,
    ExpenseManagementApi? api}) async {
  if (role != 'HEAD_OFFICE' && role != 'STAFF') return base;
  try {
    final Map<String, dynamic> data =
        await (api ?? ExpenseManagementApi()).readiness();
    return mergeExpenseGrantPermissions(base, data);
  } catch (_) {
    return base;
  }
}

Widget expenseManagementPage(Set<String> permissions) => ExpenseManagementScreen(
      key: const ValueKey<String>('financial-management'),
      initialSection: initialExpenseSection(permissions: permissions),
    );

@visibleForTesting
bool canAccessExecutiveControlNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final access = AdminAccess(role: role, permissions: permissions);
  return access.isHeadOffice ||
      (permissions.contains('executive.control_center.view') &&
          access.has(AdminPermissions.usersView) &&
          access.has(AdminPermissions.transactionsView));
}

@visibleForTesting
int preferredMarketingWorkspaceIndex({
  required List<String> labels,
  required String role,
  required Set<String> permissions,
  String staffRoleName = '',
  String staffDepartment = '',
}) {
  final AdminAccess access = AdminAccess(role: role, permissions: permissions);
  if (access.isHeadOffice) return 0;
  if (const <String>{'HEAD_OF_MARKETING', 'MARKETING_OFFICER'}
          .contains(AdminAccess.normalizeRole(staffRoleName)) ||
      AdminAccess.normalizeRole(staffDepartment) == 'MARKETING' ||
      permissions.contains('marketing.view')) {
    final int marketingIndex = labels.indexOf('Marketing');
    if (marketingIndex >= 0) return marketingIndex;
  }
  final String? preferred =
      access.permissions.contains(AdminPermissions.operationsWorkspaceView)
          ? 'Operations overview'
          : access.permissions.contains(AdminPermissions.supportWorkspaceView)
              ? 'Customer support desk'
              : null;
  if (preferred == null) return 0;
  final int index = labels.indexOf(preferred);
  return index < 0 ? 0 : index;
}

/// Scoped Operations staff administration for non-Head-Office managers with
/// the explicit capability. Head Office keeps its existing Staff Management.
/// Read-only Head Office dashboard for non-HO staff holding the explicit
/// operations.executive.view capability (no wildcard, never client-granted).
@visibleForTesting
bool canAccessScopedHeadOfficeDashboardNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final AdminAccess access = AdminAccess(role: role, permissions: permissions);
  return !access.isHeadOffice &&
      permissions
          .map((String permission) => permission.trim().toLowerCase())
          .contains(AdminPermissions.operationsExecutiveView);
}

@visibleForTesting
bool canAccessScopedOperationsStaffNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final AdminAccess access = AdminAccess(role: role, permissions: permissions);
  return !access.isHeadOffice &&
      permissions
          .map((String permission) => permission.trim().toLowerCase())
          .contains(AdminPermissions.operationsStaffManage);
}

@visibleForTesting
bool canAccessVirtualAccountManagementNavigation({
  required String role,
  required Set<String> permissions,
}) {
  return AdminAccess.normalizeRole(role) == 'HEAD_OFFICE' ||
      permissions
          .map((String permission) => permission.trim().toLowerCase())
          .contains(AdminPermissions.operationsVirtualAccountsView);
}

@visibleForTesting
bool canAccessPendingResolutionNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final AdminAccess access = AdminAccess(role: role, permissions: permissions);
  return access.isHeadOffice ||
      permissions
          .map((String permission) => permission.trim().toLowerCase())
          .contains(AdminPermissions.operationsWorkspaceView);
}

@visibleForTesting
bool canAccessCustomerWithdrawalsNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final AdminAccess access = AdminAccess(role: role, permissions: permissions);
  return AdminAccess.normalizeRole(role) == 'HEAD_OFFICE' &&
      access.has(AdminPermissions.withdrawalsView);
}

@visibleForTesting
bool canAccessCustomerLeaderboardNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final access = AdminAccess(role: role, permissions: permissions);
  return access.isHeadOffice && access.has(AdminPermissions.settingsView);
}

@visibleForTesting
bool canAccessOfficeLiveNavigation({
  required String role,
  required Set<String> permissions,
}) {
  final AdminAccess access = AdminAccess(role: role, permissions: permissions);
  return AdminAccess.normalizeRole(role) == 'HEAD_OFFICE' &&
      access.has('dashboard.view') &&
      access.has(AdminPermissions.transactionsView);
}

class AdminMainNavigation extends StatefulWidget {
  const AdminMainNavigation({
    super.key,
    @visibleForTesting this.pageOverrides = const <String, Widget>{},
  });

  @visibleForTesting
  final Map<String, Widget> pageOverrides;

  /// Testable visibility projection for role-management and deep-link callers.
  /// The live destination keeps its established ServicePay label, while the
  /// canonical module name is returned here for permission checks.
  static List<String> visibleDestinationLabels(AdminAccess access) {
    final List<String> labels = <String>[];
    final String staffRole = AdminAccess.normalizeRole(access.role);
    if (staffRole == 'CUSTOMER_SUPPORT' || staffRole == 'SUPPORT_MANAGER') {
      return <String>['Customer support desk', 'Support / Tickets'];
    }
    if (canAccessOfficeLiveNavigation(role: access.role, permissions: access.permissions)) {
      labels.add('Office Live Display');
    }
    if (access.isHeadOffice ||
        access.permissions.contains(AdminPermissions.operationsWorkspaceView)) {
      labels.add('Operations overview');
    }
    if (access.isHeadOffice ||
        access.permissions.contains(AdminPermissions.supportWorkspaceView)) {
      labels.add('Customer support desk');
    }
    if (access.isHeadOffice) {
      labels.add('Staff Management');
    }
    if (canAccessScopedOperationsStaffNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('Staff Management');
    }
    if (canAccessScopedHeadOfficeDashboardNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('Head Office Dashboard');
    }
    if (canAccessEnterpriseDevicesNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('SERVICEPAY ENTERPRISE DEVICES');
    }
    if (canViewHeadOfficePerformance(access)) {
      labels.add('Management Performance');
      labels.add('Aggregator Onboarding');
    }
    if (canAccessExecutiveControlNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('Executive Control Center');
    }
    if (access.isHeadOffice ||
        access.permissions.contains('marketing.view') ||
        const <String>{'HEAD_OF_MARKETING', 'MARKETING_OFFICER'}
            .contains(staffRole)) {
      labels.add('Marketing');
    }
    if (access.isHeadOffice) {
      labels.add('Marketing Management');
      labels.add('Marketing & AI Manager');
    }
    if (access.has(AdminPermissions.logisticsView)) {
      labels.add('Interstate Logistics');
    }
    if (canAccessPendingResolutionNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('Pending Resolution');
    }
    if (canAccessVirtualAccountManagementNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('Virtual Account Management');
    }
    if (access.hasBusinessPartnerAdmin(AdminPermissions.businessPartnersView)) {
      labels.add('Business Partners');
    }
    if (access.isHeadOffice) {
      labels.add('Promo Leaderboard');
    }
    if (canAccessCustomerLeaderboardNavigation(
        role: access.role, permissions: access.permissions)) {
      labels.add('Customer Leaderboard');
    }
    if (canAccessRevenueAccountNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('Revenue Account');
    }
    if (canAccessFinancialControlNavigation(role: access.role)) {
      labels.add('FINANCIAL CONTROL CENTER');
    }
    if (access.has(AdminPermissions.referralsView)) {
      labels.add('Referral Monitoring');
    }
    if (canManageHeadOfficeHierarchy(access)) {
      labels.add('Hierarchy Management');
      labels.add('Customer Assignments');
    }
    if (canAccessCustomerWithdrawalsNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('Customer Withdrawals');
    }
    if (canAccessEduPayNavigation(
      role: access.role,
      permissions: access.permissions,
    )) {
      labels.add('EduPay');
    }
    return labels;
  }

  @override
  State<AdminMainNavigation> createState() => _AdminMainNavigationState();

  // Preserve the existing navigation test/API contract for other departments.
  @visibleForTesting
  static int preferredWorkspaceIndex({
    required List<String> labels,
    required String role,
    required Set<String> permissions,
  }) =>
      preferredMarketingWorkspaceIndex(
        labels: labels,
        role: role,
        permissions: permissions,
      );
}

class _AdminMainNavigationState extends State<AdminMainNavigation> {
  int currentIndex = 0;
  int _pendingLogisticsPartnerCount = 0;
  final Set<int> _visitedStaffPageIndices = <int>{};

  bool isLoading = true;

  String adminRole = '';
  String staffRoleName = '';
  String staffRoleDisplayName = '';
  String staffDepartment = '';

  Set<String> permissions = <String>{};

  /// Staff permissions plus per-person expense grants; used only for
  /// Financial Management navigation.
  Set<String> expensePermissions = <String>{};

  List<Widget> pages = <Widget>[];

  List<BottomNavigationBarItem> items = <BottomNavigationBarItem>[];

  @override
  void initState() {
    super.initState();

    loadAccessAndConfigureNavigation();
    _loadPendingLogisticsPartnerCount();
  }

  Future<void> _loadPendingLogisticsPartnerCount() async {
    try {
      final count = await AdminLogisticsPartnersApi().getPendingCount();
      if (!mounted) return;
      if (count != _pendingLogisticsPartnerCount) {
        setState(() {
          _pendingLogisticsPartnerCount = count;
          if (!isLoading) configureNavigation();
        });
      }
    } catch (_) {}
  }

  String normalizeRole(String? value) {
    return (value ?? '').trim().toUpperCase().replaceAll(
          RegExp(r'[\s-]+'),
          '_',
        );
  }

  String normalizePermission(String? value) {
    return (value ?? '').trim().toLowerCase();
  }

  bool get isHeadOffice {
    return fullAccessAdminRoles.contains(adminRole);
  }

  bool get isStaff {
    return adminRole == 'STAFF';
  }

  bool hasPermission(String permission) {
    if (isHeadOffice) {
      return true;
    }

    return permissions.contains(normalizePermission(permission));
  }

  bool hasAnyPermission(List<String> requiredPermissions) {
    if (isHeadOffice) {
      return true;
    }

    return requiredPermissions.any(hasPermission);
  }

  bool hasBusinessPartnerAccess() {
    return const <String>{
          'HEAD_OFFICE',
          'HEAD_OFFICE_ADMIN',
        }.contains(adminRole) ||
        permissions.contains(AdminPermissions.businessPartnersView);
  }

  void addNavigationPage({
    required Widget page,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    pages.add(widget.pageOverrides[label] ?? page);

    items.add(
      BottomNavigationBarItem(
        icon: Icon(icon),
        activeIcon: Icon(activeIcon),
        label: label,
      ),
    );
  }

  void configureNavigation() {
    pages = <Widget>[];
    items = <BottomNavigationBarItem>[];

    // Dedicated support roles receive only customer investigation and ticket
    // workflows. Do not infer Head Office rights from their workspace access.
    if (!isHeadOffice &&
        const <String>{'CUSTOMER_SUPPORT', 'SUPPORT_MANAGER'}
            .contains(normalizeRole(staffRoleName))) {
      addNavigationPage(
        page: const CustomerSupportDashboard(),
        icon: Icons.manage_search_outlined,
        activeIcon: Icons.manage_search_rounded,
        label: 'Customer support desk',
      );
      addNavigationPage(
        page: const AdminCustomerSupportScreen(),
        icon: Icons.support_agent_outlined,
        activeIcon: Icons.support_agent_rounded,
        label: 'Support / Tickets',
      );
      currentIndex = 0;
      return;
    }

    final bool marketingRole = const <String>{
          'HEAD_OF_MARKETING',
          'MARKETING_OFFICER',
        }.contains(normalizeRole(staffRoleName)) ||
        normalizeRole(staffDepartment) == 'MARKETING';
    if (!isHeadOffice && marketingRole) {
      if (permissions.contains('marketing.view') ||
          permissions
              .any((permission) => permission.startsWith('marketing.')) ||
          normalizeRole(staffRoleName) == 'HEAD_OF_MARKETING') {
        addNavigationPage(
          page: MarketingDepartmentScreen(
            permissions: permissions,
            isHeadOffice: false,
          ),
          icon: Icons.insights_outlined,
          activeIcon: Icons.insights_rounded,
          label: 'Marketing',
        );
      }
      if (canAccessExpenseManagementNavigation(
          permissions: expensePermissions)) {
        addNavigationPage(
          page: expenseManagementPage(expensePermissions),
          icon: Icons.request_quote_outlined,
          activeIcon: Icons.request_quote_rounded,
          label: 'Financial Management',
        );
      }
      currentIndex = 0;
      return;
    }

    if (canAccessEduPayNavigation(role: adminRole, permissions: permissions)) {
      addNavigationPage(
        page: const EduPayControlCenterScreen(),
        icon: Icons.school_outlined,
        activeIcon: Icons.school_rounded,
        label: 'EduPay',
      );
    }

    /*
     * =====================================================
     * DASHBOARD
     * =====================================================
     */
    if (isHeadOffice || hasPermission('dashboard.view')) {
      addNavigationPage(
        page: AdminDashboardScreen(
          initialAccess: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.dashboard_outlined,
        activeIcon: Icons.dashboard_rounded,
        label: 'Dashboard',
      );
    }

    if (canAccessOfficeLiveNavigation(role: adminRole, permissions: permissions)) {
      addNavigationPage(
        page: const OfficeLiveLauncher(),
        icon: Icons.tv_outlined,
        activeIcon: Icons.tv_rounded,
        label: 'Office Live Display',
      );
    }

    if (canViewMarketplace(
        AdminAccess(role: adminRole, permissions: permissions))) {
      addNavigationPage(
        page: AdminMarketplaceManagementScreen(
          initialAccess: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.storefront_outlined,
        activeIcon: Icons.storefront_rounded,
        label: 'Marketplace Management',
      );
    }

    if (canAccessExecutiveControlNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: ExecutiveControlScreen(
          initialAccess: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.assessment_outlined,
        activeIcon: Icons.assessment_rounded,
        label: 'Executive Control Center',
      );
    }

    if (isHeadOffice ||
        permissions.contains(AdminPermissions.operationsWorkspaceView)) {
      addNavigationPage(
        page: const OperationsManagerDashboard(),
        icon: Icons.monitor_heart_outlined,
        activeIcon: Icons.monitor_heart_rounded,
        label: 'Operations overview',
      );
    }

    if (isHeadOffice || permissions.contains('marketing.view')) {
      addNavigationPage(
        page: MarketingDepartmentScreen(
          permissions: permissions,
          isHeadOffice: isHeadOffice,
        ),
        icon: Icons.insights_outlined,
        activeIcon: Icons.insights_rounded,
        label: 'Marketing',
      );
    }

    if (isHeadOffice) {
      addNavigationPage(
        page: const MarketingManagementScreen(),
        icon: Icons.query_stats_outlined,
        activeIcon: Icons.query_stats_rounded,
        label: 'Marketing Management',
      );
      addNavigationPage(
        page: MarketingHubScreen(role: adminRole),
        icon: Icons.campaign_outlined,
        activeIcon: Icons.campaign_rounded,
        label: 'Marketing & AI Manager',
      );
    }

    if (isHeadOffice ||
        permissions.contains(AdminPermissions.supportWorkspaceView)) {
      addNavigationPage(
        page: const CustomerSupportDashboard(),
        icon: Icons.manage_search_outlined,
        activeIcon: Icons.manage_search_rounded,
        label: 'Customer support desk',
      );
    }

    if (isHeadOffice) {
      addNavigationPage(
        page: StaffManagementScreen(role: adminRole),
        icon: Icons.groups_outlined,
        activeIcon: Icons.groups_rounded,
        label: 'Staff Management',
      );
    }

    if (canAccessScopedOperationsStaffNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: StaffManagementScreen(
          role: adminRole,
          scoped: true,
          access: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.badge_outlined,
        activeIcon: Icons.badge_rounded,
        label: 'Staff Management',
      );
    }

    if (canAccessScopedHeadOfficeDashboardNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      final AdminStaffControlCentreApi dashboardApi =
          AdminStaffControlCentreApi();
      addNavigationPage(
        page: AdminExecutiveDashboardScreen(
          // Actual STAFF identity; export/configuration stay permission-gated
          // by the existing screen. Module shortcuts are not wired here.
          initialAccess: AdminAccess(role: adminRole, permissions: permissions),
          dashboardLoader: dashboardApi.headOfficeDashboard,
        ),
        icon: Icons.space_dashboard_outlined,
        activeIcon: Icons.space_dashboard_rounded,
        label: 'Head Office Dashboard',
      );
    }

    if (canAccessEnterpriseDevicesNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: EnterpriseDevicesScreen(
          canManage: canManageEnterpriseDevices(
            role: adminRole,
            permissions: permissions,
          ),
          canEnroll: canEnrollEnterpriseDevices(
            role: adminRole,
            permissions: permissions,
          ),
        ),
        icon: Icons.phonelink_lock_outlined,
        activeIcon: Icons.phonelink_lock_rounded,
        label: 'SERVICEPAY ENTERPRISE DEVICES',
      );
    }

    if (canViewHeadOfficePerformance(
        AdminAccess(role: adminRole, permissions: permissions))) {
      addNavigationPage(
        page: AdminManagementPerformanceScreen(
          initialAccess: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.query_stats_outlined,
        activeIcon: Icons.query_stats_rounded,
        label: 'Management Performance',
      );
      addNavigationPage(
        page: const AdminAggregatorOnboardingScreen(),
        icon: Icons.person_add_alt_outlined,
        activeIcon: Icons.person_add_alt_1_rounded,
        label: 'Aggregator Onboarding',
      );
    }

    // Keep Feature Control immediately discoverable after Dashboard while
    // preserving its independent permission gate.
    if (canAccessFeatureControlsNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: const AdminFeatureControlsScreen(),
        icon: Icons.toggle_on_outlined,
        activeIcon: Icons.toggle_on_rounded,
        label: 'Feature Control',
      );
    }

    if (isHeadOffice || hasPermission(AdminPermissions.svpManagementView)) {
      addNavigationPage(
        page: const SvpManagementScreen(),
        icon: Icons.badge_outlined,
        activeIcon: Icons.badge,
        label: 'SVP',
      );
    }

    // Branch configuration and manager controls are restricted to Head Office.
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminBranchManagementScreen(
          canManage: true,
          canViewReports: true,
          canViewApprovals: true,
          canViewFinance: true,
        ),
        icon: Icons.account_tree_outlined,
        activeIcon: Icons.account_tree,
        label: 'Branch Management',
      );
    }

    if (hasPermission(AdminPermissions.logisticsView)) {
      addNavigationPage(
        page: isHeadOffice
            ? const AdminLogisticsScreen()
            : const BranchLogisticsScreen(),
        icon: Icons.route_outlined,
        activeIcon: Icons.route_rounded,
        label: 'Interstate Logistics',
      );
    }

    /*
     * =====================================================
     * TRANSACTIONS
     * =====================================================
     *
     * These are intentionally separate destinations:
     * operational transaction records versus transaction
     * intelligence and reconciliation analysis.
     */
    if (canAccessAdminNavigationModule(
      role: adminRole,
      permissions: permissions,
      permission: AdminPermissions.transactionsView,
    )) {
      addNavigationPage(
        page: const AdminTransactionsScreen(),
        icon: Icons.receipt_long_outlined,
        activeIcon: Icons.receipt_long_rounded,
        label: 'Transactions',
      );
    }

    if (canAccessPendingResolutionNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: const PendingResolutionScreen(),
        icon: Icons.fact_check_outlined,
        activeIcon: Icons.fact_check_rounded,
        label: 'Pending Resolution',
      );
    }


    if (canAccessRevenueAccountNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: const RevenueAccountScreen(),
        icon: Icons.account_balance_wallet_outlined,
        activeIcon: Icons.account_balance_wallet_rounded,
        label: 'Revenue Account',
      );
      addNavigationPage(
        page: const ProfitAnalyticsScreen(),
        icon: Icons.analytics_outlined,
        activeIcon: Icons.analytics_rounded,
        label: 'Profit Analytics',
      );
      addNavigationPage(
        page: const PropertiesManagementScreen(),
        icon: Icons.home_work_outlined,
        activeIcon: Icons.home_work_rounded,
        label: 'Properties Management',
      );
      addNavigationPage(
        page: const CashGiftManagementScreen(),
        icon: Icons.card_giftcard_outlined,
        activeIcon: Icons.card_giftcard_rounded,
        label: 'Cash Gift Management',
      );
      addNavigationPage(
        page: const TransactionPerformanceScreen(),
        icon: Icons.speed_outlined,
        activeIcon: Icons.speed_rounded,
        label: 'Transaction Performance',
      );
      addNavigationPage(
        page: const WorkforceManagementScreen(),
        icon: Icons.groups_outlined,
        activeIcon: Icons.groups_rounded,
        label: 'Workforce Management',
      );
    }

    if (canAccessExpenseManagementNavigation(
        permissions: expensePermissions)) {
      addNavigationPage(
        page: expenseManagementPage(expensePermissions),
        icon: Icons.request_quote_outlined,
        activeIcon: Icons.request_quote_rounded,
        label: 'Financial Management',
      );
    }

    if (canAccessFinancialControlNavigation(role: adminRole)) {
      addNavigationPage(
        page: const FinancialControlScreen(expenseManagementEnabled: true),
        icon: Icons.account_balance_outlined,
        activeIcon: Icons.account_balance_rounded,
        label: 'FINANCIAL CONTROL CENTER',
      );
    }

    if (canAccessAdminNavigationModule(
      role: adminRole,
      permissions: permissions,
      permission: AdminPermissions.transactionIntelligenceView,
    )) {
      addNavigationPage(
        page: const AdminTransactionIntelligenceScreen(),
        icon: Icons.insights_outlined,
        activeIcon: Icons.insights_rounded,
        label: 'Transaction Intelligence',
      );
    }

    if (isHeadOffice || hasPermission(AdminPermissions.organizationsView)) {
      addNavigationPage(
        page: const AdminOrganizationsScreen(),
        icon: Icons.business_outlined,
        activeIcon: Icons.business,
        label: 'Organizations',
      );
    }

    if (isHeadOffice || hasPermission(AdminPermissions.customer360View)) {
      addNavigationPage(
        page: const AdminCustomer360Screen(),
        icon: Icons.person_search_outlined,
        activeIcon: Icons.person_search_rounded,
        label: 'Customer 360',
      );
    }

    if (canAccessVirtualAccountManagementNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: const AdminVirtualAccountManagementScreen(),
        icon: Icons.account_balance_outlined,
        activeIcon: Icons.account_balance_rounded,
        label: 'Virtual Account Management',
      );
    }

    if (isHeadOffice ||
        (hasPermission(AdminPermissions.usersView) &&
            hasPermission(AdminPermissions.transactionsView)) ||
        hasPermission('marketing.customer_intelligence.view')) {
      addNavigationPage(
        page: const CustomerIntelligenceScreen(),
        icon: Icons.query_stats_outlined,
        activeIcon: Icons.query_stats_rounded,
        label: 'Customer Intelligence',
      );
    }

    /*
     * =====================================================
     * SERVICEPAY SOLAR - HEAD OFFICE ONLY
     * =====================================================
     */
    if (canAccessProviderManagementNavigation(role: adminRole)) {
      addNavigationPage(
        page: const ProviderManagementScreen(),
        icon: Icons.hub_outlined,
        activeIcon: Icons.hub_rounded,
        label: 'Provider Management',
      );

      addNavigationPage(
        page: const AdminDataProvidersScreen(),
        icon: Icons.cell_tower_outlined,
        activeIcon: Icons.cell_tower_rounded,
        label: 'Data Providers',
      );

      addNavigationPage(
        page: const AdminSddeScreen(),
        icon: Icons.memory_outlined,
        activeIcon: Icons.memory_rounded,
        label: 'ServicePay Direct Data',
      );

      addNavigationPage(
        page: const AdminLogisticsPartnersScreen(),
        icon: Icons.local_shipping_outlined,
        activeIcon: Icons.local_shipping_rounded,
        label: _pendingLogisticsPartnerCount > 0 ? 'Logistics Partners ($_pendingLogisticsPartnerCount)' : 'Logistics Partners',
      );

      addNavigationPage(
        page: const AdminSolarScreen(),
        icon: Icons.solar_power_outlined,
        activeIcon: Icons.solar_power_rounded,
        label: 'ServicePay Solar',
      );

      addNavigationPage(
        page: const AdminPhoneFinancingScreen(),
        icon: Icons.phone_android_outlined,
        activeIcon: Icons.phone_android_rounded,
        label: 'Phone Financing',
      );
    }

    /*
     * =====================================================
     * AMANA
     * =====================================================
     */
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminAmanaScreen(),
        icon: Icons.volunteer_activism_outlined,
        activeIcon: Icons.volunteer_activism_rounded,
        label: 'Amana',
      );
    }

    /*
   * ============================================================
   * AIRTIME TO CASH
   * ============================================================
   */
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminAirtimeToCashScreen(),
        icon: Icons.currency_exchange_outlined,
        activeIcon: Icons.currency_exchange_rounded,
        label: 'Airtime Cash',
      );
    }

    /*
     * =====================================================
     * DELIVERY
     * =====================================================
     */
    if (isHeadOffice || adminRole == 'DELIVERY_MANAGER' || hasPermission('delivery_center.view')) {
      addNavigationPage(
        page: AdminDeliveryManagerDashboardScreen(isHeadOffice: isHeadOffice),
        icon: Icons.hub_outlined,
        activeIcon: Icons.hub_rounded,
        label: 'Delivery Center',
      );
    }
    if (isHeadOffice || hasPermission('delivery.view')) {
      addNavigationPage(
        page: const AdminDeliveryManagementScreen(),
        icon: Icons.local_shipping_outlined,
        activeIcon: Icons.local_shipping_rounded,
        label: 'Delivery',
      );
    }

    /*
     * =====================================================
     * INTERSTATE LOGISTICS
     * =====================================================
     */
    if (isHeadOffice ||
        hasAnyPermission(const <String>[
          AdminPermissions.logisticsView,
          AdminPermissions.logisticsManage,
        ])) {
      addNavigationPage(
        page: const AdminLogisticsScreen(),
        icon: Icons.route_outlined,
        activeIcon: Icons.route_rounded,
        label: 'Logistics',
      );
    }

    if (isHeadOffice || hasPermission(AdminPermissions.announcementsView)) {
      addNavigationPage(
        page: const AdminAnnouncementsScreen(),
        icon: Icons.campaign_outlined,
        activeIcon: Icons.campaign,
        label: 'Announcements',
      );
    }

    if (canAccessPromoLeaderboardNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: const AdminPromoLeaderboardScreen(),
        icon: Icons.emoji_events_outlined,
        activeIcon: Icons.emoji_events_rounded,
        label: 'Promo Leaderboard',
      );
    }

    if (canAccessCustomerLeaderboardNavigation(
        role: adminRole, permissions: permissions)) {
      addNavigationPage(
        page: AdminCustomerLeaderboardScreen(
          canUpdate: hasPermission(AdminPermissions.settingsUpdate),
        ),
        icon: Icons.emoji_events_outlined,
        activeIcon: Icons.emoji_events_rounded,
        label: 'Customer Leaderboard',
      );
    }

    if (canAccessAdminNavigationModule(
      role: adminRole,
      permissions: permissions,
      permission: AdminPermissions.referralsView,
    )) {
      addNavigationPage(
        page: const AdminReferralsScreen(),
        icon: Icons.card_giftcard_outlined,
        activeIcon: Icons.card_giftcard_rounded,
        label: 'Referral Monitoring',
      );
    }

    /*
     * =====================================================
     * RIDERS
     * =====================================================
     */
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminRidersScreen(),
        icon: Icons.delivery_dining_outlined,
        activeIcon: Icons.delivery_dining_rounded,
        label: 'Riders',
      );
      addNavigationPage(
        page: const AdminRiderManagementScreen(),
        icon: Icons.manage_accounts_outlined,
        activeIcon: Icons.manage_accounts_rounded,
        label: 'Rider Management',
      );
    }

    /*
     * =====================================================
     * KEKE FARE
     * =====================================================
     *
     * Restricted to Head Office.
     */
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminKekeFareScreen(),
        icon: Icons.electric_rickshaw_outlined,
        activeIcon: Icons.electric_rickshaw_rounded,
        label: 'Keke Fare',
      );
    }

    /*
     * =====================================================
     * RIDER WITHDRAWALS
     * =====================================================
     *
     * Restricted to Head Office.
     */
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminRiderWithdrawalsScreen(),
        icon: Icons.payments_outlined,
        activeIcon: Icons.payments_rounded,
        label: 'Withdrawals',
      );
    }

    if (canAccessCustomerWithdrawalsNavigation(
      role: adminRole,
      permissions: permissions,
    )) {
      addNavigationPage(
        page: AdminCustomerWithdrawalsScreen(
          initialAccess: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.account_balance_outlined,
        activeIcon: Icons.account_balance_rounded,
        label: 'Customer Withdrawals',
      );
    }

    /*
     * =====================================================
     * WALLET / FINANCE
     * =====================================================
     */
    if (permissions.contains('wallets.adjust')) {
      addNavigationPage(
        page: const AdminManualFundingScreen(),
        icon: Icons.account_balance_wallet_outlined,
        activeIcon: Icons.account_balance_wallet_rounded,
        label: 'Wallet',
      );
    }

    if (isHeadOffice ||
        const <String>{
          'ZONAL_MANAGER',
          'STATE_MANAGER',
          'AGENT',
          'AGGREGATOR',
        }.contains(AdminAccess.normalizeRole(adminRole))) {
      addNavigationPage(
        page: Phase1OperationsScreen(
          role: adminRole,
          permissions: permissions,
        ),
        icon: Icons.account_tree_outlined,
        activeIcon: Icons.account_tree_rounded,
        label: 'Hierarchy & Wallet Operations',
      );
    }

    if (canManageHeadOfficeHierarchy(AdminAccess(
      role: adminRole,
      permissions: permissions,
    ))) {
      addNavigationPage(
        page: HierarchyManagementScreen(
          role: adminRole,
          permissions: permissions,
        ),
        icon: Icons.account_tree_outlined,
        activeIcon: Icons.account_tree_rounded,
        label: 'Hierarchy Management',
      );
      addNavigationPage(
        page: HierarchyManagementScreen(
          role: adminRole,
          permissions: permissions,
          initialRole: 'CUSTOMER',
        ),
        icon: Icons.assignment_ind_outlined,
        activeIcon: Icons.assignment_ind_rounded,
        label: 'Customer Assignments',
      );
    }

    /*
     * =====================================================
     * SUPPORT / TICKETS
     * =====================================================
     */
    if (isHeadOffice ||
        hasPermission('support.view') ||
        hasPermission(AdminPermissions.operationsWorkspaceView) ||
        hasPermission(AdminPermissions.supportWorkspaceView)) {
      addNavigationPage(
        page: const AdminCustomerSupportScreen(),
        icon: Icons.support_agent_outlined,
        activeIcon: Icons.support_agent_rounded,
        label: 'Support / Tickets',
      );
    }

    if (isHeadOffice || hasPermission(AdminPermissions.supportView)) {
      addNavigationPage(
        page: AdminAiSupportCenterScreen(
          initialAccess: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.smart_toy_outlined,
        activeIcon: Icons.smart_toy_rounded,
        label: 'AI Support Center',
      );
    }

    if (isHeadOffice || hasPermission(AdminPermissions.privacyView)) {
      addNavigationPage(
        page: const AdminPrivacyRequestsScreen(),
        icon: Icons.privacy_tip_outlined,
        activeIcon: Icons.privacy_tip_rounded,
        label: 'Account Requests',
      );
    }

    /*
     * =====================================================
     * NOTIFICATIONS
     * =====================================================
     */
    if (isHeadOffice ||
        hasAnyPermission(const <String>[
          'notifications.view',
          'notifications.create',
          'notifications.send',
        ])) {
      addNavigationPage(
        page: const AdminNotificationsScreen(),
        icon: Icons.notifications_outlined,
        activeIcon: Icons.notifications_rounded,
        label: 'Push Notifications',
      );
    }

    /*
     * =====================================================
     * COMMUNICATIONS / CUSTOMER EMAIL
     * =====================================================
     */
    if (isHeadOffice ||
        hasAnyPermission(const <String>[
          'communications.view',
          'email_campaign.create',
          'email_campaign.send',
          'email_campaign.history_view',
          'notifications.view',
          'notifications.create',
          'notifications.send',
        ])) {
      addNavigationPage(
        page: const AdminBulkEmailScreen(),
        icon: Icons.forum_outlined,
        activeIcon: Icons.forum_rounded,
        label: 'Communications',
      );
      addNavigationPage(
        page: const AdminBulkEmailScreen(),
        icon: Icons.mark_email_unread_outlined,
        activeIcon: Icons.mark_email_unread_rounded,
        label: 'Customer Email',
      );
      addNavigationPage(
        page: const AdminBulkEmailScreen(),
        icon: Icons.history_outlined,
        activeIcon: Icons.history_rounded,
        label: 'Email History',
      );
    }

    /*
     * ============================================================
     * KYC REVIEW - HEAD OFFICE ONLY
     * ============================================================
     */
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminKycScreen(),
        icon: Icons.verified_user_outlined,
        activeIcon: Icons.verified_user_rounded,
        label: 'KYC',
      );
    }

    // ================================================================
    // BUSINESS PARTNER MANAGEMENT
    // Business Partner administration is a Head Office surface. The broad
    // legacy ADMIN role keeps its other modules, but must receive an explicit
    // partner permission before this destination is shown.
    if (hasBusinessPartnerAccess()) {
      addNavigationPage(
        page: const AdminBusinessPartnersScreen(),
        icon: Icons.domain_outlined,
        activeIcon: Icons.domain_rounded,
        label: 'ServicePay Business Partner',
      );
    }

    // Business Network capabilities are separate from legacy staff/Agent
    // identities. Backend permissions remain authoritative for every request.
    if (isHeadOffice || permissions.contains('business_network.view')) {
      addNavigationPage(
        page: const BusinessNetworkScreen(),
        icon: Icons.hub_outlined,
        activeIcon: Icons.hub_rounded,
        label: 'BUSINESS NETWORK',
      );
    }

    // PARTNER API MANAGEMENT - HEAD OFFICE ONLY
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminPartnerScreen(),
        icon: Icons.handshake_outlined,
        activeIcon: Icons.handshake_rounded,
        label: 'Partners',
      );
    }

    // PARTNER APPLICATIONS - HEAD OFFICE ONLY
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminPartnerApplicationsScreen(),
        icon: Icons.assignment_outlined,
        activeIcon: Icons.assignment_turned_in_rounded,
        label: 'Applications',
      );
    }

    // EMPOWERMENT - HEAD OFFICE ONLY
    // ================================================================
    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminEmpowermentScreen(),
        icon: Icons.volunteer_activism_outlined,
        activeIcon: Icons.volunteer_activism_rounded,
        label: 'Empowerment',
      );
    }

    /*
     * =====================================================
     * STAFF
     * =====================================================
     */
    if (isHeadOffice || hasPermission('roles.view')) {
      addNavigationPage(
        page: AdminRolesPermissionsScreen(
          access: AdminAccess(role: adminRole, permissions: permissions),
        ),
        icon: Icons.manage_accounts_outlined,
        activeIcon: Icons.manage_accounts_rounded,
        label: 'Roles & Permissions',
      );
    }

    /*
     * =====================================================
     * SETTINGS
     * =====================================================
     *
     * Always shown to authorized admin/staff
     * for profile/account/logout access.
     */
    addNavigationPage(
      page: const AdminBusinessWithdrawalsScreen(),
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet_rounded,
      label: 'Business Withdrawals',
    );

    addNavigationPage(
      page: const AdminControlCenterScreen(),
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      label: 'Settings',
    );

    if (isHeadOffice) {
      addNavigationPage(
        page: const AdminCardsScreen(),
        icon: Icons.credit_card_outlined,
        activeIcon: Icons.credit_card_rounded,
        label: 'Cards',
      );
    }

    addNavigationPage(
      page: const AdminDataPricingScreen(),
      icon: Icons.sell_outlined,
      activeIcon: Icons.sell_rounded,
      label: 'Data Pricing',
    );

    addNavigationPage(
      page: const AdminDataPricingScreen(),
      icon: Icons.sell_outlined,
      activeIcon: Icons.sell_rounded,
      label: 'Manage Plans',
    );

    if (currentIndex >= pages.length) {
      currentIndex = 0;
    }
  }

  Future<void> loadAccessAndConfigureNavigation() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      final String role = normalizeRole(
        prefs.getString('user_role') ??
            prefs.getString('admin_role') ??
            prefs.getString('role'),
      );

      final List<String> savedPermissions =
          prefs.getStringList('staff_permissions') ??
              prefs.getStringList('admin_effective_permissions') ??
              <String>[];

      final Set<String> normalizedPermissions = savedPermissions
          .map(normalizePermission)
          .where((String value) => value.isNotEmpty)
          .toSet();

      const Set<String> allowedAdminRoles = <String>{
        'HEAD_OFFICE',
        'ADMIN',
        'SUPER_ADMIN',
        'HEAD_OFFICE_ADMIN',
        'SERVICEPAY_SUPER_ADMIN',
        'STAFF',
        'ZONAL_MANAGER',
        'STATE_MANAGER',
      };

      if (!allowedAdminRoles.contains(role)) {
        await prefs.clear();

        if (!mounted) {
          return;
        }

        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
          (Route<dynamic> route) => false,
        );

        return;
      }

      final Set<String> mergedExpensePermissions =
          await probeExpenseGrantPermissions(
              role: role, base: normalizedPermissions);

      if (!mounted) {
        return;
      }

      setState(() {
        adminRole = role;

        expensePermissions = mergedExpensePermissions;

        staffRoleName = prefs.getString('staff_role_name') ?? '';

        staffRoleDisplayName = prefs.getString('staff_role_display_name') ?? '';

        staffDepartment = prefs.getString('staff_department') ?? '';

        permissions = normalizedPermissions;

        configureNavigation();
        currentIndex = preferredMarketingWorkspaceIndex(
          labels: items
              .map((BottomNavigationBarItem item) => item.label ?? '')
              .toList(),
          role: adminRole,
          permissions: permissions,
          staffRoleName: staffRoleName,
          staffDepartment: staffDepartment,
        );
        if (isStaff && pages.isNotEmpty) {
          _visitedStaffPageIndices
            ..clear()
            ..add(currentIndex);
        }

        isLoading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
      });
    }
  }

  String get accountLabel {
    if (isHeadOffice) {
      return 'Head Office';
    }

    if (staffRoleDisplayName.isNotEmpty) {
      return staffRoleDisplayName;
    }

    if (staffRoleName.isNotEmpty) {
      return staffRoleName.replaceAll('_', ' ');
    }

    return 'ServicePay Staff';
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (adminRole == 'DELIVERY_MANAGER') {
      return const AdminDeliveryManagerDashboardScreen(isHeadOffice: false);
    }

    if (pages.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('ServicePay Admin')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No authorized admin pages are available for this account.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
    }

    final int safeIndex = currentIndex >= pages.length ? 0 : currentIndex;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          accountLabel,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: <Widget>[
          if (canViewMarketplace(
              AdminAccess(role: adminRole, permissions: permissions)))
            TextButton.icon(
              key: const Key('marketplace-main-menu-entry'),
              onPressed: () =>
                  Navigator.of(context).pushNamed('/marketplace'),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(MediaQuery.sizeOf(context).width >= 700
                  ? 'Marketplace Management'
                  : 'Marketplace'),
            ),
          if (isStaff && staffDepartment.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    staffDepartment.replaceAll('_', ' '),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: IndexedStack(
        index: safeIndex,
        children: pages.asMap().entries.map((MapEntry<int, Widget> entry) {
          if (!shouldBuildHeadOfficeManagementPage(
              items[entry.key].label ?? '', entry.key, safeIndex)) {
            return const SizedBox.shrink();
          }
          if (isStaff && !_visitedStaffPageIndices.contains(entry.key)) {
            return const SizedBox.shrink();
          }
          return entry.value;
        }).toList(),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            void selectModule(int index) {
              if (index < 0 || index >= pages.length) {
                return;
              }

              setState(() {
                currentIndex = index;
                if (isStaff) _visitedStaffPageIndices.add(index);
              });
            }

            final bool isDesktop = kIsWeb ||
                defaultTargetPlatform == TargetPlatform.windows ||
                defaultTargetPlatform == TargetPlatform.macOS ||
                defaultTargetPlatform == TargetPlatform.linux;
            if (isDesktop && constraints.maxWidth >= 700) {
              return AdminDesktopModuleNavigation(
                items: items,
                currentIndex: safeIndex,
                onTap: selectModule,
              );
            }

            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: items.length * 76.0,
                child: BottomNavigationBar(
                  currentIndex: safeIndex,
                  type: BottomNavigationBarType.fixed,
                  selectedItemColor: Theme.of(context).colorScheme.primary,
                  unselectedItemColor: Theme.of(
                    context,
                  ).colorScheme.onSurfaceVariant,
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  selectedFontSize: 10,
                  unselectedFontSize: 9,
                  onTap: selectModule,
                  items: items,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class AdminDesktopModuleNavigation extends StatefulWidget {
  const AdminDesktopModuleNavigation({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<BottomNavigationBarItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  State<AdminDesktopModuleNavigation> createState() =>
      _AdminDesktopModuleNavigationState();
}

class _AdminDesktopModuleNavigationState
    extends State<AdminDesktopModuleNavigation> {
  static const double _itemWidth = 76.0;
  static const double _scrollStep = 304.0;
  static const Duration _scrollDuration = Duration(milliseconds: 260);

  final ScrollController _scrollController = ScrollController();
  bool _isAnimating = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureSelectedVisible(animate: false);
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(AdminDesktopModuleNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex ||
        oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _ensureSelectedVisible();
      });
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (mounted) {
      setState(() {});
    }
  }

  bool get _canScrollLeft =>
      _scrollController.hasClients && _scrollController.offset > 0.5;

  bool get _canScrollRight =>
      _scrollController.hasClients &&
      _scrollController.offset <
          _scrollController.position.maxScrollExtent - 0.5;

  Future<void> scrollBy(double delta) async {
    if (!_scrollController.hasClients || _isAnimating) {
      return;
    }

    final ScrollPosition position = _scrollController.position;
    final double target = (position.pixels + delta).clamp(
      0.0,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 0.5) {
      return;
    }

    _isAnimating = true;
    try {
      await _scrollController.animateTo(
        target,
        duration: _scrollDuration,
        curve: Curves.easeOutCubic,
      );
    } finally {
      _isAnimating = false;
    }
  }

  void _ensureSelectedVisible({bool animate = true}) {
    if (!_scrollController.hasClients ||
        widget.currentIndex < 0 ||
        widget.currentIndex >= widget.items.length) {
      return;
    }

    final ScrollPosition position = _scrollController.position;
    final double itemStart = widget.currentIndex * _itemWidth;
    final double itemEnd = itemStart + _itemWidth;
    double target = position.pixels;

    if (itemStart < position.pixels) {
      target = itemStart;
    } else if (itemEnd > position.pixels + position.viewportDimension) {
      target = itemEnd - position.viewportDimension;
    }

    target = target.clamp(0.0, position.maxScrollExtent);
    if ((target - position.pixels).abs() < 0.5) {
      return;
    }

    if (animate) {
      _scrollController.animateTo(
        target,
        duration: _scrollDuration,
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 12,
      child: SizedBox(
        height: 64,
        child: Row(
          children: <Widget>[
            _ModuleScrollArrow(
              key: const Key('admin-modules-scroll-left'),
              icon: Icons.chevron_left_rounded,
              tooltip: 'Previous modules',
              enabled: _canScrollLeft,
              onScroll: () => scrollBy(-_scrollStep),
            ),
            Expanded(
              child: Scrollbar(
                controller: _scrollController,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  key: const Key('admin-modules-scroll-view'),
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: widget.items.length * _itemWidth,
                    child: BottomNavigationBar(
                      currentIndex: widget.currentIndex,
                      type: BottomNavigationBarType.fixed,
                      selectedItemColor: Theme.of(context).colorScheme.primary,
                      unselectedItemColor: Theme.of(
                        context,
                      ).colorScheme.onSurfaceVariant,
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      selectedFontSize: 10,
                      unselectedFontSize: 9,
                      onTap: widget.onTap,
                      items: widget.items,
                    ),
                  ),
                ),
              ),
            ),
            _ModuleScrollArrow(
              key: const Key('admin-modules-scroll-right'),
              icon: Icons.chevron_right_rounded,
              tooltip: 'More modules',
              enabled: _canScrollRight,
              onScroll: () => scrollBy(_scrollStep),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModuleScrollArrow extends StatefulWidget {
  const _ModuleScrollArrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onScroll,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onScroll;

  @override
  State<_ModuleScrollArrow> createState() => _ModuleScrollArrowState();
}

class _ModuleScrollArrowState extends State<_ModuleScrollArrow> {
  Timer? _repeatTimer;
  bool _isHovered = false;

  void _startRepeating() {
    if (!widget.enabled) {
      return;
    }
    widget.onScroll();
    _repeatTimer?.cancel();
    _repeatTimer = Timer.periodic(const Duration(milliseconds: 320), (_) {
      if (widget.enabled) {
        widget.onScroll();
      } else {
        _stopRepeating();
      }
    });
  }

  void _stopRepeating() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  @override
  void dispose() {
    _stopRepeating();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) {
          if (widget.enabled) {
            setState(() {
              _isHovered = true;
            });
          }
        },
        onExit: (_) {
          if (_isHovered) {
            setState(() {
              _isHovered = false;
            });
          }
        },
        child: GestureDetector(
          onTap: widget.enabled ? widget.onScroll : null,
          onLongPressStart: widget.enabled ? (_) => _startRepeating() : null,
          onLongPressEnd: widget.enabled ? (_) => _stopRepeating() : null,
          onLongPressCancel: widget.enabled ? _stopRepeating : null,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: widget.enabled ? 1 : 0.35,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 52,
              height: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _isHovered
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Theme.of(context).colorScheme.surface,
                border: Border(
                  left: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  right: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: Icon(
                widget.icon,
                size: 27,
                color: widget.enabled
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
