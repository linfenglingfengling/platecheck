///|
fn policy() -> @platecheck.Policy {
  {
    sample_replicates: 2,
    min_blanks: 1,
    min_standards: 1,
    min_controls: 1,
    warn_edge_samples: false,
  }
}

///|
fn has_code(issues : Array[@platecheck.Issue], code : String) -> Bool {
  for issue in issues {
    if issue.code == code {
      return true
    }
  }
  false
}

///|
test "valid layout and planned replicates" {
  let reserved : Array[@platecheck.Well] = [
    { row: 1, column: 1, role: Blank, label: "", },
    { row: 1, column: 2, role: Standard, label: "STD-1", },
    { row: 1, column: 3, role: Control, label: "QC-1", },
  ]
  match @platecheck.plan(["S01", "S02"], reserved, 2) {
    Ok(wells) => {
      assert_eq(wells.length(), 7)
      assert_eq(@platecheck.audit(wells, policy()).length(), 0)
    }
    Err(message) => fail(message)
  }
}

///|
test "audit identifies duplicate, out of bounds, missing controls, incomplete replicates" {
  let wells : Array[@platecheck.Well] = [
    { row: 1, column: 1, role: Sample, label: "S01", },
    { row: 1, column: 1, role: Blank, label: "", },
    { row: 9, column: 1, role: Control, label: "QC", },
  ]
  let issues = @platecheck.audit(wells, policy())
  assert_true(has_code(issues, "duplicate_position"))
  assert_true(has_code(issues, "invalid_position"))
  assert_true(has_code(issues, "insufficient_blanks"))
  assert_true(has_code(issues, "insufficient_controls"))
  assert_true(has_code(issues, "replicate_count"))
}

///|
test "planner rejects duplicate labels, capacity and duplicate reservations" {
  assert_true(@platecheck.plan(["S01", "S01"], [], 2) is Err(_))
  assert_true(@platecheck.plan(["S01"], [], 97) is Err(_))
  let reserved : Array[@platecheck.Well] = [
    { row: 3, column: 4, role: Blank, label: "", },
    { row: 3, column: 4, role: Standard, label: "STD", },
  ]
  assert_true(@platecheck.plan(["S01"], reserved, 1) is Err(_))
}

///|
test "reading join flags incomplete assignment and duplicates" {
  let wells : Array[@platecheck.Well] = [
    { row: 1, column: 1, role: Sample, label: "S1", },
    { row: 1, column: 2, role: Sample, label: "S1", },
    { row: 1, column: 3, role: Control, label: "Q", },
  ]
  let readings : Array[@platecheck.Reading] = [
    { row: 1, column: 1, value: 1.0, },
    { row: 1, column: 1, value: 1.1, },
    { row: 1, column: 4, value: 0.0, },
    { row: 1, column: 3, value: 0.0 / 0.0, },
  ]
  let issues = @platecheck.audit_readings(wells, readings, Some(0.1))
  assert_true(has_code(issues, "duplicate_reading"))
  assert_true(has_code(issues, "unassigned_reading"))
  assert_true(has_code(issues, "missing_reading"))
  assert_true(has_code(issues, "nonfinite_reading"))
  assert_false(has_code(issues, "replicate_spread"))
}

///|
test "researcher-defined replicate spread flags complete pair" {
  let wells : Array[@platecheck.Well] = [
    { row: 3, column: 4, role: Sample, label: "S1", },
    { row: 3, column: 5, role: Sample, label: "S1", },
  ]
  let readings : Array[@platecheck.Reading] = [
    { row: 3, column: 4, value: 1.0, },
    { row: 3, column: 5, value: 1.2, },
  ]
  assert_true(
    has_code(
      @platecheck.audit_readings(wells, readings, Some(0.1)),
      "replicate_spread",
    ),
  )
  assert_eq(@platecheck.audit_readings(wells, readings, None).length(), 0)
}

///|
test "planner prefers interior positions and preserves full plate capacity" {
  let p : @platecheck.Policy = {
    sample_replicates: 2,
    min_blanks: 0,
    min_standards: 0,
    min_controls: 0,
    warn_edge_samples: true,
  }
  match @platecheck.plan(["S1", "S2"], [], 2) {
    Ok(wells) => assert_eq(@platecheck.audit(wells, p).length(), 0)
    Err(msg) => fail(msg)
  }
  match @platecheck.plan(["S1"], [], 96) {
    Ok(wells) => {
      assert_eq(wells.length(), 96)
      let full_policy : @platecheck.Policy = {
        sample_replicates: 96,
        min_blanks: 0,
        min_standards: 0,
        min_controls: 0,
        warn_edge_samples: false,
      }
      assert_eq(@platecheck.audit(wells, full_policy).length(), 0)
    }
    Err(msg) => fail(msg)
  }
}

///|
test "reading join refuses ambiguous layout and invalid spread threshold" {
  let wells : Array[@platecheck.Well] = [
    { row: 1, column: 1, role: Sample, label: "S1", },
    { row: 1, column: 1, role: Sample, label: "S2", },
  ]
  assert_true(
    has_code(@platecheck.audit_readings(wells, [], None), "invalid_layout"),
  )
  assert_true(
    has_code(
      @platecheck.audit_readings([], [], Some(-1.0)),
      "invalid_spread_limit",
    ),
  )
}
