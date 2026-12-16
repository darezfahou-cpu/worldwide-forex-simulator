import { useEffect, useState } from "react";
import type { ReactNode } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { useRouter } from "@tanstack/react-router";
import type { User } from "@supabase/supabase-js";
import { supabase } from "@/integrations/supabase/client";
import { SessionContext, type SessionUser } from "@/components/auth-session-context";

function toUser(user: User | null | undefined): SessionUser | null {
  if (!user) return null;
  const name: unknown = user.user_metadata["full_name"];
  return {
    id: user.id,
    email: user.email ?? null,
    name: typeof name === "string" && name ? name : null,
  };
}

export function AuthSessionProvider({ children }: { children: ReactNode }) {
  const router = useRouter();
  const queryClient = useQueryClient();
  const [user, setUser] = useState<SessionUser | null>(null);

  useEffect(() => {
    const apply = (next: SessionUser | null) =>
      setUser((previous) =>
        previous?.id === next?.id &&
        previous?.email === next?.email &&
        previous?.name === next?.name
          ? previous
          : next,
      );

    void supabase.auth.getSession().then(({ data }) => apply(toUser(data.session?.user)));
    const { data } = supabase.auth.onAuthStateChange((event, session) => {
      apply(toUser(session?.user));
      if (event !== "SIGNED_IN" && event !== "SIGNED_OUT" && event !== "USER_UPDATED") return;
      void router.invalidate();
      if (event !== "SIGNED_OUT") void queryClient.invalidateQueries();
    });

    return () => data.subscription.unsubscribe();
  }, [router, queryClient]);

  return <SessionContext.Provider value={user}>{children}</SessionContext.Provider>;
}
