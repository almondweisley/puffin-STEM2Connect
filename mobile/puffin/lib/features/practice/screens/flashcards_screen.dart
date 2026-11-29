//Revision flashcards for a unit, saved on the phone so they work offline

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/widgets/empty_state.dart';
import '../../courses/providers/courses_provider.dart';
import '../models/flashcard.dart';
import '../providers/practice_provider.dart';

class FlashcardsScreen extends ConsumerStatefulWidget {
    const FlashcardsScreen({super.key, required this.courseId});

    final String courseId;

    @override
    ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
    final _pages = PageController();
    String? _topicId;
    int _page = 0;
    bool _flipped = false;

    @override
    void dispose() {
        _pages.dispose();
        super.dispose();
    }

    void _filter(String? topicId) {
        setState(() {
            _topicId = topicId;
            _page = 0;
            _flipped = false;
        });
        if (_pages.hasClients) _pages.jumpToPage(0);
    }

    @override
    Widget build(BuildContext context) {
        final cards = ref.watch(flashcardsProvider(widget.courseId));
        return Scaffold(
            appBar: AppBar(title: const Text('Flashcards')),
            body: cards.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: "Couldn't load flashcards",
                    message: describeError(error),
                    actions: [
                        FilledButton(
                            onPressed: () => ref.invalidate(flashcardsProvider(widget.courseId)),
                            child: const Text('Try again'),
                        ),
                    ],
                ),
                data: (cards) => cards.isEmpty
                    ? const EmptyState(
                        icon: Icons.style_outlined,
                        title: 'No flashcards yet',
                        message: 'Each practice question you answer becomes a flashcard, '
                            'with the question on the front and the marking guide on the back.',
                    )
                    : _deck(context, cards),
            ),
        );
    }

    Widget _deck(BuildContext context, List<Flashcard> all) {
        final course = ref.watch(courseProvider(widget.courseId));
        final topicIds = {for (final card in all) card.topicId};
        final cards = [
            for (final card in all)
                if (_topicId == null || card.topicId == _topicId) card,
        ];
        return Column(
            children: [
                SizedBox(
                    height: 56,
                    child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        children: [
                            Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: ChoiceChip(
                                    label: const Text('All'),
                                    selected: _topicId == null,
                                    onSelected: (_) => _filter(null),
                                ),
                            ),
                            for (final topicId in topicIds)
                                Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: ChoiceChip(
                                        label: Text(course?.topic(topicId)?.title ?? 'Topic'),
                                        selected: _topicId == topicId,
                                        onSelected: (_) => _filter(topicId),
                                    ),
                                ),
                        ],
                    ),
                ),
                Expanded(
                    child: PageView.builder(
                        controller: _pages,
                        itemCount: cards.length,
                        onPageChanged: (page) => setState(() {
                            _page = page;
                            _flipped = false;
                        }),
                        itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.all(24),
                            child: _FlipCard(
                                card: cards[index],
                                flipped: index == _page && _flipped,
                                onTap: () => setState(() => _flipped = !_flipped),
                            ),
                        ),
                    ),
                ),
                Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Text('${_page + 1} of ${cards.length} · Tap a card to turn it over, swipe for the next'),
                ),
            ],
        );
    }
}

class _FlipCard extends StatelessWidget {
    const _FlipCard({required this.card, required this.flipped, required this.onTap});

    final Flashcard card;
    final bool flipped;
    final VoidCallback onTap;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        return GestureDetector(
            onTap: onTap,
            child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
                child: Card(
                    key: ValueKey(flipped),
                    color: flipped ? colors.secondaryContainer : colors.surfaceContainerHigh,
                    child: SizedBox.expand(
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                    Text(flipped ? 'Answer' : 'Question', style: theme.textTheme.labelLarge),
                                    const SizedBox(height: 16),
                                    Text(
                                        flipped ? card.back : card.front,
                                        style: theme.textTheme.headlineSmall,
                                        textAlign: TextAlign.center,
                                    ),
                                ],
                            ),
                        ),
                    ),
                ),
            ),
        );
    }
}
