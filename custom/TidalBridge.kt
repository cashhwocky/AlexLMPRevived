package com.alexlmp.app

import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.util.Base64
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.io.File
import java.io.StringReader
import android.util.Xml
import org.xmlpull.v1.XmlPullParser
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.concurrent.Executors

/**
 * TIDAL account support (sign in with a code, your collection, search, playback).
 *
 * Uses TIDAL's device sign-in (the same flow TVs use) with the community client
 * keys that open-source TIDAL tools share. If TIDAL blocks those keys, the user
 * can paste other ones in Settings.
 */
object TidalBridge {
    const val CHANNEL = "com.alexlmp.app/tidal"

    private const val AUTH = "https://auth.tidal.com/v1/oauth2"
    private const val API = "https://api.tidal.com/v1"
    private const val SCOPE = "r_usr w_usr w_sub"

    /** Community device-login keys (TIDAL TV clients), tried in order. */
    private val KEYS = listOf(
        "fX2JxdmntZWK0ixT" to "1Nn9AfDAjxrgJFJbKNWLeAyKGVGmINuXPPLHVXAvxAg=",
        "zU4XHVVkc2tDPo4t" to "VJKhDFqJPqvsPVNBV6ukXTJmwlvbttP7wlMlrc72se4=",
    )

    private val workers = Executors.newFixedThreadPool(3)
    private val main = Handler(Looper.getMainLooper())
    private var ctx: Context? = null

    fun init(context: Context) {
        ctx = context.applicationContext
    }

    private fun prefs(): SharedPreferences? = ctx?.getSharedPreferences("tidal", Context.MODE_PRIVATE)

    private fun keys(): List<Pair<String, String>> {
        val p = prefs()
        val id = p?.getString("custom_id", null)?.trim().orEmpty()
        val secret = p?.getString("custom_secret", null)?.trim().orEmpty()
        return if (id.isNotEmpty() && secret.isNotEmpty()) listOf(id to secret) + KEYS else KEYS
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        workers.execute {
            try {
                val value: Any? = when (call.method) {
                    "status" -> status()
                    "startLogin" -> startLogin()
                    "pollLogin" -> pollLogin(call.argument<String>("deviceCode") ?: "", call.argument<Int>("key") ?: 0)
                    "signOut" -> {
                        prefs()?.edit()?.remove("access")?.remove("refresh")?.remove("user")?.remove("expires")?.apply()
                        true
                    }
                    "setKeys" -> {
                        prefs()?.edit()
                            ?.putString("custom_id", call.argument<String>("id") ?: "")
                            ?.putString("custom_secret", call.argument<String>("secret") ?: "")
                            ?.apply()
                        true
                    }
                    "favorites" -> favorites()
                    "favoritesPage" -> favoritesPage(call.argument<Int>("offset") ?: 0, call.argument<String>("account") ?: "")
                    "playlists" -> playlists()
                    "home" -> home(call.argument<String>("page") ?: "home")
                    "mixTracks" -> all("/mixes/${call.argument<String>("id") ?: ""}/items", true, max = 200)
                    "playlistTracks" -> playlistTracks(call.argument<String>("id") ?: "")
                    "albums" -> albums()
                    "albumTracks" -> albumTracks(call.argument<String>("id") ?: "")
                    "artists" -> artists()
                    "artistTracks" -> artistTracks(call.argument<String>("id") ?: "")
                    "artistAlbums" -> artistAlbums(call.argument<String>("id") ?: "", call.argument<Boolean>("singles") ?: false)
                    "search" -> search(call.argument<String>("query") ?: "")
                    "stream" -> stream(call.argument<String>("id") ?: "", call.argument<String>("quality") ?: "LOSSLESS")["url"]
                    "streamInfo" -> stream(call.argument<String>("id") ?: "", call.argument<String>("quality") ?: "LOSSLESS", call.argument<Boolean>("strict") ?: false)
                    "like" -> like(call.argument<String>("id") ?: "", call.argument<Boolean>("like") ?: true)
                    "favoriteIds" -> favoriteIds()
                    "favorite" -> favorite(call.argument<String>("type") ?: "", call.argument<String>("id") ?: "", call.argument<Boolean>("on") ?: true)
                    "editPlaylist" -> editPlaylist(
                        call.argument<String>("id") ?: "",
                        call.argument<String>("title"),
                        call.argument<List<String>>("order"),
                        call.argument<List<String>>("add") ?: emptyList(),
                    )
                    else -> {
                        main.post { result.notImplemented() }
                        return@execute
                    }
                }
                main.post { result.success(value) }
            } catch (e: Throwable) {
                main.post { result.error("TIDAL", e.message ?: e.toString(), null) }
            }
        }
    }

