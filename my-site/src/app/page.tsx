import Image from "next/image";
import Link from "next/link";
import { projects } from "@/data/projects";

const skills = [
  { name: "MATLAB / Simulink", level: "کاربری و پروژه‌ای" },
  { name: "Proteus", level: "متوسط" },
  { name: "LogoSoft", level: "متوسط تا پیشرفته" },
  { name: "EasySoft", level: "متوسط" },
  { name: "استفاده از هوش مصنوعی در پروژه", level: "ChatGPT، Claude، DeepSeek" },
];

const learning = [
  "TIA Portal",
  "Step 7",
  "PLC",
  "اینورتر و درایو",
  "طراحی سایت حرفه‌ای",
];

export default function Home() {
  return (
    <>
      <header className="sticky top-0 z-10 border-b border-gray-800 bg-black/80 backdrop-blur">
        <nav className="mx-auto flex max-w-5xl items-center justify-between px-6 py-4">
          <span className="text-lg font-bold">امیرعلی محمدی دیبا</span>
          <ul className="flex gap-5 text-sm">
            <li><a href="#about">درباره من</a></li>
            <li><a href="#skills">مهارت‌ها</a></li>
            <li><a href="#projects">پروژه‌ها</a></li>
            <li><a href="#contact">تماس</a></li>
          </ul>
        </nav>
      </header>

      <section className="mx-auto max-w-5xl px-6 py-24 text-center">
        <p className="text-blue-400">سلام، من</p>
        <h1 className="mt-2 text-4xl font-bold md:text-6xl">
          سید امیرعلی محمدی دیبا
        </h1>
        <p className="mt-4 text-xl text-gray-400">دانشجوی کاردانی الکتروتکنیک</p>
        <p className="mt-2 text-gray-500">دانشگاه ملی مهارت انقلاب اسلامی تهران</p>
        <a
          href="#projects"
          className="mt-8 inline-block rounded-lg bg-blue-600 px-6 py-3 font-semibold text-white hover:bg-blue-700"
        >
          دیدن پروژه‌ها
        </a>
      </section>

      <section id="about" className="mx-auto max-w-3xl px-6 py-16">
        <h2 className="mb-4 text-2xl font-bold">درباره من</h2>
        <p className="leading-8 text-gray-400">
          دانشجوی کاردانی الکتروتکنیک هستم و با شبیه‌سازی و تحلیل نتایج در
          MATLAB/Simulink کار می‌کنم. در پروژه‌هایم از ابزارهای هوش مصنوعی مثل
          ChatGPT، Claude و DeepSeek برای توسعه و عیب‌یابی کد کمک می‌گیرم.
          علاقه‌مندم اتوماسیون صنعتی (PLC و درایو) و طراحی سایت حرفه‌ای را
          یاد بگیرم.
        </p>
      </section>

      <section id="skills" className="mx-auto max-w-5xl px-6 py-16">
        <h2 className="mb-6 text-2xl font-bold">مهارت‌ها</h2>
        <div className="grid gap-4 sm:grid-cols-2">
          {skills.map((s) => (
            <div
              key={s.name}
              className="flex items-center justify-between rounded-xl border border-gray-800 px-5 py-4"
            >
              <span className="font-semibold">{s.name}</span>
              <span className="text-sm text-gray-400">{s.level}</span>
            </div>
          ))}
        </div>

        <h3 className="mb-3 mt-10 text-lg font-bold">در حال یادگیری</h3>
        <ul className="flex flex-wrap gap-3">
          {learning.map((l) => (
            <li
              key={l}
              className="rounded-full border border-blue-500/50 px-4 py-1 text-sm text-blue-300"
            >
              {l}
            </li>
          ))}
        </ul>
      </section>

      <section id="projects" className="mx-auto max-w-5xl px-6 py-16">
        <h2 className="mb-8 text-2xl font-bold">پروژه‌ها</h2>
        <div className="grid gap-6 md:grid-cols-2">
          {projects.map((p) => (
            <article
              key={p.slug}
              className="rounded-xl border border-gray-800 p-6 transition hover:border-blue-500"
            >
              <div className="relative mb-4 h-48 overflow-hidden rounded-lg">
                <Image src={p.cover} alt={p.cardTitle} fill className="object-cover object-top" />
              </div>
              <h3 className="mb-2 text-lg font-semibold">{p.cardTitle}</h3>
              <p className="text-sm leading-7 text-gray-400">{p.cardDesc}</p>
              <ul className="mt-4 flex flex-wrap gap-2">
                {p.tags.slice(0, 4).map((t) => (
                  <li key={t} className="rounded bg-gray-800 px-2 py-1 text-xs" dir="ltr">
                    {t}
                  </li>
                ))}
              </ul>
              <Link
                href={`/projects/${p.slug}`}
                className="mt-4 inline-block text-sm text-blue-400 hover:underline"
              >
                مشاهده جزئیات پروژه ←
              </Link>
            </article>
          ))}
        </div>
      </section>

      <section id="contact" className="mx-auto max-w-3xl px-6 py-16 text-center">
        <h2 className="mb-4 text-2xl font-bold">تماس با من</h2>
        <p className="text-gray-400">برای همکاری یا پروژه، ایمیل بزن:</p>
        <a
          href="mailto:arshanamirali1@gmail.com"
          className="mt-4 inline-block text-blue-400 hover:underline"
          dir="ltr"
        >
          arshanamirali1@gmail.com
        </a>
      </section>

      <footer className="border-t border-gray-800 py-6 text-center text-sm text-gray-500">
        © ۱۴۰۵ سید امیرعلی محمدی دیبا
      </footer>
    </>
  );
}
