//The signed-in student. Saved on the phone, so the app knows whose units it holds even offline.

class Account {
    const Account({required this.email, this.university = ''});

    final String email;
    final String university;

    //The backend trims and lowercases emails, so the app compares them the same way
    static String normalizeEmail(String email) => email.trim().toLowerCase();

    factory Account.fromJson(Map<String, dynamic> json) => Account(
        email: json['email'] as String? ?? '',
        university: json['university'] as String? ?? '',
    );

    Map<String, dynamic> toJson() => {'email': email, 'university': university};
}
