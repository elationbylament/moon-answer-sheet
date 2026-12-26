///|
/// Demo entry point: prints the demo answer sheet as SVG to stdout.
///
/// Run from the project root and redirect to a file, then open the file
/// in any browser to preview or print it:
///
///   moon run cmd/main > answer-sheet.svg
fn main {
  let config = @lib.demo_config()
  let errors = @lib.validate(config)
  if !errors.is_empty() {
    for error in errors {
      println("invalid config: \{error}")
    }
    return
  }
  println(@lib.render_svg(config))
}
