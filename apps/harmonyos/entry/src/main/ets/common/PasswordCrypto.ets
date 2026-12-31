import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'

export async function deriveKey(password: string, salt: Uint8Array): Promise<cryptoFramework.SymKey> {
  const spec: cryptoFramework.PBKDF2Spec = {
    algName: 'PBKDF2', password: new util.TextEncoder().encodeInto(password),
    salt: salt, iterations: 600000, keySize: 32
  }
  const raw = await cryptoFramework.createKdf('PBKDF2|SHA256').generateSecret(spec)
  try {
    return await cryptoFramework.createSymKeyGenerator('AES256').convertKey(raw)
  } finally {
    raw.data.fill(0)
  }
}

export async function cryptRecord(key: cryptoFramework.SymKey, nonce: Uint8Array, aad: Uint8Array,
  data: Uint8Array, writing: boolean): Promise<Uint8Array> {
  const params: cryptoFramework.GcmParamsSpec = {
    algName: 'GcmParamsSpec', iv: { data: nonce }, aad: { data: aad },
    authTag: { data: writing ? new Uint8Array(16) : data.slice(-16) }
  }
  const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding')
  await cipher.init(writing ? cryptoFramework.CryptoMode.ENCRYPT_MODE :
    cryptoFramework.CryptoMode.DECRYPT_MODE, key, params)
  const result = await cipher.doFinal({ data: writing ? data : data.slice(0, -16) })
  return result.data
}

const base64 = new util.Base64Helper()
const encoder = new util.TextEncoder()

export async function seal(key: cryptoFramework.SymKey, identity: string, text: string): Promise<string> {
  const nonce = (await cryptoFramework.createRandom().generateRandom(12)).data
  const cipher = await cryptRecord(key, nonce, encoder.encodeInto(identity), encoder.encodeInto(text), true)
  return base64.encodeToStringSync(nonce) + '.' + base64.encodeToStringSync(cipher)
}

export async function unseal(key: cryptoFramework.SymKey, identity: string, value: string): Promise<string> {
  const parts = value.split('.')
  if (parts.length !== 2) throw new Error('Invalid notebook record')
  const plain = await cryptRecord(key, base64.decodeSync(parts[0]), encoder.encodeInto(identity),
    base64.decodeSync(parts[1]), false)
  return util.TextDecoder.create('utf-8').decodeToString(plain)
}
