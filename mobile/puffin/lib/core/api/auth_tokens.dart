//The login tokens from the backend, kept on the phone so the student stays signed in.
//The access token goes with every request and lasts an hour. The refresh token gets a new one and lasts 7 days.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/local_db.dart';

//A ChangeNotifier so the router can send the student to the sign-in screen as soon as they are signed out
class AuthTokens extends ChangeNotifier {
    AuthTokens(this._db);

    static const _accessKey = 'access_token';
    static const _refreshKey = 'refresh_token';

    final LocalDb _db;

    String? get access => _db.read(Boxes.settings, _accessKey) as String?;
    String? get refresh => _db.read(Boxes.settings, _refreshKey) as String?;

    bool get signedIn => refresh != null;

    //Renewing only gives a new access token, so the refresh token is optional
    Future<void> save({required String access, String? refresh}) async {
        await _db.write(Boxes.settings, _accessKey, access);
        if (refresh != null) await _db.write(Boxes.settings, _refreshKey, refresh);
        notifyListeners();
    }

    Future<void> clear() async {
        await _db.delete(Boxes.settings, _accessKey);
        await _db.delete(Boxes.settings, _refreshKey);
        notifyListeners();
    }
}

final authTokensProvider = Provider<AuthTokens>((ref) {
    final tokens = AuthTokens(ref.watch(localDbProvider));
    ref.onDispose(tokens.dispose);
    return tokens;
});
