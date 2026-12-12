import { LessonPlayer } from "@/components/lesson-player";
import { ALL_LESSONS, findLesson } from "@/lib/course";
import type { Metadata } from "next";
import { notFound } from "next/navigation";

export function generateStaticParams() {
  return ALL_LESSONS.map((lesson) => ({ id: lesson.id }));
}

export async function generateMetadata({
  params,
}: PageProps<"/lesson/[id]">): Promise<Metadata> {
  const { id } = await params;
  const found = findLesson(id);
  return { title: found ? found.lesson.title : "Lesson" };
}

export default async function LessonPage({ params }: PageProps<"/lesson/[id]">) {
  const { id } = await params;
  if (!findLesson(id)) notFound();
  return <LessonPlayer lessonId={id} />;
}
