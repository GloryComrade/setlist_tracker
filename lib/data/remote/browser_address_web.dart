import 'package:web/web.dart' as web;

/// Leaves the app for [url] in the same tab (the sign-in page comes back).
void openInThisTab(String url) => web.window.location.assign(url);

/// Changes the address bar without reloading or adding a history entry.
void replaceAddress(String url) =>
    web.window.history.replaceState(null, '', url);

const _ticketKey = 'st.signin';

/// Remembers, in this browser only, the sign-in that is about to leave.
void saveSignInTicket(String ticket) =>
    web.window.localStorage.setItem(_ticketKey, ticket);

/// The remembered sign-in, once. Null when this browser didn't start one.
String? takeSignInTicket() {
  try {
    final ticket = web.window.localStorage.getItem(_ticketKey);
    web.window.localStorage.removeItem(_ticketKey);
    return ticket;
  } catch (_) {
    return null; // Storage is blocked.
  }
}
