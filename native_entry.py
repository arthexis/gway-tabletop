"""Session check for the native Windows package only. No service or background thread."""
import os


def session_state():
    import ctypes as c
    from ctypes import wintypes as w
    if c.sizeof(c.c_void_p) != 8:
        return "unknown"
    # WTS_CURRENT_SESSION, WTSSessionInfoEx. The Level 1 union has 8-byte
    # alignment on Win64 and starts with SessionId, SessionState, SessionFlags.
    data, size = c.c_void_p(), w.DWORD()
    try:
        api = c.WinDLL("wtsapi32", use_last_error=True)
        if not api.WTSQuerySessionInformationW(None, w.DWORD(-1), 25,
                                               c.byref(data), c.byref(size)):
            return "unknown"
        try:
            if not data.value or size.value < 20:
                return "unknown"
            level, _, session, state, flags = (w.DWORD*5).from_address(data.value)
            if level != 1 or session == 0 or state != 0:
                return "unavailable"
            return {0:"locked", 1:"unlocked"}.get(flags, "unknown")
        finally:
            api.WTSFreeMemory(data)
    except (AttributeError, OSError):
        return "unknown"


if __name__ == "__main__":
    import tabletop_mcp
    tabletop_mcp.main(session_check=session_state if os.name == "nt" else None)
