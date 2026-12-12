export type Img = { src: string; w: number; h: number; cap: string };
export type Download = { label: string; href: string; primary?: boolean };

export type Project = {
  slug: string;
  title: string; // عنوان کامل (صفحه پروژه)
  cardTitle: string; // عنوان کوتاه (کارت صفحه اصلی)
  cardDesc: string;
  cover: string;
  subtitle: string;
  tags: string[];
  summary: string;
  stats: { label: string; value: string }[];
  features: string[];
  main: Img[];
  extra?: { title: string; images: Img[] };
  downloads: Download[];
};

export const projects: Project[] = [
  {
    slug: "solar-pv",
    title: "شبیه‌سازی جامع سامانه فتوولتائیک با MPPT و مبدل افزاینده",
    cardTitle: "سامانه فتوولتائیک با MPPT و مبدل بوست",
    cardDesc:
      "آرایه ۸ کیلووات‌پیک با سه الگوریتم MPPT، مبدل افزاینده، بار و باتری در متلب، همراه با نرم‌افزار گرافیکی و شبیه‌سازی ۲۴ ساعته، ماهانه و سالانه.",
    cover: "/projects/solar-pv/studio.webp",
    subtitle: "درس «کاربرد نرم‌افزارهای تحلیلی در برق» · آذر ۱۴۰۵",
    tags: ["MATLAB", "MPPT", "Boost Converter", "Solar PV"],
    summary:
      "در این پروژه یک سامانه خورشیدی شامل آرایه ۱۰×۴ ماژول ۲۰۰ وات، ردیاب نقطه توان بیشینه (MPPT)، مبدل افزاینده، بار خانگی و باتری در متلب مدل شد و در قالب نرم‌افزار گرافیکی PV System Studio پیاده شد. نتیجه اصلی: انرژی تولیدی سالانه از مصرف بیشتر است، اما باتری ۱۰ kWh برای انتقال انرژی از روز به شب کم است و بخشی از انرژی هدر می‌رود.",
    stats: [
      { label: "توان نامی آرایه", value: "۸ kWp" },
      { label: "انرژی تولیدی سالانه", value: "۱۵٬۰۹۹٫۸ kWh" },
      { label: "نسبت عملکرد (PR)", value: "۹۱٫۵٪" },
      { label: "ضریب ظرفیت", value: "۲۱٫۵٪" },
      { label: "خودکفایی", value: "۶۷٫۷٪" },
      { label: "بازده مبدل بوست", value: "۹۹٫۲۶٪" },
    ],
    features: [
      "مدل تک‌دیودی ماژول (با Rs، Rsh و n) و وابستگی به تابش و دما",
      "سه الگوریتم MPPT: P&O کلاسیک، P&O با گام متغیر و رسانایی افزایشی (IncCond)",
      "مبدل بوست با مدل تلفات هدایتی، دیود، کلیدزنی و کنترل‌کننده",
      "تابش روی صفحه شیب‌دار با مدل آسمان صاف Meinel و ضریب ابرناکی",
      "بار خانگی و باتری ۱۰ kWh برای بررسی خودکفایی",
      "رابط گرافیکی سه‌بعدی و نمودارهای زنده I-V و P-V، همه در یک فایل متلب",
    ],
    main: [
      { src: "/projects/solar-pv/studio.webp", w: 1600, h: 830, cap: "نمای اصلی نرم‌افزار PV System Studio" },
      { src: "/projects/solar-pv/sim-24h.webp", w: 1213, h: 773, cap: "شبیه‌سازی ۲۴ ساعته" },
      { src: "/projects/solar-pv/sim-30d.webp", w: 1600, h: 935, cap: "شبیه‌سازی یک ماهه (۳۰ روز)" },
      { src: "/projects/solar-pv/sim-1y.webp", w: 1600, h: 936, cap: "شبیه‌سازی یک ساله" },
      { src: "/projects/solar-pv/results.webp", w: 1600, h: 860, cap: "خلاصه نتایج شبیه‌سازی یک ساله" },
    ],
    extra: {
      title: "بخش‌های تنظیمات و منحنی‌ها",
      images: [
        { src: "/projects/solar-pv/panel-model.webp", w: 607, h: 237, cap: "مدل پنل" },
        { src: "/projects/solar-pv/vi.webp", w: 607, h: 258, cap: "منحنی V-I" },
        { src: "/projects/solar-pv/curve-family.webp", w: 612, h: 652, cap: "خانواده منحنی‌ها" },
        { src: "/projects/solar-pv/mppt-load.webp", w: 610, h: 652, cap: "تنظیمات MPPT و بار" },
        { src: "/projects/solar-pv/load-profile.webp", w: 605, h: 457, cap: "الگوی مصرف" },
        { src: "/projects/solar-pv/long-term.webp", w: 603, h: 652, cap: "شبیه‌سازی بلندمدت" },
        { src: "/projects/solar-pv/start-month.webp", w: 607, h: 527, cap: "انتخاب ماه شروع" },
      ],
    },
    downloads: [
      { label: "دانلود گزارش کامل (Word)", href: "/reports/solar-pv-report.docx", primary: true },
      { label: "دانلود کد متلب (.m)", href: "/downloads/PV_MPPT_Studio.m" },
    ],
  },
  {
    slug: "tidal-turbine",
    title: "اتصال توربین جزر و مدی با ژنراتور آهنربای دائم به شبکه با مبدل پشت‌به‌پشت",
    cardTitle: "اتصال توربین جزر و مدی (PMSG) به شبکه",
    cardDesc:
      "توربین ۱ مگاواتی جزر و مدی با ژنراتور PMSG و مبدل پشت‌به‌پشت دوسطحی، شامل MPPT، کنترل میدان‌گرا، لینک DC، PLL و مدل Simulink.",
    cover: "/projects/tidal-turbine/fig1-overview.webp",
    subtitle: "درس «کاربرد نرم‌افزارهای تحلیلی در برق» · آذر ۱۴۰۵",
    tags: ["MATLAB", "Simulink", "PMSG", "Back-to-Back VSC", "MPPT", "PLL"],
    summary:
      "یک توربین جزر و مدی محور افقی با سرعت متغیر و گام متغیر، توان نامی ۱ مگاوات و ژنراتور سنکرون آهنربای دائم (۳۰ جفت‌قطب) از طریق مبدل پشت‌به‌پشت دوسطحی به شبکه ۶۹۰ ولت و ۵۰ هرتز وصل شده است. مبدل سمت ماشین ردیابی نقطه بیشینه توان و کنترل میدان‌گرا را انجام می‌دهد، مبدل سمت شبکه ولتاژ DC و توان راکتیو را تنظیم می‌کند و همگام‌سازی با PLL انجام می‌شود. سامانه در قالب نرم‌افزار گرافیکی TidalTurbineGridLab و با مدل میانگین‌گیری‌شده dq در Simulink به مدت ۳۰ ثانیه شبیه‌سازی شده است.",
    stats: [
      { label: "انرژی تحویلی به شبکه", value: "۵٫۱۸۸ kWh" },
      { label: "بازده زنجیره تبدیل", value: "۹۵٫۹۷٪" },
      { label: "ضریب ظرفیت", value: "۶۲٫۲۶٪" },
      { label: "ضریب توان توربین (متوسط)", value: "۰٫۴۷۸۴" },
      { label: "بیشینه انحراف ولتاژ DC", value: "۲٫۲۸٪" },
      { label: "توان بیشینه به شبکه", value: "۱۱۱۹ kW" },
    ],
    features: [
      "مدل توربین جزر و مدی با کنترل گام برای محدود کردن سرعت",
      "ژنراتور PMSG بدون جعبه‌دنده و مبدل سمت ماشین با MPPT و کنترل میدان‌گرا",
      "لینک DC با ولتاژ ۱۲۰۰ ولت و چاپر ترمز",
      "مبدل سمت شبکه با فیلتر L، تنظیم ولتاژ DC و توان راکتیو",
      "همگام‌سازی با شبکه با حلقه قفل فاز (PLL)",
      "مدل Simulink به همراه رابط گرافیکی و خروجی خودکار گزارش و داده‌ها",
    ],
    main: [
      { src: "/projects/tidal-turbine/simulink-model.webp", w: 1600, h: 597, cap: "مدل Simulink کل سامانه: منبع جریان آب، توربین، PMSG، مبدل‌ها، لینک DC، فیلتر، PLL و شبکه" },
      { src: "/projects/tidal-turbine/fig1-overview.webp", w: 1600, h: 1068, cap: "نمای کلی نتایج شبیه‌سازی" },
      { src: "/projects/tidal-turbine/fig2-hydro.webp", w: 1600, h: 1063, cap: "هیدرودینامیک و زاویه گام" },
      { src: "/projects/tidal-turbine/fig3-generator.webp", w: 1600, h: 1066, cap: "ژنراتور و مبدل سمت ماشین" },
      { src: "/projects/tidal-turbine/fig4-dclink.webp", w: 1600, h: 1066, cap: "لینک DC و شارش توان" },
      { src: "/projects/tidal-turbine/fig5-grid.webp", w: 1600, h: 1053, cap: "سمت شبکه و PLL" },
      { src: "/projects/tidal-turbine/fig6-waveforms.webp", w: 1600, h: 1062, cap: "شکل‌موج‌ها و مدولاسیون" },
    ],
    downloads: [
      { label: "دانلود گزارش کامل (Word)", href: "/reports/tidal-turbine-report.docx", primary: true },
      { label: "گزارش نتایج (PDF)", href: "/reports/tidal-turbine-results.pdf" },
      { label: "کد متلب (.m)", href: "/downloads/TidalTurbineGridLab.m" },
      { label: "مدل Simulink (.slx)", href: "/downloads/TidalTurbine_GridConnected.slx" },
    ],
  },
  {
    slug: "smart-parking",
    title: "شبیه‌سازی سامانه کنترل پارکینگ هوشمند با رزرو و تخصیص پویا",
    cardTitle: "کنترل پارکینگ هوشمند با رزرو و قیمت‌گذاری پویا",
    cardDesc:
      "پارکینگ ۴۰ فضایی با رزرو، تخصیص فضا، قیمت‌گذاری پویا و مسیریابی دایکسترا؛ مقایسه سه الگوریتم تخصیص و رابط مانیتورینگ زنده در متلب.",
    cover: "/projects/smart-parking/main.webp",
    subtitle: "درس «کاربرد نرم‌افزارهای تحلیلی در برق» · آذر ۱۴۰۵",
    tags: ["MATLAB", "Simulink", "Dijkstra", "Event-driven simulation", "Dynamic pricing"],
    summary:
      "یک پارکینگ ۴۰ فضایی با یک ورودی و یک خروجی در متلب شبیه‌سازی شد. سامانه رزرو با تقویم زمانی هر فضا، تخصیص فضا به پنج نوع خودرو، قیمت‌گذاری پویا بر پایه درصد اشغال و ساعت اوج، و مسیریابی با الگوریتم دایکسترا را در یک مدل رویدادمحور کنار هم قرار می‌دهد. ترافیک ورودی با فرایند پواسون ناهمگن ساخته شد و سه الگوریتم تخصیص و یک راهبرد با قیمت‌گذاری پویا مقایسه شدند. یک مدل سیال در Simulink هم برای حلقه بازخورد قیمت‌گذاری ساخته شد.",
    stats: [
      { label: "خودرو پارک‌شده", value: "۲۹۴" },
      { label: "درآمد (راهبرد هوشمند)", value: "۱۲٬۱۱۰ دلار" },
      { label: "میانگین زمان یافتن فضا", value: "۳٫۶ دقیقه" },
      { label: "کاهش زمان یافتن فضا", value: "۱۱٫۴٪" },
      { label: "کاهش ازدحام", value: "۳۲٫۵٪" },
      { label: "افزایش درآمد", value: "۲۱٫۱٪" },
    ],
    features: [
      "رزرو پیشین فضا با تقویم زمانی هر فضا و فاصله ایمنی",
      "تخصیص فضا به پنج نوع خودرو در پنج نوع فضا",
      "سه الگوریتم تخصیص: First Available، Nearest Slot و Smart Weighted",
      "قیمت‌گذاری پویا بر پایه درصد اشغال، ساعت اوج و نرخ ورود",
      "مسیریابی خودروها با الگوریتم دایکسترا و امکان بستن یا باز کردن خط",
      "محیط مانیتورینگ زنده، مقایسه الگوریتم‌ها و گزارش نهایی",
    ],
    main: [
      { src: "/projects/smart-parking/main.webp", w: 1600, h: 848, cap: "رابط اصلی سامانه: نقشه پارکینگ، شاخص‌ها و نمودارهای زنده" },
      { src: "/projects/smart-parking/block-lane.webp", w: 1600, h: 828, cap: "بستن یک خط و مسیریابی دوباره" },
      { src: "/projects/smart-parking/strategy-comparison.webp", w: 1600, h: 798, cap: "مقایسه راهبردهای تخصیص" },
      { src: "/projects/smart-parking/final-report.webp", w: 1600, h: 847, cap: "گزارش نهایی شبیه‌سازی" },
    ],
    downloads: [
      { label: "دانلود گزارش کامل (Word)", href: "/reports/smart-parking-report.docx", primary: true },
      { label: "دانلود کد متلب (.m)", href: "/downloads/SmartParkingSim.m" },
    ],
  },
];
