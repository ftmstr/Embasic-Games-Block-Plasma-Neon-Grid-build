package com.embasicgames.block_plasma_neon_grid.ads

import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** B1 deliberately accepts a conservative ASCII, integer-only canonical subset.
 * No strings carrying user text are part of the ledger. Unsupported encodings fail closed. */
internal object CanonicalLedgerJson {
    private val token = Regex("[A-Za-z0-9_.:-]{1,256}")
    fun encode(m: Map<String, Any?>): ByteArray = objectText(m).toByteArray(Charsets.UTF_8)
    private fun objectText(m: Map<*, *>): String = m.entries.sortedBy { it.key.toString() }.joinToString(",", "{", "}") {
        val key=it.key as? String ?: throw IllegalArgumentException("key")
        require(token.matches(key)); "\"$key\":" + valueText(it.value)
    }
    private fun valueText(v: Any?): String = when(v) {
        null -> "null"
        is Long, is Int -> v.toString()
        is String -> { require(token.matches(v)); "\"$v\"" }
        is Map<*,*> -> objectText(v)
        else -> throw IllegalArgumentException("unsupported JSON value")
    }
    fun decode(bytes: ByteArray): Map<String,Any?> {
        require(bytes.size in 2..65536)
        val s=try { Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString() }
        catch(e: Exception) { throw IllegalArgumentException("invalid UTF-8",e) }
        val p=Parser(s); val m=p.obj(0); require(p.i==s.length)
        // Exact canonical byte form rules out whitespace, alternate numbers and ambiguous escapes.
        require(encode(m).contentEquals(bytes)); return m
    }
    private class Parser(val s: String) {
        var i=0
        private fun peek(): Char = s.getOrNull(i) ?: '\u0000'
        private fun take(c: Char) { require(peek()==c); i++ }
        private fun string(): String { take('"'); val start=i; while(peek()!='"' && i<s.length) i++; val v=s.substring(start,i); take('"'); require(token.matches(v)); return v }
        fun obj(depth: Int): Map<String,Any?> {
            require(depth<=1); take('{'); val m=linkedMapOf<String,Any?>()
            if(peek()=='}') { i++; return m }
            while(true) {
                require(m.size<40); val key=string(); require(!m.containsKey(key)); take(':')
                m[key]=when(peek()) {
                    '"' -> string()
                    '{' -> obj(depth+1)
                    'n' -> { require(s.startsWith("null",i)); i+=4; null }
                    else -> { val start=i; if(peek()=='-') i++; while(peek() in '0'..'9') i++; require(i>start); s.substring(start,i).toLongOrNull() ?: throw IllegalArgumentException("integer") }
                }
                if(peek()=='}') { i++; return m }; take(',')
            }
        }
    }
}

