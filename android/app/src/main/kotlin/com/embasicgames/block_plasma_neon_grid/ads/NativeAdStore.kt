package com.embasicgames.block_plasma_neon_grid.ads

import android.content.ContentValues
import android.database.DatabaseErrorHandler
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import java.io.File

/** Isolated B1 store candidate. No production enrollment or app wiring.
 * Existing witness is a consistency check, not independent anti-rollback proof. */
internal class NativeAdStore(private val directory:File) {
    companion object {
        const val DB_NAME="ads-ledger-v1.db"
        const val WITNESS="ads-enrollment-v1.witness"
        const val CREATE_SQL="CREATE TABLE ledger(id INTEGER PRIMARY KEY CHECK(id=1), envelope INTEGER NOT NULL CHECK(envelope=1), epoch TEXT NOT NULL, revision INTEGER NOT NULL CHECK(revision>=0), watermark INTEGER NOT NULL CHECK(watermark=revision), schema INTEGER NOT NULL CHECK(schema=1), payload BLOB NOT NULL CHECK(length(payload) BETWEEN 2 AND 65536), digest TEXT NOT NULL)"
    }
    private fun witness():String {
        val f=File(directory,WITNESS); check(f.isFile && f.length() in 1..128)
        val bytes=f.inputStream().use { it.readNBytesCompat(129) }; check(bytes.size in 1..128)
        val token=bytes.toString(Charsets.UTF_8); check(Regex("[A-Za-z0-9_.-]{1,128}").matches(token)); return token
    }
    private fun java.io.InputStream.readNBytesCompat(limit:Int):ByteArray { val out=java.io.ByteArrayOutputStream(); repeat(limit) { val b=read(); if(b<0)return out.toByteArray(); out.write(b) };return out.toByteArray() }
    private fun open():SQLiteDatabase {
        witness(); val f=File(directory,DB_NAME); check(f.isFile)
        // Default corruption handler can delete the database. Never use it here.
        val db=SQLiteDatabase.openDatabase(f.path,null,SQLiteDatabase.OPEN_READWRITE or SQLiteDatabase.NO_LOCALIZED_COLLATORS,DatabaseErrorHandler { _ -> /* preserve evidence; no repair */ })
        try {
            check(db.version==1)
            db.rawQuery("SELECT sql FROM sqlite_master WHERE type='table' AND name='ledger'",null).use { check(it.moveToFirst() && it.getString(0)==CREATE_SQL && !it.moveToNext()) }
            db.rawQuery("SELECT count(*) FROM sqlite_master WHERE type='trigger'",null).use { check(it.moveToFirst() && it.getLong(0)==0L) }
            db.disableWriteAheadLogging()
            db.rawQuery("PRAGMA journal_mode=DELETE",null).use { check(it.moveToFirst() && it.getString(0).equals("delete",true)) }
            db.execSQL("PRAGMA synchronous=FULL")
            db.rawQuery("PRAGMA synchronous",null).use { check(it.moveToFirst() && it.getInt(0)>=2) }
            return db
        } catch(e:Exception) { db.close(); throw e }
    }
    private fun readRow(db:SQLiteDatabase,epoch:String):LedgerEnvelope {
        db.rawQuery("SELECT id,envelope,epoch,revision,watermark,schema,length(payload),CASE WHEN length(payload) BETWEEN 2 AND 65536 THEN payload ELSE NULL END,digest FROM ledger",null).use { c ->
            check(c.moveToFirst() && c.getInt(0)==1 && c.getInt(1)==1 && c.getString(2)==epoch && c.getInt(5)==1)
            check(listOf(0,1,3,4,5,6).all { c.getType(it)==Cursor.FIELD_TYPE_INTEGER })
            check(c.getType(2)==Cursor.FIELD_TYPE_STRING && c.getType(7)==Cursor.FIELD_TYPE_BLOB && c.getType(8)==Cursor.FIELD_TYPE_STRING)
            val rev=c.getLong(3); check(rev==c.getLong(4) && c.getLong(6) in 2..65536 && !c.isNull(7))
            val bytes=c.getBlob(7); check(LedgerEnvelope.sha(bytes)==c.getString(8))
            val l=LedgerEnvelope.decode(bytes); check(l.revision==rev && l.epoch==epoch && !c.moveToNext()); return l
        }
    }
    fun read():LedgerEnvelope { val epoch=witness(); return open().use { readRow(it,epoch).also { check(witness()==epoch) } } }
    /** false only a definite, read-validated revision conflict; exceptions include uncertain ACK.
     * Null expected revision deliberately rejected: no trusted production enrollment in B1. */
    fun cas(expected:Long?,payload:ByteArray):Boolean {
        require(expected!=null && expected in 0 until LedgerEnvelope.MAX)
        val next=LedgerEnvelope.decode(payload); require(next.revision==expected+1)
        val epoch=witness(); require(next.epoch==epoch)
        return open().use { db ->
            db.beginTransaction()
            try {
                val old=readRow(db,epoch)
                if(old.revision!=expected) return@use false
                old.validateNext(next)
                val values=ContentValues().apply { put("revision",next.revision);put("watermark",next.revision);put("payload",next.bytes());put("digest",LedgerEnvelope.sha(next.bytes())) }
                check(db.update("ledger",values,"id=1 AND epoch=? AND revision=?",arrayOf(epoch,expected.toString()))==1)
                check(witness()==epoch); db.setTransactionSuccessful()
            } finally { db.endTransaction() }
            // If another writer advanced, no stale success is returned. The caller must lock.
            check(witness()==epoch && readRow(db,epoch).bytes().contentEquals(next.bytes()))
            true
        }
    }
}
