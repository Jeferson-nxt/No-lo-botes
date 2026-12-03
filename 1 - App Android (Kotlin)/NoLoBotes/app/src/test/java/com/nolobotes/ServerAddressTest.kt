package com.nolobotes

import com.nolobotes.data.remote.ServerAddress
import org.junit.Assert.assertEquals
import org.junit.Test

class ServerAddressTest {
    @Test fun emulatorReachesThePcThrough10022() {
        assertEquals("http://10.0.2.2:3000/api/", ServerAddress.resolve("http://localhost:3000/api/", emulator = true))
        assertEquals("http://10.0.2.2:3000/api/", ServerAddress.resolve("http://127.0.0.1:3000/api/", emulator = true))
    }

    @Test fun phoneKeepsLocalhostForAdbReverse() {
        assertEquals("http://localhost:3000/api/", ServerAddress.resolve("http://localhost:3000/api/", emulator = false))
    }

    @Test fun otherHostsAreNeverChanged() {
        assertEquals("https://api.nolobotes.pe/api/", ServerAddress.resolve("https://api.nolobotes.pe/api/", emulator = true))
        assertEquals("http://localhost.pe:3000/api/", ServerAddress.resolve("http://localhost.pe:3000/api/", emulator = true))
    }
}
