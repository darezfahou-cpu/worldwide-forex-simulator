import { useContext } from "react";
import { SessionContext } from "@/components/auth-session-context";

export function useSession() {
  const user = useContext(SessionContext);
  return { data: user ? { user } : null };
}
