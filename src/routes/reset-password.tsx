import { useState } from "react";
import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Logo } from "@/components/brand";
import { useSessionUser } from "@/hooks/use-platform";
import { supabase } from "@/integrations/supabase/client";

export const Route = createFileRoute("/reset-password")({
  head: () => ({
    meta: [
      { title: "Reset your password — Worldwide Forex Trading Company" },
      {
        name: "description",
        content: "Get a link by email to choose a new password for your client account.",
      },
      { name: "robots", content: "noindex" },
    ],
  }),
  component: ResetPasswordPage,
});

function ResetPasswordPage() {
  const { data: user } = useSessionUser();
  const navigate = useNavigate();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [busy, setBusy] = useState(false);
  const [sent, setSent] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function sendLink(event: React.FormEvent) {
    event.preventDefault();
    setError(null);
    const value = email.trim();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)) {
      setError("Please enter a valid email address.");
      return;
    }

    setBusy(true);
    const { error: failed } = await supabase.auth.resetPasswordForEmail(value, {
      redirectTo: `${window.location.origin}/reset-password`,
    });
    setBusy(false);
    if (failed) setError(failed.message);
    else setSent(true);
  }

  async function savePassword(event: React.FormEvent) {
    event.preventDefault();
    setError(null);
    if (password.length < 8) {
      setError("Choose a password of at least 8 characters.");
      return;
    }
    if (password !== confirm) {
      setError("The two passwords do not match.");
      return;
    }

    setBusy(true);
    const { error: failed } = await supabase.auth.updateUser({ password });
    setBusy(false);
    if (failed) {
      setError(failed.message);
      return;
    }
    await navigate({ to: "/dashboard" });
  }

  return (
    <div className="bg-hero flex min-h-screen flex-col items-center px-4 py-10">
      <Logo />
      <main className="mt-8 w-full max-w-md rounded-2xl border bg-card p-6 shadow-card sm:p-8">
        <h1 className="text-2xl font-semibold">
          {user ? "Choose a new password" : "Reset your password"}
        </h1>
        <p className="mt-1 text-sm text-muted-foreground">
          {user
            ? (user.email ?? "")
            : "Enter your email and we will send you a link to choose a new password."}
        </p>
        <div className="mt-6 space-y-4">
          {error && (
            <p
              role="alert"
              className="rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-sm text-destructive"
            >
              {error}
            </p>
          )}
          {user ? (
            <form onSubmit={savePassword} className="space-y-3" noValidate>
              <div className="space-y-1.5">
                <Label htmlFor="new-password">New password</Label>
                <Input
                  id="new-password"
                  type="password"
                  autoComplete="new-password"
                  value={password}
                  onChange={(event) => setPassword(event.target.value)}
                />
              </div>
              <div className="space-y-1.5">
                <Label htmlFor="confirm-password">Repeat new password</Label>
                <Input
                  id="confirm-password"
                  type="password"
                  autoComplete="new-password"
                  value={confirm}
                  onChange={(event) => setConfirm(event.target.value)}
                />
              </div>
              <Button type="submit" className="w-full" disabled={busy}>
                {busy ? "Please wait..." : "Save password"}
              </Button>
            </form>
          ) : sent ? (
            <p
              role="status"
              className="rounded-md border border-primary/40 bg-primary/10 px-3 py-2 text-sm"
            >
              If an account exists for that address, a link is on its way. Open it on this device to
              choose a new password.
            </p>
          ) : (
            <form onSubmit={sendLink} className="space-y-3" noValidate>
              <div className="space-y-1.5">
                <Label htmlFor="reset-email">Email</Label>
                <Input
                  id="reset-email"
                  type="email"
                  autoComplete="email"
                  inputMode="email"
                  placeholder="you@example.com"
                  value={email}
                  onChange={(event) => setEmail(event.target.value)}
                />
              </div>
              <Button type="submit" className="w-full" disabled={busy}>
                {busy ? "Please wait..." : "Email me a link"}
              </Button>
            </form>
          )}
        </div>
      </main>
      <Link
        to={user ? "/profile" : "/auth"}
        className="mt-6 text-sm text-muted-foreground hover:text-foreground"
      >
        {user ? "Back to profile" : "Back to login"}
      </Link>
    </div>
  );
}
