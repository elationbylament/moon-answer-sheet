///|
/// moon-answer-sheet: generate printable A4 answer sheets as SVG.
///
/// A teacher describes an exam as a list of sections (single choice,
/// multiple choice, true/false, fill-in-the-blank). The library validates
/// the configuration, lays the questions out in columns, paginates them
/// over A4 pages, and renders deterministic SVG text. No file I/O, no
/// dependencies beyond MoonBit core, so the same code runs on native,
/// JavaScript and WebAssembly targets.

///|
/// The kind of questions in one section of an exam.
#derive(Eq, Debug)
pub enum QuestionKind {
  SingleChoice
  MultipleChoice
  TrueFalse
  FillBlank
}

///|
/// One section of an exam, e.g. "一、单项选择题" with 20 questions.
///
/// `start` is the printed number of the first question in the section, so
/// sections can continue numbering across the paper (1-20, 21-30, ...).
/// `options` is the number of choices per question (A, B, C, ...); it is
/// ignored for true/false (always two boxes) and fill-in-the-blank
/// (always an underline).
#derive(Eq, Debug)
pub(all) struct Section {
  title : String
  kind : QuestionKind
  count : Int32
  options : Int32
  start : Int32
}

///|
/// A whole answer sheet: title block plus ordered sections.
///
/// `columns` is how many questions sit side by side in one row.
/// Fill-in-the-blank rows always use at most two columns so each blank
/// keeps enough writing width.
#derive(Eq, Debug)
pub(all) struct SheetConfig {
  title : String
  subtitle : String
  sections : Array[Section]
  columns : Int32
  show_student_info : Bool
}

///|
/// A4 page geometry at 96 dpi, in SVG user units.
pub const PAGE_WIDTH : Int32 = 794

///|
pub const PAGE_HEIGHT : Int32 = 1123

///|
const MARGIN : Int32 = 48

///|
const ROW_HEIGHT : Int32 = 36

///|
const FILL_ROW_HEIGHT : Int32 = 48

///|
const SECTION_HEADER_HEIGHT : Int32 = 34

///|
/// Convenience constructor for a choice section.
pub fn choice_section(
  title : String,
  count : Int32,
  options~ : Int32 = 4,
  start~ : Int32 = 1,
  multiple~ : Bool = false,
) -> Section {
  {
    title,
    kind: if multiple {
      MultipleChoice
    } else {
      SingleChoice
    },
    count,
    options,
    start,
  }
}

///|
/// Convenience constructor for a true/false section.
pub fn true_false_section(
  title : String,
  count : Int32,
  start~ : Int32 = 1,
) -> Section {
  { title, kind: TrueFalse, count, options: 2, start, }
}

///|
/// Convenience constructor for a fill-in-the-blank section.
pub fn fill_blank_section(
  title : String,
  count : Int32,
  start~ : Int32 = 1,
) -> Section {
  { title, kind: FillBlank, count, options: 0, start, }
}

///|
/// A sheet config with sensible defaults: three columns, student info on.
pub fn sheet_config(
  title : String,
  sections : Array[Section],
  subtitle~ : String = "",
  columns~ : Int32 = 3,
  show_student_info~ : Bool = true,
) -> SheetConfig {
  { title, subtitle, sections, columns, show_student_info, }
}

///|
/// Chinese label for a question kind, for section headings and reports.
pub fn kind_label(kind : QuestionKind) -> String {
  match kind {
    SingleChoice => "单项选择题"
    MultipleChoice => "多项选择题"
    TrueFalse => "判断题"
    FillBlank => "填空题"
  }
}

///|
/// Option letter for a zero-based index: 0 -> "A", 1 -> "B", ...
/// Returns "?" outside the supported A-H range.
pub fn option_label(index : Int32) -> String {
  let letters = ["A", "B", "C", "D", "E", "F", "G", "H"]
  if index >= 0 && index < letters.length() {
    letters[index]
  } else {
    "?"
  }
}

///|
/// Total number of questions across all sections.
pub fn total_questions(config : SheetConfig) -> Int32 {
  let mut total = 0
  for section in config.sections {
    total += section.count
  }
  total
}

