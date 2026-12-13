package io.github.friesi23.mhabit

// Intentionally empty.
//
// This file used to hold a NotificationListenerService. That Android
// permission can only be granted for ALL notifications on the phone (it cannot
// be limited to the app's own), so it was removed: the app no longer asks for
// "Notification access" at all. Sticky reminders work without it (Loop-style
// delete callback). The file is kept only because a patch zip cannot delete
// files; it can be deleted from the repository safely.
