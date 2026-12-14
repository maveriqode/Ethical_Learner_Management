import { ArrowRight, BookOpen, GraduationCap, Users, UserPlus, ShieldCheck } from "lucide-react";

type Props = { onNavigate: (module: string) => void; onOpenUsers: () => void };

const steps = [
  { number: "01", title: "Create mentor & student accounts", description: "Generate Login IDs and one-time temporary passwords. No email or invitation flow.", detail: "First sign-in requires a password change.", icon: UserPlus, action: "Open user management", run: (p: Props) => p.onOpenUsers() },
  { number: "02", title: "Create your course", description: "Add the course code and name once. Reuse it while organising your academic batches.", detail: "Existing courses remain available.", icon: BookOpen, action: "Open courses & batches", run: (p: Props) => p.onNavigate("Courses & batches") },
  { number: "03", title: "Create the batch", description: "Add a batch code and display name under Courses & batches.", detail: "Activate the batch before assigning people.", icon: GraduationCap, action: "Open batch setup", run: (p: Props) => p.onNavigate("Courses & batches") },
  { number: "04", title: "Assign mentor & learners", description: "Assign an active branch mentor to the batch, then enrol active learners in the same branch.", detail: "Only active, authorised accounts appear in assignment lists.", icon: Users, action: "Open assignments", run: (p: Props) => p.onNavigate("Mentors & staff") },
];

export default function AcademicSetup({ onNavigate, onOpenUsers }: Props) {
  const props = { onNavigate, onOpenUsers };
  return <section className="academic-page">
    <div className="academic-heading">
      <div className="academic-icon"><GraduationCap size={22}/></div>
      <div><p className="eyebrow">ACADEMIC OPERATIONS · GUIDED SETUP</p><h1>Academic Setup</h1><p>Set up a branch in a simple sequence. Each step opens the existing live workflow.</p></div>
    </div>
    <div className="academic-alert"><ShieldCheck size={16}/> Secure setup · All records remain institution- and branch-scoped. Existing approval and first-login password rules stay in force.</div>
    <div className="academic-card">
      <div className="academic-card-head"><div><h2>Set up your academic workspace</h2><p>Complete these steps in order. You can return to any step later.</p></div></div>
      <div className="academic-setup-steps">
        {steps.map((step, index) => {
          const Icon = step.icon;
          return <article className="academic-setup-step" key={step.number}>
            <div className="academic-setup-step-number">{step.number}</div>
            <div className="academic-setup-step-icon"><Icon size={19}/></div>
            <div className="academic-setup-step-copy"><h3>{step.title}</h3><p>{step.description}</p><small>{step.detail}</small></div>
            <button className="academic-primary" onClick={() => step.run(props)}>{step.action}<ArrowRight size={15}/></button>
          </article>;
        })}
      </div>
    </div>
    <div className="academic-help">Tip: Create and activate the mentor account first. If a role grant is pending independent approval, complete that approval with a different authorised administrator before assigning the mentor to a batch.</div>
  </section>;
}
