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
    static String courseTopics(String courseId) => '/courses/$courseId/topics/';
    //Replaces every topic, so topic ids change each time
    static String extractTopics(String courseId) => '/courses/$courseId/extract-topics/';

    //Uploaded files. The list holds every unit's files; each file says which course it belongs to.
    static const documents = '/documents/';
    static String document(String documentId) => '/documents/$documentId/';

    static String plan(String courseId) => '/courses/$courseId/plan/';

    //Answers from the unit's notes, or gives a hint instead in hint mode
    static String tutor(String courseId) => '/courses/$courseId/ask/';

    //Writes new questions on one topic, from the notes and in the style of the past papers
    static String practiceQuestions(String courseId) => '/courses/$courseId/practice/generate/';
    //Marks an answer. Each question can be answered once, and the marking guide comes back with the mark.
    static String answerQuestion(String questionId) => '/practice/questions/$questionId/answer/';
}
