//Every backend path the app calls, relative to API_URL. Django REST paths end with a slash.

class Endpoints {
    Endpoints._();//private constructor, this class holds only static values

    //Accounts. Only these work without a login token.
    static const register = '/auth/register/';
    static const login = '/auth/login/';
    static const refreshToken = '/auth/refresh/';
    static const me = '/auth/me/';

    static const courses = '/courses/';
    static String course(String courseId) => '/courses/$courseId/';
    static String courseFiles(String courseId) => '/courses/$courseId/files/';
    static String extractTopics(String courseId) => '/courses/$courseId/extract-topics/';

    static String plan(String courseId) => '/courses/$courseId/plan/';

    static String tutor(String courseId) => '/courses/$courseId/tutor/';

    static String quiz(String courseId) => '/courses/$courseId/quiz/';
    static String flashcards(String courseId) => '/courses/$courseId/flashcards/';
    static String answers(String courseId) => '/courses/$courseId/answers/';
    static String markAnswer(String questionId) => '/questions/$questionId/mark/';
}
