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
  Subjective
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
  lines : Int32
  score : Int32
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
  exam_number_digits : Int32
  show_barcode_area : Bool
  show_notices : Bool
}

///|
/// A4 page geometry at 96 dpi, in SVG user units.
pub const PAGE_WIDTH : Int32 = 794

///|
pub const PAGE_HEIGHT : Int32 = 1123

///|
const MARGIN : Int32 = 56

///|
const ROW_HEIGHT : Int32 = 34

///|
const FILL_ROW_HEIGHT : Int32 = 46

///|
const SECTION_HEADER_HEIGHT : Int32 = 38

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
    lines: 0,
    score: 0,
  }
}

///|
/// Convenience constructor for a true/false section.
pub fn true_false_section(
  title : String,
  count : Int32,
  start~ : Int32 = 1,
) -> Section {
  { title, kind: TrueFalse, count, options: 2, start, lines: 0, score: 0, }
}

///|
/// Convenience constructor for a fill-in-the-blank section.
pub fn fill_blank_section(
  title : String,
  count : Int32,
  start~ : Int32 = 1,
) -> Section {
  { title, kind: FillBlank, count, options: 0, start, lines: 0, score: 0, }
}

///|
/// Convenience constructor for a subjective (written-answer) section.
/// Each question gets a bordered writing box with `lines` ruled lines;
/// `score` is the points per question, shown in the box header.
pub fn subjective_section(
  title : String,
  count : Int32,
  lines~ : Int32 = 8,
  start~ : Int32 = 1,
  score~ : Int32 = 0,
) -> Section {
  { title, kind: Subjective, count, options: 0, start, lines, score, }
}

///|
/// A sheet config with sensible defaults: three columns, student info on.
pub fn sheet_config(
  title : String,
  sections : Array[Section],
  subtitle~ : String = "",
  columns~ : Int32 = 3,
  show_student_info~ : Bool = true,
  exam_number_digits~ : Int32 = 8,
  show_barcode_area~ : Bool = true,
  show_notices~ : Bool = true,
) -> SheetConfig {
  {
    title,
    subtitle,
    sections,
    columns,
    show_student_info,
    exam_number_digits,
    show_barcode_area,
    show_notices,
  }
}

