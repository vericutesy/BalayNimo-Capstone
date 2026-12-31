import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:balaynimo/features/admin/presentation/admin_home_page.dart';
import 'package:balaynimo/features/applications/presentation/application_details_page.dart';
import 'package:balaynimo/features/applications/presentation/applications_page.dart';
import 'package:balaynimo/features/auth/presentation/login_page.dart';
import 'package:balaynimo/features/leases/presentation/lease_details_page.dart';
import 'package:balaynimo/features/leases/presentation/leases_page.dart';
import 'package:balaynimo/features/comparison/presentation/compare_page.dart';
import 'package:balaynimo/features/auth/presentation/register_page.dart';
import 'package:balaynimo/features/home/presentation/role_home_page.dart';
import 'package:balaynimo/features/matching/presentation/preferences_page.dart';
import 'package:balaynimo/features/messaging/presentation/chat_page.dart';
import 'package:balaynimo/features/messaging/presentation/conversations_page.dart';
import 'package:balaynimo/features/notifications/presentation/notifications_page.dart';
import 'package:balaynimo/features/predictive/presentation/insights_page.dart';
import 'package:balaynimo/features/maintenance/presentation/maintenance_details_page.dart';
import 'package:balaynimo/features/maintenance/presentation/maintenance_page.dart';
import 'package:balaynimo/features/payments/presentation/payments_page.dart';
import 'package:balaynimo/features/analytics/presentation/analytics_page.dart';
import 'package:balaynimo/features/reviews/presentation/my_reputation_page.dart';
import 'package:balaynimo/features/reviews/presentation/review_widgets.dart';
import 'package:balaynimo/features/profile/presentation/edit_profile_page.dart';
import 'package:balaynimo/features/verification/presentation/landlord_apply_page.dart';
import 'package:balaynimo/features/property/presentation/listing_form_page.dart';
import 'package:balaynimo/features/property/presentation/my_listings_page.dart';
import 'package:balaynimo/features/property/presentation/property_details_page.dart';
import 'package:balaynimo/features/verification/presentation/verification_page.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:balaynimo/features/documents/documents_page.dart';
import 'package:balaynimo/features/support/support.dart';

abstract class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';
  static const home = '/home';
  static const admin = '/admin';
  static const blocked = '/blocked';
  static const verification = '/verification';
  static const editProfile = '/profile/edit';
  static const listings = '/listings';
  static const property = '/property';
  static const compare = '/compare';
  static const preferences = '/preferences';
  static const applications = '/applications';
  static const leases = '/leases';
  static const payments = '/payments';
  static const maintenance = '/maintenance';
  static const insights = '/insights';
  static const messages = '/messages';
  static const chat = '/chat';
  static const notifications = '/notifications';
  static const reputation = '/reputation';
  static const analytics = '/analytics';
  static const landlordReviews = '/landlord-reviews';
}

