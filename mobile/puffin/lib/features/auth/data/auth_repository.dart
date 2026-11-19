//Creating an account, signing in and signing out. The tokens live in AuthTokens, everything else in LocalDb.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/auth_tokens.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../models/account.dart';

//What login returns, before it is saved
typedef LoginTokens = ({String access, String refresh});

class AuthRepository {
    AuthRepository(this._api, this._db, this._tokens);

    static const _accountKey = 'account';

    final ApiClient _api;
    final LocalDb _db;
    final AuthTokens _tokens;

    //The last student who signed in on this phone
    Account? get account {
        final json = _db.read(Boxes.settings, _accountKey);
        return json == null ? null : Account.fromJson(json as Map<String, dynamic>);
    }

    //The backend doesn't sign the student in when it makes the account, so login() comes next.
    //Only called once the student has ticked the AI notice.
    Future<void> register({required String email, required String password, required String university}) async {
        await _api.post(Endpoints.register, data: {
            'email': Account.normalizeEmail(email),
            'password': password,
            'university': university.trim(),
            'accepted_ai_notice': true,
        });
    }

    Future<LoginTokens> login({required String email, required String password}) async {
        final data = await _api.post(
            Endpoints.login,
            data: {'email': Account.normalizeEmail(email), 'password': password},
        ) as Map<String, dynamic>;
        return (access: data['access'] as String, refresh: data['refresh'] as String);
    }

    //Saving the tokens is what signs the student in, so the router moves on to their courses
    Future<void> startSession(String email, LoginTokens tokens) async {
        final address = Account.normalizeEmail(email);
        if (account?.email != address) await _db.write(Boxes.settings, _accountKey, Account(email: address).toJson());
        await _tokens.save(access: tokens.access, refresh: tokens.refresh);
    }

    //Fills in the university, which login doesn't return
    Future<Account> fetchAccount() async {
        final account = Account.fromJson(await _api.get(Endpoints.me) as Map<String, dynamic>);
        await _db.write(Boxes.settings, _accountKey, account.toJson());
        return account;
    }

    //Only the University can change. The email is what the student signs in with
    Future<Account> updateUniversity(String university) async{
      final data = await _api.patch(Endpoints.me, data: {'university': university.trim()});
      final account = Account.fromJson(data as Map<String, dynamic>);
      await _db.write(Boxes.settings, _accountKey, account.toJson());
      return account;
    }

    //Removes everything saved on the phone, including the login tokens
    Future<void> clearLocalData() async {
        for (final name in Boxes.all) {
            await _db.box(name).clear();
        }
    }

    //Clears the phone first, so the next person to use it starts fresh
    Future<void> signOut() async {
        await clearLocalData();
        await _tokens.clear();
    }
}

final authRepositoryProvider = Provider<AuthRepository>(
    (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(localDbProvider), ref.watch(authTokensProvider)),
);
