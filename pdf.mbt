///|
/// PDF output: a minimal, dependency-free PDF 1.4 writer.
///
/// The layout is the same A4 geometry as the SVG renderer (794x1123 units
/// at 96 dpi), scaled to PDF points (595.28x841.89). Text uses the
/// standard Adobe CJK font STSong-Light with UniGB-UCS2-H encoding, so
/// Chinese renders in mainstream PDF readers without embedding a font
/// file. The whole document is ASCII text (Chinese is hex-encoded
/// UTF-16BE), which keeps byte offsets trivially correct.

///|
/// Format an integer number of tenths as a decimal string: 5953 -> "595.3".
fn fmt_tenths(v : Int32) -> String {
  let sign = if v < 0 { "-" } else { "" }
  let a = if v < 0 { -v } else { v }
  "\{sign}\{a / 10}.\{a % 10}"
}

///|
/// SVG units to PDF points, in tenths: pt = units * 595.28 / 794.
fn pt_tenths(units : Int32) -> Int32 {
  units * 7497 / 1000
}

///|
fn fmt_pt(units : Int32) -> String {
  fmt_tenths(pt_tenths(units))
}

///|
/// PDF y coordinate (bottom-up) for an SVG y (top-down), in tenths.
fn pdf_y_tenths(y : Int32) -> Int32 {
  8419 - pt_tenths(y)
}