    // ── Sign in ──

    private fun form(url: String, params: Map<String, String>): Pair<Int, JSONObject> {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 15_000
            conn.readTimeout = 20_000
            conn.requestMethod = "POST"
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
            val body = params.entries.joinToString("&") { "${it.key}=${URLEncoder.encode(it.value, "UTF-8")}" }
            conn.outputStream.use { it.write(body.toByteArray()) }
            val code = conn.responseCode
            val text = (if (code >= 400) conn.errorStream else conn.inputStream)?.use { it.readBytes().toString(Charsets.UTF_8) } ?: ""
            return code to (try { JSONObject(text) } catch (_: Throwable) { JSONObject().put("raw", text) })
        } finally {
            conn.disconnect()
        }
    }

    private fun startLogin(): Map<String, Any?> {
        var lastError = "TIDAL sign-in is unavailable"
        for ((i, k) in keys().withIndex()) {
            val (code, j) = form("$AUTH/device_authorization", mapOf("client_id" to k.first, "scope" to SCOPE))
            if (code in 200..299 && j.has("deviceCode")) {
                var link = j.optString("verificationUriComplete", j.optString("verificationUri", "link.tidal.com"))
                if (!link.startsWith("http")) link = "https://$link"
                return mapOf(
                    "deviceCode" to j.optString("deviceCode"),
                    "userCode" to j.optString("userCode"),
                    "url" to link,
                    "interval" to j.optInt("interval", 2),
                    "expiresIn" to j.optInt("expiresIn", 300),
                    "key" to i,
                )
            }
            lastError = j.optString("error_description", j.optString("userMessage", "HTTP $code"))
        }
        throw IOException(lastError)
    }

    private fun pollLogin(deviceCode: String, keyIndex: Int): Map<String, Any?> {
        val k = keys().getOrElse(keyIndex) { keys().first() }
        val (code, j) = form(
            "$AUTH/token",
            mapOf(
                "client_id" to k.first,
                "client_secret" to k.second,
                "device_code" to deviceCode,
                "grant_type" to "urn:ietf:params:oauth:grant-type:device_code",
                "scope" to SCOPE,
            ),
        )
        if (code !in 200..299) {
            val err = j.optString("error")
            if (err == "authorization_pending" || err == "slow_down") return mapOf("pending" to true)
            throw IOException(j.optString("error_description", err.ifEmpty { "HTTP $code" }))
        }
        save(j, k)
        return status()
    }

    private fun save(j: JSONObject, k: Pair<String, String>) {
        val e = prefs()?.edit() ?: return
        e.putString("access", j.optString("access_token"))
        if (j.has("refresh_token")) e.putString("refresh", j.optString("refresh_token"))
        e.putLong("expires", System.currentTimeMillis() + j.optLong("expires_in", 3600) * 1000L - 60_000L)
        e.putString("key_id", k.first)
        e.putString("key_secret", k.second)
        j.optJSONObject("user")?.let { e.putString("user", it.toString()) }
        e.apply()
    }

    private fun user(): JSONObject? = prefs()?.getString("user", null)?.let { JSONObject(it) }

    private fun status(): Map<String, Any?> {
        val p = prefs()
        if (p?.getString("access", null) == null) return mapOf("signedIn" to false)
        val u = user()
        val name = u?.optString("username")?.takeIf { it.isNotEmpty() && it != "null" }
            ?: u?.optString("email")?.takeIf { it.isNotEmpty() && it != "null" }
            ?: "TIDAL"
        return mapOf("signedIn" to true, "name" to name, "country" to country(), "account" to uid().toString())
    }

    private fun country(): String = user()?.optString("countryCode")?.takeIf { it.length == 2 } ?: "US"
    private fun uid(): Long = user()?.optLong("userId") ?: throw IOException("Sign in to TIDAL first")

    @Synchronized
    private fun token(force: Boolean = false): String {
        val p = prefs() ?: throw IOException("Not ready")
        val access = p.getString("access", null) ?: throw IOException("Sign in to TIDAL first")
        if (!force && System.currentTimeMillis() < p.getLong("expires", 0)) return access
        val refresh = p.getString("refresh", null) ?: return access
        val k = (p.getString("key_id", null) ?: KEYS[0].first) to (p.getString("key_secret", null) ?: KEYS[0].second)
        val (code, j) = form(
            "$AUTH/token",
            mapOf("client_id" to k.first, "client_secret" to k.second, "refresh_token" to refresh,
                "grant_type" to "refresh_token", "scope" to SCOPE),
        )
        if (code !in 200..299) throw IOException("Your TIDAL sign-in expired. Sign in again in Settings.")
        save(j, k)
        return j.optString("access_token")
    }

    // ── API ──

    private var lastEtag: String? = null

    private fun req(
        method: String,
        path: String,
        params: Map<String, String> = emptyMap(),
        body: String? = null,
        ifNoneMatch: String? = null,
    ): JSONObject {
        fun once(tok: String): Pair<Int, String> {
            val q = (params + ("countryCode" to country())).entries
                .joinToString("&") { "${it.key}=${URLEncoder.encode(it.value, "UTF-8")}" }
            val conn = URL("$API$path?$q").openConnection() as HttpURLConnection
            try {
                conn.connectTimeout = 15_000
                conn.readTimeout = 25_000
                conn.requestMethod = method
                conn.setRequestProperty("Authorization", "Bearer $tok")
                if (ifNoneMatch != null) conn.setRequestProperty("If-None-Match", ifNoneMatch)
                if (body != null) {
                    conn.doOutput = true
                    conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                    conn.outputStream.use { it.write(body.toByteArray()) }
                }
                val code = conn.responseCode
                lastEtag = conn.getHeaderField("ETag")
                val text = (if (code >= 400) conn.errorStream else conn.inputStream)?.use { it.readBytes().toString(Charsets.UTF_8) } ?: ""
                return code to text
            } finally {
                conn.disconnect()
            }
        }
        var (code, text) = once(token())
        if (code == 401) {
            val r = once(token(force = true))
            code = r.first
            text = r.second
        }
        if (code !in 200..299) {
            val msg = try { JSONObject(text).optString("userMessage") } catch (_: Throwable) { "" }
            throw IOException("TIDAL HTTP $code${if (msg.isNotEmpty()) ": $msg" else ""}")
        }
        return if (text.isBlank()) JSONObject() else JSONObject(text)
    }

    private fun img(uuid: String?, size: String = "640x640"): String? {
        if (uuid.isNullOrEmpty() || uuid == "null") return null
        return "https://resources.tidal.com/images/${uuid.replace('-', '/')}/$size.jpg"
    }

    private fun track(t: JSONObject, includeUnavailable: Boolean = false): Map<String, Any?>? {
        if (!includeUnavailable && !t.optBoolean("streamReady", true)) return null
        val id = t.opt("id")?.toString() ?: return null
        val artists = t.optJSONArray("artists")
        val names = (0 until (artists?.length() ?: 0)).mapNotNull { artists?.optJSONObject(it)?.optString("name") }
        val album = t.optJSONObject("album")
        var title = t.optString("title")
        val version = t.optString("version")
        if (version.isNotEmpty() && version != "null") title = "$title ($version)"
        return mapOf(
            "id" to id,
            "title" to title,
            "artist" to (if (names.isNotEmpty()) names.joinToString(", ") else t.optJSONObject("artist")?.optString("name") ?: ""),
            "artistId" to (t.optJSONObject("artist")?.opt("id")?.toString() ?: artists?.optJSONObject(0)?.opt("id")?.toString()),
            "album" to (album?.optString("title") ?: ""),
            "albumId" to album?.opt("id")?.toString(),
            "durationSeconds" to t.optInt("duration"),
            "thumbnail" to img(album?.optString("cover")),
            "quality" to t.optString("audioQuality"),
        )
    }

    private fun tracks(arr: JSONArray?, wrapped: Boolean, includeUnavailable: Boolean = false): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        for (i in 0 until (arr?.length() ?: 0)) {
            val o = arr!!.optJSONObject(i) ?: continue
            val t = if (wrapped) (o.optJSONObject("item") ?: o.optJSONObject("track") ?: o) else o
            if (wrapped && o.optString("type").let { it.isNotEmpty() && !it.equals("track", ignoreCase = true) }) continue
            track(t, includeUnavailable)?.let { out.add(it) }
        }
        return out
    }

    /** Pages through a list endpoint. */
    private fun all(path: String, wrapped: Boolean, extra: Map<String, String> = emptyMap(), max: Int = 2000): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        var offset = 0
        while (out.size < max) {
            val r = req("GET", path, extra + mapOf("limit" to "100", "offset" to "$offset"))
            val items = r.optJSONArray("items")
            val got = tracks(items, wrapped)
            out.addAll(got)
            val n = items?.length() ?: 0
            offset += n
            val total = r.optInt("totalNumberOfItems", -1)
            if (n == 0 || (total >= 0 && offset >= total) || (total < 0 && n < 100)) break
        }
        return out
    }

    private fun favoritesPage(offset: Int, account: String): Map<String, Any?> {
        val userId = uid().toString()
        if (account != userId) throw IOException("TIDAL account changed")
        val r = req("GET", "/users/$userId/favorites/tracks",
            mapOf("limit" to "100", "offset" to offset.coerceAtLeast(0).toString(),
                "order" to "DATE", "orderDirection" to "DESC"))
        if (uid().toString() != account) throw IOException("TIDAL account changed")
        val items = r.optJSONArray("items") ?: throw IOException("TIDAL returned no favorites list")
        val total = r.optInt("totalNumberOfItems", -1)
        val next = offset + items.length()
        if (items.length() == 0 && total > offset) throw IOException("TIDAL returned an incomplete favorites page")
        return mapOf("tracks" to tracks(items, true, true), "next" to next,
            "total" to total, "done" to (items.length() == 0 || (total >= 0 && next >= total)))
    }

    private fun favorites(): List<Map<String, Any?>> {
        val account = uid().toString()
        val out = LinkedHashMap<String, Map<String, Any?>>()
        var offset = 0
        while (true) {
            val page = favoritesPage(offset, account)
            @Suppress("UNCHECKED_CAST")
            val rows = page["tracks"] as List<Map<String, Any?>>
            for (row in rows) out[row["id"].toString()] = row
            if (page["done"] == true) break
            offset = page["next"] as Int
        }
        return out.values.toList()
    }

    private fun playlists(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        var offset = 0
        while (true) {
            val r = req("GET", "/users/${uid()}/playlistsAndFavoritePlaylists",
                mapOf("limit" to "50", "offset" to "$offset", "order" to "DATE", "orderDirection" to "DESC"))
            val items = r.optJSONArray("items") ?: break
            for (i in 0 until items.length()) {
                val p = items.optJSONObject(i)?.optJSONObject("playlist") ?: continue
                out.add(mapOf(
                    "id" to p.optString("uuid"),
                    "title" to p.optString("title"),
                    "count" to p.optInt("numberOfTracks"),
                    "image" to (img(p.optString("squareImage")) ?: img(p.optString("image"), "640x428")),
                    "creator" to (p.optJSONObject("creator")?.optString("name")?.takeIf { it != "null" } ?: ""),
                    "mine" to (p.optJSONObject("creator")?.optLong("id") == uid()),
                ))
            }
            offset += items.length()
            if (items.length() < 50 || offset >= r.optInt("totalNumberOfItems", 0)) break
        }
        return out
    }

    /** TIDAL's own home page (mixes, new albums, playlists, artists) as simple shelves. */
    private fun home(page: String): List<Map<String, Any?>> {
        val r = req("GET", "/pages/$page", mapOf("deviceType" to "PHONE", "locale" to "en_US"))
        val out = ArrayList<Map<String, Any?>>()
        val rows = r.optJSONArray("rows") ?: return out
        for (i in 0 until rows.length()) {
            val mods = rows.optJSONObject(i)?.optJSONArray("modules") ?: continue
            for (j in 0 until mods.length()) {
                val m = mods.optJSONObject(j) ?: continue
                val type = m.optString("type")
                val title = m.optString("title").takeIf { it != "null" } ?: ""
                val list = m.optJSONObject("pagedList")?.optJSONArray("items")
                    ?: m.optJSONArray("items") ?: continue
                val items = ArrayList<Map<String, Any?>>()
                for (k in 0 until list.length()) {
                    var o = list.optJSONObject(k) ?: continue
                    o.optJSONObject("item")?.let { o = it }
                    try {
                        when (type) {
                            "ALBUM_LIST" -> items.add(albumMap(o) + ("kind" to "album"))
                            "PLAYLIST_LIST" -> items.add(mapOf(
                                "kind" to "playlist", "id" to o.optString("uuid"), "title" to o.optString("title"),
                                "artist" to (o.optJSONObject("creator")?.optString("name")?.takeIf { it != "null" } ?: "TIDAL"),
                                "image" to (img(o.optString("squareImage")) ?: img(o.optString("image"), "640x428"))))
                            "MIX_LIST" -> {
                                val im = o.optJSONObject("images")
                                val url = (im?.optJSONObject("MEDIUM") ?: im?.optJSONObject("LARGE") ?: im?.optJSONObject("SMALL"))?.optString("url")
                                items.add(mapOf("kind" to "mix", "id" to o.optString("id"), "title" to o.optString("title"),
                                    "artist" to (o.optString("subTitle").takeIf { it != "null" } ?: ""), "image" to url))
                            }
                            "ARTIST_LIST" -> items.add(mapOf("kind" to "artist", "id" to o.opt("id")?.toString(),
                                "title" to o.optString("name"), "artist" to "Artist", "image" to img(o.optString("picture"), "750x750")))
                            "TRACK_LIST" -> track(o)?.let { items.add(it + ("kind" to "track")) }
                        }
                    } catch (_: Throwable) {}
                }
                if (items.isNotEmpty()) out.add(mapOf("title" to title, "type" to type, "items" to items))
            }
        }
        return out
    }

    private fun playlistTracks(id: String) = all("/playlists/$id/items", true)

    private fun albums(): List<Map<String, Any?>> {
        val r = req("GET", "/users/${uid()}/favorites/albums", mapOf("limit" to "200", "order" to "DATE", "orderDirection" to "DESC"))
        val items = r.optJSONArray("items") ?: return emptyList()
        return (0 until items.length()).mapNotNull { i ->
            val a = items.optJSONObject(i)?.optJSONObject("item") ?: return@mapNotNull null
            albumMap(a)
        }
    }

    private fun albumMap(a: JSONObject) = mapOf(
        "id" to a.opt("id")?.toString(),
        "title" to a.optString("title"),
        "artist" to (a.optJSONObject("artist")?.optString("name") ?: ""),
        "image" to img(a.optString("cover")),
        "count" to a.optInt("numberOfTracks"),
    )

    private fun albumTracks(id: String) = all("/albums/$id/tracks", false)

    private fun artists(): List<Map<String, Any?>> {
        val r = req("GET", "/users/${uid()}/favorites/artists", mapOf("limit" to "200", "order" to "DATE", "orderDirection" to "DESC"))
        val items = r.optJSONArray("items") ?: return emptyList()
        return (0 until items.length()).mapNotNull { i ->
            val a = items.optJSONObject(i)?.optJSONObject("item") ?: return@mapNotNull null
            mapOf("id" to a.opt("id")?.toString(), "name" to a.optString("name"), "image" to img(a.optString("picture"), "750x750"))
        }
    }

    /** An artist's albums, or their singles and EPs, newest first. */
    private fun artistAlbums(id: String, singles: Boolean): List<Map<String, Any?>> {
        val params = mutableMapOf("limit" to "50", "offset" to "0")
        if (singles) params["filter"] = "EPSANDSINGLES"
        val r = req("GET", "/artists/$id/albums", params)
        val items = r.optJSONArray("items") ?: return emptyList()
        val out = ArrayList<Map<String, Any?>>()
        val seen = HashSet<String>()
        for (i in 0 until items.length()) {
            val a = items.optJSONObject(i) ?: continue
            if (!seen.add(a.optString("title").lowercase())) continue
            out.add(albumMap(a) + ("year" to a.optString("releaseDate").take(4)))
        }
        return out
    }

    private fun artistTracks(id: String): List<Map<String, Any?>> {
        val r = req("GET", "/artists/$id/toptracks", mapOf("limit" to "50"))
        return tracks(r.optJSONArray("items"), false)
    }

    private fun search(q: String): Map<String, Any?> {
        val r = req("GET", "/search", mapOf("query" to q, "types" to "TRACKS,ALBUMS,ARTISTS,PLAYLISTS", "limit" to "25"))
        val albums = r.optJSONObject("albums")?.optJSONArray("items")
        val artists = r.optJSONObject("artists")?.optJSONArray("items")
        val pls = r.optJSONObject("playlists")?.optJSONArray("items")
        return mapOf(
            "tracks" to tracks(r.optJSONObject("tracks")?.optJSONArray("items"), false),
            "albums" to (0 until (albums?.length() ?: 0)).mapNotNull { albums!!.optJSONObject(it)?.let { a -> albumMap(a) } },
            "artists" to (0 until (artists?.length() ?: 0)).mapNotNull { i ->
                artists!!.optJSONObject(i)?.let { a ->
                    mapOf("id" to a.opt("id")?.toString(), "name" to a.optString("name"), "image" to img(a.optString("picture"), "750x750"))
                }
            },
            "playlists" to (0 until (pls?.length() ?: 0)).mapNotNull { i ->
                pls!!.optJSONObject(i)?.let { p ->
                    mapOf("id" to p.optString("uuid"), "title" to p.optString("title"), "count" to p.optInt("numberOfTracks"),
                        "image" to (img(p.optString("squareImage")) ?: img(p.optString("image"), "640x428")), "creator" to "")
                }
            },
        )
    }

    /** Parse an authorized, clear audio-only DASH manifest. Protected manifests are not supported. */
    private fun clearDash(xml: String): Map<String, Any?> {
        require(xml.length <= 2_000_000 && !xml.contains("<!DOCTYPE", true) && !xml.contains("<!ENTITY", true)) { "Invalid DASH manifest" }
        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, true)
        parser.setInput(StringReader(xml))
        var reps = 0
        var hasTemplate = false
        var codec: String? = null
        var sampleRate: Int? = null
        var bandwidth: Int? = null
        var mime: String? = null
        var baseUrl = false
        var relative = false
        while (parser.eventType != XmlPullParser.END_DOCUMENT) {
            if (parser.eventType == XmlPullParser.START_TAG) {
                val name = parser.name
                require(name != "ContentProtection" && name != "pssh" && name != "Laurl") { "Protected DASH is not supported" }
                for (i in 0 until parser.attributeCount) {
                    require(parser.getAttributeName(i) != "href") { "External DASH references are not supported" }
                }
                when(name) {
                    "MPD" -> require(parser.getAttributeValue(null, "type") != "dynamic") { "Live DASH is not supported" }
                    "AdaptationSet" -> { mime = parser.getAttributeValue(null,"mimeType") ?: mime }
                    "Representation" -> {
                        reps++
                        codec = parser.getAttributeValue(null,"codecs")
                        sampleRate = parser.getAttributeValue(null,"audioSamplingRate")?.toIntOrNull()
                        bandwidth = parser.getAttributeValue(null,"bandwidth")?.toIntOrNull()
                        mime = parser.getAttributeValue(null,"mimeType") ?: mime
                    }
                    "BaseURL" -> {
                        val value = parser.nextText().trim()
                        require(value.startsWith("https://")) { "Unsupported DASH base URL" }
                        baseUrl = true
                    }
                    "SegmentTemplate" -> {
                        hasTemplate = true
                        for (a in listOf("initialization", "media")) {
                            val v = parser.getAttributeValue(null,a) ?: continue
                            if (!v.startsWith("https://")) {
                                require(!v.contains("://") && !v.startsWith("//")) { "Unsupported DASH segment URL" }
                                relative = true
                            }
                        }
                    }
                    "SegmentList", "SegmentBase" -> throw IOException("Unsupported DASH segment layout")
                }
            }
            parser.next()
        }
        require(reps == 1 && hasTemplate && (!relative || baseUrl) &&
            (mime?.startsWith("audio/") == true || codec?.contains("flac", true) == true)) { "Unsupported DASH audio manifest" }
        val dir = File(ctx?.cacheDir ?: throw IOException("App not initialized"), "tidal-mpd")
        dir.mkdirs()
        dir.listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86400000L }?.forEach { it.delete() }
        val file = File.createTempFile("audio-", ".mpd", dir)
        file.writeText(xml, Charsets.UTF_8)
        return mapOf("url" to android.net.Uri.fromFile(file).toString(), "codec" to codec,
            "mime" to mime, "sampleRate" to sampleRate, "bitrate" to bandwidth, "manifestType" to "DASH")
    }

    private fun stream(id: String, quality: String, strict: Boolean = false): Map<String, Any?> {
        require(quality in listOf("LOW","HIGH","LOSSLESS","HI_RES_LOSSLESS")) { "Unknown quality" }
        val tries = if (strict) listOf(quality) else when (quality) {
            "LOW" -> listOf("LOW")
            "HIGH" -> listOf("HIGH", "LOW")
            else -> listOf(quality, "LOSSLESS", "HIGH", "LOW")
        }
        val reasons = mutableListOf<String>()
        for (q in tries.distinct()) {
            try {
                val r = req("GET", "/tracks/$id/playbackinfopostpaywall",
                    mapOf("audioquality" to q, "playbackmode" to "STREAM", "assetpresentation" to "FULL"))
                if (r.optString("assetPresentation") == "PREVIEW") throw IOException("Only a preview is available")
                val returned = r.optString("audioQuality").takeIf { it.isNotBlank() }
                if (strict && returned != q) throw IOException("Service returned ${returned ?: "unknown quality"} instead")
                val raw = String(Base64.decode(r.optString("manifest"), Base64.DEFAULT), Charsets.UTF_8)
                val info = when (r.optString("manifestMimeType")) {
                    "application/dash+xml" -> clearDash(raw)
                    "application/vnd.tidal.bts" -> {
                        val manifest = JSONObject(raw)
                        require(manifest.optString("encryptionType", "NONE") == "NONE") { "Protected stream not supported" }
                        val url = manifest.optJSONArray("urls")?.optString(0)
                        require(!url.isNullOrEmpty() && url.startsWith("https://")) { "No HTTPS stream" }
                        fun field(n: String): Int? = manifest.optInt(n,0).takeIf { it > 0 }
                        mapOf("url" to url, "codec" to manifest.optString("codecs").takeIf { it.isNotBlank() },
                            "mime" to manifest.optString("mimeType").takeIf { it.isNotBlank() }, "manifestType" to "Direct",
                            "sampleRate" to field("sampleRate"), "bitDepth" to field("bitDepth"),
                            "bitrate" to field("bitrate"), "channels" to field("channels"))
                    }
                    else -> throw IOException("Unsupported stream manifest")
                }
                fun field(name: String): Int? = r.optInt(name,0).takeIf { it > 0 } ?: (info[name] as? Int)
                return info + mapOf("requested" to quality, "quality" to returned,
                    "sampleRate" to field("sampleRate"), "bitDepth" to field("bitDepth"),
                    "bitrate" to field("bitrate"), "channels" to field("channels"),
                    "fallback" to if (q != quality || (returned != null && returned != quality))
                        (reasons + if (returned != q) listOf("Service returned ${returned ?: "unknown"}") else emptyList()).joinToString("; ").ifBlank { "Requested quality unavailable" } else null)
            } catch (e: Exception) {
                // Do not include signed media URLs in messages.
                val reason = if (e is IOException || e is IllegalArgumentException)
                    (e.message ?: "Stream unavailable").substringBefore("https://").take(160)
                else "Stream manifest could not be read"
                reasons.add("$q: $reason")
            }
        }
        throw IOException(reasons.joinToString("; ").ifBlank { "No playable stream" })
    }

    private fun favoriteIds(): Map<String, Any?> {
        val r = req("GET", "/users/${uid()}/favorites/ids")
        fun ids(k: String): List<String> {
            val a = r.optJSONArray(k) ?: return emptyList()
            return (0 until a.length()).map { a.opt(it).toString() }
        }
        return mapOf("tracks" to ids("TRACK"), "albums" to ids("ALBUM"), "artists" to ids("ARTIST"), "playlists" to ids("PLAYLIST"))
    }

    /** Favorite / unfavorite an album, follow / unfollow an artist, save / unsave a playlist. */
    private fun favorite(type: String, id: String, on: Boolean): Boolean {
        val (seg, key) = when (type) {
            "album" -> "albums" to "albumIds"
            "artist" -> "artists" to "artistIds"
            "playlist" -> "playlists" to "uuids"
            else -> "tracks" to "trackIds"
        }
        if (on) req("POST", "/users/${uid()}/favorites/$seg", body = "$key=$id&onArtifactNotFound=FAIL")
        else req("DELETE", "/users/${uid()}/favorites/$seg/$id")
        return true
    }

    private fun etag(uuid: String): String {
        req("GET", "/playlists/$uuid")
        return lastEtag ?: "*"
    }

    /** Current track ids of one of your playlists, in order. */
    private fun playlistIds(uuid: String): MutableList<String> {
        val out = ArrayList<String>()
        var offset = 0
        while (true) {
            val r = req("GET", "/playlists/$uuid/items", mapOf("limit" to "100", "offset" to "$offset"))
            val items = r.optJSONArray("items") ?: break
            for (i in 0 until items.length()) {
                out.add(items.optJSONObject(i)?.optJSONObject("item")?.opt("id")?.toString() ?: "")
            }
            offset += items.length()
            if (items.length() < 100 || offset >= r.optInt("totalNumberOfItems", 0)) break
        }
        return out
    }

    /**
     * Renames, adds to, removes from and reorders one of your TIDAL playlists.
     * [order] is every track id in the order wanted (left-out ones are removed).
     */
    private fun editPlaylist(uuid: String, title: String?, order: List<String>?, add: List<String>): Boolean {
        if (!title.isNullOrBlank()) {
            req("POST", "/playlists/$uuid", body = "title=${URLEncoder.encode(title, "UTF-8")}", ifNoneMatch = etag(uuid))
        }
        if (add.isNotEmpty()) {
            req("POST", "/playlists/$uuid/items",
                body = "trackIds=${add.joinToString(",")}&onArtifactNotFound=SKIP&onDupes=ADD", ifNoneMatch = etag(uuid))
        }
        if (order == null) return true
        val sim = playlistIds(uuid)
        val keep = order.toSet()
        for (i in sim.indices.reversed()) {
            if (sim[i] !in keep) {
                req("DELETE", "/playlists/$uuid/items/$i", ifNoneMatch = etag(uuid))
                sim.removeAt(i)
            }
        }
        val target = order.filter { it in sim }
        for (i in target.indices) {
            val j = sim.indexOf(target[i])
            if (j == i || j < 0) continue
            req("POST", "/playlists/$uuid/items/$j", body = "toIndex=$i", ifNoneMatch = etag(uuid))
            sim.removeAt(j)
            sim.add(i, target[i])
        }
        return true
    }

    private fun like(id: String, on: Boolean): Boolean {
        if (on) req("POST", "/users/${uid()}/favorites/tracks", body = "trackIds=$id&onArtifactNotFound=FAIL")
        else req("DELETE", "/users/${uid()}/favorites/tracks/$id")
        return true
    }
}
