//A two-sided revision card for one topic

class Flashcard {
    const Flashcard({required this.id, required this.topicId, required this.front, required this.back});

    final String id;
    final String topicId;
    final String front;
    final String back;

    factory Flashcard.fromJson(Map<String, dynamic> json) => Flashcard(
        id: '${json['id']}',
        topicId: '${json['topic_id']}',
        front: json['front'] as String? ?? '',
        back: json['back'] as String? ?? '',
    );

    Map<String, dynamic> toJson() => {'id': id, 'topic_id': topicId, 'front': front, 'back': back};
}
