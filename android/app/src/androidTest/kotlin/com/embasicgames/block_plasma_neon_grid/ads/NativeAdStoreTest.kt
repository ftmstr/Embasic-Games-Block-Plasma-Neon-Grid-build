package com.embasicgames.block_plasma_neon_grid.ads

import android.database.sqlite.SQLiteDatabase
import android.app.Instrumentation
import android.app.Activity
import android.os.Bundle
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

// Platform-only runner. Explicit adb am instrument; not run by existing Flutter CI.
class NativeAdStoreTest : Instrumentation() {
    override fun onCreate(arguments: Bundle?) { super.onCreate(arguments); start() }
    override fun onStart() {
        val result=Bundle(); var passed=0; var failed=0
        val cases=listOf("missing-db" to ::testMissingDatabaseNotCreated,"missing-witness" to ::testMissingWitnessPreservesDatabase,"corrupt-db" to ::testCorruptDatabaseNotDeleted,"two-connections" to ::testTwoConnectionsOneRevision,"lost-ack" to ::testLostAckReplayConflicts,"unsupported-schema" to ::testUnsupportedSchema,"revision-mismatch" to ::testRevisionMismatch,"bad-digest" to ::testBadDigest,"no-enrollment" to ::testNoEnrollment)
        for((name,body) in cases) {
            try { setUp(); body(); passed++; sendStatus(0,Bundle().apply { putString("stream","PASS ADS02-B1 $name\n") }) }
            catch(t:Throwable) { failed++; sendStatus(0,Bundle().apply { putString("stream","FAIL ADS02-B1 $name: ${t.javaClass.simpleName}\n") }) }
            finally { if(::dir.isInitialized) dir.deleteRecursively() }
        }
        result.putString("stream","ADS02_B1_NATIVE passed=$passed failed=$failed\n"); finish(if(failed==0) Activity.RESULT_OK else Activity.RESULT_CANCELED,result)
    }
    private fun assertTrue(v:Boolean)=check(v)
    private fun assertFalse(v:Boolean)=check(!v)
    private fun assertEquals(a:Any?,b:Any?)=check(a==b)
    private fun fail(message:String):Nothing=throw AssertionError(message)
    private lateinit var dir: File
    private fun setUp() {
        dir = File(targetContext.noBackupFilesDir, "ads-b1-test-" + java.util.UUID.randomUUID())
        check(dir.mkdir())
    }
    private fun payload(rev: Long, registered: Boolean = false): ByteArray = CanonicalLedgerJson.encode(linkedMapOf(
        "schemaVersion" to 1L,"revision" to rev,"enrollmentEpoch" to "test-epoch","firstSessionId" to 1L,
        "currentSessionId" to 1L,"nextGameSeq" to if(registered) 2L else 1L,"completedGames" to 0L,"completionHighWater" to 0L,
        "lastCompletedGameSeq" to 0L,"lastImpressionCompletionCount" to 0L,"sessionBudgetUsed" to 0L,"dayBudgetUsed" to 0L,
        "sessionImpressions" to 0L,"dayImpressions" to 0L,"dayKey" to "2026-12-12","maxSeenWallUtc" to 1797076800000L,
        "clockEpoch" to "test-process","offsetMinutes" to 0L,"sessionStartMonotonic" to 0L,"lastClockMonotonic" to 0L,
        "lastImpressionAnchor" to null,"conservativeAttemptAnchor" to null,"attemptCompletionCount" to 0L,
        "activeGameSeq" to if(registered) 1L else null,"activeGameGeneration" to if(registered) 7L else null,
        "activeReservation" to null,"opportunityHighWater" to 0L,"clockHealth" to "valid"))
    private fun fixture() {
        File(dir, NativeAdStore.WITNESS).writeText("test-epoch")
        val db=SQLiteDatabase.openOrCreateDatabase(File(dir,NativeAdStore.DB_NAME),null)
        db.use { it.execSQL(NativeAdStore.CREATE_SQL); it.version=1; val p=payload(0); it.execSQL("INSERT INTO ledger VALUES(1,1,?,0,0,1,?,?)", arrayOf("test-epoch",p,LedgerEnvelope.sha(p))) }
    }
    fun testMissingDatabaseNotCreated() { File(dir,NativeAdStore.WITNESS).writeText("test-epoch"); try { NativeAdStore(dir).read(); fail("missing DB accepted") } catch (_: Exception) {} ; assertFalse(File(dir,NativeAdStore.DB_NAME).exists()) }
    fun testMissingWitnessPreservesDatabase() { fixture(); File(dir,NativeAdStore.WITNESS).delete(); val f=File(dir,NativeAdStore.DB_NAME); val before=f.readBytes(); try { NativeAdStore(dir).read(); fail("missing witness accepted") } catch (_: Exception) {}; assertTrue(before.contentEquals(f.readBytes())) }
    fun testCorruptDatabaseNotDeleted() { File(dir,NativeAdStore.WITNESS).writeText("test-epoch"); val f=File(dir,NativeAdStore.DB_NAME); f.writeText("invalid sqlite"); val b=f.readBytes(); try { NativeAdStore(dir).read(); fail("corruption accepted") } catch (_: Exception) {}; assertTrue(b.contentEquals(f.readBytes())) }
    fun testTwoConnectionsOneRevision() {
        fixture(); val gate=CountDownLatch(1); val pool=Executors.newFixedThreadPool(2)
        try { val jobs=(1..2).map { pool.submit<Boolean> { gate.await(); NativeAdStore(dir).cas(0,payload(1,true)) } }; gate.countDown(); val results=jobs.map { it.get(10,TimeUnit.SECONDS) }; assertEquals(1,results.count { it }); assertEquals(1L,NativeAdStore(dir).read().revision) } finally { pool.shutdownNow() }
    }
    fun testLostAckReplayConflicts() { fixture(); val store=NativeAdStore(dir); assertTrue(store.cas(0,payload(1,true))); assertFalse(store.cas(0,payload(1,true))); assertEquals(1L,store.read().revision) }
    fun testUnsupportedSchema() { fixture(); SQLiteDatabase.openDatabase(File(dir,NativeAdStore.DB_NAME).path,null,SQLiteDatabase.OPEN_READWRITE).use { it.version=2 }; try { NativeAdStore(dir).read(); fail("schema accepted") } catch (_: Exception) {}; SQLiteDatabase.openDatabase(File(dir,NativeAdStore.DB_NAME).path,null,SQLiteDatabase.OPEN_READONLY).use { assertEquals(2,it.version) } }
    fun testRevisionMismatch() { fixture(); SQLiteDatabase.openDatabase(File(dir,NativeAdStore.DB_NAME).path,null,SQLiteDatabase.OPEN_READWRITE).use { it.execSQL("UPDATE ledger SET revision=1,watermark=1") }; try { NativeAdStore(dir).read(); fail("revision accepted") } catch (_: Exception) {} }
    fun testBadDigest() { fixture(); SQLiteDatabase.openDatabase(File(dir,NativeAdStore.DB_NAME).path,null,SQLiteDatabase.OPEN_READWRITE).use { it.execSQL("UPDATE ledger SET digest='bad'") }; try { NativeAdStore(dir).read(); fail("digest accepted") } catch (_: Exception) {} }
    fun testNoEnrollment() { val store=NativeAdStore(dir); NativeAdWorker(store).use { assertFalse(it.inspectEnrollment()) }; try { store.cas(null,payload(0)); fail("enrollment accepted") } catch (_: Exception) {}; assertFalse(File(dir,NativeAdStore.DB_NAME).exists()) }

}
