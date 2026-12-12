import Image from "next/image";
import Link from "next/link";
import type { Project } from "@/data/projects";

export default function ProjectPage({ p }: { p: Project }) {
  return (
    <main className="mx-auto max-w-5xl px-6 py-10">
      <Link href="/#projects" className="text-sm text-blue-400 hover:underline">
        ← بازگشت به پروژه‌ها
      </Link>

      <h1 className="mt-6 text-3xl font-bold leading-snug md:text-4xl">{p.title}</h1>
      <p className="mt-3 text-gray-400">{p.subtitle}</p>
      <ul className="mt-4 flex flex-wrap gap-2">
        {p.tags.map((t) => (
          <li key={t} className="rounded bg-gray-800 px-2 py-1 text-xs" dir="ltr">
            {t}
          </li>
        ))}
      </ul>

      <section className="mt-10">
        <h2 className="mb-3 text-2xl font-bold">خلاصه پروژه</h2>
        <p className="leading-8 text-gray-400">{p.summary}</p>
      </section>

      <section className="mt-10">
        <h2 className="mb-4 text-2xl font-bold">نتایج شبیه‌سازی</h2>
        <div className="grid grid-cols-2 gap-4 md:grid-cols-3">
          {p.stats.map((s) => (
            <div key={s.label} className="rounded-xl border border-gray-800 p-4">
              <div className="text-xl font-bold text-blue-400">{s.value}</div>
              <div className="mt-1 text-sm text-gray-400">{s.label}</div>
            </div>
          ))}
        </div>
      </section>

      <section className="mt-10">
        <h2 className="mb-3 text-2xl font-bold">امکانات</h2>
        <ul className="list-disc space-y-2 pr-6 leading-8 text-gray-400">
          {p.features.map((f) => (
            <li key={f}>{f}</li>
          ))}
        </ul>
      </section>

      <section className="mt-12">
        <h2 className="mb-6 text-2xl font-bold">تصاویر</h2>
        <div className="space-y-8">
          {p.main.map((img) => (
            <figure key={img.src}>
              <Image
                src={img.src}
                alt={img.cap}
                width={img.w}
                height={img.h}
                className="w-full rounded-xl border border-gray-800"
              />
              <figcaption className="mt-2 text-center text-sm text-gray-500">{img.cap}</figcaption>
            </figure>
          ))}
        </div>

        {p.extra && (
          <>
            <h3 className="mb-4 mt-12 text-xl font-bold">{p.extra.title}</h3>
            <div className="grid gap-6 sm:grid-cols-2">
              {p.extra.images.map((img) => (
                <figure key={img.src}>
                  <Image
                    src={img.src}
                    alt={img.cap}
                    width={img.w}
                    height={img.h}
                    className="w-full rounded-xl border border-gray-800"
                  />
                  <figcaption className="mt-2 text-center text-sm text-gray-500">{img.cap}</figcaption>
                </figure>
              ))}
            </div>
          </>
        )}
      </section>

      <section className="mt-12">
        <h2 className="mb-4 text-2xl font-bold">دانلودها</h2>
        <div className="flex flex-wrap gap-3">
          {p.downloads.map((d) => (
                       <a
              key={d.href}
              href={d.href}
              {...(d.href.endsWith(".pdf")
                ? { target: "_blank", rel: "noreferrer" }
                : { download: true })}
              className={
                d.primary
                  ? "rounded-lg bg-blue-600 px-5 py-3 font-semibold text-white hover:bg-blue-700"
                  : "rounded-lg border border-gray-700 px-5 py-3 font-semibold hover:border-blue-500"
              }
            >
              {d.label}
            </a>
          ))}
        </div>
      </section>
    </main>
  );
}