///|
/// Validate a config, returning every problem found as a readable message.
/// An empty array means the config is safe to render.
pub fn validate(config : SheetConfig) -> Array[String] {
  let errors : Array[String] = []
  if config.title.trim().is_empty() {
    errors.push("title must not be empty")
  }
  if config.sections.is_empty() {
    errors.push("at least one section is required")
  }
  if config.columns < 1 || config.columns > 5 {
    errors.push("columns must be between 1 and 5, got \{config.columns}")
  }
  let mut total = 0
  for i, section in config.sections {
    let place = "section \{i + 1} (\{section.title})"
    if section.title.trim().is_empty() {
      errors.push("section \{i + 1}: title must not be empty")
    }
    if section.count < 1 || section.count > 500 {
      errors.push(
        "\{place}: count must be between 1 and 500, got \{section.count}",
      )
    }
    if section.start < 1 {
      errors.push("\{place}: start must be at least 1, got \{section.start}")
    }
    match section.kind {
      SingleChoice | MultipleChoice =>
        if section.options < 2 || section.options > 8 {
          errors.push(
            "\{place}: options must be between 2 and 8, got \{section.options}",
          )
        }
      TrueFalse | FillBlank => ()
    }
    total += section.count
  }
  if total > 1000 {
    errors.push("total questions must not exceed 1000, got \{total}")
  }
  errors
}

