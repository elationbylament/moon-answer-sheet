// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "elationbylament/moon-answer-sheet"

version = "0.2.1"

readme = "README.mbt.md"

repository = "https://github.com/elationbylament/moon-answer-sheet"

license = "Apache-2.0"

keywords = [ "answer-sheet", "exam", "svg", "education", "a4" ]

preferred_target = "wasm"

description = "Generate printable A4 answer sheets as SVG: single/multiple choice, true/false and fill-in-the-blank sections with validation and pagination."
