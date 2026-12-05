# S1 / core review — open notes (severity: note)
- packages/frogkit_db_core/lib/src/transactional_connection.dart `_serial`: a detached callback created inside savepoint A keeps a zone containing `tx`; if it calls `tx.execute` while a later savepoint B holds the queue, it throws instead of queueing. Optional fix: store the holding savepoint in the zone and compare identity.
- Process: S1 needed a third review round, and core hardening a second round (re-entrancy deadlocks introduced by fixes); both fixed and re-reviewed clean.
