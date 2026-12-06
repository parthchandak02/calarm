package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class OccurrenceIdTest {
    @Test fun roundTrips() {
        val id = OccurrenceId.of("42", NOW)
        assertEquals(id, OccurrenceId.parse(id.rawValue))
    }

    @Test fun identifierMayContainUnderscores() =
        assertEquals(OccurrenceId("a_b", 100), OccurrenceId.parse("a_b_100"))

    @Test fun acceptsIosFractionalTimestamp() =
        assertEquals(OccurrenceId("x", 1733500000), OccurrenceId.parse("x_1733500000.0"))

    @Test fun rejectsBareIdentifier() {
        assertNull(OccurrenceId.parse("abc"))
        assertNull(OccurrenceId.parse("_100"))
    }
}
