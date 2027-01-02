-- Merge the other phone's database, attached as "other", into this one. Run it in one transaction.
-- Rules: data-model.md. Cases: shared/test-cases/merge.json. Must run on SQLite 3.18 (Android 8): no UPSERT.
-- Android splits this file on semicolons, so none may appear in a comment or a string.

PRAGMA defer_foreign_keys = ON;

-- Editable rows: the later edit wins.

UPDATE member SET (role, name, birthday, avatar_color, pin_hash, recovery_hash, password_hash, sort_order, created_at, updated_at) = (
  SELECT role, name, birthday, avatar_color, pin_hash, recovery_hash, password_hash, sort_order, created_at, updated_at
  FROM other.member o WHERE o.id = member.id
) WHERE EXISTS (SELECT 1 FROM other.member o WHERE o.id = member.id AND o.updated_at > member.updated_at);

UPDATE elder_side SET (parent_id, created_at, updated_at) = (
  SELECT parent_id, created_at, updated_at FROM other.elder_side o WHERE o.elder_id = elder_side.elder_id
) WHERE EXISTS (SELECT 1 FROM other.elder_side o WHERE o.elder_id = elder_side.elder_id AND o.updated_at > elder_side.updated_at);

UPDATE goal SET (child_id, name, target_amount, priority, fill_enabled, created_by, created_at, updated_at) = (
  SELECT child_id, name, target_amount, priority, fill_enabled, created_by, created_at, updated_at
  FROM other.goal o WHERE o.id = goal.id
) WHERE EXISTS (SELECT 1 FROM other.goal o WHERE o.id = goal.id AND o.updated_at > goal.updated_at);

UPDATE allowance_schedule SET (child_id, source_id, amount, period, weekday, month_day, active_from, paused, created_at, updated_at) = (
  SELECT child_id, source_id, amount, period, weekday, month_day, active_from, paused, created_at, updated_at
  FROM other.allowance_schedule o WHERE o.id = allowance_schedule.id
) WHERE EXISTS (SELECT 1 FROM other.allowance_schedule o WHERE o.id = allowance_schedule.id AND o.updated_at > allowance_schedule.updated_at);

UPDATE task SET (batch_id, child_id, title, reward_amount, issuer_id, created_by, created_at, updated_at) = (
  SELECT batch_id, child_id, title, reward_amount, issuer_id, created_by, created_at, updated_at
  FROM other.task o WHERE o.id = task.id
) WHERE EXISTS (SELECT 1 FROM other.task o WHERE o.id = task.id AND o.updated_at > task.updated_at);

UPDATE task_proposal SET (child_id, title, created_at, updated_at) = (
  SELECT child_id, title, created_at, updated_at FROM other.task_proposal o WHERE o.id = task_proposal.id
) WHERE EXISTS (SELECT 1 FROM other.task_proposal o WHERE o.id = task_proposal.id AND o.updated_at > task_proposal.updated_at);

-- A row deleted on either phone stays deleted. The app has no undelete.

UPDATE member SET deleted_at = (SELECT o.deleted_at FROM other.member o WHERE o.id = member.id)
WHERE EXISTS (SELECT 1 FROM other.member o WHERE o.id = member.id AND o.deleted_at < COALESCE(member.deleted_at, '~'));

UPDATE goal SET deleted_at = (SELECT o.deleted_at FROM other.goal o WHERE o.id = goal.id)
WHERE EXISTS (SELECT 1 FROM other.goal o WHERE o.id = goal.id AND o.deleted_at < COALESCE(goal.deleted_at, '~'));

UPDATE allowance_schedule SET deleted_at = (SELECT o.deleted_at FROM other.allowance_schedule o WHERE o.id = allowance_schedule.id)
WHERE EXISTS (SELECT 1 FROM other.allowance_schedule o WHERE o.id = allowance_schedule.id AND o.deleted_at < COALESCE(allowance_schedule.deleted_at, '~'));

UPDATE task SET deleted_at = (SELECT o.deleted_at FROM other.task o WHERE o.id = task.id)
WHERE EXISTS (SELECT 1 FROM other.task o WHERE o.id = task.id AND o.deleted_at < COALESCE(task.deleted_at, '~'));

UPDATE task_proposal SET deleted_at = (SELECT o.deleted_at FROM other.task_proposal o WHERE o.id = task_proposal.id)
WHERE EXISTS (SELECT 1 FROM other.task_proposal o WHERE o.id = task_proposal.id AND o.deleted_at < COALESCE(task_proposal.deleted_at, '~'));

-- Records that are only ever added: when both phones made the same one, the earlier one wins.

UPDATE ledger_entry SET (group_id, child_id, account, kind, amount, occurred_on, source_id, goal_id, note, message, allowance_id, allowance_due, recorded_by, created_at) = (
  SELECT group_id, child_id, account, kind, amount, occurred_on, source_id, goal_id, note, message, allowance_id, allowance_due, recorded_by, created_at
  FROM other.ledger_entry o WHERE o.id = ledger_entry.id
) WHERE EXISTS (SELECT 1 FROM other.ledger_entry o WHERE o.id = ledger_entry.id AND o.created_at < ledger_entry.created_at);

UPDATE ledger_void SET (voided_by, created_at) = (
  SELECT voided_by, created_at FROM other.ledger_void o WHERE o.id = ledger_void.id
) WHERE EXISTS (SELECT 1 FROM other.ledger_void o WHERE o.id = ledger_void.id AND o.created_at < ledger_void.created_at);

