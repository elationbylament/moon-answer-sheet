# moon-answer-sheet

用 MoonBit 生成可打印的 A4 答题卡（SVG / PDF / HTML）。老师把一场考试描述成若干大题
（单项选择、多项选择、判断、填空、主观题），库负责校验配置、按列排版、
A4 分页，输出确定性的 SVG 文本或 print-ready PDF。卡面按正规答题卡构成：
手写信息区、条形码粘贴区、注意事项、缺考标记、考号填涂区、四角定位黑块、
选择题填涂区与非选择题书写区。零第三方依赖，只用 MoonBit core，native / JS /
WebAssembly 三个目标都能跑。

Generate printable A4 answer sheets as SVG with MoonBit. Describe an exam
as sections of single/multiple choice, true/false and fill-in-the-blank
questions; the library validates the config, lays questions out in
columns, paginates over A4 pages and renders deterministic SVG.
Zero dependencies beyond MoonBit core.

## 快速开始 / Quick start

```bash
moon run cmd/main > answer-sheet.svg   # SVG
moon run cmd/pdf  > answer-sheet.pdf   # PDF（A4，可直接打印）
moon run cmd/html > answer-sheet.html  # 浏览器打开打印/另存 PDF
```

用浏览器打开 `answer-sheet.svg` 即可预览和打印。仓库里也附了一份生成好的
演示：[`examples/demo.pdf`](examples/demo.pdf) /
[`examples/demo.svg`](examples/demo.svg)（20 道单选 + 10 道判断 +
10 道填空 + 2 道解答题，两页）。

## 用法 / Usage

```moonbit nocheck
///|
let config = @lib.sheet_config(
  "七年级数学期中考试答题卡",
  [
    @lib.choice_section("一、单项选择题", 20, options=4, start=1),
    @lib.choice_section(
      "二、多项选择题",
      5,
      options=4,
      start=21,
      multiple=true,
    ),
    @lib.true_false_section("三、判断题", 10, start=26),
    @lib.fill_blank_section("四、填空题", 10, start=36),
  ],
  subtitle="满分 100 分 · 考试时间 90 分钟",
  columns=3,
)

///|
let errors = @lib.validate(config) // 空数组 = 配置合法

///|
let svg = @lib.render_svg(config) // 全部页面纵向拼成一张 SVG，方便预览

///|
let pages = @lib.render_pages(config) // 每页一份独立的 A4 SVG，方便逐页打印
```

## 功能 / Features

- 五种题型：单选（圆角框）、多选（方框）、判断（√ / ×）、填空（横线）、主观题（带横线的书写框，可标分值）
- 正规卡面：四角定位黑块、外边框、姓名/班级/座位号/考号手写区、注意事项框、条形码粘贴区、缺考标记、考号 0–9 填涂区（位数可调）、每大题得分栏
- 三种输出：SVG（预览）、PDF（A4 直接打印，内置中文标准字体引用）、HTML（浏览器打印）
- 题号跨大题连续编号（`start` 指定每大题起始题号）
- 每行题数可调（1–5 列），填空题自动收窄到最多 2 列保证书写宽度
- 标题、副标题、姓名/班级/考号栏，页脚带页码，多页自动加“（续）”页眉
- 配置校验一次报全所有问题：空标题、题量/选项数/列数越界、总量超限
- 标题等文本做 XML 转义，特殊字符不会破坏 SVG
- 纯函数、无 I/O：同样的配置永远生成同样的 SVG，方便测试和缓存

## API

| 函数 | 说明 |
| --- | --- |
| `choice_section(title, count, options~=4, start~=1, multiple~=false)` | 选择题大题 |
| `true_false_section(title, count, start~=1)` | 判断题大题 |
| `fill_blank_section(title, count, start~=1)` | 填空题大题 |
| `subjective_section(title, count, lines~=8, start~=1, score~=0)` | 主观题大题 |
| `sheet_config(title, sections, subtitle~="", columns~=3, show_student_info~=true)` | 整张答题卡配置 |
| `validate(config) -> Array[String]` | 校验配置，返回所有问题 |
| `render_svg(config) -> String` | 全部页面拼成一张 SVG |
| `render_pdf(config) -> String` | A4 PDF 文档（ASCII 文本，写成 .pdf 即可） |
| `render_html(config) -> String` | 可打印 HTML（每页一张 A4 SVG） |
| `render_pages(config) -> Array[String]` | 每页一份 A4 SVG |
| `render_page(config, index) -> String` | 指定页（从 0 开始），越界返回空串 |
| `page_count(config) -> Int` | 总页数 |
| `total_questions(config) -> Int` | 总题数 |
| `demo_config() -> SheetConfig` | 演示考试配置 |

## 开发 / Development

```bash
moon check --deny-warn
moon test
moon run cmd/main > answer-sheet.svg   # SVG
moon run cmd/pdf  > answer-sheet.pdf   # PDF（A4，可直接打印）
moon run cmd/html > answer-sheet.html  # 浏览器打开打印/另存 PDF
```

## 参赛说明

本项目为 2026 MoonBit 线上开源黑客松 12 月赛参赛项目，开发计划与验收
对照见 [`docs/HACKATHON.md`](docs/HACKATHON.md)。

## License

Apache-2.0
