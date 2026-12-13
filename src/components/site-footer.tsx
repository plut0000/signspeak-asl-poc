import { AppServerLink } from "@/components/app-server-link";

export function SiteFooter({ note }: { note?: string }) {
  return (
    <footer className="border-t border-rule">
      <div className="mx-auto flex w-full max-w-6xl flex-col gap-1 px-4 py-6 text-sm text-mist sm:flex-row sm:justify-between sm:px-6">
        <p>SignSpeak is a DECA Entrepreneurship Innovation Plan feasibility demo.</p>
        <p className="flex flex-wrap gap-x-4">
          <span>{note ?? "No accounts, no database."}</span>
          <AppServerLink />
        </p>
      </div>
    </footer>
  );
}
