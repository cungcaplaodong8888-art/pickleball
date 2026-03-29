import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

serve(async (req) => {
  const authHeader = req.headers.get("Authorization")!;
  const supabaseClient = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_ANON_KEY") ?? "",
    { global: { headers: { Authorization: authHeader } } },
  );

  const supabaseAdmin = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  );

  try {
    // 1. Xác thực caller.
    const {
      data: { user: caller },
      error: authError,
    } = await supabaseClient.auth.getUser();

    if (authError || !caller) {
      return new Response("Unauthorized", { status: 401 });
    }

    // 2. Chỉ owner mới có quyền quản lý staff.
    const { data: callerProfile } = await supabaseAdmin
      .from("profiles")
      .select("role")
      .eq("id", caller.id)
      .single();

    if (callerProfile?.role !== "owner") {
      return new Response("Chỉ Owner mới có quyền này", { status: 403 });
    }

    const { action, staff_id, permissions, is_active } = await req.json();

    // 3. Staff phải thuộc quyền managed_by_id của owner hiện tại.
    const { data: staffProfile } = await supabaseAdmin
      .from("profiles")
      .select("managed_by_id")
      .eq("id", staff_id)
      .single();

    if (staffProfile?.managed_by_id !== caller.id) {
      return new Response("Bạn không có quyền thao tác trên nhân sự này", {
        status: 403,
      });
    }

    if (action === "delete") {
      await supabaseAdmin.auth.admin.deleteUser(staff_id);
      return new Response(JSON.stringify({ msg: "Đã xóa sạch data staff" }));
    }

    if (action === "toggle_status") {
      await supabaseAdmin.from("profiles").update({ is_active }).eq("id", staff_id);
      return new Response(JSON.stringify({ msg: "Đã cập nhật trạng thái" }));
    }

    if (action === "update_permissions") {
      await supabaseAdmin.from("staff_permissions").delete().eq("staff_id", staff_id);
      const data = (permissions as string[]).map((p: string) => ({
        staff_id,
        permission_type: p,
      }));
      await supabaseAdmin.from("staff_permissions").insert(data);
      return new Response(JSON.stringify({ msg: "Đã cập nhật quyền" }));
    }

    return new Response(JSON.stringify({ error: "Unknown action" }), {
      status: 400,
    });
  } catch (e) {
    return new Response(
      JSON.stringify({
        error: e instanceof Error ? e.message : String(e),
      }),
      { status: 500 },
    );
  }
});
