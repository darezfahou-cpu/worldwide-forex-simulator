import { createContext } from "react";

export type SessionUser = { id: string; email: string | null; name: string | null };

export const SessionContext = createContext<SessionUser | null>(null);
