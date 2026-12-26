///|
test "option labels run A to H" {
  assert_eq(option_label(0), "A")
  assert_eq(option_label(3), "D")
  assert_eq(option_label(7), "H")
  assert_eq(option_label(8), "?")
  assert_eq(option_label(-1), "?")
}

///|
test "kind labels are Chinese" {
  assert_eq(kind_label(SingleChoice), "单项选择题")
  assert_eq(kind_label(MultipleChoice), "多项选择题")
  assert_eq(kind_label(TrueFalse), "判断题")
  assert_eq(kind_label(FillBlank), "填空题")
}

///|
test "demo config is valid and counts questions" {
  let config = demo_config()
  assert_eq(validate(config).length(), 0)
  assert_eq(total_questions(config), 42)
}

///|
test "validation reports every problem" {
  let bad = sheet_config(
    "",
    [choice_section("选择题", 0, options=9, start=0)],
    columns=9,
  )
  let errors = validate(bad)
  // empty title, columns out of range, count, start, options
  assert_eq(errors.length(), 5)
}

///|
test "validation rejects empty sections and huge totals" {
  assert_eq(validate(sheet_config("考试", [])).length(), 1)
  let huge = sheet_config("考试", [
    choice_section("一", 500, start=1),
    choice_section("二", 500, start=501),
    choice_section("三", 1, start=1001),
  ])
  assert_true(validate(huge).length() >= 1)
}

///|
test "xml escaping covers all five characters" {
  assert_eq(
    escape_xml("<a href=\"x\">&'</a>"),
    "&lt;a href=&quot;x&quot;&gt;&amp;&apos;&lt;/a&gt;",
  )
  assert_eq(escape_xml("七年级数学"), "七年级数学")
}

///|
test "rendered svg contains title, info line and bubbles" {
  let svg = render_svg(demo_config())
  assert_true(svg.contains("<svg"))
  assert_true(svg.contains("七年级数学期中考试答题卡"))
  assert_true(svg.contains("姓名"))
  assert_true(svg.contains(">A</text>"))
  assert_true(svg.contains(">D</text>"))
  assert_true(svg.contains("√"))
  assert_true(svg.contains("<line"))
  assert_true(svg.contains("</svg>"))
}

///|
test "question numbering continues across sections" {
  let svg = render_svg(demo_config())
  assert_true(svg.contains(">1.</text>"))
  assert_true(svg.contains(">20.</text>"))
  assert_true(svg.contains(">21.</text>"))
  assert_true(svg.contains(">42.</text>"))
}

///|
test "titles are escaped in the output" {
  let config = sheet_config("数学<考试>&\"测验\"", [
    choice_section("一、选择题", 2),
  ])
  let svg = render_svg(config)
  assert_true(svg.contains("数学&lt;考试&gt;&amp;&quot;测验&quot;"))
  assert_false(svg.contains("数学<考试>"))
}

///|
test "pagination grows with question count" {
  let small = sheet_config("小测", [choice_section("一", 6)])
  assert_eq(page_count(small), 1)
  let big = sheet_config(
    "大考",
    [choice_section("一", 300, start=1)],
    columns=3,
  )
  assert_true(page_count(big) > 3)
  assert_eq(render_pages(big).length(), page_count(big))
}

///|
test "render_page is a standalone A4 document" {
  let config = demo_config()
  let page = render_page(config, 0)
  assert_true(page.contains("width=\"210mm\""))
  assert_true(page.contains("height=\"297mm\""))
  assert_true(page.contains("第 1 页"))
  assert_eq(render_page(config, 99), "")
  assert_eq(render_page(config, -1), "")
}

///|
test "multiple choice uses square boxes, single uses round" {
  let single = render_svg(
    sheet_config("考试", [choice_section("一", 1, options=2)]),
  )
  let multiple = render_svg(
    sheet_config("考试", [choice_section("一", 1, options=2, multiple=true)]),
  )
  assert_true(single.contains("rx=\"11\""))
  assert_true(multiple.contains("rx=\"3\""))
}

///|
test "student info can be hidden" {
  let config = sheet_config(
    "随堂小测",
    [choice_section("一", 4)],
    show_student_info=false,
  )
  assert_false(render_svg(config).contains("座位号"))
}

///|
test "card face has barcode area, notices and exam bubbles" {
  let svg = render_svg(demo_config())
  assert_true(svg.contains("条形码粘贴区"))
  assert_true(svg.contains("缺考标记"))
  assert_true(svg.contains("注意事项"))
  assert_true(svg.contains("考号填涂区"))
  assert_true(svg.contains("fill=\"black\""))
  assert_true(svg.contains("得分"))
}

///|
test "subjective section renders writing box with score" {
  let config = sheet_config("考试", [
    subjective_section("一、解答题", 1, lines=5, start=1, score=10),
  ])
  let svg = render_svg(config)
  assert_true(svg.contains("主观题"))
  assert_true(svg.contains("10 分"))
  assert_true(svg.contains("请在答题区域内作答"))
  assert_eq(validate(config).length(), 0)
}

///|
test "validation rejects bad subjective lines and exam digits" {
  let bad = sheet_config(
    "考试",
    [subjective_section("一", 1, lines=0)],
    exam_number_digits=13,
  )
  assert_eq(validate(bad).length(), 2)
}

///|
test "exam bubbles can be turned off" {
  let config = sheet_config(
    "随堂小测",
    [choice_section("一", 4)],
    exam_number_digits=0,
    show_barcode_area=false,
    show_notices=false,
  )
  let svg = render_svg(config)
  assert_false(svg.contains("考号填涂区"))
  assert_false(svg.contains("条形码粘贴区"))
  assert_false(svg.contains("注意事项"))
}

///|
test "pdf output is a well-formed document" {
  let pdf = render_pdf(demo_config())
  assert_true(pdf.has_prefix("%PDF-1.4"))
  assert_true(pdf.contains("/MediaBox [0 0 595.28 841.89]"))
  assert_true(pdf.contains("STSong-Light"))
  assert_true(pdf.contains("startxref"))
  assert_true(pdf.contains("%%EOF"))
  // two pages in the demo
  assert_true(pdf.contains("/Count 2"))
}

///|
test "html output embeds printable A4 pages" {
  let html = render_html(demo_config())
  assert_true(html.contains("@page{size:A4"))
  assert_true(html.contains("七年级数学期中考试答题卡"))
  assert_true(html.contains("window.print()"))
}
