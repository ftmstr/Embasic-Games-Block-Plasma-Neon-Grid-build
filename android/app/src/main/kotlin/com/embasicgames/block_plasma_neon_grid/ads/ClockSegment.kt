package com.embasicgames.block_plasma_neon_grid.ads

/** A process-local observation, NOT boot identity or enrollment proof. */
internal data class ClockBracket(val processEpoch:String,val before:Long,val wall:Long,val after:Long,val offset:Int,val zone:String) {
    fun valid()=processEpoch.isNotEmpty() && before>=0 && after>=before && after<=LedgerEnvelope.MAX && after-before<=100 && wall in 0..253402214399999L && offset in -840..840 && zone.isNotEmpty()
}

/** Short-lived foreground proof. No cross-process or cross-day reset authorization. */
internal class ClockSegment(private val anchor:ClockBracket) {
    private var last=anchor
    private var valid=anchor.valid()
    @Synchronized fun invalidate() { valid=false }
    @Synchronized fun accept(next:ClockBracket):Boolean {
        if(!valid || !next.valid() || next.processEpoch!=anchor.processEpoch || next.zone!=anchor.zone || next.offset!=anchor.offset || next.before<last.after || next.wall<last.wall || next.after-last.before>1000 || kotlin.math.abs((next.wall-anchor.wall)-(next.before-anchor.before))>1000) { valid=false; return false }
        last=next; return true
    }
}