///|
fn hex4(n : Int32) -> String {
  let digits = "0123456789ABCDEF"
  let sb = StringBuilder()
  for shift in [12, 8, 4, 0] {
    let d = (n >> shift) & 15
    sb.write_char(digits[d].unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Encode text as UTF-16BE hex with BOM, for UniGB-UCS2-H.
fn utf16_hex(text : String) -> String {
  let sb = StringBuilder()
  sb.write_string("FEFF")
  for c in text {
    let code = c.to_int()
    if code <= 0xFFFF {
      sb.write_string(hex4(code))
    } else {
      let v = code - 0x10000
      sb.write_string(hex4(0xD800 + (v >> 10)))
      sb.write_string(hex4(0xDC00 + (v & 0x3FF)))
    }
  }
  sb.to_string()
}

///|
/// Approximate text width in PDF points (tenths): CJK glyphs are one em,
/// ASCII about half an em. Good enough for centering headings.
fn text_width_tenths(text : String, size : Int32) -> Int32 {
  let size_pt = pt_tenths(size)
  let mut width = 0
  for c in text {
    if c.to_int() < 128 {
      width += size_pt * 52 / 100
    } else {
      width += size_pt
    }
  }
  width
}

///|
fn pdf_text(
  sb : StringBuilder,
  x : Int32,
  y : Int32,
  size : Int32,
  anchor : String,
  bold : Bool,
  content : String,
) -> Unit {
  let width = text_width_tenths(content, size)
  let mut x_pt = pt_tenths(x)
  if anchor == "middle" {
    x_pt -= width / 2
  } else if anchor == "end" {
    x_pt -= width
  }
  let mode = if bold { "2 Tr 0.4 w " } else { "" }
  sb.write_string(
    "BT /F1 \{fmt_pt(size)} Tf \{mode}1 0 0 1 \{fmt_tenths(x_pt)} \{fmt_tenths(pdf_y_tenths(y))} Tm <\{utf16_hex(content)}> Tj ET\n",
  )
}

///|
fn pdf_rect(
  sb : StringBuilder,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  fill : Bool,
  dashed : Bool,
) -> Unit {
  if dashed {
    sb.write_string("[4 3] 0 d ")
  }
  let op = if fill { "f" } else { "S" }
  sb.write_string(
    "\{fmt_pt(x)} \{fmt_tenths(pdf_y_tenths(y + h))} \{fmt_pt(w)} \{fmt_pt(h)} re \{op}\n",
  )
  if dashed {
    sb.write_string("[] 0 d\n")
  }
}

///|
fn pdf_line(
  sb : StringBuilder,
  x1 : Int32,
  y1 : Int32,
  x2 : Int32,
  y2 : Int32,
  gray : Bool,
) -> Unit {
  if gray {
    sb.write_string("0.73 g ")
  }
  sb.write_string(
    "\{fmt_pt(x1)} \{fmt_tenths(pdf_y_tenths(y1))} m \{fmt_pt(x2)} \{fmt_tenths(pdf_y_tenths(y2))} l S\n",
  )
  if gray {
    sb.write_string("0 g\n")
  }
}

///|
fn pdf_question_cell(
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
  pdf_text(sb, x + offset + 4, y + 22, 15, "start", true, "\{number}.")
  match section.kind {
    Subjective => {
      let box_height = 26 + section.lines * 26
      pdf_rect(sb, x, y + 2, cell_width, box_height, false, false)
      let score_text = if section.score > 0 {
        "（\{section.score} 分）"
      } else {
        ""
      }
      pdf_text(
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
        pdf_line(sb, x + 10, line_y, x + cell_width - 10, line_y, true)
      }
    }
    FillBlank =>
      pdf_line(sb, x + 44, y + 26, x + cell_width - 16, y + 26, false)
    TrueFalse =>
      for i, label in ["√", "×"] {
        let box_x = x + offset + 44 + i * 40
        pdf_rect(sb, box_x, y + 4, 30, 22, false, false)
        pdf_text(sb, box_x + 15, y + 20, 14, "middle", false, label)
      }
    SingleChoice | MultipleChoice =>
      for i in 0..<section.options {
        let box_x = x + offset + 44 + i * 40
        pdf_rect(sb, box_x, y + 4, 30, 22, false, false)
        pdf_text(sb, box_x + 15, y + 20, 14, "middle", false, option_label(i))
      }
  }
}

///|
fn pdf_page_content(
  config : SheetConfig,
  rows : Array[Row],
  page_index : Int32,
  total_pages : Int32,
) -> String {
  let sb = StringBuilder()
  sb.write_string("0 g 0.8 w\n")
  for
    corner in [
      (24, 24),
      (PAGE_WIDTH - 42, 24),
      (24, PAGE_HEIGHT - 42),
      (PAGE_WIDTH - 42, PAGE_HEIGHT - 42),
    ] {
    pdf_rect(sb, corner.0, corner.1, 18, 18, true, false)
  }
  pdf_rect(
    sb,
    MARGIN - 16,
    MARGIN - 16,
    PAGE_WIDTH - (MARGIN - 16) * 2,
    PAGE_HEIGHT - (MARGIN - 16) * 2,
    false,
    false,
  )
  let content_width = PAGE_WIDTH - MARGIN * 2
  let mut y = MARGIN
  if page_index == 0 {
    pdf_text(sb, PAGE_WIDTH / 2, y + 24, 24, "middle", true, config.title)
    y += 36
    if !config.subtitle.trim().is_empty() {
      pdf_text(sb, PAGE_WIDTH / 2, y + 13, 13, "middle", false, config.subtitle)
      y += 22
    }
    y += 8
    if config.show_student_info {
      let fields = ["姓名", "班级", "座位号", "考号"]
      let field_width = content_width / 4
      pdf_rect(sb, MARGIN, y, content_width, 34, false, false)
      for i, label in fields {
        let fx = MARGIN + i * field_width
        if i > 0 {
          pdf_line(sb, fx, y, fx, y + 34, false)
        }
        pdf_text(sb, fx + 10, y + 22, 14, "start", false, label + "：")
        let line_x = fx + 16 + label.length() * 14
        pdf_line(sb, line_x, y + 25, fx + field_width - 10, y + 25, true)
      }
      y += 42
    }
    if config.show_notices || config.show_barcode_area {
      let notice_width = 400
      if config.show_notices {
        pdf_rect(sb, MARGIN, y, notice_width, 76, false, false)
        pdf_text(sb, MARGIN + 12, y + 20, 13, "start", true, "注意事项")
        pdf_text(
          sb,
          MARGIN + 12,
          y + 40,
          12,
          "start",
          false,
          "1. 选择题用 2B 铅笔填涂，修改时擦干净。",
        )
        pdf_text(
          sb,
          MARGIN + 12,
          y + 57,
          12,
          "start",
          false,
          "2. 非选择题用 0.5mm 黑色签字笔书写。",
        )
        pdf_text(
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
        pdf_rect(sb, bx, y, bw, 48, false, true)
        pdf_text(
          sb,
          bx + bw / 2,
          y + 29,
          13,
          "middle",
          false,
          "条形码粘贴区",
        )
        pdf_rect(sb, bx, y + 56, 14, 14, false, false)
        pdf_text(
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
      pdf_text(
        sb,
        PAGE_WIDTH / 2,
        y + 16,
        14,
        "middle",
        true,
        "考号填涂区（用 2B 铅笔将对应数字涂黑）",
      )
      y += 24
      pdf_rect(
        sb,
        grid_x - 12,
        y - 2,
        grid_width + 24,
        24 + 10 * 16 + 12,
        false,
        false,
      )
      for d in 0..<config.exam_number_digits {
        let dx = grid_x + d * digit_width
        pdf_rect(sb, dx + 9, y, 34, 20, false, false)
        for n in 0..<10 {
          let by = y + 24 + n * 16
          pdf_rect(sb, dx + 13, by, 26, 14, false, false)
          pdf_text(sb, dx + 26, by + 11, 11, "middle", false, "\{n}")
        }
      }
      y += 24 + 10 * 16 + 14
    }
  } else {
    pdf_text(sb, MARGIN, y + 18, 14, "start", true, config.title + "（续）")
    y += 16
  }
  for row in rows {
    match row {
      Heading(section) => {
        let heading = "\{section.title}（共 \{section.count} 题，\{kind_label(section.kind)}）"
        sb.write_string("0.94 g\n")
        pdf_rect(sb, MARGIN, y + 4, content_width, 30, true, false)
        sb.write_string("0 g\n")
        pdf_rect(sb, MARGIN, y + 4, content_width, 30, false, false)
        pdf_text(sb, MARGIN + 12, y + 25, 16, "start", true, heading)
        let score_x = PAGE_WIDTH - MARGIN - 108
        sb.write_string("1 g\n")
        pdf_rect(sb, score_x, y + 8, 96, 22, true, false)
        sb.write_string("0 g\n")
        pdf_rect(sb, score_x, y + 8, 96, 22, false, false)
        pdf_text(sb, score_x + 8, y + 24, 13, "start", false, "得分")
        y += SECTION_HEADER_HEIGHT
      }
      Questions(section, numbers) => {
        let cols = columns_for(config, section)
        let cell_width = content_width / cols
        for i, number in numbers {
          pdf_question_cell(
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
  pdf_text(
    sb,
    PAGE_WIDTH / 2,
    PAGE_HEIGHT - 28,
    12,
    "middle",
    false,
    "第 \{page_index + 1} 页 / 共 \{total_pages} 页",
  )
  sb.to_string()
}

///|
fn pad10(n : Int32) -> String {
  let s = n.to_string()
  let mut out = ""
  for _ in 0..<(10 - s.length()) {
    out += "0"
  }
  out + s
}

///|
/// Render the whole sheet as a print-ready A4 PDF document.
/// The result is ASCII text; write it to a `.pdf` file as-is.
pub fn render_pdf(config : SheetConfig) -> String {
  let pages = paginate(config)
  let objects : Array[String] = []
  let mut kids = ""
  for i in 0..<pages.length() {
    kids += "\{5 + i * 2} 0 R "
  }
  objects.push("<< /Type /Catalog /Pages 2 0 R >>")
  objects.push("<< /Type /Pages /Kids [\{kids}] /Count \{pages.length()} >>")
  objects.push(
    "<< /Type /Font /Subtype /Type0 /BaseFont /STSong-Light /Encoding /UniGB-UCS2-H /DescendantFonts [4 0 R] >>",
  )
  objects.push(
    "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /STSong-Light /CIDSystemInfo << /Registry (Adobe) /Ordering (GB1) /Supplement 2 >> /DW 1000 >>",
  )
  for i, rows in pages {
    let content = pdf_page_content(config, rows, i, pages.length())
    objects.push(
      "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /Font << /F1 3 0 R >> >> /Contents \{6 + i * 2} 0 R >>",
    )
    objects.push(
      "<< /Length \{content.length()} >>\nstream\n\{content}endstream",
    )
  }
  let sb = StringBuilder()
  sb.write_string("%PDF-1.4\n")
  let offsets : Array[Int32] = []
  let mut pos = 9
  for i, body in objects {
    offsets.push(pos)
    let chunk = "\{i + 1} 0 obj\n\{body}\nendobj\n"
    sb.write_string(chunk)
    pos += chunk.length()
  }
  let xref_pos = pos
  sb.write_string("xref\n0 \{objects.length() + 1}\n")
  sb.write_string("0000000000 65535 f \n")
  for offset in offsets {
    sb.write_string("\{pad10(offset)} 00000 n \n")
  }
  sb.write_string(
    "trailer\n<< /Size \{objects.length() + 1} /Root 1 0 R >>\nstartxref\n\{xref_pos}\n%%EOF\n",
  )
  sb.to_string()
}

///|
/// Render a print-ready HTML page embedding one A4 SVG per sheet page.
/// Open it in a browser and print (or save as PDF) with no margins.
pub fn render_html(config : SheetConfig) -> String {
  let sb = StringBuilder()
  sb.write_string("<!DOCTYPE html>\n<html lang=\"zh-CN\">\n<head>\n")
  sb.write_string("<meta charset=\"utf-8\">\n")
  sb.write_string("<title>\{escape_xml(config.title)}</title>\n")
  sb.write_string(
    "<style>@page{size:A4;margin:0}body{margin:0;background:#888}.page{width:210mm;height:297mm;margin:0 auto 8mm;background:#fff;page-break-after:always}.page svg{width:100%;height:100%;display:block}@media print{body{background:#fff}.page{margin:0}.toolbar{display:none}}.toolbar{text-align:center;padding:12px}</style>\n",
  )
  sb.write_string("</head>\n<body>\n")
  sb.write_string(
    "<div class=\"toolbar\"><button onclick=\"window.print()\">打印 / 另存为 PDF</button></div>\n",
  )
  for page in render_pages(config) {
    sb.write_string("<div class=\"page\">")
    sb.write_string(page)
    sb.write_string("</div>\n")
  }
  sb.write_string("</body>\n</html>\n")
  sb.to_string()
}
