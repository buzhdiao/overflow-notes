import { asset } from '@kit.AssetStoreKit'
import { userAuth } from '@kit.UserAuthenticationKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'

function bookAlias(id: string): asset.AssetMap {
  const query: asset.AssetMap = new Map()
  query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('book/' + id))
  return query
}

export async function hasFingerprint(id: string): Promise<boolean> {
  const query = bookAlias(id)
  query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ATTRIBUTES)
  try {
    return (await asset.query(query)).length > 0
  } catch (_) {
    return false
  }
}

export async function forgetFingerprint(id: string): Promise<void> {
  try {
    await asset.remove(bookAlias(id))
  } catch (error) {
    if ((error as BusinessError).code !== asset.ErrorCode.NOT_FOUND) throw new Error('Asset unavailable')
  }
}

export async function enableFingerprint(id: string, key: cryptoFramework.SymKey): Promise<void> {
  userAuth.getAvailableStatus(userAuth.UserAuthType.FINGERPRINT, userAuth.AuthTrustLevel.ATL1)
  const attrs = bookAlias(id)
  const bytes = key.getEncoded().data
  try {
    attrs.set(asset.Tag.SECRET, bytes)
    attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED)
    attrs.set(asset.Tag.REQUIRE_PASSWORD_SET, true)
    attrs.set(asset.Tag.AUTH_TYPE, asset.AuthType.ANY)
    attrs.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE)
    await asset.add(attrs)
  } finally {
    bytes.fill(0)
  }
}

function fingerprintToken(challenge: Uint8Array): Promise<Uint8Array> {
  const param: userAuth.AuthParam = {
    challenge: challenge, authType: [userAuth.UserAuthType.FINGERPRINT], authTrustLevel: userAuth.AuthTrustLevel.ATL1
  }
  const auth = userAuth.getUserAuthInstance(param, { title: '指纹解锁笔记本' })
  return new Promise<Uint8Array>((resolve, reject) => {
    auth.on('result', {
      onResult(result: userAuth.UserAuthResult): void {
        auth.off('result')
        if (result.result === userAuth.UserAuthResultCode.SUCCESS && result.token) resolve(result.token)
        else reject(new Error('Locked'))
      }
    })
    auth.start()
  })
}

export async function fingerprintKey(id: string): Promise<cryptoFramework.SymKey> {
  const query = bookAlias(id)
  const challenge = await asset.preQuery(query)
  try {
    query.set(asset.Tag.AUTH_CHALLENGE, challenge)
    query.set(asset.Tag.AUTH_TOKEN, await fingerprintToken(challenge))
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL)
    const secret = (await asset.query(query))[0].get(asset.Tag.SECRET) as Uint8Array
    try {
      return await cryptoFramework.createSymKeyGenerator('AES256').convertKey({ data: secret })
    } finally {
      secret.fill(0)
    }
  } finally {
    const handle: asset.AssetMap = new Map()
    handle.set(asset.Tag.AUTH_CHALLENGE, challenge)
    await asset.postQuery(handle).catch(() => {})
  }
}
