# Flutter App Shell

This directory will hold the Flutter desktop application.

The first shipped UI should stay close to the product doc:

- chat box first
- projects second
- recent conversations third
- pending approvals and running tasks always visible

The app is intentionally split by feature from the start:

- `lib/app`: application shell
- `lib/features/home`: first-screen contract
- `lib/shared`: reusable widgets
