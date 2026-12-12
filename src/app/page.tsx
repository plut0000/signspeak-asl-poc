import { LessonPath } from "@/components/lesson-path";
import { SiteFooter } from "@/components/site-footer";
import { SiteHeader } from "@/components/site-header";
import type { Metadata } from "next";

export const metadata: Metadata = {
  title: { absolute: "SignSpeak — learn ASL with your camera" },
  description:
    "Bite-size American Sign Language lessons. Your camera checks every sign as you go.",
};

export default function LearnPage() {
  return (
    <div className="flex min-h-full flex-col">
      <SiteHeader />
      <main className="mx-auto w-full max-w-5xl flex-1 px-4 pt-8 pb-16 sm:px-6 sm:pt-10">
        <div className="mb-10 max-w-[48ch] space-y-2">
          <h1 className="text-3xl leading-[1.1] font-extrabold tracking-tight sm:text-4xl">
            Learn ASL, one sign at a time
          </h1>
          <p className="text-lg leading-relaxed text-mist">
            Quick lessons. Your camera checks every sign. First one takes about
            3 minutes.
          </p>
        </div>
        <LessonPath />
      </main>
      <SiteFooter note="Practice tool, not a certified interpreter." />
    </div>
  );
}
