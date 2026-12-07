# TrackIt

TrackIt is a mobile app for splitting shared expenses in Indian rupees (₹). Whether you’re sharing rent with roommates or taking a trip with friends, you can record who paid, decide how to split each bill, and see who owes whom.

## Features

- **Accounts and profiles.** Create an account, sign in with an email address or username and password, or use Google Sign-In when configured. Edit your name, username, or UPI ID, set or change your password, recover access through an emailed reset link, sign out, or delete your account.
- **Group overview.** Create a group or open a recent one to see its member count, total spending, and your balance. Search and browse the full list of your groups.
- **Invitations.** Invite someone by username or email, or copy a group invite link to share. Accept or decline direct invitations, or open a copied link to preview and join a group.
- **Group management.** View members, rename a group, or leave it. Owners can remove members, delete the group, and choose whether members can rename it or invite others. When an owner leaves a group with members remaining, another member takes ownership.
- **Expense splitting.** Add, edit, or delete an expense. Enter a description and amount, choose who paid, and split the bill equally among everyone, equally among selected members, or by an exact amount per person.
- **Balances and settlements.** See who owes whom. Switch to simplified debts when fewer payments can settle the group. Record a full or partial payment and edit or delete a settlement you took part in.
- **UPI payment details.** When the recipient has saved a UPI ID, copy it or generate a QR code for the amount you want to pay. After paying, record the settlement in TrackIt to update the group’s balances.
- **Group history.** Browse dated expense and settlement entries, see who paid and how much, and search expenses by description.

## Tech stack

| Area | Technology |
| --- | --- |
| Mobile app | Flutter and Dart, with Android and iOS projects |
| User interface | Flutter Material widgets and the `material_ui` package |
| API client | Dart’s `dart:io` `HttpClient` for requests to the TrackIt API |
| Authentication and storage | Cookie-based sessions, `google_sign_in` for Google authentication, and `flutter_secure_storage` for session persistence |
| Payments and formatting | `qr_flutter` for UPI payment QR codes and `intl` for date and currency formatting |
| Testing and linting | `flutter_test` and `flutter_lints` |
