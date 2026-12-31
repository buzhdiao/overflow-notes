package dev.pdca.diary

import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

object Secrets {
    private val random = SecureRandom()
    fun random(size: Int = 32) = ByteArray(size).also(random::nextBytes)
    fun encode(bytes: ByteArray): String = Base64.getEncoder().encodeToString(bytes)
    fun decode(value: String): ByteArray = Base64.getDecoder().decode(value)

    fun derive(password: String, salt: ByteArray): ByteArray {
        require(password.isNotEmpty() && salt.size == 32)
        val spec = PBEKeySpec(password.toCharArray(), salt, 600_000, 256)
        return try { SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded }
        finally { spec.clearPassword() }
    }

    fun transform(key: ByteArray, nonce: ByteArray, identity: String, data: ByteArray, encrypt: Boolean): ByteArray {
        require(nonce.size == 12 && key.size == 32)
        return Cipher.getInstance("AES/GCM/NoPadding").run {
            init(if (encrypt) Cipher.ENCRYPT_MODE else Cipher.DECRYPT_MODE,
                SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
            updateAAD(identity.toByteArray())
            doFinal(data)
        }
    }

    fun seal(key: ByteArray, identity: String, text: String): String {
        val nonce = random(12)
        return encode(nonce) + "." + encode(transform(key, nonce, identity, text.toByteArray(), true))
    }

    fun open(key: ByteArray, identity: String, sealed: String): String {
        val parts = sealed.split('.')
        require(parts.size == 2)
        return transform(key, decode(parts[0]), identity, decode(parts[1]), false).decodeToString(throwOnInvalidSequence = true)
    }
}

const val PRIVATE = "private-diary/key"
fun proofFor(scope: String) = when (scope) {
    PRIVATE -> "PDCA private diary"
    "app" -> "Android app lock"
    else -> "notebook"
}
