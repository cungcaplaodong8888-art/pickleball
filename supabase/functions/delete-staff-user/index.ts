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

    // 1. Xác thực người gọi bằng access token từ Authorization header.
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("Missing Authorization header");

    const token = authHeader.replace("Bearer ", "").trim();
    const {
      data: { user: owner },
      error: authError,
    } = await supabaseAdmin.auth.getUser(token);

    if (authError || !owner) throw new Error("Unauthorized");

    // 2. Chỉ cho phép tài khoản owner thực hiện xóa staff.
    const { data: profile } = await supabaseAdmin
      .from("profiles")
      .select("role")
      .eq("id", owner.id)
      .single();

    if (String(profile?.role ?? "").trim().toLowerCase() !== "owner") {
      throw new Error("Only owners can delete staff");
    }

    // 3. Chỉ cho xóa staff thuộc managed_by_id của owner hiện tại.
    const { userId } = await req.json();
    if (!userId) throw new Error("User ID is required");

    const { data: staffMember } = await supabaseAdmin
      .from("profiles")
      .select("id")
      .eq("id", userId)
      .eq("managed_by_id", owner.id)
      .single();

    if (!staffMember) {
      throw new Error("Staff not found or not managed by you");
    }

    const { error: deleteError } = await supabaseAdmin.auth.admin.deleteUser(
      userId,
    );
    if (deleteError) throw deleteError;

    return new Response(JSON.stringify({ message: "Staff deleted" }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
      status: 200,
    });
  } catch (error) {
    return new Response(
      JSON.stringify({
        error: error instanceof Error ? error.message : String(error),
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 400,
      },
    );
  }
});