///|
/// Escape the five XML special characters for safe SVG text content.
pub fn escape_xml(text : String) -> String {
  let sb = StringBuilder()
  for c in text {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&apos;")
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// One laid-out row: either a section heading or a row of questions.
priv enum Row {
  Heading(Section)
  Questions(Section, Array[Int32])
}

///|
fn row_height(row : Row) -> Int32 {
  match row {
    Heading(_) => SECTION_HEADER_HEIGHT
    Questions(section, _) =>
      if section.kind == FillBlank {
        FILL_ROW_HEIGHT
      } else {
        ROW_HEIGHT
      }
  }
}

///|
fn columns_for(config : SheetConfig, section : Section) -> Int32 {
  if section.kind == FillBlank && config.columns > 2 {
    2
  } else if config.columns < 1 {
    1
  } else {
    config.columns
  }
}

///|
fn build_rows(config : SheetConfig) -> Array[Row] {
  let rows : Array[Row] = []
  for section in config.sections {
    rows.push(Heading(section))
    let cols = columns_for(config, section)
    let mut numbers : Array[Int32] = []
    for i in 0..<section.count {
      numbers.push(section.start + i)
      if numbers.length() == cols || i == section.count - 1 {
        rows.push(Questions(section, numbers))
        numbers = []
      }
    }
  }
  rows
}

///|
/// Vertical space taken by the title block on the first page.
fn first_page_header_height(config : SheetConfig) -> Int32 {
  let mut height = 84
  if !config.subtitle.trim().is_empty() {
    height += 26
  }
  if config.show_student_info {
    height += 40
  }
  height
}

///|
/// Split rows into pages. The first page reserves room for the title
/// block; later pages only carry a slim running header.
fn paginate(config : SheetConfig) -> Array[Array[Row]] {
  let rows = build_rows(config)
  let pages : Array[Array[Row]] = []
  let mut page : Array[Row] = []
  let mut used = first_page_header_height(config)
  let limit = PAGE_HEIGHT - MARGIN - 36
  for row in rows {
    let height = row_height(row)
    if used + height > limit && !page.is_empty() {
      pages.push(page)
      page = []
      used = 64
    }
    page.push(row)
    used += height
  }
  if !page.is_empty() || pages.is_empty() {
    pages.push(page)
  }
  pages
}

///|
/// How many A4 pages the sheet needs.
pub fn page_count(config : SheetConfig) -> Int32 {
  paginate(config).length()
}

///|
fn text_element(
  sb : StringBuilder,
  x : Int32,
  y : Int32,
  size : Int32,
  anchor : String,
  bold : Bool,
  content : String,
) -> Unit {
  let weight = if bold { " font-weight=\"bold\"" } else { "" }
  sb.write_string(
    "<text x=\"\{x}\" y=\"\{y}\" font-size=\"\{size}\" text-anchor=\"\{anchor}\"\{weight}>\{escape_xml(content)}</text>\n",
  )
}

///|
fn render_question_cell(
  sb : StringBuilder,
  section : Section,
  number : Int32,
  x : Int32,
  y : Int32,
  cell_width : Int32,
) -> Unit {
  text_element(sb, x + 4, y + 22, 15, "start", true, "\{number}.")
  match section.kind {
    FillBlank => {
      let line_x = x + 44
      let line_end = x + cell_width - 16
      sb.write_string(
        "<line x1=\"\{line_x}\" y1=\"\{y + 26}\" x2=\"\{line_end}\" y2=\"\{y + 26}\" stroke=\"#333\" stroke-width=\"1\"/>\n",
      )
    }
    TrueFalse =>
      for i, label in ["√", "×"] {
        let box_x = x + 44 + i * 40
        sb.write_string(
          "<rect x=\"\{box_x}\" y=\"\{y + 4}\" width=\"30\" height=\"22\" rx=\"4\" fill=\"none\" stroke=\"#333\"/>\n",
        )
        text_element(sb, box_x + 15, y + 20, 14, "middle", false, label)
      }
    SingleChoice | MultipleChoice => {
      let radius = if section.kind == MultipleChoice { 3 } else { 11 }
      for i in 0..<section.options {
        let box_x = x + 44 + i * 40
        sb.write_string(
          "<rect x=\"\{box_x}\" y=\"\{y + 4}\" width=\"30\" height=\"22\" rx=\"\{radius}\" fill=\"none\" stroke=\"#333\"/>\n",
        )
        text_element(
          sb,
          box_x + 15,
          y + 20,
          14,
          "middle",
          false,
          option_label(i),
        )
      }
    }
  }
}

///|
fn render_page_body(
  config : SheetConfig,
  rows : Array[Row],
  page_index : Int32,
  total_pages : Int32,
  y_offset : Int32,
) -> String {
  let sb = StringBuilder()
  sb.write_string(
    "<rect x=\"0\" y=\"\{y_offset}\" width=\"\{PAGE_WIDTH}\" height=\"\{PAGE_HEIGHT}\" fill=\"white\"/>\n",
  )
  let mut y = y_offset + MARGIN
  if page_index == 0 {
    text_element(sb, PAGE_WIDTH / 2, y + 28, 26, "middle", true, config.title)
    y += 44
    if !config.subtitle.trim().is_empty() {
      text_element(
        sb,
        PAGE_WIDTH / 2,
        y + 16,
        15,
        "middle",
        false,
        config.subtitle,
      )
      y += 26
    }
    if config.show_student_info {
      let info = "姓名：____________    班级：____________    考号：____________"
      text_element(sb, PAGE_WIDTH / 2, y + 22, 15, "middle", false, info)
      y += 40
    }
  } else {
    text_element(
      sb,
      MARGIN,
      y + 18,
      14,
      "start",
      true,
      config.title + "（续）",
    )
    y += 16
  }
  let content_width = PAGE_WIDTH - MARGIN * 2
  for row in rows {
    match row {
      Heading(section) => {
        let heading = "\{section.title}（共 \{section.count} 题，\{kind_label(section.kind)}）"
        text_element(sb, MARGIN, y + 24, 17, "start", true, heading)
        y += SECTION_HEADER_HEIGHT
      }
      Questions(section, numbers) => {
        let cols = columns_for(config, section)
        let cell_width = content_width / cols
        for i, number in numbers {
          render_question_cell(
            sb,
            section,
            number,
            MARGIN + i * cell_width,
            y,
            cell_width,
          )
        }
        y += row_height(row)
      }
    }
  }
  let footer = "第 \{page_index + 1} 页 / 共 \{total_pages} 页"
  text_element(
    sb,
    PAGE_WIDTH / 2,
    y_offset + PAGE_HEIGHT - 28,
    12,
    "middle",
    false,
    footer,
  )
  sb.to_string()
}

///|
/// Render one page (zero-based) as a standalone A4 SVG document.
/// Returns an empty string when the page index is out of range.
pub fn render_page(config : SheetConfig, page_index : Int32) -> String {
  let pages = paginate(config)
  if page_index < 0 || page_index >= pages.length() {
    return ""
  }
  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"210mm\" height=\"297mm\" viewBox=\"0 0 \{PAGE_WIDTH} \{PAGE_HEIGHT}\" font-family=\"sans-serif\">\n",
  )
  sb.write_string(
    render_page_body(config, pages[page_index], page_index, pages.length(), 0),
  )
  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render every page as its own standalone SVG document, in order.
pub fn render_pages(config : SheetConfig) -> Array[String] {
  let pages = paginate(config)
  let out : Array[String] = []
  for i in 0..<pages.length() {
    out.push(render_page(config, i))
  }
  out
}

///|
/// Render the whole sheet as one SVG with pages stacked vertically,
/// handy for previewing in a browser before printing page by page.
pub fn render_svg(config : SheetConfig) -> String {
  let pages = paginate(config)
  let total_height = PAGE_HEIGHT * pages.length()
  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"210mm\" viewBox=\"0 0 \{PAGE_WIDTH} \{total_height}\" font-family=\"sans-serif\">\n",
  )
  for i, rows in pages {
    sb.write_string(
      render_page_body(config, rows, i, pages.length(), i * PAGE_HEIGHT),
    )
  }
  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// A ready-made demo exam used by `cmd/main` and the README example:
/// 20 single choice, 10 true/false and 10 fill-in-the-blank questions.
pub fn demo_config() -> SheetConfig {
  sheet_config(
    "七年级数学期中考试答题卡",
    [
      choice_section("一、单项选择题", 20, options=4, start=1),
      true_false_section("二、判断题", 10, start=21),
      fill_blank_section("三、填空题", 10, start=31),
    ],
    subtitle="满分 100 分 · 考试时间 90 分钟",
    columns=3,
  )
}