/** Strict B1 candidate. Day/session reset is intentionally not implemented. */
internal class LedgerEnvelope private constructor(private val m: Map<String,Any?>) {
    companion object {
        const val MAX = 9007199254740991L
        private val ints=setOf("schemaVersion","revision","firstSessionId","currentSessionId","nextGameSeq","completedGames","completionHighWater","lastCompletedGameSeq","lastImpressionCompletionCount","sessionBudgetUsed","dayBudgetUsed","sessionImpressions","dayImpressions","maxSeenWallUtc","sessionStartMonotonic","lastClockMonotonic","attemptCompletionCount","opportunityHighWater")
        private val strings=setOf("enrollmentEpoch","dayKey","clockEpoch","clockHealth")
        private val nullable=setOf("lastImpressionAnchor","conservativeAttemptAnchor","activeGameSeq","activeGameGeneration")
        private val keys=ints+strings+nullable+setOf("offsetMinutes","activeReservation")
        private val clocks=setOf("maxSeenWallUtc","lastClockMonotonic")
        fun sha(bytes: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(Locale.ROOT,it.toInt() and 255) }
        fun decode(bytes: ByteArray): LedgerEnvelope = LedgerEnvelope(CanonicalLedgerJson.decode(bytes)).also { it.validate() }
        private fun bounded(v: Any?): Long { require(v is Long && v in 0..MAX); return v }
        private fun str(v: Any?): String { require(v is String && v.length in 1..128 && ':' !in v); return v }
    }
    val revision get()=n("revision")
    val epoch get()=s("enrollmentEpoch")
    fun bytes()=CanonicalLedgerJson.encode(m)
    private fun n(k: String)=bounded(m[k])
    private fun s(k: String)=str(m[k])
    private fun opt(k: String)=m[k]?.let { bounded(it) }
    @Suppress("UNCHECKED_CAST") private fun reservation()=m["activeReservation"] as? Map<String,Any?>
    private fun validate() {
        require(m.keys==keys); ints.forEach { n(it) }; strings.forEach { s(it) }; nullable.forEach { opt(it) }
        val offset=m["offsetMinutes"]; require(offset is Long && offset in -840..840)
        require(n("schemaVersion")==1L && s("clockHealth")=="valid" && n("firstSessionId")==1L && n("currentSessionId")>=1)
        val next=n("nextGameSeq"); val last=n("lastCompletedGameSeq"); val games=n("completedGames")
        require(next>=1 && last<next && games<=last && (games==0L)==(last==0L))
        require(n("completionHighWater")==last && n("opportunityHighWater")==last)
        require(n("lastImpressionCompletionCount")<=games && n("attemptCompletionCount")<=games)
        val sb=n("sessionBudgetUsed"); val db=n("dayBudgetUsed"); val si=n("sessionImpressions"); val di=n("dayImpressions")
        require(sb<=2 && db<=4 && si<=sb && di<=db && sb<=games && db<=games)
        require(n("currentSessionId")!=1L || (sb==0L && db==0L))
        val wall=n("maxSeenWallUtc"); val mono=n("lastClockMonotonic"); val start=n("sessionStartMonotonic")
        require(wall<=253402214399999L && start<=mono)
        val format=SimpleDateFormat("yyyy-MM-dd",Locale.US).apply { timeZone=TimeZone.getTimeZone("UTC") }
        require(format.format(Date(wall+offset*60000))==s("dayKey"))
        val seq=opt("activeGameSeq"); val gen=opt("activeGameGeneration")
        require((seq==null)==(gen==null)); if(seq!=null) require(seq==next-1 && seq>last)
        for(k in listOf("lastImpressionAnchor","conservativeAttemptAnchor")) opt(k)?.let { require(it in start..mono) }
        val raw=m["activeReservation"]; if(raw==null) return
        val r=reservation() ?: throw IllegalArgumentException("reservation type")
        require(r.keys==setOf("id","epoch","gameSeq","routeGeneration","sessionId","dayKey","issuedRevision","monotonicAnchor","state"))
        val re=str(r["epoch"]); val rg=bounded(r["gameSeq"]); val rs=bounded(r["sessionId"]); val rr=bounded(r["issuedRevision"]); val ra=bounded(r["monotonicAnchor"]); bounded(r["routeGeneration"])
        require(r["id"]=="$re:$rs:$rg:$rr" && rg>0 && rs>0 && rr>0 && r["state"] in setOf("reserved","impression"))
        require(re==epoch && rs==n("currentSessionId") && r["dayKey"]==s("dayKey") && rg==last && rr<=revision && ra<=mono && ra==opt("conservativeAttemptAnchor") && seq==null && sb>0 && db>0)
        require(r["state"]!="impression" || (si>0 && di>0))
    }
    fun validateNext(next: LedgerEnvelope) {
        val b=next; require(revision<MAX && b.revision==revision+1 && b.epoch==epoch)
        val changed=m.keys.filter { m[it]!=b.m[it] }.toSet()-"revision"
        require(changed.isNotEmpty())
        // No trusted boot/session/day proof exists in B1: neither reset nor epoch transition.
        require(b.s("dayKey")==s("dayKey") && b.s("clockEpoch")==s("clockEpoch") && b.m["offsetMinutes"]==m["offsetMinutes"] && b.n("currentSessionId")==n("currentSessionId"))
        val dm=b.n("lastClockMonotonic")-n("lastClockMonotonic"); val dw=b.n("maxSeenWallUtc")-n("maxSeenWallUtc")
        require(dm>=0 && dw>=0 && kotlin.math.abs(dm-dw)<=1000)
        val old=reservation(); val fresh=b.reservation()
        fun only(vararg allowed: String) { require(changed.all { it in allowed }) }
        if(old!=null) {
            if(fresh==null) { only("activeReservation"); return }
            require(old["state"]=="reserved" && fresh==old+mapOf("state" to "impression"))
            only("activeReservation","sessionImpressions","dayImpressions","lastImpressionCompletionCount","lastImpressionAnchor",*clocks.toTypedArray())
            require(b.n("sessionImpressions")==n("sessionImpressions")+1 && b.n("dayImpressions")==n("dayImpressions")+1 && b.n("lastImpressionCompletionCount")==n("completedGames") && b.opt("lastImpressionAnchor")==b.n("lastClockMonotonic")); return
        }
        if(b.n("nextGameSeq")==n("nextGameSeq")+1) {
            only("nextGameSeq","activeGameSeq","activeGameGeneration",*clocks.toTypedArray())
            require(fresh==null && b.opt("activeGameSeq")==n("nextGameSeq")); return
        }
        val active=opt("activeGameSeq") ?: throw IllegalArgumentException("no active game")
        val completion=arrayOf("completedGames","lastCompletedGameSeq","completionHighWater","opportunityHighWater","activeGameSeq","activeGameGeneration",*clocks.toTypedArray())
        require(b.n("completedGames")==n("completedGames")+1 && b.n("lastCompletedGameSeq")==active && b.opt("activeGameSeq")==null)
        if(fresh==null) { only(*completion); return }
        only(*completion,"sessionBudgetUsed","dayBudgetUsed","conservativeAttemptAnchor","attemptCompletionCount","activeReservation")
        val anchor=maxOf(n("sessionStartMonotonic"),opt("lastImpressionAnchor")?:0,opt("conservativeAttemptAnchor")?:0)
        require(n("currentSessionId")!=1L && b.n("completedGames")>=4 && b.n("completedGames")-maxOf(n("attemptCompletionCount"),n("lastImpressionCompletionCount"))>=3 && b.n("lastClockMonotonic")-anchor>=420000)
        require(b.n("sessionBudgetUsed")==n("sessionBudgetUsed")+1 && b.n("dayBudgetUsed")==n("dayBudgetUsed")+1 && b.n("attemptCompletionCount")==b.n("completedGames") && b.opt("conservativeAttemptAnchor")==b.n("lastClockMonotonic"))
        require(fresh["state"]=="reserved" && fresh["routeGeneration"]==opt("activeGameGeneration") && fresh["issuedRevision"]==b.revision)
    }
}
