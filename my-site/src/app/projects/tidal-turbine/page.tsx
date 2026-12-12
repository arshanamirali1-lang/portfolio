import type { Metadata } from "next";
import ProjectPage from "@/components/ProjectPage";
import { projects } from "@/data/projects";

const p = projects.find((x) => x.slug === "tidal-turbine")!;

export const metadata: Metadata = {
  title: `${p.cardTitle} | امیرعلی محمدی دیبا`,
  description: p.cardDesc,
};

export default function Page() {
  return <ProjectPage p={p} />;
}