/// Bridges Riverpod auth/profile state to GoRouter's refresh mechanism.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen<AsyncValue<AppUser?>>(
        currentUserProvider, (_, __) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  String? redirect(BuildContext context, GoRouterState state) {
    if (kIsWeb && state.matchedLocation == '/register') return '/login';
    final auth = ref.read(currentUserProvider);
    final loc = state.matchedLocation;

    if (auth.isLoading && !auth.hasValue) return Routes.splash;
    final user = auth.valueOrNull;
    final isAuthRoute = loc == Routes.login || loc == Routes.register;

    if (user == null) {
      return isAuthRoute ? null : Routes.login;
    }
    if (!user.isActive) return loc == Routes.blocked ? null : Routes.blocked;

    final landing = user.role == UserRole.admin ? Routes.admin : Routes.home;
    if (isAuthRoute || loc == Routes.splash || loc == Routes.blocked) {
      return landing;
    }
    // Role guard: only admins reach /admin; admins have no tenant/landlord home.
    if (loc.startsWith(Routes.admin) && user.role != UserRole.admin) {
      return landing;
    }
    // Landlord-only area (tenants browse listings through their own routes).
    if ((loc.startsWith(Routes.listings) || loc == Routes.insights) &&
        user.role == UserRole.tenant) {
      return landing;
    }
    if (loc == Routes.analytics && user.role != UserRole.landlord) {
      return landing;
    }
    if (loc == Routes.home && user.role == UserRole.admin) return Routes.admin;
    return null;
  }

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: redirect,
    routes: [
      GoRoute(
        path: Routes.splash,
        builder: (_, __) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: Routes.login, builder: (_, __) => const LoginPage()),
      GoRoute(path: Routes.register, builder: (_, __) => const RegisterPage()),
      GoRoute(path: Routes.home, builder: (_, __) => const RoleHomePage()),
      GoRoute(path: Routes.admin, builder: (_, __) => const AdminHomePage()),
      GoRoute(path: Routes.blocked, builder: (_, __) => const BlockedPage()),
      GoRoute(
          path: Routes.verification,
          builder: (_, __) => const VerificationPage()),
      GoRoute(
          path: '/landlord-apply',
          builder: (_, __) => const LandlordApplyPage()),
      GoRoute(
          path: Routes.editProfile,
          builder: (_, __) => const EditProfilePage()),
      GoRoute(
        path: '${Routes.property}/:id',
        builder: (_, s) =>
            PropertyDetailsPage(propertyId: s.pathParameters['id']!),
      ),
      GoRoute(path: Routes.compare, builder: (_, __) => const ComparePage()),
      GoRoute(
          path: Routes.preferences,
          builder: (_, __) => const PreferencesPage()),
      GoRoute(
        path: Routes.applications,
        builder: (_, __) => const ApplicationsPage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, s) =>
                ApplicationDetailsPage(applicationId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
          path: Routes.payments,
          builder: (_, __) => const PaymentHistoryPage()),
          GoRoute(path: '/documents', builder: (_, __) => const DocumentsPage()),
          GoRoute(path: '/support', builder: (_, __) => const SupportPage()),
      GoRoute(path: Routes.insights, builder: (_, __) => const InsightsPage()),
      GoRoute(
          path: Routes.reputation,
          builder: (_, __) => const MyReputationPage()),
      GoRoute(
          path: Routes.analytics, builder: (_, __) => const AnalyticsPage()),
      GoRoute(
        path: '${Routes.landlordReviews}/:id',
        builder: (_, s) => LandlordReviewsPage(
          landlordId: s.pathParameters['id']!,
          name: s.uri.queryParameters['name'] ?? 'Landlord',
        ),
      ),
      GoRoute(
          path: Routes.messages, builder: (_, __) => const ConversationsPage()),
      GoRoute(
        path: '${Routes.chat}/:id',
        builder: (_, s) => ChatPage(conversationId: s.pathParameters['id']!),
      ),
      GoRoute(
          path: Routes.notifications,
          builder: (_, __) => const NotificationsPage()),
      GoRoute(
        path: Routes.maintenance,
        builder: (_, __) => const MaintenancePage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, s) =>
                MaintenanceDetailsPage(requestId: s.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: Routes.leases,
        builder: (_, __) => const LeasesPage(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, s) =>
                LeaseDetailsPage(leaseId: s.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'payments',
                builder: (_, s) =>
                    PaymentsPage(leaseId: s.pathParameters['id']!),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.listings,
        builder: (_, __) => const MyListingsPage(),
        routes: [
          // 'new' must be declared before ':id'.
          GoRoute(path: 'new', builder: (_, __) => const ListingFormPage()),
          GoRoute(
            path: ':id',
            builder: (_, s) =>
                PropertyDetailsPage(propertyId: s.pathParameters['id']!),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, s) =>
                    ListingFormPage(propertyId: s.pathParameters['id']),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
