# Spec: snooze a reminder

## Problem

A task reminder can only be opened or dismissed. 34% of reminders are
dismissed without the task being opened, and in support tickets users say they
dismiss reminders they cannot act on yet, then forget the task.

## Users

People with timed reminders on their own tasks, on iOS, Android and web.

## Goals

- Snooze a reminder in one tap from the notification.
- A snoozed reminder fires once at the new time on every signed-in device.
- Reminders dismissed without opening: from 34% to under 25% four weeks after release.

## Non-goals

- Custom snooze times.
- Changing the task's due date.
- Reminders on tasks shared with other people.

## Acceptance criteria

1. On iOS and Android, a reminder notification has a Snooze action with three options: 10 minutes, 1 hour, Tomorrow 9:00.
2. Choosing an option clears the notification and schedules the reminder 10 minutes from now, 1 hour from now, or at 9:00 the next day in the user's local time zone.
3. Snoozing does not change the task's due date.
4. Until it fires, task detail shows "Reminder snoozed until <time>" and a Cancel snooze button. Cancel snooze removes the reminder on every device; the due date stays.
5. After a snooze, no online device fires the original reminder, and each fires the snoozed one exactly once. A device that was offline drops the original when it next syncs.
6. A reminder can be snoozed again any number of times; the latest snooze replaces the earlier one.
7. On mobile with no network, the snoozed reminder still fires at the new time, and the snooze reaches the server once the network is back.
8. On web, the in-app reminder banner offers the same three options.

## Edge cases

1. Task completed or deleted while snoozed: the reminder never fires.
2. Snooze between 00:00 and 06:00: the third option reads "This morning 9:00" and fires that day.
3. Time zone change while snoozed: 10 minutes and 1 hour stay 10 and 60 real minutes; Tomorrow 9:00 keeps the time chosen at snooze.
4. Daylight saving change: 1 hour is 60 real minutes; Tomorrow 9:00 is 9:00 on the wall clock, not 24 hours later.
5. Snooze time after the due date: allowed; the reminder shows the task as overdue.

## Open questions

- Should Tomorrow 9:00 follow the user's start-of-day setting? Owner: product. Needed before: plan step 4. Default: fixed 9:00.
- Does the snooze analytics event need new consent? Owner: privacy review. Needed before: release. Default: event stays off.
