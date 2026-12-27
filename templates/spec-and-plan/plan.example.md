# Plan: snooze a reminder

Spec: `spec.example.md`. Verify: `make verify` (Go tests, `flutter analyze`, `flutter test`).

## Before starting

- `make verify` passes on `main` at the commit this branch starts from.
- Open questions: Tomorrow 9:00 uses the default, fixed 9:00. Analytics event ships off.
- Assumptions: the server stores reminders in `reminders` and a scheduler sends them; the app also schedules local notifications. Checked in `server/reminders/scheduler.go` and `app/lib/notifications/`.

## Steps

### 1. Store the snooze time

- Files: `server/db/migrations/0042_reminder_snooze.sql`, `server/reminders/model.go`, `server/reminders/model_test.go`
- Change: add nullable `snoozed_until` (UTC) to `reminders`, with up and down migrations.
- Check: migration runs up, down, up on a fresh database; `go test ./server/reminders/ -run SnoozedUntil` saves and reloads the column.
- Covers: none (storage for steps 2 and 3)

### 2. Snooze endpoints

- Files: `server/reminders/snooze.go`, `server/reminders/handler.go`, `server/reminders/snooze_test.go`
- Change: `POST /reminders/{id}/snooze` with `{"snoozed_until": "<RFC 3339>"}`; the app computes the time, so an offline snooze sent later keeps it. Rejects a past time with 400 and a completed or deleted task with 409. `DELETE /reminders/{id}/snooze` cancels it.
- Check: `go test ./server/reminders/ -run Snooze` passes, with cases for a valid time, a past time, 409, a second snooze replacing the first, and cancel.
- Covers: 3, 4, 6

### 3. Scheduler sends snoozed reminders

- Files: `server/reminders/scheduler.go`, `server/reminders/scheduler_test.go`, `server/sync/events.go`
- Change: send at `snoozed_until` when set; skip completed or deleted tasks; emit `reminder.snoozed` and `reminder.snooze_cancelled` sync events to the user's devices.
- Check: `go test ./server/reminders/ -run Scheduler` with a fake clock: snooze, advance past the time, exactly one send; complete the task while snoozed, no send; cancel, no send.
- Covers: 5, edge case 1

### 4. Snooze from the notification

- Files: `app/lib/notifications/reminder_actions.dart`, `app/lib/reminders/snooze_service.dart`, `app/test/reminders/snooze_service_test.dart`
- Change: add the three actions; compute the snooze time in local time; reschedule the local notification; send it to the server, queued while offline.
- Check: `flutter test test/reminders/snooze_service_test.dart` covers each option, 00:00 to 06:00, a time zone change, a DST day, and the offline queue. Manual on one iPhone and one Android phone, with the app force-quit and airplane mode on: snooze 10 minutes, the notification comes 10 minutes later; airplane mode off, the server has the snooze.
- Covers: 1, 2, 7, edge cases 2, 3, 4

### 5. Sync the snooze across devices

- Files: `app/lib/sync/reminder_events.dart`, `app/test/sync/reminder_events_test.dart`
- Change: on `reminder.snoozed`, cancel the original local notification and schedule the snoozed one; on `reminder.snooze_cancelled`, cancel both.
- Check: `flutter test test/sync/reminder_events_test.dart`. Manual, two phones on one account: snooze on one, each phone shows one notification at the new time.
- Covers: 4, 5

### 6. Show and cancel the snooze

- Files: `app/lib/tasks/task_detail.dart`, `app/lib/reminders/reminder_banner.dart`, `app/test/tasks/task_detail_test.dart`, `app/test/reminders/reminder_banner_test.dart`
- Change: task detail shows the snoozed time and Cancel snooze; the web banner offers the three options; a snooze past the due date shows the task as overdue.
- Check: `flutter test test/tasks/task_detail_test.dart test/reminders/reminder_banner_test.dart`. Manual on web: snooze from the banner, reload, the label is still there.
- Covers: 4, 8, edge case 5

Order: 1, 2, 3 in sequence. 4 needs 2. 5 needs 3 and 4. 6 needs 4; 5 and 6 can run in parallel.

## Leave alone

- Due dates and the task edit flow.
- Reminders on shared tasks.

## Risks

- A phone shows two notifications when local and server schedules disagree. Caught by: step 5 manual check. Fallback: snoozed reminders come from server push only.
- Android 12+ delays the alarm without the exact-alarm permission; an iOS action tapped while the app is force-quit gets only seconds of background time. Caught by: step 4 manual check. Fallback: the action opens the app to finish the snooze.

## Release

- Order: migration, then server, then app.
- Older app versions: no Snooze action; they ignore the new sync events and may still fire the original reminder.
- Roll back: release the app without the actions; the server endpoints and column stay unused.

## Done

- Every acceptance criterion and edge case has a passing test or a recorded manual check.
- `make verify` passes.
- Live: on a phone, snooze a real reminder for 10 minutes, and it fires once, 10 minutes later.
