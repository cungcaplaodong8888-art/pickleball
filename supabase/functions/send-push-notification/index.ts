import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { JWT } from "https://esm.sh/google-auth-library@8.7.0"

serve(async (req) => {
  try {
    // 1. Nhận dữ liệu gửi từ App hoặc Database Webhook
    const { fcm_token, title, body, data } = await req.json()

    // 2. Lấy thông tin từ Secrets trên Dashboard
    const clientEmail = Deno.env.get('FIREBASE_CLIENT_EMAIL')
    const privateKey = Deno.env.get('FIREBASE_PRIVATE_KEY')?.replace(/\\n/g, '\n')
    const projectId = Deno.env.get('FIREBASE_PROJECT_ID')

    // 3. Tạo Token xác thực với Google
    const client = new JWT({
      email: clientEmail,
      key: privateKey,
      scopes: ['https://www.googleapis.com/auth/cloud-platform'],
    })

    const gToken = await client.getAccessToken()

    // 4. Gọi API Firebase để gửi Push
    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
      {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${gToken.token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          message: {
            token: fcm_token,
            notification: { title, body },
            data: data || {}, // Các thông tin thêm (id trận đấu, v.v.)
          },
        }),
      }
    )

    const result = await res.json()
    return new Response(
      JSON.stringify(result),
      { status: 200, headers: { "Content-Type": "application/json" } }
    )
  } catch (error) {
    return new Response(
      JSON.stringify({ error: error.message }),
      { status: 500 }
    )
  }
})
