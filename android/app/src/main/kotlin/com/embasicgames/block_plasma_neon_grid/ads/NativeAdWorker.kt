package com.embasicgames.block_plasma_neon_grid.ads

import android.os.SystemClock
import android.content.Context
import java.util.TimeZone
import java.util.UUID
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ScheduledThreadPoolExecutor
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.Semaphore
import java.util.concurrent.atomic.AtomicBoolean

/** Unregistered B1 worker. No channel or UI wiring, no production capability to enroll.
 * Every timeout poisons this worker; a late commit is possible but never reported as success. */
internal class NativeAdWorker(private val store:NativeAdStore):AutoCloseable {
    companion object {
        private val processEpoch=UUID.randomUUID().toString()
        // Factory is not called by MainActivity or Flutter. No directory creation.
        fun forApp(context:Context)=NativeAdWorker(NativeAdStore(context.applicationContext.noBackupFilesDir))
    }
    private val blocked=AtomicBoolean(false)
    private val admission=Semaphore(9) // one running + eight queued
    private val worker=ThreadPoolExecutor(1,1,0L,TimeUnit.MILLISECONDS,ArrayBlockingQueue(8))
    private val deadlines=ScheduledThreadPoolExecutor(1).apply { removeOnCancelPolicy=true }
    private fun <T> submit(action:()->T,callback:(Result<T>)->Unit) {
        if(blocked.get()) { callback(Result.failure(IllegalStateException("blocked")));return }
        if(!admission.tryAcquire()) { blocked.set(true);callback(Result.failure(IllegalStateException("queue full")));return }
        val delivered=AtomicBoolean(false)
        fun finish(r:Result<T>) { if(delivered.compareAndSet(false,true)) { if(r.isFailure)blocked.set(true); callback(r) } }
        try {
            val deadline=deadlines.schedule({finish(Result.failure(IllegalStateException("ambiguous timeout")))},1,TimeUnit.SECONDS)
            try { worker.execute {
                try { val r=if(blocked.get())Result.failure(IllegalStateException("blocked")) else runCatching(action); finish(if(blocked.get())Result.failure(IllegalStateException("blocked")) else r) }
                finally { deadline.cancel(false);admission.release() }
            } } catch(e:Exception) { deadline.cancel(false);admission.release();finish(Result.failure(e)) }
        } catch(e:Exception) { admission.release();finish(Result.failure(e)) }
    }
    fun readLedger(cb:(Result<ByteArray>)->Unit)=submit({store.read().bytes()},cb)
    fun casLedger(expected:Long?,payload:ByteArray,cb:(Result<Boolean>)->Unit) {
        if(payload.size !in 2..65536) { blocked.set(true);cb(Result.failure(IllegalArgumentException("payload")));return }
        val copy=payload.copyOf(); submit({store.cas(expected,copy)},cb)
    }
    fun inspectEnrollment():Boolean=false // no trusted enrollment authority exists
    fun readClockProof(cb:(Result<ClockBracket>)->Unit)=submit({
        val before=SystemClock.elapsedRealtime(); val wall=System.currentTimeMillis(); val zone=TimeZone.getDefault()
        val offset=zone.getOffset(wall)/60000; val after=SystemClock.elapsedRealtime()
        ClockBracket(processEpoch,before,wall,after,offset,zone.id).also { check(it.valid()) }
    },cb)
    override fun close() { blocked.set(true);worker.shutdown();deadlines.shutdown() }
}
