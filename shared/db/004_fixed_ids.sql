-- Cacao schema version 4: a record two phones can both make for the same thing has an id that names that thing.
-- allowance: '<schedule id>:<due date>', task reward and completion: the task id, void: the group it voids.

CREATE INDEX task_completion_group ON task_completion(ledger_group_id);

UPDATE ledger_void SET group_id = (
  SELECT e.allowance_id || ':' || e.allowance_due FROM ledger_entry e WHERE e.group_id = ledger_void.group_id
) WHERE group_id IN (SELECT group_id FROM ledger_entry WHERE allowance_id IS NOT NULL);

UPDATE ledger_entry SET
  id = allowance_id || ':' || allowance_due,
  group_id = allowance_id || ':' || allowance_due
WHERE allowance_id IS NOT NULL;

UPDATE ledger_void SET group_id = (
  SELECT c.task_id FROM task_completion c WHERE c.ledger_group_id = ledger_void.group_id
) WHERE group_id IN (SELECT ledger_group_id FROM task_completion);

UPDATE ledger_entry SET
  id = (SELECT c.task_id FROM task_completion c WHERE c.ledger_group_id = ledger_entry.group_id),
  group_id = (SELECT c.task_id FROM task_completion c WHERE c.ledger_group_id = ledger_entry.group_id)
WHERE group_id IN (SELECT ledger_group_id FROM task_completion);

DROP INDEX task_completion_group;

UPDATE task_completion SET id = task_id, ledger_group_id = task_id;

UPDATE ledger_void SET id = group_id;
