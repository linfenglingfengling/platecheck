///|
fn main {
  let reserved : Array[@lib.Well] = [
    { row: 1, column: 1, role: Blank, label: "", },
    { row: 1, column: 2, role: Standard, label: "STD-1", },
    { row: 1, column: 3, role: Control, label: "QC-1", },
  ]
  let policy : @lib.Policy = {
    sample_replicates: 2,
    min_blanks: 1,
    min_standards: 1,
    min_controls: 1,
    warn_edge_samples: true,
  }
  match @lib.plan(["S01", "S02", "S03"], reserved, 2) {
    Ok(wells) => {
      println(
        "1. Synthetic plate plan: " +
        wells.length().to_string() +
        " assigned wells",
      )
      for well in wells {
        println(
          @lib.well_name(well) +
          "\t" +
          @lib.role_name(well.role) +
          "\t" +
          well.label,
        )
      }
      let issues = @lib.audit(wells, policy)
      println("Audit findings: " + issues.length().to_string())
      for issue in issues {
        println(@lib.format_issue(issue))
      }
    }
    Err(message) => println("Planning error: " + message)
  }
  println("\n2. Deliberately incorrect layout")
  let bad : Array[@lib.Well] = [
    { row: 1, column: 1, role: Sample, label: "X01", },
    { row: 1, column: 1, role: Blank, label: "", },
    { row: 9, column: 2, role: Control, label: "QC", },
  ]
  for issue in @lib.audit(bad, policy) {
    println(@lib.format_issue(issue))
  }
  println("\n3. Synthetic instrument readings with a discrepancy")
  let pair : Array[@lib.Well] = [
    { row: 3, column: 4, role: Sample, label: "T01", },
    { row: 3, column: 5, role: Sample, label: "T01", },
    { row: 3, column: 6, role: Control, label: "C01", },
  ]
  let readings : Array[@lib.Reading] = [
    { row: 3, column: 4, value: 1.0, },
    { row: 3, column: 5, value: 1.35, },
  ]
  for issue in @lib.audit_readings(pair, readings, Some(0.1)) {
    println(@lib.format_issue(issue))
  }
}
