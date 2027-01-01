import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { jsonHandler } from '../_shared/http.ts'
import { redeemInvite } from '../_shared/invites.ts'

serve(jsonHandler(redeemInvite))