///|
/// Chinese label for a question kind, for section headings and reports.
pub fn kind_label(kind : QuestionKind) -> String {
  match kind {
    SingleChoice => "单项选择题"
    MultipleChoice => "多项选择题"
    TrueFalse => "判断题"
    FillBlank => "填空题"
    Subjective => "主观题"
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
  if config.exam_number_digits < 0 || config.exam_number_digits > 12 {
    errors.push(
      "exam_number_digits must be between 0 and 12, got \{config.exam_number_digits}",
    )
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
      Subjective =>
        if section.lines < 1 || section.lines > 40 {
          errors.push(
            "\{place}: lines must be between 1 and 40, got \{section.lines}",
          )
        }
    }
    if section.score < 0 {
      errors.push("\{place}: score must not be negative, got \{section.score}")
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
      match section.kind {
        FillBlank => FILL_ROW_HEIGHT
        Subjective => 34 + section.lines * 26
        _ => ROW_HEIGHT
      }
  }
}

///|
fn columns_for(config : SheetConfig, section : Section) -> Int32 {
  if section.kind == Subjective {
    1
  } else if section.kind == FillBlank && config.columns > 2 {
    2
  } else if section.kind == TrueFalse && config.columns < 5 {
    5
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
  let mut height = 100
  if !config.subtitle.trim().is_empty() {
    height += 22
  }
  if config.show_student_info {
    height += 42
  }
  if config.show_notices || config.show_barcode_area {
    height += 84
  }
  if config.exam_number_digits > 0 {
    height += 222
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
  for i, row in rows {
    let height = row_height(row)
    let mut needed = height
    match row {
      Heading(_) =>
        if i + 1 < rows.length() {
          needed += row_height(rows[i + 1])
        }
      _ => ()
    }
    if used + needed > limit && !page.is_empty() {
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
  let block_width = 44 + section.options * 40 - 10
  let offset = if section.kind == SingleChoice ||
    section.kind == MultipleChoice ||
    section.kind == TrueFalse {
    let o = (cell_width - block_width) / 2
    if o > 0 {
      o
    } else {
      0
    }
  } else {
    8
  }
  text_element(sb, x + offset + 4, y + 22, 15, "start", true, "\{number}.")
  match section.kind {
    Subjective => {
      let box_height = 26 + section.lines * 26
      sb.write_string(
        "<rect x=\"\{x}\" y=\"\{y + 2}\" width=\"\{cell_width}\" height=\"\{box_height}\" fill=\"none\" stroke=\"#333\"/>\n",
      )
      let score_text = if section.score > 0 {
        "（\{section.score} 分）"
      } else {
        ""
      }
      text_element(
        sb,
        x + cell_width - 10,
        y + 20,
        12,
        "end",
        false,
        "\{score_text}请在答题区域内作答，超出区域无效",
      )
      for i in 0..<section.lines {
        let line_y = y + 26 + (i + 1) * 26
        sb.write_string(
          "<line x1=\"\{x + 10}\" y1=\"\{line_y}\" x2=\"\{x + cell_width - 10}\" y2=\"\{line_y}\" stroke=\"#bbb\" stroke-width=\"1\"/>\n",
        )
      }
    }
    FillBlank => {
      let line_x = x + 56
      let line_end = x + cell_width - 16
      sb.write_string(
        "<line x1=\"\{line_x}\" y1=\"\{y + 26}\" x2=\"\{line_end}\" y2=\"\{y + 26}\" stroke=\"#333\" stroke-width=\"1\"/>\n",
      )
    }
    TrueFalse =>
      for i, label in ["√", "×"] {
        let box_x = x + offset + 44 + i * 40
        sb.write_string(
          "<rect x=\"\{box_x}\" y=\"\{y + 4}\" width=\"30\" height=\"22\" rx=\"4\" fill=\"none\" stroke=\"#333\"/>\n",
        )
        text_element(sb, box_x + 15, y + 20, 14, "middle", false, label)
      }
    SingleChoice | MultipleChoice => {
      let radius = if section.kind == MultipleChoice { 3 } else { 11 }
      for i in 0..<section.options {
        let box_x = x + offset + 44 + i * 40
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
  // Scanner定位黑块 at the four corners, outside the content border.
  for
    corner in [
      (24, 24),
      (PAGE_WIDTH - 42, 24),
      (24, PAGE_HEIGHT - 42),
      (PAGE_WIDTH - 42, PAGE_HEIGHT - 42),
    ] {
    sb.write_string(
      "<rect x=\"\{corner.0}\" y=\"\{y_offset + corner.1}\" width=\"18\" height=\"18\" fill=\"black\"/>\n",
    )
  }
  sb.write_string(
    "<rect x=\"\{MARGIN - 16}\" y=\"\{y_offset + MARGIN - 16}\" width=\"\{PAGE_WIDTH - (MARGIN - 16) * 2}\" height=\"\{PAGE_HEIGHT - (MARGIN - 16) * 2}\" fill=\"none\" stroke=\"#333\" stroke-width=\"1.5\"/>\n",
  )
  let content_width = PAGE_WIDTH - MARGIN * 2
  let mut y = y_offset + MARGIN
  if page_index == 0 {
    text_element(sb, PAGE_WIDTH / 2, y + 24, 24, "middle", true, config.title)
    y += 36
    if !config.subtitle.trim().is_empty() {
      text_element(
        sb,
        PAGE_WIDTH / 2,
        y + 13,
        13,
        "middle",
        false,
        config.subtitle,
      )
      y += 22
    }
    y += 8
    if config.show_student_info {
      let fields = ["姓名", "班级", "座位号", "考号"]
      let field_width = content_width / 4
      sb.write_string(
        "<rect x=\"\{MARGIN}\" y=\"\{y}\" width=\"\{content_width}\" height=\"34\" fill=\"none\" stroke=\"#333\"/>\n",
      )
      for i, label in fields {
        let fx = MARGIN + i * field_width
        if i > 0 {
          sb.write_string(
            "<line x1=\"\{fx}\" y1=\"\{y}\" x2=\"\{fx}\" y2=\"\{y + 34}\" stroke=\"#333\"/>\n",
          )
        }
        text_element(sb, fx + 10, y + 22, 14, "start", false, label + "：")
        let line_x = fx + 16 + label.length() * 14
        sb.write_string(
          "<line x1=\"\{line_x}\" y1=\"\{y + 25}\" x2=\"\{fx + field_width - 10}\" y2=\"\{y + 25}\" stroke=\"#999\"/>\n",
        )
      }
      y += 42
    }
    if config.show_notices || config.show_barcode_area {
      let notice_width = 400
      if config.show_notices {
        sb.write_string(
          "<rect x=\"\{MARGIN}\" y=\"\{y}\" width=\"\{notice_width}\" height=\"76\" fill=\"none\" stroke=\"#333\"/>\n",
        )
        text_element(sb, MARGIN + 12, y + 20, 13, "start", true, "注意事项")
        text_element(
          sb,
          MARGIN + 12,
          y + 40,
          12,
          "start",
          false,
          "1. 选择题用 2B 铅笔填涂，修改时擦干净。",
        )
        text_element(
          sb,
          MARGIN + 12,
          y + 57,
          12,
          "start",
          false,
          "2. 非选择题用 0.5mm 黑色签字笔书写。",
        )
        text_element(
          sb,
          MARGIN + 12,
          y + 72,
          12,
          "start",
          false,
          "3. 保持卡面清洁，勿折叠、勿涂改定位点。",
        )
      }
      if config.show_barcode_area {
        let bx = MARGIN + notice_width + 12
        let bw = content_width - notice_width - 12
        sb.write_string(
          "<rect x=\"\{bx}\" y=\"\{y}\" width=\"\{bw}\" height=\"48\" fill=\"none\" stroke=\"#333\" stroke-dasharray=\"5 4\"/>\n",
        )
        text_element(
          sb,
          bx + bw / 2,
          y + 29,
          13,
          "middle",
          false,
          "条形码粘贴区",
        )
        sb.write_string(
          "<rect x=\"\{bx}\" y=\"\{y + 56}\" width=\"14\" height=\"14\" fill=\"none\" stroke=\"#333\"/>\n",
        )
        text_element(
          sb,
          bx + 20,
          y + 68,
          12,
          "start",
          false,
          "缺考标记（监考员填涂）",
        )
      }
      y += 84
    }
    if config.exam_number_digits > 0 {
      let digit_width = 52
      let grid_width = config.exam_number_digits * digit_width
      let grid_x = MARGIN + (content_width - grid_width) / 2
      text_element(
        sb,
        PAGE_WIDTH / 2,
        y + 16,
        14,
        "middle",
        true,
        "考号填涂区（用 2B 铅笔将对应数字涂黑）",
      )
      y += 24
      sb.write_string(
        "<rect x=\"\{grid_x - 12}\" y=\"\{y - 2}\" width=\"\{grid_width + 24}\" height=\"\{24 + 10 * 16 + 12}\" fill=\"none\" stroke=\"#333\"/>\n",
      )
      for d in 0..<config.exam_number_digits {
        let dx = grid_x + d * digit_width
        sb.write_string(
          "<rect x=\"\{dx + 9}\" y=\"\{y}\" width=\"34\" height=\"20\" fill=\"none\" stroke=\"#333\"/>\n",
        )
        for n in 0..<10 {
          let by = y + 24 + n * 16
          sb.write_string(
            "<rect x=\"\{dx + 13}\" y=\"\{by}\" width=\"26\" height=\"14\" rx=\"7\" fill=\"none\" stroke=\"#333\"/>\n",
          )
          text_element(sb, dx + 26, by + 11, 11, "middle", false, "\{n}")
        }
      }
      y += 24 + 10 * 16 + 14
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
  for row in rows {
    match row {
      Heading(section) => {
        let heading = "\{section.title}（共 \{section.count} 题，\{kind_label(section.kind)}）"
        sb.write_string(
          "<rect x=\"\{MARGIN}\" y=\"\{y + 4}\" width=\"\{content_width}\" height=\"30\" fill=\"#f0f0f0\" stroke=\"#333\"/>\n",
        )
        text_element(sb, MARGIN + 12, y + 25, 16, "start", true, heading)
        let score_x = PAGE_WIDTH - MARGIN - 108
        sb.write_string(
          "<rect x=\"\{score_x}\" y=\"\{y + 8}\" width=\"96\" height=\"22\" fill=\"white\" stroke=\"#333\"/>\n",
        )
        text_element(sb, score_x + 8, y + 24, 13, "start", false, "得分")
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
/// 20 single choice, 10 true/false, 10 fill-in-the-blank and
/// 2 subjective questions, with exam-number bubbles and barcode area.
pub fn demo_config() -> SheetConfig {
  sheet_config(
    "七年级数学期中考试答题卡",
    [
      choice_section("一、单项选择题", 20, options=4, start=1),
      true_false_section("二、判断题", 10, start=21),
      fill_blank_section("三、填空题", 10, start=31),
      subjective_section("四、解答题", 2, lines=13, start=41, score=12),
    ],
    subtitle="满分 100 分 · 考试时间 90 分钟",
    columns=3,
  )
}
