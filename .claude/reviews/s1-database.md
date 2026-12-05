# S1 review — open notes (severity: note)
- packages/frogkit_db_core/lib/src/transactional_connection.dart:68-71: re-entrancy zone holds only the innermost connection; connA.transaction -> connB.transaction -> connA.execute still deadlocks. Fix: keep a set of held connections in the zone.
- packages/frogkit_db_core/lib/src/transactional_connection.dart:111: callbacks created inside the action (unawaited futures, timers) keep the zone and get TransactionException after commit. Fix: store the active transaction in the zone and check `_active`.
- Process: S1 needed a third review round (round-2 fix introduced a re-entrancy deadlock); exception to the 2-round rule, fixed and re-reviewed clean.