UPDATE task_completion SET (verified_by, completed_at) = (
  SELECT verified_by, completed_at FROM other.task_completion o WHERE o.id = task_completion.id
) WHERE EXISTS (SELECT 1 FROM other.task_completion o WHERE o.id = task_completion.id AND o.completed_at < task_completion.completed_at);

-- Rows only the other phone has.

INSERT INTO member(id, role, name, birthday, avatar_color, pin_hash, recovery_hash, password_hash, sort_order, created_at, updated_at, deleted_at)
SELECT id, role, name, birthday, avatar_color, pin_hash, recovery_hash, password_hash, sort_order, created_at, updated_at, deleted_at
FROM other.member WHERE id NOT IN (SELECT id FROM main.member);

INSERT INTO elder_side(elder_id, parent_id, created_at, updated_at)
SELECT elder_id, parent_id, created_at, updated_at FROM other.elder_side WHERE elder_id NOT IN (SELECT elder_id FROM main.elder_side);

INSERT INTO goal(id, child_id, name, target_amount, priority, fill_enabled, created_by, created_at, updated_at, deleted_at)
SELECT id, child_id, name, target_amount, priority, fill_enabled, created_by, created_at, updated_at, deleted_at
FROM other.goal WHERE id NOT IN (SELECT id FROM main.goal);

INSERT INTO allowance_schedule(id, child_id, source_id, amount, period, weekday, month_day, active_from, paused, created_at, updated_at, deleted_at)
SELECT id, child_id, source_id, amount, period, weekday, month_day, active_from, paused, created_at, updated_at, deleted_at
FROM other.allowance_schedule WHERE id NOT IN (SELECT id FROM main.allowance_schedule);

INSERT INTO task(id, batch_id, child_id, title, reward_amount, issuer_id, created_by, created_at, updated_at, deleted_at)
SELECT id, batch_id, child_id, title, reward_amount, issuer_id, created_by, created_at, updated_at, deleted_at
FROM other.task WHERE id NOT IN (SELECT id FROM main.task);

INSERT INTO task_proposal(id, child_id, title, created_at, updated_at, deleted_at)
SELECT id, child_id, title, created_at, updated_at, deleted_at
FROM other.task_proposal WHERE id NOT IN (SELECT id FROM main.task_proposal);

INSERT INTO ledger_entry(id, group_id, child_id, account, kind, amount, occurred_on, source_id, goal_id, note, message, allowance_id, allowance_due, recorded_by, created_at)
SELECT id, group_id, child_id, account, kind, amount, occurred_on, source_id, goal_id, note, message, allowance_id, allowance_due, recorded_by, created_at
FROM other.ledger_entry WHERE id NOT IN (SELECT id FROM main.ledger_entry)
ORDER BY created_at;

INSERT INTO ledger_void(id, group_id, voided_by, created_at)
SELECT id, group_id, voided_by, created_at FROM other.ledger_void WHERE id NOT IN (SELECT id FROM main.ledger_void);

INSERT INTO goal_event(id, goal_id, kind, amount, ledger_group_id, member_id, created_at)
SELECT id, goal_id, kind, amount, ledger_group_id, member_id, created_at
FROM other.goal_event WHERE id NOT IN (SELECT id FROM main.goal_event)
ORDER BY created_at, rowid;

INSERT INTO task_completion(id, task_id, verified_by, ledger_group_id, completed_at)
SELECT id, task_id, verified_by, ledger_group_id, completed_at
FROM other.task_completion WHERE id NOT IN (SELECT id FROM main.task_completion);

-- A new target survives a later edit of another field, because the event keeps it.

UPDATE goal SET target_amount = (
  SELECT e.amount FROM goal_event e WHERE e.goal_id = goal.id AND e.kind = 'target_changed' ORDER BY e.created_at DESC, e.id DESC LIMIT 1
) WHERE id IN (SELECT goal_id FROM goal_event WHERE kind = 'target_changed');

-- A finished task is what was approved and paid, not a later edit from a phone that had not heard.

UPDATE task SET (child_id, title, reward_amount, issuer_id) = (
  SELECT e.child_id, COALESCE(e.note, task.title), e.amount, e.source_id FROM ledger_entry e WHERE e.id = task.id
) WHERE id IN (
  SELECT t.id FROM task t JOIN ledger_entry e ON e.id = t.id
  WHERE e.child_id <> t.child_id OR e.amount <> t.reward_amount OR e.note <> t.title OR e.source_id <> t.issuer_id
);

-- Allowance a phone paid by itself before it heard that the schedule had changed, or had stopped.

UPDATE ledger_entry SET (amount, source_id) = (
  SELECT s.amount, s.source_id FROM allowance_schedule s WHERE s.id = ledger_entry.allowance_id
) WHERE allowance_id IS NOT NULL
  AND created_at > (SELECT s.updated_at FROM allowance_schedule s WHERE s.id = ledger_entry.allowance_id);

INSERT INTO ledger_void(id, group_id, voided_by, created_at)
SELECT e.group_id, e.group_id, s.source_id, COALESCE(s.deleted_at, s.updated_at)
FROM ledger_entry e JOIN allowance_schedule s ON s.id = e.allowance_id
WHERE (s.paused = 1 OR s.deleted_at IS NOT NULL)
  AND e.created_at > COALESCE(s.deleted_at, s.updated_at)
  AND e.group_id NOT IN (SELECT group_id FROM ledger_void);
