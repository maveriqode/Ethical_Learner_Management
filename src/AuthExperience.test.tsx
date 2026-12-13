import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { AdminActivationScreen, AuthExperience, LoginScreen, RecoverScreen, ResetPasswordScreen } from "./AuthExperience";

const auth = vi.hoisted(() => ({
  signInWithPassword: vi.fn(),
  verifyOtp: vi.fn(),
  updateUser: vi.fn(),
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
    fireEvent.click(screen.getByRole("button", { name: /^Student Classes, learning & progress$/i }));
    fireEvent.click(screen.getByRole("button", { name: /Continue as Student/i }));
    expect(await screen.findByText("Enter your Login ID.")).toBeTruthy();
    expect(auth.invoke).not.toHaveBeenCalled();
  });

  it("shows a non-enumerating sign-in error and does not leave a loading state", async () => {
    auth.invoke.mockResolvedValue({ data: null, error: { message: "invalid credentials" } });
    render(<LoginScreen unavailable={false}/>);
    fireEvent.click(screen.getByRole("button", { name: /^Student Classes, learning & progress$/i }));
    fireEvent.change(screen.getByLabelText("Login ID"), { target: { value: "EL-ABCDEF123456" } });
    fireEvent.change(screen.getByLabelText("Password"), { target: { value: "password123" } });
    fireEvent.click(screen.getByRole("button", { name: /Continue as Student/i }));
    expect((await screen.findByRole("alert")).textContent).toContain("Check your Login ID and password");
    expect(auth.invoke).toHaveBeenCalledWith("admin-id-auth", { body: { loginId: "EL-ABCDEF123456", password: "password123" } });
    await waitFor(() => expect((screen.getByRole("button", { name: /Continue as Student/i }) as HTMLButtonElement).disabled).toBe(false));
  });

  it("rejects credentials when the selected portal does not match an active assigned role", async () => {
    auth.invoke.mockImplementation(async (name:string) => {
      if (name === "admin-id-auth") return { data: { session: { access_token: "token", refresh_token: "refresh" } }, error: null };
      if (name === "access-context") return { data: { platformRoles: [], memberships: [{ membershipStatus: "active", roles: [{ role: "student", status: "active" }] }] }, error: null };
      return { data: null, error: null };
    });
    auth.setSession.mockResolvedValue({ data: { session: { user: { app_metadata: {} } } }, error: null });
    auth.signOut.mockResolvedValue({ error: null });
    render(<LoginScreen unavailable={false}/>);
    fireEvent.click(screen.getByRole("button", { name: /^Super Admin Platform control & institutions$/i }));
    fireEvent.change(screen.getByLabelText("Login ID"), { target: { value: "EL-ABCDEF123456" } });
    fireEvent.change(screen.getByLabelText("Password"), { target: { value: "password123" } });
    fireEvent.click(screen.getByRole("button", { name: /Continue as Super Admin/i }));
    expect((await screen.findByRole("alert")).textContent).toContain("not assigned to the selected portal");
    expect(auth.signOut).toHaveBeenCalledOnce();
  });

  it("sends a non-enumerating password recovery request by Admin ID", async () => {
    auth.invoke.mockResolvedValue({ data: { accepted: true }, error: null });
    render(<RecoverScreen unavailable={false}/>);
    fireEvent.change(screen.getByLabelText("Admin ID"), { target: { value: "EL-ABCDEF123456" } });
    fireEvent.click(screen.getByRole("button", { name: /send recovery link/i }));
    expect((await screen.findByRole("status")).textContent).toContain("contact your institution administrator");
    expect(auth.invoke).toHaveBeenCalledWith("admin-id-recover", { body: { loginId: "EL-ABCDEF123456" } });
  });

  it("handles an expired or invalid recovery link without allowing a password update", () => {
    window.history.replaceState({}, "", "/reset-password?error=access_denied");
    render(<ResetPasswordScreen unavailable={false} hasSession={false}/>);
    expect(screen.getByText("This reset link is invalid")).toBeTruthy();
    expect(screen.getByRole("alert").textContent).toContain("expired or invalid");
  });

  it("activates a new Institution Admin only after code validation, email OTP and password setup", async () => {
    window.history.replaceState({}, "", "/activate-admin?activation=123e4567-e89b-42d3-a456-426614174000");
    auth.invoke.mockImplementation(async (name:string, options:any) => {
      if (name === "admin-activation-otp") return { data: { status: "otp_sent" }, error: null };
      if (name === "admin-activation" && options.body.action === "context") return { data: { institutionName: "Ethical Learner", needsPasswordSetup: true }, error: null };
      if (name === "admin-activation" && options.body.action === "activate") return { data: { status: "activated", loginId: "EL-ABCDEF123456" }, error: null };
      return { data: null, error: { message: "unexpected call" } };
    });
    auth.verifyOtp.mockResolvedValue({ data: { user: { id: "admin-1", email: "admin@example.test" } }, error: null });
    auth.updateUser.mockResolvedValue({ data: { user: { id: "admin-1" } }, error: null });
    render(<AdminActivationScreen unavailable={false}/>);
    fireEvent.change(screen.getByLabelText("Verified email address"), { target: { value: "admin@example.test" } });
    fireEvent.change(screen.getByLabelText("One-time activation code"), { target: { value: "ELACT-0123456789ABCDEF0123456789ABCDEF" } });
    fireEvent.click(screen.getByRole("button", { name: /send email verification code/i }));
    expect(await screen.findByText(/six-digit verification code has been sent/i)).toBeTruthy();
    fireEvent.change(screen.getByLabelText("Email verification code"), { target: { value: "123456" } });
    fireEvent.click(screen.getByRole("button", { name: /verify email/i }));
    expect(await screen.findByRole("heading", { name: "Create your password" })).toBeTruthy();
    fireEvent.change(screen.getByLabelText("Create password"), { target: { value: "StrongPassword123" } });
    fireEvent.change(screen.getByLabelText("Confirm password"), { target: { value: "StrongPassword123" } });
    fireEvent.click(screen.getByRole("button", { name: /save password/i }));
    expect(await screen.findByRole("heading", { name: "Complete activation" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: /activate institution admin access/i }));
    expect(await screen.findByText("EL-ABCDEF123456")).toBeTruthy();
    expect(auth.verifyOtp).toHaveBeenCalledWith({ email: "admin@example.test", token: "123456", type: "email" });
    expect(auth.updateUser).toHaveBeenCalledWith({ password: "StrongPassword123" });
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
