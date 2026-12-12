import { createClient, type SupabaseClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL?.trim();
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY?.trim();

export const isSupabaseConfigured = Boolean(url && anonKey);

let client: SupabaseClient | undefined;
export function getSupabaseClient(): SupabaseClient {
  if (!isSupabaseConfigured || !url || !anonKey) {
    throw new Error("Authentication is unavailable until the public Supabase URL and anon key are configured.");
  }
  client ??= createClient(url, anonKey, {
    auth: { autoRefreshToken: true, persistSession: true, detectSessionInUrl: true },
  });
  return client;
}
