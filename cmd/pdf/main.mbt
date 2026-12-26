///|
/// Demo entry point: prints the demo answer sheet as a PDF document.
/// Redirect to a file: `moon run cmd/pdf > answer-sheet.pdf`
fn main {
  println(@lib.render_pdf(@lib.demo_config()))
}
