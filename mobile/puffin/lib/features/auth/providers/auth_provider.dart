//Who is signed in. Signing in resets every screen's state, so nothing from an earlier session shows up.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../courses/providers/courses_provider.dart';
import '../../planner/providers/planner_provider.dart';
import '../../practice/providers/practice_provider.dart';
import '../../tutor/providers/tutor_provider.dart';
import '../data/auth_repository.dart';
import '../models/account.dart';

class AuthController extends Notifier<Account?> {
    AuthRepository get _repo => ref.read(authRepositoryProvider);

    @override
    Account? build() => _repo.account;

    Future<void> signIn({required String email, required String password}) async {
        final tokens = await _repo.login(email: email, password: password);
        //Another student's units and answers must not show up for this one.
        //The same student signing in again keeps what is saved, including answers not yet synced.
        if (_repo.account?.email != Account.normalizeEmail(email)) await _repo.clearLocalData();
        _resetStudyState();
        await _repo.startSession(email, tokens);
        state = _repo.account;
        unawaited(loadAccount());
    }

    Future<void> signUp({required String email, required String password, required String university}) async {
        await _repo.register(email: email, password: password, university: university);
        await signIn(email: email, password: password);
    }

    Future<void> signOut() async {
        await _repo.signOut();
        state = null;
    }

    //Gets the latest copy from the server, e.g. a university changed on another phone
    Future<void> loadAccount() async {
        try {
            final account = await _repo.fetchAccount();
            if (ref.mounted) state = account;
        } catch (_) {
            //Offline, so the profile keeps showing the copy saved on the phone
        }
    }

    Future<void> updateUniversity(String university) async {
        final account = await _repo.updateUniversity(university);
        if (ref.mounted) state = account;
    }

    //Screens keep their data in memory, so they start again from what is now saved on the phone
    void _resetStudyState() {
        ref
            ..invalidate(coursesProvider)
            ..invalidate(activeCourseIdProvider)
            ..invalidate(planProvider)
            ..invalidate(planProgressProvider)
            ..invalidate(answersProvider)
            ..invalidate(flashcardsProvider)
            ..invalidate(tutorChatProvider)
            ..invalidate(hintFirstProvider);
    }
}

final authProvider = NotifierProvider<AuthController, Account?>(AuthController.new);
