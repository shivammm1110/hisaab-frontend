import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../data/repositories.dart';
import '../../../domain/dates.dart';
import '../../../state/providers.dart';
import '../../widgets/common_widgets.dart';

class InvitePreviewScreen extends ConsumerStatefulWidget {
  const InvitePreviewScreen({
    super.key,
    required this.token,
  });

  final String token;

  @override
  ConsumerState<InvitePreviewScreen> createState() =>
      _InvitePreviewScreenState();
}

class _InvitePreviewScreenState extends ConsumerState<InvitePreviewScreen> {
  String? _selectedClaimMemberId;
  bool _joining = false;
  bool _loading = false;
  InvitePreview? _remotePreview;
  Object? _remoteError;
  String? _loadedToken;
  String? _loadedUserId;

  Future<void> _fetchRemotePreview(String token, String? userId) async {
    setState(() {
      _loading = true;
      _remoteError = null;
      _loadedToken = token;
      _loadedUserId = userId;
    });
    try {
      final fetched =
          await ref.read(groupRepoProvider).fetchInvitePreview(token);
      if (mounted && _loadedToken == token) {
        setState(() {
          _remotePreview = fetched;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted && _loadedToken == token) {
        setState(() {
          _remoteError = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(dataRevisionProvider);
    final user = ref.watch(currentUserProvider);
    final groupRepo = ref.watch(groupRepoProvider);

    if (_loadedToken != widget.token || _loadedUserId != user?.id) {
      Future.microtask(() {
        if (mounted) {
          _fetchRemotePreview(widget.token, user?.id);
        }
      });
    }

    InvitePreview? preview = _remotePreview;
    Object? loadError = _remoteError;
    if (preview == null && loadError == null) {
      try {
        preview = groupRepo.previewInvite(widget.token);
      } catch (e) {
        if (!_loading) {
          loadError = e;
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(user == null ? '/' : '/dashboard');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text('Group Invite'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _loading && preview == null
                ? const Center(child: CircularProgressIndicator())
                : loadError != null
                    ? ErrorRetryCard(
                        message: loadError.toString(),
                        onRetry: () =>
                            _fetchRemotePreview(widget.token, user?.id),
                      )
                    : _buildPreviewCard(context, preview!, user != null),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewCard(
    BuildContext context,
    InvitePreview preview,
    bool isSignedIn,
  ) {
    final ext = context.hisaab;
    String? bannerText;
    if (preview.isAlreadyMember) {
      bannerText = 'You are already an active member of this group.';
    } else if (preview.isRevoked) {
      bannerText = 'This invitation link has been revoked.';
    } else if (preview.isExpired) {
      bannerText = 'This invitation link has expired.';
    } else if (preview.isUsedUp) {
      bannerText = 'This invitation link has reached its maximum uses.';
    }

    return SoftCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondary,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Text(
                preview.groupEmoji,
                style: const TextStyle(fontSize: 38),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            preview.groupName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Invited by ${preview.inviterName} · ${preview.activeMemberCount} members',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: ext.mutedText,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Expires ${CalendarDate.formatTimestamp(preview.expiresAt)}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (preview.claimMemberName != null) ...[
            const SizedBox(height: 14),
            Center(
              child: PillBadge(
                icon: Icons.person_pin_rounded,
                label: 'Reserved for "${preview.claimMemberName}"',
              ),
            ),
          ],
          if (bannerText != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: preview.isAlreadyMember
                    ? ext.positiveSurface
                    : ext.warningSurface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                bannerText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: preview.isAlreadyMember
                      ? ext.positiveColor
                      : ext.warningColor,
                ),
              ),
            ),
          ],
          if (isSignedIn &&
              preview.isUsable &&
              !preview.isAlreadyMember &&
              preview.claimMemberName == null &&
              preview.unclaimedPlaceholders.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Already listed in this group? Claim your placeholder:',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              initialValue: _selectedClaimMemberId,
              decoration: const InputDecoration(
                labelText: 'Join as',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Join as new member'),
                ),
                for (final m in preview.unclaimedPlaceholders)
                  DropdownMenuItem<String?>(
                    value: m.id,
                    child: Text('Claim "${m.displayName}" (name-only)'),
                  ),
              ],
              onChanged: (val) => setState(() => _selectedClaimMemberId = val),
            ),
          ],
          const SizedBox(height: 24),
          if (preview.isAlreadyMember)
            FilledButton(
              onPressed: () => context.go('/groups/${preview.groupId}'),
              child: const Text('Open group'),
            )
          else if (!preview.isUsable)
            OutlinedButton(
              onPressed: () => context.go(isSignedIn ? '/dashboard' : '/'),
              child: Text(isSignedIn ? 'Go to dashboard' : 'Back to home'),
            )
          else if (!isSignedIn) ...[
            FilledButton(
              onPressed: () {
                ref.read(authRepoProvider).setPendingInviteToken(widget.token);
                context.go('/login');
              },
              child: const Text('Sign in to join group'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () {
                ref.read(authRepoProvider).setPendingInviteToken(widget.token);
                context.go('/register');
              },
              child: const Text('Create an account to join'),
            ),
          ] else
            FilledButton(
              onPressed: _joining ? null : _joinGroup,
              child: _joining
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Join group'),
            ),
          const SizedBox(height: 12),
          Text(
            'Group expenses and member identities stay hidden until you join.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<void> _joinGroup() async {
    setState(() => _joining = true);
    try {
      final groupId = await ref.read(groupRepoProvider).acceptInvite(
            rawToken: widget.token,
            claimMemberId: _selectedClaimMemberId,
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) {
        showAppMessage(context, 'Welcome to the group!');
        context.go('/groups/$groupId');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }
}
