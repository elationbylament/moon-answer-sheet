///|
/// Demo entry point: prints a print-ready HTML page embedding the demo
/// answer sheet. Redirect: `moon run cmd/html > answer-sheet.html`
fn main {
  println(@lib.render_html(@lib.demo_config()))
}
