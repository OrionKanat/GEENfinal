// Import the Supabase client for server-side RPC calls.
import { createClient } from "npm:@supabase/supabase-js@2";

// Initialize using environment variables; never expose the service-role key to firmware or browser.
const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  {
    // Disable persistent sessions and automatic token refresh for this server-side client.
    auth: {
      persistSession: false,
      autoRefreshToken: false,
    },
  }
);

// Handle incoming HTTP requests.
Deno.serve(async (req) => {
  // Accept only POST uploads.
  if (req.method !== "POST") {
    return Response.json(
      { error: "Method not allowed" },
      { status: 405 }
    );
  }

  try {
    // Read the ESP32 private upload key from the request header.
    const deviceKey = req.headers.get("x-device-key");

    // Reject missing credentials with HTTP 401.
    if (!deviceKey) {
      return Response.json(
        { error: "Missing device key" },
        { status: 401 }
      );
    }

    // Parse the incoming JSON payload.
    const body = await req.json();

    // Validate hardware ID type and batch size before calling the database.
    if (
      typeof body.device_id !== "string" ||
      !Array.isArray(body.catches) ||
      body.catches.length < 1 ||
      body.catches.length > 100
    ) {
      return Response.json(
        { error: "Invalid request" },
        { status: 400 }
      );
    }

    // Pass the device UUID, key and catch array to the database for authentication and insertion.
    const { data, error } = await supabase.rpc(
      "ingest_device_catches",
      {
        p_device_id: body.device_id,
        p_device_key: deviceKey,
        p_catches: body.catches,
      }
    );

    // Validate hardware ID type and batch size before calling the database.
    if (error) {
      console.error(
        "Upload rejected:",
        error.code,
        error.message
      );

      return Response.json(
        { error: "Upload rejected" },
        { status: 400 }
      );
    }

    // Return the database result, including inserted and duplicate counts.
    return Response.json(data, { status: 200 });

  // Handle malformed JSON or other exceptions with HTTP 400.
  } catch {
    return Response.json(
      { error: "Invalid JSON request" },
      { status: 400 }
    );
  }
});
