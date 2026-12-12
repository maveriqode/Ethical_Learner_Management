const modules = [
  "Admissions",
  "Learners",
  "Finance",
  "Mentoring",
  "Administration",
];

export default function App() {
  return (
    <main className="min-h-screen bg-background text-foreground">
      <div className="mx-auto flex min-h-screen max-w-7xl flex-col px-6 py-8 sm:px-10">
        <header className="flex items-center justify-between border-b border-border pb-6">
          <div>
            <p className="text-sm font-medium text-primary">ETHICAL LEARNER</p>
            <h1 className="mt-1 text-2xl font-semibold tracking-tight">
              Management OS
            </h1>
          </div>
          <span className="rounded-full border border-border px-3 py-1 text-xs text-muted-foreground">
            Phase 0 foundation
          </span>
        </header>

        <section className="grid flex-1 content-center gap-8 py-12 lg:grid-cols-[1.2fr_0.8fr]">
          <div>
            <p className="text-sm font-medium text-primary">A dedicated system</p>
            <h2 className="mt-3 max-w-2xl text-4xl font-semibold tracking-tight sm:text-5xl">
              A secure foundation for learner operations.
            </h2>
            <p className="mt-5 max-w-xl text-base leading-7 text-muted-foreground">
              This independent application will bring admissions, finance,
              mentoring, and learner records into one carefully governed workspace.
            </p>
          </div>
          <aside className="rounded-xl border border-border bg-card p-6 shadow-sm">
            <h3 className="font-semibold">Planned workspaces</h3>
            <ul className="mt-4 divide-y divide-border">
              {modules.map((module) => (
                <li className="py-3 text-sm" key={module}>{module}</li>
              ))}
            </ul>
            <p className="mt-4 text-xs leading-5 text-muted-foreground">
              Access becomes available only after trusted authentication and
              server-enforced authorization are implemented.
            </p>
          </aside>
        </section>

        <footer className="border-t border-border pt-5 text-xs text-muted-foreground">
          Separate frontend and database project · No public website integration
        </footer>
      </div>
    </main>
  );
}
