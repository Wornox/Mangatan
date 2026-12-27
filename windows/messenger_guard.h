#ifndef MESSENGER_GUARD_H_
#define MESSENGER_GUARD_H_

// Included ahead of every source of Flutter's plugin wrapper (see
// windows/CMakeLists.txt).
//
// When the window closes, Flutter detaches its messenger from the engine and
// only then destroys the plugins. A plugin that unregisters its channel in its
// destructor, as desktop_webview_window does, makes flutter_windows.dll read
// through a null engine, and the app crashes on exit. Without an engine there
// is nothing to unregister from or send to, so these calls do nothing then.

#include <flutter_messenger.h>

inline bool GuardedMessengerSend(FlutterDesktopMessengerRef messenger,
                                 const char* channel,
                                 const uint8_t* message,
                                 const size_t message_size) {
  return FlutterDesktopMessengerIsAvailable(messenger) &&
         FlutterDesktopMessengerSend(messenger, channel, message, message_size);
}

inline bool GuardedMessengerSendWithReply(
    FlutterDesktopMessengerRef messenger,
    const char* channel,
    const uint8_t* message,
    const size_t message_size,
    const FlutterDesktopBinaryReply reply,
    void* user_data) {
  return FlutterDesktopMessengerIsAvailable(messenger) &&
         FlutterDesktopMessengerSendWithReply(messenger, channel, message,
                                              message_size, reply, user_data);
}

inline void GuardedMessengerSetCallback(FlutterDesktopMessengerRef messenger,
                                        const char* channel,
                                        FlutterDesktopMessageCallback callback,
                                        void* user_data) {
  if (FlutterDesktopMessengerIsAvailable(messenger)) {
    FlutterDesktopMessengerSetCallback(messenger, channel, callback, user_data);
  }
}

#define FlutterDesktopMessengerSend GuardedMessengerSend
#define FlutterDesktopMessengerSendWithReply GuardedMessengerSendWithReply
#define FlutterDesktopMessengerSetCallback GuardedMessengerSetCallback

#endif  // MESSENGER_GUARD_H_
