/*
 * set-theme 0|1: tell Windows programs to be dark or light, as its settings do.
 *
 * Writing the registry alone would only reach programs started afterwards.
 */
#include <windows.h>

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, PWSTR arguments,
                    int show) {
  DWORD light = arguments[0] != L'0';
  LSTATUS status;

  (void)instance, (void)previous, (void)show;
  status = RegSetKeyValueW(
      HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
      L"AppsUseLightTheme", REG_DWORD, &light, sizeof(light));
  if (status)
    return status;
  SendMessageTimeoutW(HWND_BROADCAST, WM_SETTINGCHANGE, 0,
                      (LPARAM)L"ImmersiveColorSet", SMTO_ABORTIFHUNG, 1000,
                      NULL);
  return 0;
}
