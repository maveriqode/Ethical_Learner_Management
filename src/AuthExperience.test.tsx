import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { AuthExperience, LoginScreen, RecoverScreen, ResetPasswordScreen } from "./AuthExperience";

const auth = vi.hoisted(() => ({
  signInWithPassword: vi.fn(),
  setSession: vi.fn(),
  resetPasswordForEmail: vi.fn(),
  getSession: vi.fn(),
  getUser: vi.fn(),
  onAuthStateChange: vi.fn(),
  signOut: vi.fn(),
  invoke: vi.fn(),
}));
vi.mock("./lib/supabase", () => ({
  isSupabaseConfigured: true,
  getSupabaseClient: () => ({ auth, functions: { invoke: auth.invoke } }),
}));

describe("authentication screens", () => {
  afterEach(() => cleanup());
  beforeEach(() => { Object.values(auth).forEach(mock => mock.mockReset()); window.history.replaceState({}, "", "/"); });

  it("validates missing login credentials before calling Auth", async () => {
    render(<LoginScreen unavailable={false}/>);
    fireEvent.click(screen.getByRole("button", { name: /sign in/i }));
    expect(await screen.findByText("Enter your Admin ID.")).toBeTruthy();
    expect(auth.invoke).not.toHaveBeenCalled();
  });

  it("shows a non-enumerating sign-in error and does not leave a loading state", async () => {
    auth.invoke.mockResolvedValue({ data: null, error: { message: "invalid credentials" } });
    render(<LoginScreen unavailable={false}/>);
    fireEvent.change(screen.getByLabelText("Admin ID"), { target: { value: "EL-ABCDEF123456" } });
    fireEvent.change(screen.getByLabelText("Password"), { target: { value: "password123" } });
    fireEvent.click(screen.getByRole("button", { name: /sign in/i }));
    expect((await screen.findByRole("alert")).textContent).toContain("Check your Admin ID and password");
    expect(auth.invoke).toHaveBeenCalledWith("admin-id-auth", { body: { loginId: "EL-ABCDEF123456", password: "password123" } });
    await waitFor(() => expect((screen.getByRole("button", { name: /sign in/i }) as HTMLButtonElement).disabled).toBe(false));
  });

  it("sends a recovery request with a same-origin reset destination and generic response", async () => {
    auth.resetPasswordForEmail.mockResolvedValue({ error: null });
    render(<RecoverScreen unavailable={false}/>);
    fireEvent.change(screen.getByLabelText("Email address"), { target: { value: "PERSON@example.test" } });
    fireEvent.click(screen.getByRole("button", { name: /send recovery link/i }));
    expect((await screen.findByRole("status")).textContent).toContain("If an account exists for that address");
    expect(auth.resetPasswordForEmail).toHaveBeenCalledWith("person@example.test", { redirectTo: `${window.location.origin}/reset-password` });
  });

  it("handles an expired or invalid recovery link without allowing a password update", () => {
    window.history.replaceState({}, "", "/reset-password?error=access_denied");
    render(<ResetPasswordScreen unavailable={false} hasSession={false}/>);
    expect(screen.getByText("This reset link is invalid")).toBeTruthy();
    expect(screen.getByRole("alert").textContent).toContain("expired or invalid");
  });

  it("rejects a restored session that fails server-side getUser validation", async () => {
    auth.getSession.mockResolvedValue({ data: { session: { access_token: "session", user: { id: "user-1", email: "person@example.test" } } } });
    auth.getUser.mockResolvedValue({ data: { user: null }, error: { message: "expired" } });
    auth.signOut.mockResolvedValue({ error: null });
    auth.onAuthStateChange.mockReturnValue({ data: { subscription: { unsubscribe: vi.fn() } } });
    render(<AuthExperience>{()=><p>Private workspace</p>}</AuthExperience>);
    expect(await screen.findByRole("heading", { name: "Sign in to your workspace" })).toBeTruthy();
    expect(auth.signOut).toHaveBeenCalledOnce();
    expect(screen.queryByText("Private workspace")).toBeNull();
  });

  it("clears the authenticated workspace on logout", async () => {
    const user={id:"user-2",email:"admin@example.test"};
    auth.getSession.mockResolvedValue({data:{session:{access_token:"session",user}}});
    auth.getUser.mockResolvedValue({data:{user},error:null});
    auth.signOut.mockResolvedValue({error:null});
    auth.invoke.mockResolvedValue({data:{userId:user.id,memberships:[{institutionId:"tenant-1",membershipId:"member-1",membershipStatus:"active",roles:[{role:"admin",scope:"institution",branchId:null,status:"active",startsAt:"now",endsAt:null}],branches:[]}]},error:null});
    auth.onAuthStateChange.mockReturnValue({data:{subscription:{unsubscribe:vi.fn()}}});
    render(<AuthExperience>{({logout})=><button onClick={()=>void logout()}>Test logout</button>}</AuthExperience>);
    fireEvent.click(await screen.findByRole("button",{name:"Test logout"}));
    expect(await screen.findByRole("heading",{name:"Sign in to your workspace"})).toBeTruthy();
    expect(auth.signOut).toHaveBeenCalledOnce();
    expect(screen.queryByText("Private workspace")).toBeNull();
  });
});
