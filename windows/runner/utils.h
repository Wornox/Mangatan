#ifndef RUNNER_UTILS_H_
#define RUNNER_UTILS_H_

#include <string>
#include <vector>

// Creates a console for the process, and redirects stdout and stderr to
// it for both the runner and the Flutter library.
void CreateAndAttachConsole();

// Takes a null-terminated wchar_t* encoded in UTF-16 and returns a std::string
// encoded in UTF-8. Returns an empty std::string on failure.
std::string Utf8FromUtf16(const wchar_t* utf16_string);

// Gets the command line arguments passed in as a std::vector<std::string>,
// encoded in UTF-8. Returns an empty std::vector<std::string> on failure.
std::vector<std::string> GetCommandLineArguments();

// Separate from app_links, which accepts only URIs and drops drive paths.
constexpr unsigned long kOpenVideoMessage = 0x4D47564C;
// Whether this is a test build with a profile of its own: own-profile.txt is
// next to the executable. lib/services/preview_profile.dart looks for the same
// file.
bool IsPreviewBuild();

bool IsShellFilePath(const std::string& path);
bool ForwardFileToInstance(const std::string& path);

#endif  // RUNNER_UTILS_H_
