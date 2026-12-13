import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'court_screen.dart';

class SavedScreen extends StatelessWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final saved = state.saved;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Text('Saved courts',
                style: TextStyle(
                    color: HF.ink, fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (saved.isEmpty)
              const HFMissingData(
                'Courts you save show up here. Open a court and tap Save.',
              ),
            for (final c in saved)
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    state.select(c);
                    Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => CourtScreen(court: c),
                    ));
                  },
                  child: HFBox(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Icon(
                        c.isIndoor ? Icons.home_work_outlined : Icons.park,
                        color: HF.orange,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name,
                                style: const TextStyle(
                                    color: HF.ink,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.5)),
                            const SizedBox(height: 3),
                            Text(
                              [c.summary, state.distanceLabel(c)]
                                  .whereType<String>()
                                  .join(' · '),
                              style: const TextStyle(
                                  color: HF.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: HF.muted),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
