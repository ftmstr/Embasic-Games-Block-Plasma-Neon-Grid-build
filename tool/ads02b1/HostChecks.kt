package com.embasicgames.block_plasma_neon_grid.ads

// Standalone JVM tests, not Android instrumentation or Flutter tests.
internal object HostChecks {
    private var count = 0
    private fun checkCase(name: String, f: () -> Unit) { f(); count++; println("PASS $name") }
    private fun reject(f: () -> Unit) { var denied = false; try { f() } catch (_: IllegalArgumentException) { denied = true }; check(denied) }
    private fun base() = linkedMapOf<String,Any?>(
        "schemaVersion" to 1L,"revision" to 0L,"enrollmentEpoch" to "test-epoch","firstSessionId" to 1L,
        "currentSessionId" to 1L,"nextGameSeq" to 1L,"completedGames" to 0L,"completionHighWater" to 0L,
        "lastCompletedGameSeq" to 0L,"lastImpressionCompletionCount" to 0L,"sessionBudgetUsed" to 0L,
        "dayBudgetUsed" to 0L,"sessionImpressions" to 0L,"dayImpressions" to 0L,"dayKey" to "2026-12-12",
        "maxSeenWallUtc" to 1797076800000L,"clockEpoch" to "process-test","offsetMinutes" to 0L,
        "sessionStartMonotonic" to 0L,"lastClockMonotonic" to 0L,"lastImpressionAnchor" to null,
        "conservativeAttemptAnchor" to null,"attemptCompletionCount" to 0L,"activeGameSeq" to null,
        "activeGameGeneration" to null,"activeReservation" to null,"opportunityHighWater" to 0L,"clockHealth" to "valid")
    private fun ledger(vararg changes: Pair<String,Any?>) = LedgerEnvelope.decode(CanonicalLedgerJson.encode(base().apply { putAll(changes) }))
    @JvmStatic fun main(args: Array<String>) {
        val l=ledger()
        checkCase("B-STORE-06 canonical roundtrip") { check(LedgerEnvelope.decode(l.bytes()).bytes().contentEquals(l.bytes())) }
        checkCase("B-STORE-06 oversize") { reject { LedgerEnvelope.decode(ByteArray(65537)) } }
        checkCase("B-STORE-06 malformed UTF8") { reject { LedgerEnvelope.decode(byteArrayOf(0xc3.toByte(),0x28)) } }
        checkCase("B-STORE-06 duplicate key") { reject { LedgerEnvelope.decode("{\"revision\":0,\"revision\":0}".toByteArray()) } }
        checkCase("B-STORE-06 unknown key") { reject { ledger("extra" to 1L) } }
        checkCase("B-STORE-06 double") { reject { LedgerEnvelope.decode(l.bytes().decodeToString().replace("\"revision\":0", "\"revision\":0.0").toByteArray()) } }
        checkCase("B-STORE-06 string counter") { reject { ledger("revision" to "0") } }
        checkCase("B-STORE-02 unsupported schema") { reject { ledger("schemaVersion" to 2L) } }
        checkCase("B-CAS-06 overflow") { reject { ledger("revision" to 9007199254740992L) } }
        checkCase("B-STORE-05 bad day") { reject { ledger("dayKey" to "2026-12-11") } }
        checkCase("B-CAS-07 no-op increment") { reject { l.validateNext(ledger("revision" to 1L)) } }
        val registered=ledger("revision" to 1L,"nextGameSeq" to 2L,"activeGameSeq" to 1L,"activeGameGeneration" to 7L)
        checkCase("B-CAS-07 legal register") { l.validateNext(registered) }
        val completed=ledger("revision" to 2L,"nextGameSeq" to 2L,"completedGames" to 1L,"lastCompletedGameSeq" to 1L,"completionHighWater" to 1L,"opportunityHighWater" to 1L)
        checkCase("B-CAS-07 legal denied completion") { registered.validateNext(completed) }
        checkCase("B-CAS-06 epoch mismatch") { reject { l.validateNext(ledger("revision" to 1L,"enrollmentEpoch" to "other","nextGameSeq" to 2L,"activeGameSeq" to 1L,"activeGameGeneration" to 7L)) } }
        checkCase("B-CAS-07 forged charge") { reject { registered.validateNext(ledger("revision" to 2L,"nextGameSeq" to 2L,"completedGames" to 1L,"lastCompletedGameSeq" to 1L,"completionHighWater" to 1L,"opportunityHighWater" to 1L,"dayBudgetUsed" to 1L)) } }
        checkCase("B-CLOCK-05 day rollover blocked") { reject { l.validateNext(ledger("revision" to 1L,"dayKey" to "2026-12-13","maxSeenWallUtc" to 1797163200000L,"lastClockMonotonic" to 86400000L)) } }
        checkCase("B-CLOCK-06 session rollover blocked") { reject { l.validateNext(ledger("revision" to 1L,"currentSessionId" to 2L)) } }
        // Actual reservation path with sufficient games and elapsed time.
        val ready=base().apply { putAll(mapOf("revision" to 7L,"currentSessionId" to 2L,"nextGameSeq" to 5L,"completedGames" to 3L,"lastCompletedGameSeq" to 3L,"completionHighWater" to 3L,"opportunityHighWater" to 3L,"activeGameSeq" to 4L,"activeGameGeneration" to 7L,"lastClockMonotonic" to 420000L,"maxSeenWallUtc" to 1797077220000L)) }
        val readyLedger=LedgerEnvelope.decode(CanonicalLedgerJson.encode(ready))
        val reserved=ready.toMutableMap().apply { putAll(mapOf("revision" to 8L,"completedGames" to 4L,"lastCompletedGameSeq" to 4L,"completionHighWater" to 4L,"opportunityHighWater" to 4L,"activeGameSeq" to null,"activeGameGeneration" to null,"sessionBudgetUsed" to 1L,"dayBudgetUsed" to 1L,"attemptCompletionCount" to 4L,"conservativeAttemptAnchor" to 420000L,"activeReservation" to mapOf("id" to "test-epoch:2:4:8","epoch" to "test-epoch","gameSeq" to 4L,"routeGeneration" to 7L,"sessionId" to 2L,"dayKey" to "2026-12-12","issuedRevision" to 8L,"monotonicAnchor" to 420000L,"state" to "reserved"))) }
        val reservedLedger=LedgerEnvelope.decode(CanonicalLedgerJson.encode(reserved))
        checkCase("B-CAS-02 legal reservation charge") { readyLedger.validateNext(reservedLedger) }
        checkCase("B-CAS-07 wrong generation") { val x=reserved.toMutableMap(); @Suppress("UNCHECKED_CAST") val r=(x["activeReservation"] as Map<String,Any?>).toMutableMap(); r["routeGeneration"]=9L; x["activeReservation"]=r; reject { readyLedger.validateNext(LedgerEnvelope.decode(CanonicalLedgerJson.encode(x))) } }
        checkCase("B-CAS-07 no refund") { val x=reserved.toMutableMap(); x.putAll(mapOf("revision" to 9L,"activeReservation" to null,"sessionBudgetUsed" to 0L,"dayBudgetUsed" to 0L)); reject { reservedLedger.validateNext(LedgerEnvelope.decode(CanonicalLedgerJson.encode(x))) } }
        val confirmed=reserved.toMutableMap().apply { @Suppress("UNCHECKED_CAST") val r=(get("activeReservation") as Map<String,Any?>).toMutableMap(); r["state"]="impression"; putAll(mapOf("revision" to 9L,"activeReservation" to r,"sessionImpressions" to 1L,"dayImpressions" to 1L,"lastImpressionCompletionCount" to 4L,"lastImpressionAnchor" to 420000L)) }
        val confirmedLedger=LedgerEnvelope.decode(CanonicalLedgerJson.encode(confirmed))
        checkCase("B-CAS-07 legal impression") { reservedLedger.validateNext(confirmedLedger) }
        checkCase("B-CAS-07 duplicate impression") { reject { confirmedLedger.validateNext(LedgerEnvelope.decode(CanonicalLedgerJson.encode(confirmed+mapOf("revision" to 10L)))) } }
        checkCase("B-CAS-07 terminal retains charge") { confirmedLedger.validateNext(LedgerEnvelope.decode(CanonicalLedgerJson.encode(confirmed+mapOf("revision" to 10L,"activeReservation" to null)))) }
        val first=ClockBracket("process-test",1000,1797076801000L,1010,0,"UTC")
        val guard=ClockSegment(first)
        checkCase("B-CLOCK-01 valid bracket") { check(guard.accept(ClockBracket("process-test",1500,1797076801500L,1510,0,"UTC"))) }
        checkCase("B-CLOCK-02 rollback") { check(!ClockSegment(first).accept(ClockBracket("process-test",1500,1797076800000L,1510,0,"UTC"))) }
        checkCase("B-CLOCK-02 forward jump") { check(!ClockSegment(first).accept(ClockBracket("process-test",1500,1797163201500L,1510,0,"UTC"))) }
        checkCase("B-CLOCK-03 process epoch change") { check(!ClockSegment(first).accept(ClockBracket("other",1500,1797076801500L,1510,0,"UTC"))) }
        checkCase("B-CLOCK-04 zone change") { check(!ClockSegment(first).accept(ClockBracket("process-test",1500,1797076801500L,1510,60,"Europe/Paris"))) }
        checkCase("B-CLOCK-07 stale segment") { check(!ClockSegment(first).accept(ClockBracket("process-test",3000,1797076803000L,3010,0,"UTC"))) }
        checkCase("B-CLOCK-07 wide bracket") { check(!ClockSegment(first).accept(ClockBracket("process-test",1500,1797076801500L,1700,0,"UTC"))) }
        checkCase("B-CLOCK-07 invalidation sticky") { val g=ClockSegment(first); g.invalidate(); check(!g.accept(first)) }
        println("HOST_JVM_PASS=$count")
    }
}
