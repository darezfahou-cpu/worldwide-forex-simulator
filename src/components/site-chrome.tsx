import { Link } from "@tanstack/react-router";
import { Button } from "@/components/ui/button";
import { Logo } from "@/components/brand";
import { useSessionUser } from "@/hooks/use-platform";
import { SUPPORT_EMAIL, SUPPORT_WHATSAPP, SUPPORT_WHATSAPP_URL } from "@/lib/support";

export function SiteHeader() {
  const { data: user } = useSessionUser();
  return (
    <header className="sticky top-0 z-40 border-b bg-background/85 backdrop-blur-md">
      <div className="mx-auto grid h-16 max-w-6xl grid-cols-[minmax(0,1fr)_auto] items-center gap-3 px-4 sm:px-6">
        <div className="flex min-w-0 items-center gap-10">
          <Logo />
          <nav className="hidden items-center gap-6 text-sm text-muted-foreground lg:flex" aria-label="Main">
            <a href="/#services" className="hover:text-foreground">Services</a>
            <a href="/#markets" className="hover:text-foreground">Market insights</a>
            <a href="/#why-us" className="hover:text-foreground">Why choose us</a>
            <a href="/#faq" className="hover:text-foreground">FAQ</a>
          </nav>
        </div>
        <div className="flex items-center gap-2">
          {user ? (
            <Button asChild size="sm">
              <Link to="/dashboard">My dashboard</Link>
            </Button>
          ) : (
            <>
              <Button asChild size="sm" variant="ghost">
                <Link to="/auth">Login</Link>
              </Button>
              <Button asChild size="sm">
                <Link to="/auth" search={{ mode: "register" }}>
                  Get Started
                </Link>
              </Button>
            </>
          )}
        </div>
      </div>
    </header>
  );
}

export function SiteFooter() {
  return (
    <footer className="border-t bg-card/40">
      <div className="mx-auto grid max-w-6xl gap-10 px-4 py-12 sm:px-6 md:grid-cols-[1.4fr_1fr_1fr]">
        <div>
          <Logo />
          <p className="mt-4 max-w-sm text-sm leading-relaxed text-muted-foreground">
            A forex trading platform with personal client accounts, a wallet and a market dashboard. This
            version runs on simulated balances and sample market data.
          </p>
        </div>
        <div>
          <h3 className="text-sm font-semibold">Contact</h3>
          <ul className="mt-4 space-y-2 text-sm text-muted-foreground">
            <li>
              Email:{" "}
              <a href={`mailto:${SUPPORT_EMAIL}`} className="break-all hover:text-foreground">
                {SUPPORT_EMAIL}
              </a>
            </li>
            <li>
              WhatsApp:{" "}
              <a href={SUPPORT_WHATSAPP_URL} target="_blank" rel="noreferrer" className="hover:text-foreground">
                {SUPPORT_WHATSAPP}
              </a>
            </li>
          </ul>
        </div>
        <div>
          <h3 className="text-sm font-semibold">Legal</h3>
          <ul className="mt-4 space-y-2 text-sm text-muted-foreground">
            <li><Link to="/risk-disclosure" className="hover:text-foreground">Risk disclosure</Link></li>
            <li><Link to="/terms" className="hover:text-foreground">Terms of use</Link></li>
            <li><Link to="/privacy" className="hover:text-foreground">Privacy policy</Link></li>
          </ul>
        </div>
      </div>
      <div className="border-t">
        <div className="mx-auto max-w-6xl space-y-3 px-4 py-6 text-xs leading-relaxed text-muted-foreground sm:px-6">
          <p>
            <span className="font-semibold text-foreground">Risk disclosure: </span>
            Trading foreign exchange on margin carries a high level of risk and may not be suitable for
            everyone. You can lose more than you put in. Nothing on this website is investment advice.
          </p>
          <p>
            <span className="font-semibold text-foreground">Simulation notice: </span>
            Account balances, deposits, withdrawals, trades and market prices on this platform are simulated
            for demonstration. No real money is held, traded or paid out, and no licence or regulatory
            authorisation is claimed.
          </p>
          <p>© {new Date().getFullYear()} Worldwide Forex Trading Company.</p>
        </div>
      </div>
    </footer>
  );
}

export function LegalPage({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div className="flex min-h-screen flex-col">
      <SiteHeader />
      <main className="mx-auto w-full max-w-3xl flex-1 px-4 py-12 sm:px-6">
        <h1 className="text-3xl font-semibold sm:text-4xl">{title}</h1>
        <div className="mt-6 space-y-4 text-sm leading-relaxed text-muted-foreground [&_h2]:pt-4 [&_h2]:text-lg [&_h2]:font-semibold [&_h2]:text-foreground">
          {children}
        </div>
      </main>
      <SiteFooter />
    </div>
  );
}
