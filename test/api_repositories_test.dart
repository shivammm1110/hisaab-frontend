import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hisaab/app/env.dart';
import 'package:hisaab/data/api_auth_repository.dart';
import 'package:hisaab/data/api_client.dart';
import 'package:hisaab/data/api_group_repository.dart';
import 'package:hisaab/data/api_notification_repository.dart';
import 'package:hisaab/data/api_personal_repository.dart';
import 'package:hisaab/data/api_report_repository.dart';
import 'package:hisaab/data/local_api_cache.dart';
import 'package:hisaab/data/local_database.dart';
import 'package:hisaab/data/repositories.dart';
import 'package:hisaab/domain/balance_calculator.dart';
import 'package:hisaab/domain/errors.dart';
import 'package:hisaab/domain/models.dart';
import 'package:hisaab/domain/phone.dart';
import 'package:hisaab/domain/split_calculator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Flutter API Client & Repositories (M1 Auth + M2 Personal)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists session cookies across sign-up/verify, sends Origin & Idempotency-Key, and syncs personal ledger', () async {
      final seenRequests = <http.Request>[];
      var signedIn = false;

      final mockHttp = MockClient((req) async {
        seenRequests.add(req);
        final path = req.url.path;

        if (path == '/api/auth/sign-up/email' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'token': null,
              'user': {
                'id': '675a00000000000000000001',
                'name': 'Priya Sharma',
                'email': 'priya@example.com',
                'emailVerified': false,
                'createdAt': '2026-12-11T10:00:00.000Z',
                'updatedAt': '2026-12-11T10:00:00.000Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/auth/email-otp/verify-email' && req.method == 'POST') {
          signedIn = true;
          return http.Response(
            jsonEncode({'status': true}),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie':
                  'better-auth.session_token=tok_abc_123; Max-Age=2592000; Path=/; HttpOnly; SameSite=Lax',
            },
          );
        }

        if (path == '/api/v1/me' && req.method == 'GET') {
          if (!signedIn || !(req.headers['cookie']?.contains('tok_abc_123') ?? false)) {
            return http.Response(
              jsonEncode({'error': {'code': 'UNAUTHENTICATED', 'message': 'Sign in required'}}),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'data': {
                'id': '675a00000000000000000001',
                'name': 'Priya Sharma',
                'email': 'priya@example.com',
                'emailVerified': true,
                'timezone': 'Asia/Kolkata',
                'theme': 'light',
                'currency': 'INR',
                'createdAt': '2026-12-11T10:00:00.000Z',
                'updatedAt': '2026-12-11T10:00:00.000Z',
              },
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/v1/me/sessions' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'ses_1',
                  'ipAddress': '127.0.0.1',
                  'userAgent': 'Dart/3.12 (dart:io)',
                  'createdAt': '2026-12-11T10:00:00.000Z',
                  'updatedAt': '2026-12-11T10:01:00.000Z',
                  'expiresAt': '2027-01-10T10:00:00.000Z',
                  'isCurrent': true,
                },
              ],
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/v1/categories' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'cat_sys_food',
                  'isSystem': true,
                  'kind': 'expense',
                  'name': 'Food & Dining',
                  'icon': 'utensils',
                  'color': '#6741C8',
                  'sortOrder': 10,
                  'archivedAt': null,
                  'createdAt': '2026-12-11T09:00:00.000Z',
                },
              ],
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/v1/personal/transactions' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': {
                'items': [],
                'summary': {'count': 0, 'incomePaise': 0, 'expensePaise': 0, 'netPaise': 0},
              },
              'meta': {'nextCursor': null},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/v1/personal/transactions' && req.method == 'POST') {
          expect(req.headers['Idempotency-Key'], 'idem-flutter-001');
          expect(req.headers['Origin'], 'hisaab://app');
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 'ptx_atlas_01',
                'kind': body['kind'],
                'amountPaise': body['amountPaise'],
                'categoryId': body['categoryId'],
                'txnDate': body['txnDate'],
                'note': body['note'],
                'createdAt': '2026-12-11T10:05:00.000Z',
                'updatedAt': '2026-12-11T10:05:00.000Z',
                'deletedAt': null,
              },
              'meta': {},
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/auth/sign-out' && req.method == 'POST') {
          expect(req.headers['Origin'], 'hisaab://app');
          expect(req.headers['cookie'], contains('tok_abc_123'));
          signedIn = false;
          return http.Response(
            jsonEncode({'success': true}),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie': 'better-auth.session_token=; Max-Age=0; Path=/',
            },
          );
        }

        return http.Response(
          jsonEncode({'error': {'code': 'NOT_FOUND', 'message': 'Unexpected route $path'}}),
          404,
        );
      });

      final prefs = await SharedPreferences.getInstance();
      final shadowDb = LocalHisaabDatabase.inMemory();
      final client = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://10.0.2.2:3000',
      );

      late final ApiAuthRepository authRepo;
      final personalRepo = ApiPersonalRepository(
        client: client,
        getCurrentUser: () => authRepo.currentUser,
      );
      authRepo = ApiAuthRepository(
        client: client,
        shadowDb: shadowDb,
        onSessionReady: personalRepo.syncFromServer,
        onSignedOut: personalRepo.clear,
      );

      // 1. Register -> unverified yet, OTP code sent by server
      final reg = await authRepo.register(
        name: 'Priya Sharma',
        email: 'priya@example.com',
        password: 'HisaabStrong#2026',
        phone: '9876543210',
      );
      expect(reg.user.emailVerified, false);
      expect(authRepo.currentUser, isNull);

      // 2. Verify OTP -> cookie captured, /api/v1/me + categories synced
      final verified = await authRepo.verifyEmail(
        email: 'priya@example.com',
        code: '123456',
      );
      expect(verified.user.name, 'Priya Sharma');
      expect(client.hasSessionCookie, true);
      expect(authRepo.listSessions(), hasLength(1));
      expect(personalRepo.listCategories(), hasLength(1));

      // 3. Create transaction -> Idempotency-Key & cached immediately
      final tx = await personalRepo.createTransaction(
        kind: TransactionKind.expense,
        amountPaise: 24500,
        categoryId: 'cat_sys_food',
        txnDate: '2026-12-11',
        note: 'Masala dosa',
        idempotencyKey: 'idem-flutter-001',
      );
      expect(tx.id, 'ptx_atlas_01');
      expect(personalRepo.listTransactions(), hasLength(1));
      expect(personalRepo.getMonthSummary('2026-12').expensePaise, 24500);

      // 4. Logout clears cookie, shadow user, and caches
      await authRepo.logout();
      expect(client.hasSessionCookie, false);
      expect(authRepo.currentUser, isNull);
      expect(seenRequests, isNotEmpty);
      expect(
        () => personalRepo.listTransactions(),
        throwsA(isA<AppException>().having((e) => e.code, 'code', AppErrorCode.unauthenticated)),
      );
    });

    test('hydrates groups, expenses, settlement plan, invites, notifications & reports across M3/M5/M6/M7/M8 APIs', () async {
      final user = UserProfile(
        id: '675a00000000000000000001',
        name: 'Aarav Mehta',
        email: 'aarav@example.com',
        emailVerified: true,
        passwordHash: '',
        timezone: 'Asia/Kolkata',
        theme: AppThemePreference.light,
        currency: 'INR',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
      );

      var hasExpense = false;
      var hasSettlement = false;
      var settlementConfirmed = false;
      var clearedPending = false;
      var unread = 1;

      Map<String, dynamic> groupDto() => {
            'id': 'grp_01',
            'name': 'Goa Trip',
            'type': 'trip',
            'emoji': '✈️',
            'description': 'Beach trip',
            'currency': 'INR',
            'status': 'active',
            'startsOn': null,
            'endsOn': null,
            'createdById': user.id,
            'createdAt': '2026-12-10T10:00:00.000Z',
            'updatedAt': '2026-12-10T10:00:00.000Z',
          };

      final ownerMemberDto = {
        'id': 'gm_owner',
        'groupId': 'grp_01',
        'userId': user.id,
        'isPlaceholder': false,
        'displayName': 'Aarav Mehta',
        'role': 'owner',
        'status': 'active',
        'joinedAt': '2026-12-10T10:00:00.000Z',
        'leftAt': null,
      };
      final vikramMemberDto = {
        'id': 'gm_vikram',
        'groupId': 'grp_01',
        'userId': null,
        'isPlaceholder': true,
        'displayName': 'Vikram',
        'role': 'member',
        'status': 'active',
        'joinedAt': '2026-12-10T10:00:01.000Z',
        'leftAt': null,
      };

      http.Response utf8Json(Object body, [int status = 200]) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }

      final mockHttp = MockClient((req) async {
        final path = req.url.path;

        if (path == '/api/v1/categories') {
          return utf8Json({
            'data': [
              {
                'id': 'cat_food',
                'isSystem': true,
                'kind': 'expense',
                'name': 'Food & Dining',
                'icon': 'utensils',
                'color': '#6741C8',
                'sortOrder': 10,
                'archivedAt': null,
                'createdAt': '2026-12-01T00:00:00.000Z',
              },
            ],
            'meta': {},
          });
        }
        if (path == '/api/v1/personal/transactions') {
          return utf8Json({
            'data': {
              'items': [
                {
                  'id': 'ptx_1',
                  'kind': 'expense',
                  'amountPaise': 20000,
                  'categoryId': 'cat_food',
                  'category': null,
                  'txnDate': '2026-12-12',
                  'note': 'Tea & Snacks',
                  'createdAt': '2026-12-12T10:00:00.000Z',
                  'updatedAt': '2026-12-12T10:00:00.000Z',
                  'deletedAt': null,
                },
              ],
              'summary': {
                'count': 1,
                'incomePaise': 0,
                'expensePaise': 20000,
                'netPaise': -20000,
              },
            },
            'meta': {'nextCursor': null},
          });
        }

        if (path == '/api/v1/groups' && req.method == 'GET') {
          return utf8Json({
            'data': [
              {
                'group': groupDto(),
                'callerMember': ownerMemberDto,
                'members': [ownerMemberDto, vikramMemberDto],
                'totalSpentPaise': hasExpense ? 100000 : 0,
                'callerNetPaise':
                    hasExpense ? (settlementConfirmed ? 0 : 50000) : 0,
              },
            ],
            'meta': {},
          });
        }

        if (path == '/api/v1/groups/grp_01' && req.method == 'GET') {
          return utf8Json({
            'data': {
              'group': groupDto(),
              'callerMember': ownerMemberDto,
              'members': [ownerMemberDto, vikramMemberDto],
              'balances': {
                'groupTotalPaise': hasExpense ? 100000 : 0,
                'outstandingPaise':
                    hasExpense && !settlementConfirmed ? 50000 : 0,
                'members': [],
              },
              'recentActivities': [],
            },
            'meta': {},
          });
        }

        if (path == '/api/v1/groups/grp_01/balances') {
          final ownerNet = hasExpense ? (settlementConfirmed ? 0 : 50000) : 0;
          final vikNet = -ownerNet;
          return http.Response(
            jsonEncode({
              'data': {
                'groupId': 'grp_01',
                'groupTotalPaise': hasExpense ? 100000 : 0,
                'outstandingPaise': ownerNet > 0 ? ownerNet : 0,
                'members': [
                  {
                    'memberId': 'gm_owner',
                    'paidPaise': hasExpense ? 100000 : 0,
                    'owedPaise': hasExpense ? 50000 : 0,
                    'outSettlementPaise': 0,
                    'inSettlementPaise': settlementConfirmed ? 50000 : 0,
                    'netPaise': ownerNet,
                    'contributionPercent': hasExpense ? 100.0 : 0.0,
                  },
                  {
                    'memberId': 'gm_vikram',
                    'paidPaise': 0,
                    'owedPaise': hasExpense ? 50000 : 0,
                    'outSettlementPaise': settlementConfirmed ? 50000 : 0,
                    'inSettlementPaise': 0,
                    'netPaise': vikNet,
                    'contributionPercent': 0.0,
                  },
                ],
                'settlementPlan': ownerNet > 0
                    ? [
                        {
                          'fromMemberId': 'gm_vikram',
                          'toMemberId': 'gm_owner',
                          'amountPaise': 50000,
                        },
                      ]
                    : [],
              },
              'meta': {},
            }),
            200,
          );
        }

        if (path == '/api/v1/groups/grp_01/expenses' && req.method == 'POST') {
          expect(req.headers['idempotency-key'], 'exp-idem-1');
          hasExpense = true;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 'exp_01',
                'groupId': 'grp_01',
                'title': 'Dinner',
                'totalPaise': 100000,
                'splitType': 'equal',
                'categoryId': 'cat_food',
                'category': null,
                'expenseDate': '2026-12-12',
                'note': '',
                'createdById': 'gm_owner',
                'updatedById': null,
                'version': 1,
                'payers': [
                  {'memberId': 'gm_owner', 'paidPaise': 100000},
                ],
                'splits': [
                  {'memberId': 'gm_owner', 'owedPaise': 50000},
                  {'memberId': 'gm_vikram', 'owedPaise': 50000},
                ],
                'createdAt': '2026-12-12T10:00:00.000Z',
                'updatedAt': '2026-12-12T10:00:00.000Z',
                'deletedAt': null,
              },
              'meta': {},
            }),
            201,
          );
        }

        if (path == '/api/v1/groups/grp_01/expenses' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': {
                'items': hasExpense
                    ? [
                        {
                          'id': 'exp_01',
                          'groupId': 'grp_01',
                          'title': 'Dinner',
                          'totalPaise': 100000,
                          'splitType': 'equal',
                          'categoryId': 'cat_food',
                          'category': null,
                          'expenseDate': '2026-12-12',
                          'note': '',
                          'createdById': 'gm_owner',
                          'updatedById': null,
                          'version': 1,
                          'payers': [
                            {'memberId': 'gm_owner', 'paidPaise': 100000},
                          ],
                          'splits': [
                            {'memberId': 'gm_owner', 'owedPaise': 50000},
                            {'memberId': 'gm_vikram', 'owedPaise': 50000},
                          ],
                          'createdAt': '2026-12-12T10:00:00.000Z',
                          'updatedAt': '2026-12-12T10:00:00.000Z',
                          'deletedAt': null,
                        },
                      ]
                    : [],
              },
              'meta': {'nextCursor': null},
            }),
            200,
          );
        }

        if (path == '/api/v1/groups/grp_01/settlements' && req.method == 'POST') {
          expect(req.headers['idempotency-key'], 'stl-idem-1');
          hasSettlement = true;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 'stl_01',
                'groupId': 'grp_01',
                'fromMemberId': 'gm_vikram',
                'toMemberId': 'gm_owner',
                'amountPaise': 50000,
                'note': 'UPI',
                'settledOn': '2026-12-12',
                'status': 'pending',
                'requestedByMemberId': 'gm_owner',
                'createdById': 'gm_owner',
                'createdAt': '2026-12-12T11:00:00.000Z',
                'deletedAt': null,
              },
              'meta': {},
            }),
            201,
          );
        }

        if (path == '/api/v1/groups/grp_01/settlements/stl_01/confirm' &&
            req.method == 'POST') {
          settlementConfirmed = true;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 'stl_01',
                'groupId': 'grp_01',
                'fromMemberId': 'gm_vikram',
                'toMemberId': 'gm_owner',
                'amountPaise': 50000,
                'note': 'UPI',
                'settledOn': '2026-12-12',
                'status': 'completed',
                'requestedByMemberId': 'gm_owner',
                'respondedByMemberId': 'gm_vikram',
                'respondedAt': '2026-12-12T11:05:00.000Z',
                'createdById': 'gm_owner',
                'createdAt': '2026-12-12T11:00:00.000Z',
                'deletedAt': null,
              },
              'meta': {},
            }),
            200,
          );
        }

        if (path == '/api/v1/groups/grp_01/settlements' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': {
                'items': hasSettlement
                    ? [
                        {
                          'id': 'stl_01',
                          'groupId': 'grp_01',
                          'fromMemberId': 'gm_vikram',
                          'toMemberId': 'gm_owner',
                          'amountPaise': 50000,
                          'note': 'UPI',
                          'settledOn': '2026-12-12',
                          'status': settlementConfirmed ? 'completed' : 'pending',
                          'requestedByMemberId': 'gm_owner',
                          'createdById': 'gm_owner',
                          'createdAt': '2026-12-12T11:00:00.000Z',
                          'deletedAt': null,
                        },
                      ]
                    : [],
              },
              'meta': {'nextCursor': null},
            }),
            200,
          );
        }

        if (path == '/api/v1/groups/grp_01/invites' && req.method == 'GET') {
          return http.Response(jsonEncode({'data': [], 'meta': {}}), 200);
        }

        if (path == '/api/v1/groups/grp_01/activity' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': {
                'items': [
                  {
                    'id': 'act_1',
                    'groupId': 'grp_01',
                    'actorMemberId': 'gm_owner',
                    'action': 'group_created',
                    'entityType': 'group',
                    'entityId': 'grp_01',
                    'summary': 'Aarav created Goa Trip',
                    'createdAt': '2026-12-10T10:00:00.000Z',
                  },
                ],
              },
              'meta': {'nextCursor': null},
            }),
            200,
          );
        }

        if (path == '/api/v1/invites/tok_secret_123' && req.method == 'GET') {
          return utf8Json({
            'data': {
              'inviteId': 'inv_1',
              'groupId': 'grp_01',
              'groupName': 'Goa Trip',
              'groupEmoji': '✈️',
              'inviterName': 'Aarav Mehta',
              'activeMemberCount': 2,
              'expiresAt': '2026-12-19T00:00:00.000Z',
              'isExpired': false,
              'isRevoked': false,
              'isUsedUp': false,
              'isUsable': true,
              'isAlreadyMember': false,
              'claimMemberName': null,
              'unclaimedPlaceholders': [
                {'id': 'gm_vikram', 'displayName': 'Vikram'},
              ],
            },
            'meta': {},
          });
        }

        if (path == '/api/v1/invites/tok_secret_123/accept' && req.method == 'POST') {
          return utf8Json({
            'data': {
              'groupId': 'grp_01',
              'memberId': 'gm_vikram',
              'alreadyMember': false,
              'claimedPlaceholder': true,
            },
            'meta': {},
          });
        }

        if (path == '/api/v1/notifications/unread-count' && req.method == 'GET') {
          return utf8Json({
            'data': {
              'unreadCount': unread,
              'totalCount': 1,
              'latestId': 'ntf_1',
            },
            'meta': {},
          });
        }

        if (path == '/api/v1/notifications' && req.method == 'GET') {
          return utf8Json({
            'data': {
              'items': [
                {
                  'id': 'ntf_1',
                  'userId': user.id,
                  'type': 'payment_reminder',
                  'title': 'Balance reminder · Goa Trip',
                  'body': 'Vikram sent a gentle reminder for ₹500.00',
                  'groupId': 'grp_01',
                  'entityType': 'balances',
                  'entityId': 'grp_01',
                  'isUnread': unread > 0,
                  'readAt': unread > 0 ? null : '2026-12-12T12:00:00.000Z',
                  'createdAt': '2026-12-12T11:30:00.000Z',
                },
              ],
              'unreadCount': unread,
            },
            'meta': {'nextCursor': null},
          });
        }

        if (path == '/api/v1/notifications/ntf_1' && req.method == 'DELETE') {
          unread = 0;
          return utf8Json({
            'data': {'deleted': true, 'id': 'ntf_1', 'unreadCount': 0},
            'meta': {},
          });
        }

        if (path == '/api/v1/notifications/ntf_1/read' && req.method == 'POST') {
          unread = 0;
          return utf8Json({
            'data': {
              'notification': {
                'id': 'ntf_1',
                'userId': user.id,
                'type': 'payment_reminder',
                'title': 'Balance reminder · Goa Trip',
                'body': 'Vikram sent a gentle reminder for ₹500.00',
                'groupId': 'grp_01',
                'entityType': 'balances',
                'entityId': 'grp_01',
                'isUnread': false,
                'readAt': '2026-12-12T12:00:00.000Z',
                'createdAt': '2026-12-12T11:30:00.000Z',
              },
              'unreadCount': 0,
            },
            'meta': {},
          });
        }

        return utf8Json({'error': {'code': 'NOT_FOUND', 'message': path}}, 404);
      });

      final prefs = await SharedPreferences.getInstance();
      final client = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://localhost:3000',
      );

      final personalRepo = ApiPersonalRepository(
        client: client,
        getCurrentUser: () => user,
      );
      final groupRepo = ApiGroupRepository(
        client: client,
        getCurrentUser: () => user,
        onClearPendingInvite: () => clearedPending = true,
      );
      final notificationRepo = ApiNotificationRepository(
        client: client,
        getCurrentUser: () => user,
      );
      final reportRepo = ApiReportRepository(
        getCurrentUser: () => user,
        personalRepo: personalRepo,
        groupRepo: groupRepo,
      );

      await Future.wait([
        personalRepo.syncFromServer(),
        groupRepo.syncFromServer(),
        notificationRepo.syncFromServer(),
      ]);

      expect(groupRepo.listGroups(), hasLength(1));
      expect(groupRepo.getGroupDetail('grp_01').activities.first.action, GroupActivityAction.groupCreated);
      expect(notificationRepo.unreadCount(), 1);
      expect(notificationRepo.listNotifications().first.type, NotificationType.paymentReminder);

      // Add group expense & verify balances + settlement plan + report CSV
      await groupRepo.createExpense(
        groupId: 'grp_01',
        title: 'Dinner',
        totalPaise: 100000,
        splitType: SplitType.equal,
        categoryId: 'cat_food',
        expenseDate: '2026-12-12',
        payers: const [ExpensePayer(memberId: 'gm_owner', paidPaise: 100000)],
        splitInputs: const [
          SplitParticipantInput(memberId: 'gm_owner'),
          SplitParticipantInput(memberId: 'gm_vikram'),
        ],
        idempotencyKey: 'exp-idem-1',
      );
      final midDetail = groupRepo.getGroupDetail('grp_01');
      expect(midDetail.expenses, hasLength(1));
      expect(midDetail.settlementPlan, hasLength(1));
      expect(midDetail.settlementPlan.first.amountPaise, 50000);

      final dash = reportRepo.getDashboard('2026-12');
      // 20000 personal expense + 100000 group expense paid by owner = 120000
      expect(dash.monthSummary.expensePaise, 120000);
      expect(dash.monthSummary.incomePaise, 0);
      expect(dash.youAreOwedGroupsPaise, 50000);
      expect(reportRepo.exportGroupCsv('grp_01'), contains('Dinner'));

      // Request settlement -> remains pending and balance/income stay unchanged
      final pendingStl = await groupRepo.recordSettlement(
        groupId: 'grp_01',
        fromMemberId: 'gm_vikram',
        toMemberId: 'gm_owner',
        amountPaise: 50000,
        settledOn: '2026-12-12',
        note: 'UPI',
        idempotencyKey: 'stl-idem-1',
      );
      expect(pendingStl.status, SettlementStatus.pending);
      expect(groupRepo.getGroupDetail('grp_01').settlementPlan, hasLength(1));
      expect(reportRepo.getDashboard('2026-12').monthSummary.incomePaise, 0);

      // Confirm settlement -> balance clears and owner's income increases by 50000
      final completedStl = await groupRepo.confirmSettlement(
        groupId: 'grp_01',
        settlementId: pendingStl.id,
      );
      expect(completedStl.status, SettlementStatus.completed);
      expect(groupRepo.getGroupDetail('grp_01').settlementPlan, isEmpty);
      expect(reportRepo.getDashboard('2026-12').monthSummary.incomePaise, 50000);
      expect(reportRepo.getDashboard('2026-12').monthSummary.expensePaise, 120000);

      // Preview & accept invite clears pending token
      final preview = await groupRepo.fetchInvitePreview('tok_secret_123');
      expect(preview.unclaimedPlaceholders.first.displayName, 'Vikram');
      final joinedGroupId = await groupRepo.acceptInvite(
        rawToken: 'tok_secret_123',
        claimMemberId: 'gm_vikram',
      );
      expect(joinedGroupId, 'grp_01');
      expect(clearedPending, true);

      await notificationRepo.markRead('ntf_1');
      expect(notificationRepo.unreadCount(), 0);
      expect((await notificationRepo.syncIfChanged()).changed, isFalse);
      await notificationRepo.deleteNotification('ntf_1');
      expect(notificationRepo.listNotifications(), isEmpty);
      expect(notificationRepo.unreadCount(), 0);
      expect(reportRepo.exportFullAccountJson(), contains('aarav@example.com'));
    });

    test('normalizes phone numbers, signs up with phone, searches registered user by phone & creates group with memberUserIds', () async {
      expect(PhoneUtils.normalize('98765 43210'), '+919876543210');
      expect(PhoneUtils.normalize('+91-98765-43210'), '+919876543210');
      expect(PhoneUtils.tryNormalize('12345'), isNull);

      String? capturedSignUpPhone;
      String? capturedSignInIdentifier;
      List<dynamic>? capturedMemberUserIds;

      http.Response utf8Json(Object body, [int status = 200]) {
        return http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }

      final actor = UserProfile(
        id: 'usr_bob',
        name: 'Bob',
        email: 'bob@example.com',
        phone: '+919123456789',
        emailVerified: true,
        passwordHash: '',
        timezone: 'Asia/Kolkata',
        theme: AppThemePreference.light,
        currency: 'INR',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
      );

      final mockHttp = MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/auth/sign-up/email' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          capturedSignUpPhone = body['phone'] as String?;
          return utf8Json({
            'token': 'tok',
            'user': {
              'id': actor.id,
              'name': actor.name,
              'email': actor.email,
              'phone': '+91$capturedSignUpPhone',
              'emailVerified': true,
              'createdAt': '2026-12-12T00:00:00.000Z',
              'updatedAt': '2026-12-12T00:00:00.000Z',
            },
          });
        }
        if (path == '/api/auth/sign-in/identifier' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          capturedSignInIdentifier = body['identifier'] as String?;
          return utf8Json({
            'token': 'tok',
            'user': {
              'id': actor.id,
              'name': actor.name,
              'email': actor.email,
              'phone': '+919123456789',
              'emailVerified': true,
              'createdAt': '2026-12-12T00:00:00.000Z',
              'updatedAt': '2026-12-12T00:00:00.000Z',
            },
          });
        }
        if (path == '/api/v1/me' && req.method == 'GET') {
          return utf8Json({
            'data': {
              'id': actor.id,
              'name': actor.name,
              'email': actor.email,
              'phone': '+919123456789',
              'emailVerified': true,
              'timezone': 'Asia/Kolkata',
              'theme': 'light',
              'currency': 'INR',
              'createdAt': '2026-12-12T00:00:00.000Z',
              'updatedAt': '2026-12-12T00:00:00.000Z',
            },
            'meta': {},
          });
        }
        if (path == '/api/v1/me/sessions') {
          return utf8Json({'data': [], 'meta': {}});
        }
        if (path == '/api/v1/users/search' && req.method == 'GET') {
          final phone = req.url.queryParameters['phone'];
          if (phone == '+919876543210') {
            return utf8Json({
              'data': {
                'found': true,
                'isSelf': false,
                'user': {'id': 'usr_alice', 'name': 'Alice Verma'},
              },
              'meta': {},
            });
          }
          return utf8Json({
            'data': {'found': false, 'isSelf': false, 'user': null},
            'meta': {},
          });
        }
        if (path == '/api/v1/groups' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          capturedMemberUserIds = body['memberUserIds'] as List<dynamic>?;
          return utf8Json({
            'data': {
              'group': {
                'id': 'grp_phone_1',
                'name': body['name'],
                'type': 'trip',
                'emoji': '✈️',
                'description': '',
                'currency': 'INR',
                'status': 'active',
                'startsOn': null,
                'endsOn': null,
                'createdById': actor.id,
                'createdAt': '2026-12-12T00:00:00.000Z',
                'updatedAt': '2026-12-12T00:00:00.000Z',
              },
            },
            'meta': {},
          }, 201);
        }
        if (path == '/api/v1/groups/grp_phone_1') {
          return utf8Json({
            'data': {
              'group': {
                'id': 'grp_phone_1',
                'name': 'Roommates',
                'type': 'trip',
                'emoji': '✈️',
                'description': '',
                'currency': 'INR',
                'status': 'active',
                'startsOn': null,
                'endsOn': null,
                'createdById': actor.id,
                'createdAt': '2026-12-12T00:00:00.000Z',
                'updatedAt': '2026-12-12T00:00:00.000Z',
              },
              'callerMember': {
                'id': 'gm_bob',
                'groupId': 'grp_phone_1',
                'userId': actor.id,
                'isPlaceholder': false,
                'displayName': 'Bob',
                'role': 'owner',
                'status': 'active',
                'joinedAt': '2026-12-12T00:00:00.000Z',
                'leftAt': null,
              },
              'members': [
                {
                  'id': 'gm_bob',
                  'groupId': 'grp_phone_1',
                  'userId': actor.id,
                  'isPlaceholder': false,
                  'displayName': 'Bob',
                  'role': 'owner',
                  'status': 'active',
                  'joinedAt': '2026-12-12T00:00:00.000Z',
                  'leftAt': null,
                },
                {
                  'id': 'gm_alice',
                  'groupId': 'grp_phone_1',
                  'userId': 'usr_alice',
                  'isPlaceholder': false,
                  'displayName': 'Alice Verma',
                  'role': 'member',
                  'status': 'active',
                  'joinedAt': '2026-12-12T00:00:01.000Z',
                  'leftAt': null,
                },
              ],
              'balances': {
                'groupTotalPaise': 0,
                'outstandingPaise': 0,
                'members': [],
              },
              'recentActivities': [],
            },
            'meta': {},
          });
        }
        if (path == '/api/v1/groups/grp_phone_1/balances') {
          return utf8Json({
            'data': {
              'groupId': 'grp_phone_1',
              'groupTotalPaise': 0,
              'outstandingPaise': 0,
              'members': [],
              'settlementPlan': [],
            },
            'meta': {},
          });
        }
        if (path == '/api/v1/groups/grp_phone_1/expenses' ||
            path == '/api/v1/groups/grp_phone_1/settlements' ||
            path == '/api/v1/groups/grp_phone_1/activity') {
          return utf8Json({'data': {'items': []}, 'meta': {'nextCursor': null}});
        }
        if (path == '/api/v1/groups/grp_phone_1/invites') {
          return utf8Json({'data': [], 'meta': {}});
        }
        return utf8Json({'error': {'code': 'NOT_FOUND', 'message': path}}, 404);
      });

      final prefs = await SharedPreferences.getInstance();
      final client = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://localhost:3000',
      );
      final authRepo = ApiAuthRepository(
        client: client,
        shadowDb: LocalHisaabDatabase.inMemory(),
      );
      final groupRepo = ApiGroupRepository(
        client: client,
        getCurrentUser: () => authRepo.currentUser,
      );

      // Non-10-digit or empty phone fails cleanly before request
      await expectLater(
        authRepo.register(
          name: 'Bob',
          email: 'bob@example.com',
          password: 'HisaabStrong#2026',
          phone: '91234',
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            contains('10 digits'),
          ),
        ),
      );

      final reg = await authRepo.register(
        name: 'Bob',
        email: 'bob@example.com',
        password: 'HisaabStrong#2026',
        phone: '9123456789',
      );
      expect(capturedSignUpPhone, '9123456789');
      expect(reg.user.phone, '+919123456789');

      // Login with 10-digit phone number routes through /api/auth/sign-in/identifier
      final phoneLogin = await authRepo.login(
        email: '9123456789',
        password: 'HisaabStrong#2026',
      );
      expect(capturedSignInIdentifier, '+919123456789');
      expect(phoneLogin.user.id, 'usr_bob');

      // Outdated server returning 404 on /api/auth/sign-in/identifier surfaces clear guidance
      final staleServerClient = HisaabApiClient(
        prefs: prefs,
        httpClient: MockClient((req) async {
          if (req.url.path == '/api/auth/sign-in/identifier') {
            return http.Response('', 404);
          }
          return utf8Json({'data': {}}, 200);
        }),
        initialBaseUrl: 'http://localhost:3000',
      );
      final staleAuthRepo = ApiAuthRepository(
        client: staleServerClient,
        shadowDb: LocalHisaabDatabase.inMemory(),
      );
      await expectLater(
        staleAuthRepo.login(
          email: '9123456789',
          password: 'HisaabStrong#2026',
        ),
        throwsA(
          isA<AppException>()
              .having((e) => e.code, 'code', AppErrorCode.notFound)
              .having((e) => e.message, 'message', contains('Redeploy the backend')),
        ),
      );

      final matched = await groupRepo.searchUserByPhone('98765 43210');
      expect(matched?.name, 'Alice Verma');
      expect(matched?.id, 'usr_alice');
      expect(await groupRepo.searchUserByPhone('9000000001'), isNull);

      final created = await groupRepo.createGroup(
        name: 'Roommates',
        type: GroupType.trip,
        emoji: '✈️',
        memberUserIds: [matched!.id],
      );
      expect(capturedMemberUserIds, ['usr_alice']);
      final members = groupRepo.getGroupDetail(created.id).members;
      expect(members.any((m) => m.displayName == 'Alice Verma' && !m.isPlaceholder), true);
    });

    test('recovers automatically when saved SharedPreferences server URL is unreachable', () async {
      SharedPreferences.setMockInitialValues({
        'hisaab_api_base_url_v1': 'http://10.0.0.0:3000',
      });
      final prefs = await SharedPreferences.getInstance();

      final mockHttp = MockClient((req) async {
        if (req.url.host == '10.0.0.0') {
          throw http.ClientException('Connection timed out', req.url);
        }
        if (req.url.host == 'localhost' && req.url.path == '/api/v1/health') {
          return http.Response(
            jsonEncode({'data': {'status': 'ok'}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'error': {'code': 'NOT_FOUND', 'message': req.url.path}}),
          404,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = HisaabApiClient(prefs: prefs, httpClient: mockHttp);
      expect(await client.checkHealth(), true);
      expect(client.baseUrl, 'http://localhost:3000');
      expect(prefs.getString('hisaab_api_base_url_v1'), isNull);
    });

    test('uses single-request /groups/sync and /groups/:id/sync plus debounced warmUp', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final requestedPaths = <String>[];
      var healthCalls = 0;

      final sampleSnap = {
        'group': {
          'id': 'grp_fast_1',
          'name': 'Fast Group',
          'type': 'trip',
          'emoji': '⚡',
          'description': '',
          'currency': 'INR',
          'status': 'active',
          'startsOn': null,
          'endsOn': null,
          'createdById': 'usr_bob',
          'createdAt': '2026-12-15T10:00:00.000Z',
          'updatedAt': '2026-12-15T10:00:00.000Z',
        },
        'callerMember': {
          'id': 'gm_bob',
          'groupId': 'grp_fast_1',
          'userId': 'usr_bob',
          'isPlaceholder': false,
          'displayName': 'Bob',
          'role': 'owner',
          'status': 'active',
          'joinedAt': '2026-12-15T10:00:00.000Z',
          'leftAt': null,
        },
        'members': [
          {
            'id': 'gm_bob',
            'groupId': 'grp_fast_1',
            'userId': 'usr_bob',
            'isPlaceholder': false,
            'displayName': 'Bob',
            'role': 'owner',
            'status': 'active',
            'joinedAt': '2026-12-15T10:00:00.000Z',
            'leftAt': null,
          },
        ],
        'balances': {
          'groupTotalPaise': 0,
          'outstandingPaise': 0,
          'members': [
            {
              'memberId': 'gm_bob',
              'paidPaise': 0,
              'owedPaise': 0,
              'outSettlementPaise': 0,
              'inSettlementPaise': 0,
              'netPaise': 0,
              'contributionPercent': 0,
            },
          ],
          'settlementPlan': [],
        },
        'expenses': [],
        'settlements': [],
        'invites': [],
        'activities': [],
      };

      final mockHttp = MockClient((req) async {
        requestedPaths.add(req.url.path);
        if (req.url.path == '/api/v1/health') {
          healthCalls++;
          return http.Response(
            jsonEncode({'data': {'status': 'ok'}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/v1/groups/sync') {
          return http.Response(
            jsonEncode({'data': [sampleSnap], 'meta': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path == '/api/v1/groups/grp_fast_1/sync') {
          return http.Response(
            jsonEncode({'data': sampleSnap, 'meta': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'error': {'code': 'NOT_FOUND', 'message': req.url.path}}),
          404,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://localhost:3000',
      );
      final now = DateTime.now().toUtc();
      final user = UserProfile(
        id: 'usr_bob',
        name: 'Bob',
        email: 'bob@example.com',
        emailVerified: true,
        passwordHash: '',
        timezone: 'Asia/Kolkata',
        theme: AppThemePreference.light,
        currency: 'INR',
        createdAt: now,
        updatedAt: now,
      );
      final groupRepo = ApiGroupRepository(
        client: client,
        getCurrentUser: () => user,
      );

      await Future.wait([client.warmUp(), client.warmUp()]);
      expect(healthCalls, 1);

      await groupRepo.syncFromServer();
      expect(groupRepo.listGroups(), hasLength(1));
      expect(groupRepo.getGroupDetail('grp_fast_1').group.name, 'Fast Group');
      expect(requestedPaths, ['/api/v1/health', '/api/v1/groups/sync']);

      await groupRepo.refreshGroup('grp_fast_1');
      expect(requestedPaths, [
        '/api/v1/health',
        '/api/v1/groups/sync',
        '/api/v1/groups/grp_fast_1/sync',
      ]);
    });

    test('loads API_BASE_URL, API_ORIGIN, and API_TIMEOUT_SECONDS from flutter_dotenv', () async {
      dotenv.loadFromString(
        envString: '''
API_BASE_URL=http://192.168.1.50:4000/
API_ORIGIN=hisaab://custom-origin
API_TIMEOUT_SECONDS=25
APP_ENV=staging
''',
      );
      addTearDown(dotenv.clean);

      expect(AppEnv.apiBaseUrl, 'http://192.168.1.50:4000/');
      expect(AppEnv.apiOrigin, 'hisaab://custom-origin');
      expect(AppEnv.apiTimeout, const Duration(seconds: 25));
      expect(AppEnv.appEnv, 'staging');

      String? seenOrigin;
      Uri? seenUri;
      final mockHttp = MockClient((req) async {
        seenOrigin = req.headers['Origin'];
        seenUri = req.url;
        return http.Response(
          jsonEncode({'data': {'status': 'ok'}}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final client = HisaabApiClient(httpClient: mockHttp);
      expect(client.baseUrl, 'http://192.168.1.50:4000');
      expect(await client.checkHealth(), true);
      expect(seenUri.toString(), 'http://192.168.1.50:4000/api/v1/health');
      expect(seenOrigin, 'hisaab://custom-origin');
    });

    test('persists user, personal, groups & notifications to LocalApiCache and restores immediately', () async {
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalApiCache(prefs);

      final userJson = {
        'id': 'usr_cache_1',
        'name': 'Riya Sharma',
        'email': 'riya@example.com',
        'phone': '+919999888877',
        'emailVerified': true,
        'timezone': 'Asia/Kolkata',
        'theme': 'light',
        'currency': 'INR',
        'createdAt': '2026-12-10T10:00:00.000Z',
        'updatedAt': '2026-12-10T10:00:00.000Z',
      };

      final mockHttp = MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/auth/sign-in/email' && req.method == 'POST') {
          return http.Response(
            jsonEncode({'token': 't1'}),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie': 'better-auth.session_token=tok_cache_1; Path=/',
            },
          );
        }
        if (path == '/api/v1/me') {
          return http.Response(
            jsonEncode({'data': userJson, 'meta': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/me/sessions') {
          return http.Response(
            jsonEncode({'data': [], 'meta': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/categories') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'cat_food',
                  'isSystem': true,
                  'kind': 'expense',
                  'name': 'Food & Dining',
                  'icon': 'restaurant',
                  'color': '#FF6B4A',
                  'sortOrder': 1,
                  'createdAt': '2026-12-10T10:00:00.000Z',
                },
              ],
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/personal/transactions') {
          return http.Response(
            jsonEncode({
              'data': {
                'items': [
                  {
                    'id': 'ptx_cache_1',
                    'kind': 'expense',
                    'amountPaise': 15000,
                    'categoryId': 'cat_food',
                    'txnDate': '2026-12-14',
                    'note': 'Coffee',
                    'createdAt': '2026-12-14T08:00:00.000Z',
                    'updatedAt': '2026-12-14T08:00:00.000Z',
                  },
                ],
              },
              'meta': {'nextCursor': null},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/groups') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'group': {
                    'id': 'grp_cache_1',
                    'name': 'Coorg Trip',
                    'type': 'trip',
                    'emoji': '☕',
                    'description': '',
                    'currency': 'INR',
                    'status': 'active',
                    'createdById': 'usr_cache_1',
                    'createdAt': '2026-12-10T10:00:00.000Z',
                    'updatedAt': '2026-12-14T08:00:00.000Z',
                  },
                  'callerMember': {
                    'id': 'gm_1',
                    'groupId': 'grp_cache_1',
                    'userId': 'usr_cache_1',
                    'displayName': 'Riya Sharma',
                    'role': 'owner',
                    'status': 'active',
                    'joinedAt': '2026-12-10T10:00:00.000Z',
                  },
                  'members': [
                    {
                      'id': 'gm_1',
                      'groupId': 'grp_cache_1',
                      'userId': 'usr_cache_1',
                      'displayName': 'Riya Sharma',
                      'role': 'owner',
                      'status': 'active',
                      'joinedAt': '2026-12-10T10:00:00.000Z',
                    },
                  ],
                  'totalSpentPaise': 0,
                  'callerNetPaise': 0,
                },
              ],
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/groups/grp_cache_1') {
          return http.Response(
            jsonEncode({
              'data': {
                'group': {
                  'id': 'grp_cache_1',
                  'name': 'Coorg Trip',
                  'type': 'trip',
                  'emoji': '☕',
                  'description': '',
                  'currency': 'INR',
                  'status': 'active',
                  'createdById': 'usr_cache_1',
                  'createdAt': '2026-12-10T10:00:00.000Z',
                  'updatedAt': '2026-12-14T08:00:00.000Z',
                },
                'callerMember': {
                  'id': 'gm_1',
                  'groupId': 'grp_cache_1',
                  'userId': 'usr_cache_1',
                  'displayName': 'Riya Sharma',
                  'role': 'owner',
                  'status': 'active',
                  'joinedAt': '2026-12-10T10:00:00.000Z',
                },
                'members': [
                  {
                    'id': 'gm_1',
                    'groupId': 'grp_cache_1',
                    'userId': 'usr_cache_1',
                    'displayName': 'Riya Sharma',
                    'role': 'owner',
                    'status': 'active',
                    'joinedAt': '2026-12-10T10:00:00.000Z',
                  },
                ],
              },
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/groups/grp_cache_1/balances') {
          return http.Response(
            jsonEncode({
              'data': {
                'groupTotalPaise': 0,
                'outstandingPaise': 0,
                'members': [
                  {
                    'memberId': 'gm_1',
                    'paidPaise': 0,
                    'owedPaise': 0,
                    'outSettlementPaise': 0,
                    'inSettlementPaise': 0,
                    'netPaise': 0,
                    'contributionPercent': 0.0,
                  },
                ],
                'settlementPlan': [],
              },
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/groups/grp_cache_1/expenses' ||
            path == '/api/v1/groups/grp_cache_1/settlements' ||
            path == '/api/v1/groups/grp_cache_1/activity') {
          return http.Response(
            jsonEncode({'data': {'items': []}, 'meta': {'nextCursor': null}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/groups/grp_cache_1/invites') {
          return http.Response(
            jsonEncode({'data': [], 'meta': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/notifications') {
          return http.Response(
            jsonEncode({
              'data': {
                'unreadCount': 1,
                'items': [
                  {
                    'id': 'ntf_cache_1',
                    'userId': 'usr_cache_1',
                    'type': 'expense_added',
                    'title': 'New expense',
                    'body': 'Coffee added',
                    'readAt': null,
                    'createdAt': '2026-12-14T08:00:00.000Z',
                  },
                ],
              },
              'meta': {'nextCursor': null},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/auth/sign-out') {
          return http.Response(
            jsonEncode({'success': true}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'error': {'message': 'Not found'}}), 404);
      });

      final client1 = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://localhost:3000',
      );
      late final ApiAuthRepository auth1;
      final personal1 = ApiPersonalRepository(
        client: client1,
        getCurrentUser: () => auth1.currentUser,
        cache: cache,
      );
      final group1 = ApiGroupRepository(
        client: client1,
        getCurrentUser: () => auth1.currentUser,
        cache: cache,
      );
      final notif1 = ApiNotificationRepository(
        client: client1,
        getCurrentUser: () => auth1.currentUser,
        cache: cache,
      );
      auth1 = ApiAuthRepository(
        client: client1,
        shadowDb: LocalHisaabDatabase.inMemory(),
        cache: cache,
        onSessionReady: () => Future.wait([
          personal1.syncFromServer(),
          group1.syncFromServer(),
          notif1.syncFromServer(),
        ]),
      );

      await auth1.login(email: 'riya@example.com', password: 'Password@123');

      // Simulate cold app restart while offline (network throws if called)
      final offlineHttp = MockClient(
        (_) async => throw http.ClientException('Offline'),
      );
      final client2 = HisaabApiClient(
        prefs: prefs,
        httpClient: offlineHttp,
        initialBaseUrl: 'http://localhost:3000',
      );
      late final ApiAuthRepository auth2;
      final personal2 = ApiPersonalRepository(
        client: client2,
        getCurrentUser: () => auth2.currentUser,
        cache: cache,
      );
      final group2 = ApiGroupRepository(
        client: client2,
        getCurrentUser: () => auth2.currentUser,
        cache: cache,
      );
      final notif2 = ApiNotificationRepository(
        client: client2,
        getCurrentUser: () => auth2.currentUser,
        cache: cache,
      );
      auth2 = ApiAuthRepository(
        client: client2,
        shadowDb: LocalHisaabDatabase.inMemory(),
        cache: cache,
        onCacheRestored: () {
          personal2.loadFromCache();
          group2.loadFromCache();
          notif2.loadFromCache();
        },
        onSignedOut: () {
          personal2.clear();
          group2.clear();
          notif2.clear();
        },
      );

      final restoredUser = await auth2.restoreSession(fastCacheBoot: true);
      expect(restoredUser?.name, 'Riya Sharma');
      expect(personal2.listTransactions().first.note, 'Coffee');
      expect(group2.listGroups().first.group.name, 'Coorg Trip');
      expect(group2.getGroupDetail('grp_cache_1').group.name, 'Coorg Trip');
      expect(notif2.unreadCount(), 1);
      expect(notif2.listNotifications().first.title, 'New expense');

      await auth2.logout();
      expect(cache.loadUser(), isNull);
      expect(cache.loadPersonal('usr_cache_1'), isNull);
      expect(cache.loadGroups('usr_cache_1'), isNull);
      expect(cache.loadNotifications('usr_cache_1'), isNull);
    });

    test('ApiGroupRepository supports direct 1-to-1 split creation, latestExpenseTitle & kind filtering', () async {
      SharedPreferences.setMockInitialValues({
        'hisaab_api_cookies_v1': jsonEncode({
          'better-auth.session_token': 'dir_tok',
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalApiCache(prefs);
      Map<String, dynamic>? lastCreateBody;

      const userDto = {
        'id': 'usr_dir_1',
        'name': 'Shivam Singh',
        'email': 'shivam@example.com',
        'emailVerified': true,
        'timezone': 'Asia/Kolkata',
        'theme': 'light',
        'currency': 'INR',
        'createdAt': '2026-12-17T10:00:00.000Z',
        'updatedAt': '2026-12-17T10:00:00.000Z',
      };
      const directGroupDto = {
        'id': 'grp_dir_1',
        'kind': 'direct',
        'name': 'Shivam Singh & Ananya Sharma',
        'type': 'friends',
        'emoji': '💬',
        'description': '',
        'currency': 'INR',
        'status': 'active',
        'startsOn': null,
        'endsOn': null,
        'createdById': 'usr_dir_1',
        'createdAt': '2026-12-17T10:00:00.000Z',
        'updatedAt': '2026-12-17T11:00:00.000Z',
      };
      const m1Dto = {
        'id': 'gm_dir_1',
        'groupId': 'grp_dir_1',
        'userId': 'usr_dir_1',
        'displayName': 'Shivam Singh',
        'role': 'owner',
        'status': 'active',
        'joinedAt': '2026-12-17T10:00:00.000Z',
        'leftAt': null,
      };
      const m2Dto = {
        'id': 'gm_dir_2',
        'groupId': 'grp_dir_1',
        'userId': 'usr_dir_2',
        'displayName': 'Ananya Sharma',
        'role': 'member',
        'status': 'active',
        'joinedAt': '2026-12-17T10:00:01.000Z',
        'leftAt': null,
      };

      final mockHttp = MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/v1/me' && req.method == 'GET') {
          return http.Response(
            jsonEncode({'data': userDto, 'meta': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/groups' && req.method == 'POST') {
          lastCreateBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'group': directGroupDto,
                'callerMember': m1Dto,
                'members': [m1Dto, m2Dto],
                'balances': {
                  'groupTotalPaise': 0,
                  'outstandingPaise': 0,
                  'members': [],
                },
                'recentActivities': [],
              },
              'meta': {},
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        if (path == '/api/v1/groups/grp_dir_1/sync' && req.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': {
                'group': directGroupDto,
                'callerMember': m1Dto,
                'members': [m1Dto, m2Dto],
                'balances': {
                  'groupTotalPaise': 90000,
                  'outstandingPaise': 45000,
                  'members': [
                    {
                      'memberId': 'gm_dir_1',
                      'paidPaise': 90000,
                      'owedPaise': 45000,
                      'outSettlementPaise': 0,
                      'inSettlementPaise': 0,
                      'netPaise': 45000,
                      'contributionPercent': 100.0,
                    },
                    {
                      'memberId': 'gm_dir_2',
                      'paidPaise': 0,
                      'owedPaise': 45000,
                      'outSettlementPaise': 0,
                      'inSettlementPaise': 0,
                      'netPaise': -45000,
                      'contributionPercent': 0.0,
                    },
                  ],
                  'settlementPlan': [],
                },
                'expenses': [
                  {
                    'id': 'exp_dir_1',
                    'groupId': 'grp_dir_1',
                    'title': 'Movie tickets & snacks',
                    'totalPaise': 90000,
                    'splitType': 'equal',
                    'categoryId': 'cat_entertainment',
                    'expenseDate': '2026-12-17',
                    'note': '',
                    'createdById': 'gm_dir_1',
                    'updatedById': null,
                    'version': 1,
                    'payers': [
                      {'memberId': 'gm_dir_1', 'paidPaise': 90000},
                    ],
                    'splits': [
                      {'memberId': 'gm_dir_1', 'owedPaise': 45000},
                      {'memberId': 'gm_dir_2', 'owedPaise': 45000},
                    ],
                    'editCount': 1,
                    'editHistory': [
                      {
                        'version': 2,
                        'editedByMemberId': 'gm_dir_2',
                        'editedByName': 'Ananya Sharma',
                        'editedAt': '2026-12-17T10:35:00.000Z',
                        'changes': [
                          {
                            'field': 'title',
                            'label': 'Title',
                            'fromValue': 'Movie tickets',
                            'toValue': 'Movie tickets & snacks',
                          },
                        ],
                      },
                    ],
                    'createdAt': '2026-12-17T10:30:00.000Z',
                    'updatedAt': '2026-12-17T10:35:00.000Z',
                    'deletedAt': null,
                  },
                ],
                'settlements': [
                  {
                    'id': 'stl_dir_1',
                    'groupId': 'grp_dir_1',
                    'fromMemberId': 'gm_dir_2',
                    'toMemberId': 'gm_dir_1',
                    'amountPaise': 45000,
                    'note': 'UPI',
                    'rejectionReason': 'Wrong screenshot',
                    'settledOn': '2026-12-17',
                    'status': 'rejected',
                    'requestedByMemberId': 'gm_dir_2',
                    'respondedByMemberId': 'gm_dir_1',
                    'respondedAt': '2026-12-17T10:40:00.000Z',
                    'createdById': 'gm_dir_2',
                    'createdAt': '2026-12-17T10:38:00.000Z',
                    'updatedAt': '2026-12-17T10:40:00.000Z',
                    'deletedAt': null,
                  },
                ],
                'invites': [],
                'activities': [],
              },
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(jsonEncode({'error': {'message': 'Not found'}}), 404);
      });

      final client = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://localhost:3000',
      );
      final auth = ApiAuthRepository(
        client: client,
        shadowDb: LocalHisaabDatabase.inMemory(),
        cache: cache,
      );
      await auth.restoreSession();

      final groupRepo = ApiGroupRepository(
        client: client,
        getCurrentUser: () => auth.currentUser,
        cache: cache,
      );
      final created = await groupRepo.createGroup(
        kind: GroupKind.direct,
        name: '',
        type: GroupType.friends,
        emoji: '💬',
        memberUserIds: const ['usr_dir_2'],
      );
      expect(lastCreateBody?['kind'], 'direct');
      expect(created.isDirect, isTrue);

      final directItems = groupRepo.listGroups(kind: GroupKind.direct);
      expect(directItems, hasLength(1));
      expect(directItems.first.displayTitle, 'Ananya Sharma');
      expect(directItems.first.peerInitials, 'AS');
      expect(
        directItems.first.latestExpenseTitle,
        'Movie tickets & snacks',
      );
      expect(directItems.first.callerNetPaise, 45000);
      expect(groupRepo.listGroups(kind: GroupKind.group), isEmpty);

      final hydrated = groupRepo.getGroupDetail('grp_dir_1');
      expect(hydrated.isOneToOne, isTrue);
      expect(hydrated.expenses.first.editCount, 1);
      expect(hydrated.expenses.first.editHistory.first.editedByName, 'Ananya Sharma');
      expect(hydrated.expenses.first.editHistory.first.changes.first.toValue, 'Movie tickets & snacks');
      expect(hydrated.settlements.first.rejectionReason, 'Wrong screenshot');
    });

    test('supports guest lookup, guest creation, custom contact rename & GROUP_DELETED 410 decoding', () async {
      SharedPreferences.setMockInitialValues({
        'hisaab_api_cookies_v1': jsonEncode({
          'better-auth.session_token': 'gst_tok',
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalApiCache(prefs);
      Map<String, dynamic>? capturedCreateBody;
      Map<String, dynamic>? capturedRenameBody;

      final mockHttp = MockClient((req) async {
        final path = req.url.path;
        if (path == '/api/v1/me') {
          return http.Response(
            jsonEncode({
              'data': {
                'id': 'usr_shivam',
                'name': 'Shivam Verma',
                'email': 'shivam@example.com',
                'phone': '+919810000001',
                'emailVerified': true,
                'timezone': 'Asia/Kolkata',
                'theme': 'light',
                'currency': 'INR',
                'createdAt': '2026-12-10T00:00:00.000Z',
                'updatedAt': '2026-12-10T00:00:00.000Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path == '/api/v1/users/search') {
          return http.Response(
            jsonEncode({
              'data': {
                'found': false,
                'isSelf': false,
                'user': null,
                'guest': {
                  'id': 'gst_1',
                  'defaultName': 'Rahul Sharma',
                  'phoneMasked': '98••••55',
                },
                'savedContactName': 'Rahul Office',
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path == '/api/v1/groups' && req.method == 'POST') {
          capturedCreateBody =
              jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'group': {
                  'id': 'grp_gst_1',
                  'kind': 'group',
                  'name': 'Office Trip',
                  'type': 'trip',
                  'emoji': '✈️',
                  'description': '',
                  'currency': 'INR',
                  'status': 'active',
                  'createdById': 'usr_shivam',
                  'createdAt': '2026-12-14T10:00:00.000Z',
                  'updatedAt': '2026-12-14T10:00:00.000Z',
                  'deletedAt': null,
                  'deletedByName': null,
                },
              },
            }),
            201,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path == '/api/v1/groups/grp_gst_1/sync') {
          return http.Response(
            jsonEncode({
              'data': {
                'group': {
                  'id': 'grp_gst_1',
                  'kind': 'group',
                  'name': 'Office Trip',
                  'type': 'trip',
                  'emoji': '✈️',
                  'description': '',
                  'currency': 'INR',
                  'status': 'deleted',
                  'createdById': 'usr_other',
                  'createdAt': '2026-12-14T10:00:00.000Z',
                  'updatedAt': '2026-12-14T11:00:00.000Z',
                  'deletedAt': '2026-12-14T11:00:00.000Z',
                  'deletedByName': 'Amit Owner',
                },
                'callerMember': {
                  'id': 'gm_1',
                  'groupId': 'grp_gst_1',
                  'userId': 'usr_shivam',
                  'displayName': 'Shivam Verma',
                  'role': 'member',
                  'status': 'active',
                  'joinedAt': '2026-12-14T10:00:00.000Z',
                },
                'members': [
                  {
                    'id': 'gm_1',
                    'groupId': 'grp_gst_1',
                    'userId': 'usr_shivam',
                    'displayName': 'Shivam Verma',
                    'role': 'member',
                    'status': 'active',
                    'joinedAt': '2026-12-14T10:00:00.000Z',
                  },
                  {
                    'id': 'gm_2',
                    'groupId': 'grp_gst_1',
                    'userId': null,
                    'isGuest': true,
                    'guestPhoneMasked': '98••••55',
                    'hasCustomName': true,
                    'displayName': 'Rahul Office',
                    'role': 'member',
                    'status': 'active',
                    'joinedAt': '2026-12-14T10:00:01.000Z',
                  },
                ],
                'balances': {
                  'groupTotalPaise': 0,
                  'outstandingPaise': 0,
                  'members': [],
                  'settlementPlan': [],
                },
                'expenses': [],
                'settlements': [],
                'invites': [],
                'activities': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path == '/api/v1/groups/grp_gst_1/members/gm_2/contact-name' &&
            req.method == 'PUT') {
          capturedRenameBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 'gm_2',
                'groupId': 'grp_gst_1',
                'userId': null,
                'isGuest': true,
                'guestPhoneMasked': '98••••55',
                'hasCustomName': true,
                'displayName': 'Rahul Desk',
                'role': 'member',
                'status': 'active',
                'joinedAt': '2026-12-14T10:00:01.000Z',
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (path == '/api/v1/groups/grp_gst_1/expenses' &&
            req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'GROUP_DELETED',
                'message': 'This group was deleted by its owner.',
              },
            }),
            410,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(
          jsonEncode({'data': const <dynamic>[]}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final client = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://localhost:3000',
      );
      final auth = ApiAuthRepository(
        client: client,
        shadowDb: LocalHisaabDatabase.inMemory(),
        cache: cache,
      );
      await auth.restoreSession();

      final groupRepo = ApiGroupRepository(
        client: client,
        getCurrentUser: () => auth.currentUser,
        cache: cache,
      );

      final lookup = await groupRepo.lookupPhoneParticipant('9822334455');
      expect(lookup.user, isNull);
      expect(lookup.guest?.defaultName, 'Rahul Sharma');
      expect(lookup.savedContactName, 'Rahul Office');

      await groupRepo.createGroup(
        name: 'Office Trip',
        type: GroupType.trip,
        emoji: '✈️',
        guestMembers: const [
          GuestMemberInput(name: 'Rahul Office', phone: '+919822334455'),
        ],
      );
      expect(capturedCreateBody?['guestMembers'], [
        {'name': 'Rahul Office', 'phone': '+919822334455'},
      ]);

      final detail = groupRepo.getGroupDetail('grp_gst_1');
      expect(detail.group.status, GroupStatus.deleted);
      expect(detail.group.deletedByName, 'Amit Owner');
      final guestMem = detail.members.firstWhere((m) => m.isGuest);
      expect(guestMem.displayName, 'Rahul Office');
      expect(guestMem.hasCustomName, isTrue);

      final updatedMem = await groupRepo.updateMemberContactName(
        groupId: 'grp_gst_1',
        memberId: 'gm_2',
        name: 'Rahul Desk',
      );
      expect(capturedRenameBody?['name'], 'Rahul Desk');
      expect(updatedMem.displayName, 'Rahul Desk');

      await expectLater(
        () => groupRepo.createExpense(
          groupId: 'grp_gst_1',
          title: 'Tea',
          totalPaise: 5000,
          splitType: SplitType.equal,
          categoryId: 'cat_food',
          expenseDate: '2026-12-14',
          payers: const [ExpensePayer(memberId: 'gm_1', paidPaise: 5000)],
          splitInputs: const [SplitParticipantInput(memberId: 'gm_1')],
          idempotencyKey: 'k-del',
        ),
        throwsA(
          isA<AppException>()
              .having((e) => e.code, 'code', AppErrorCode.groupDeleted),
        ),
      );
    });

    test(
        'auto-refreshes expired access session with single-flight lock and resets password by phone or email',
        () async {
      var refreshCalls = 0;
      var accessCookieValue = 'tok_expired';
      var refreshCookieValue = 'ref_1';
      String? capturedResetReqIdentifier;
      String? capturedResetConfirmIdentifier;
      String? capturedResetConfirmOtp;

      final mockHttp = MockClient((req) async {
        final path = req.url.path;

        if (path == '/api/auth/refresh' && req.method == 'POST') {
          refreshCalls++;
          expect(req.headers['cookie'], contains('hisaab.refresh_token=$refreshCookieValue'));
          accessCookieValue = 'tok_fresh_2';
          refreshCookieValue = 'ref_2';
          return http.Response(
            jsonEncode({'status': true}),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie':
                  'better-auth.session_token=$accessCookieValue; Max-Age=900; Path=/; HttpOnly; SameSite=Lax, '
                      'hisaab.refresh_token=$refreshCookieValue; Max-Age=2592000; Path=/; HttpOnly; SameSite=Lax',
            },
          );
        }

        if (path == '/api/v1/me' && req.method == 'GET') {
          final cookie = req.headers['cookie'] ?? '';
          if (!cookie.contains('better-auth.session_token=tok_fresh_2')) {
            return http.Response(
              jsonEncode({
                'error': {'code': 'UNAUTHENTICATED', 'message': 'Expired'}
              }),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'data': {
                'id': '675a00000000000000000001',
                'name': 'Shivam Verma',
                'email': 'shivam@example.com',
                'phone': '+919876543210',
                'emailVerified': true,
                'timezone': 'Asia/Kolkata',
                'theme': 'light',
                'currency': 'INR',
                'createdAt': '2026-12-11T10:00:00.000Z',
                'updatedAt': '2026-12-11T10:00:00.000Z',
              },
              'meta': {},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/v1/categories' && req.method == 'GET') {
          final cookie = req.headers['cookie'] ?? '';
          if (!cookie.contains('better-auth.session_token=tok_fresh_2')) {
            return http.Response(
              jsonEncode({
                'error': {'code': 'UNAUTHENTICATED', 'message': 'Expired'}
              }),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'data': [], 'meta': {}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/auth/password-reset/request' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          capturedResetReqIdentifier = body['identifier'] as String?;
          return http.Response(
            jsonEncode({'success': true}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (path == '/api/auth/password-reset/confirm' && req.method == 'POST') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          capturedResetConfirmIdentifier = body['identifier'] as String?;
          capturedResetConfirmOtp = body['otp'] as String?;
          return http.Response(
            jsonEncode({'success': true}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response(
          jsonEncode({
            'error': {'code': 'NOT_FOUND', 'message': 'Unexpected route $path'}
          }),
          404,
        );
      });

      SharedPreferences.setMockInitialValues({
        'hisaab_api_cookies_v1': jsonEncode({
          'better-auth.session_token': accessCookieValue,
          'hisaab.refresh_token': refreshCookieValue,
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final shadowDb = LocalHisaabDatabase.inMemory();
      final client = HisaabApiClient(
        prefs: prefs,
        httpClient: mockHttp,
        initialBaseUrl: 'http://localhost:3000',
      );
      expect(client.hasRefreshToken, isTrue);
      expect(client.hasSessionCookie, isTrue);

      // Two concurrent 401 requests trigger only ONE /api/auth/refresh rotation.
      final results = await Future.wait([
        client.getJson('/api/v1/me'),
        client.getJson('/api/v1/categories'),
      ]);
      expect(refreshCalls, 1);
      expect((results[0]['data'] as Map<String, dynamic>)['name'], 'Shivam Verma');

      final auth = ApiAuthRepository(
        client: client,
        shadowDb: shadowDb,
        cache: LocalApiCache(prefs),
      );

      await auth.requestPasswordReset('9876543210');
      expect(capturedResetReqIdentifier, '+919876543210');

      await auth.resetPassword(
        email: '9876543210',
        code: '000000',
        newPassword: 'UpdatedStrongPassword#2026',
      );
      expect(capturedResetConfirmIdentifier, '+919876543210');
      expect(capturedResetConfirmOtp, '000000');

      await auth.requestPasswordReset('Shivam@Example.com');
      expect(capturedResetReqIdentifier, 'shivam@example.com');
    });

    test('decodes large JSON responses via isolate helper and persists per-group Hive snapshots incrementally', () async {
      final tempDir = await Directory.systemTemp.createTemp('hisaab_hive_test_');
      addTearDown(() async {
        await Hive.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      Hive.init(tempDir.path);
      final box = await Hive.openBox<String>('test_cache_box');
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalApiCache(prefs, hiveBox: box);

      final largeItems = List.generate(
        600,
        (i) => {'id': 'item_$i', 'title': 'Expense number $i with details'},
      );
      final largeJson = jsonEncode({'data': {'items': largeItems}, 'meta': {}});
      expect(largeJson.length, greaterThan(16 * 1024));
      final decodedLarge = await HisaabApiClient.decodeJsonResponseObject(largeJson);
      expect((decodedLarge['data'] as Map)['items'], hasLength(600));

      final now = DateTime.utc(2026, 12, 26, 10, 0);
      GroupListItem makeItem(String gid, String name) {
        final member = GroupMember(
          id: 'gm_$gid',
          groupId: gid,
          userId: 'u_hive',
          displayNameSnapshot: 'Shivam',
          role: MemberRole.owner,
          status: MemberStatus.active,
          joinedAt: now,
        );
        final group = Group(
          id: gid,
          name: name,
          type: GroupType.trip,
          emoji: '✈️',
          status: GroupStatus.active,
          createdById: 'u_hive',
          createdAt: now,
          updatedAt: now,
        );
        return GroupListItem(
          group: group,
          callerMember: member,
          members: [member],
          totalSpentPaise: 0,
          callerNetPaise: 0,
        );
      }

      GroupDetailData makeDetail(GroupListItem item) => GroupDetailData(
            group: item.group,
            callerMember: item.callerMember,
            members: item.members,
            expenses: const [],
            settlements: const [],
            balances: const GroupBalancesSummary(
              groupTotalPaise: 0,
              outstandingPaise: 0,
              members: [],
            ),
            settlementPlan: const [],
            invites: const [],
            activities: const [],
          );

      final item1 = makeItem('g1', 'Goa');
      final item2 = makeItem('g2', 'Delhi');
      await cache.saveGroupsAsync(
        'u_hive',
        [item1, item2],
        {'g1': makeDetail(item1), 'g2': makeDetail(item2)},
      );

      final loaded1 = cache.loadGroups('u_hive');
      expect(loaded1?.groupList.map((g) => g.group.id), ['g1', 'g2']);

      final updatedItem2 = makeItem('g2', 'Delhi Updated');
      cache.saveGroupSnapshot('u_hive', updatedItem2, makeDetail(updatedItem2));
      final loaded2 = cache.loadGroups('u_hive');
      expect(
        loaded2?.details['g2']?.group.name,
        'Delhi Updated',
      );
      expect(loaded2?.details['g1']?.group.name, 'Goa');

      cache.removeGroupSnapshot('u_hive', 'g1');
      final loaded3 = cache.loadGroups('u_hive');
      expect(loaded3?.groupList.map((g) => g.group.id), ['g2']);
    });
  });
}
