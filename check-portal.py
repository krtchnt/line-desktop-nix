"""Stands in for a desktop that switches between light and dark on SIGUSR1."""

import asyncio, signal
from dbus_fast import Variant
from dbus_fast.aio import MessageBus
from dbus_fast.service import ServiceInterface, dbus_method, dbus_signal

N, K = "org.freedesktop.appearance", "color-scheme"


class Settings(ServiceInterface):
    dark = 0

    @dbus_method()
    def ReadOne(self, namespace: "s", key: "s") -> "v":
        return Variant("u", self.dark)

    @dbus_signal()
    def SettingChanged(self) -> "ssv":
        return [N, K, Variant("u", self.dark)]


async def main():
    bus = await MessageBus().connect()
    s = Settings("org.freedesktop.portal.Settings")
    bus.export("/org/freedesktop/portal/desktop", s)
    await bus.request_name("org.freedesktop.portal.Desktop")

    def flip():
        s.dark ^= 1
        s.SettingChanged()

    asyncio.get_running_loop().add_signal_handler(signal.SIGUSR1, flip)
    await asyncio.Event().wait()


asyncio.run(main())
