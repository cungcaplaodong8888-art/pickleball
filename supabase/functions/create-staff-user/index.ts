import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );

    // 1. Xác thực người gọi phải là owner.
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("Missing Authorization header");

    const {
      data: { user: caller },
      error: authError,
    } = await supabaseAdmin.auth.getUser(authHeader.replace("Bearer ", ""));

    if (authError || !caller) throw new Error("Unauthorized caller");

    const { data: callerProfile } = await supabaseAdmin
      .from("profiles")
      .select("role")
      .eq("id", caller.id)
      .single();

    if (String(callerProfile?.role ?? "").trim().toLowerCase() !== "owner") {
      throw new Error("Only owners can create staff");
    }

    // 1.5. Giới hạn mỗi owner tối đa 5 staff.
    const { count: existingStaffCount, error: countError } = await supabaseAdmin
      .from("profiles")
      .select("id", { count: "exact", head: true })
      .eq("role", "staff")
      .eq("managed_by_id", caller.id);

    if (countError) throw countError;
    if ((existingStaffCount ?? 0) >= 5) {
      return new Response(
        JSON.stringify({ error: "Bạn đã đạt giới hạn tối đa 5 nhân viên" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 400,
        },
      );
    }

    // 2. Nhận payload và log để debug.
    const { email, password, display_name, managed_by_id } = await req.json();
    console.log(
      `[Debug] Đang xử lý tạo staff: ${email} cho Owner: ${managed_by_id}`,
    );

    if (!email || !password || !display_name || managed_by_id !== caller.id) {
      throw new Error("Invalid payload");
    }

    // 3. Tạo Auth user.
    const { data: authData, error: createAuthError } = await supabaseAdmin.auth
      .admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { display_name, role: "staff" },
      });

    if (createAuthError || !authData.user) {
      console.error("[Error Auth]:", createAuthError?.message);
      throw createAuthError ?? new Error("Failed to create auth user");
    }

    // 4. Upsert profile theo schema hiện tại.
    const { error: profileError } = await supabaseAdmin
      .from("profiles")
      .upsert({
        id: authData.user.id,
        display_name,
        role: "staff",
        managed_by_id,
        is_active: true,
        is_verified: true,
        email,
        updated_at: new Date().toISOString(),
      });

    if (profileError) {
      console.error("[Error Profiles Table]:", profileError.message);
      await supabaseAdmin.auth.admin.deleteUser(authData.user.id);
      throw profileError;
    }

    return new Response(
      JSON.stringify({ message: "Staff created successfully" }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 200,
      },
    );
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error("[Final Error]:", message);
    return new Response(JSON.stringify({ error: message }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
      status: 500,
    });
  }
});
