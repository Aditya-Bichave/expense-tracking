import { create, getNumericDate } from 'https://deno.land/x/djwt@v2.8/mod.ts'

export interface ServiceAccount {
  client_email: string
  private_key: string
  project_id: string
}

const tokenTtlMs = 50 * 60 * 1000 // Google tokens last 60 minutes.
let cachedToken: { value: string; expiresAt: number } | null = null
let pendingToken: Promise<string> | null = null

async function importPrivateKey(pem: string): Promise<CryptoKey> {
  const base64 = pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')
  const der = Uint8Array.from(atob(base64), (char) => char.charCodeAt(0))
  return await crypto.subtle.importKey(
    'pkcs8',
    der,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  )
}

async function fetchAccessToken(account: ServiceAccount): Promise<string> {
  const assertion = await create(
    { alg: 'RS256', typ: 'JWT' },
    {
      iss: account.client_email,
      sub: account.client_email,
      aud: 'https://oauth2.googleapis.com/token',
      iat: getNumericDate(0),
      exp: getNumericDate(3600),
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
    },
    // djwt signs with a CryptoKey, not with the PEM text.
    await importPrivateKey(account.private_key),
  )
  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  })
  if (!response.ok) {
    throw new Error(`Google token request failed with ${response.status}`)
  }
  const { access_token: value } = await response.json()
  cachedToken = { value, expiresAt: Date.now() + tokenTtlMs }
  return value
}

export async function getAccessToken(account: ServiceAccount): Promise<string> {
  if (cachedToken && Date.now() < cachedToken.expiresAt) return cachedToken.value
  // Concurrent requests share one token fetch.
  pendingToken ??= fetchAccessToken(account).finally(() => {
    pendingToken = null
  })
  return await pendingToken
}

export type SendResult = 'sent' | 'dead_token' | 'failed'

export async function sendPush(
  account: ServiceAccount,
  accessToken: string,
  deviceToken: string,
  message: { notification: Record<string, string>; data: Record<string, string> },
): Promise<SendResult> {
  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ message: { ...message, token: deviceToken } }),
    },
  )
  if (response.ok) return 'sent'

  const body = await response.json().catch(() => null)
  const errorCode = body?.error?.details?.find(
    (detail: { errorCode?: string }) => detail.errorCode,
  )?.errorCode
  // INVALID_ARGUMENT can also mean a malformed message, so it must not delete
  // the user's device registration.
  if (response.status === 404 || errorCode === 'UNREGISTERED') {
    return 'dead_token'
  }
  console.error('FCM dispatch failed:', response.status, body?.error?.status)
  return 'failed'
}
