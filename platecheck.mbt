///|
/// Intended role of a well; names are identifiers, not patient information.
#derive(Eq)
pub(all) enum Role {
  Sample
  Blank
  Standard
  Control
}

///|
/// Row and column are 1-based. 96-well plates have 8 rows × 12 columns.
#derive(Eq)
pub(all) struct Well {
  row : Int32
  column : Int32
  role : Role
  label : String
}

///|
/// Project-defined layout constraints. No assay-specific defaults are assumed.
pub(all) struct Policy {
  sample_replicates : Int32
  min_blanks : Int32
  min_standards : Int32
  min_controls : Int32
  warn_edge_samples : Bool
}

///|
/// Stable machine-readable issue code, severity, position and explanation.
#derive(Eq)
pub(all) struct Issue {
  code : String
  error : Bool
  row : Int32
  column : Int32
  label : String
  message : String
}

///|
fn valid_position(row : Int32, column : Int32) -> Bool {
  row >= 1 && row <= 8 && column >= 1 && column <= 12
}

///|
fn position(row : Int32, column : Int32) -> Int32 {
  (row - 1) * 12 + column - 1
}

///|
fn add_issue(
  issues : Array[Issue],
  code : String,
  error : Bool,
  well : Well,
  message : String,
) -> Unit {
  issues.push({
    code,
    error,
    row: well.row,
    column: well.column,
    label: well.label,
    message,
  })
}

///|
fn global_issue(issues : Array[Issue], code : String, message : String) -> Unit {
  issues.push({ code, error: true, row: 0, column: 0, label: "", message, })
}

///|
/// Validate well coordinates, duplicate assignments, missing labels, control
/// counts, sample replicate counts, and optional edge-position warnings.
/// Invalid or duplicate coordinates do not contribute to control counts.
pub fn audit(wells : Array[Well], policy : Policy) -> Array[Issue] {
  let issues : Array[Issue] = []
  if policy.sample_replicates < 1 ||
    policy.min_blanks < 0 ||
    policy.min_standards < 0 ||
    policy.min_controls < 0 {
    global_issue(
      issues, "invalid_policy", "Replicates must be positive; control minima must be nonnegative.",
    )
    return issues
  }
  let seen = Array::make(96, false)
  let accepted : Array[Well] = []
  let mut blanks = 0
  let mut standards = 0
  let mut controls = 0
  for well in wells {
    if !valid_position(well.row, well.column) {
      add_issue(
        issues, "invalid_position", true, well, "Position is outside the 8 × 12 plate.",
      )
      continue
    }
    let p = position(well.row, well.column)
    if seen[p] {
      add_issue(
        issues, "duplicate_position", true, well, "A position has more than one assignment.",
      )
      continue
    }
    seen[p] = true
    if well.role != Blank && well.label == "" {
      add_issue(
        issues, "missing_label", true, well, "Non-blank wells require a label.",
      )
      continue
    }
    accepted.push(well)
    match well.role {
      Blank => blanks = blanks + 1
      Standard => standards = standards + 1
      Control => controls = controls + 1
      Sample =>
        if policy.warn_edge_samples &&
          (
            well.row == 1 ||
            well.row == 8 ||
            well.column == 1 ||
            well.column == 12
          ) {
          add_issue(
            issues, "edge_sample", false, well, "Sample is on the outer edge; review placement against your protocol.",
          )
        }
    }
  }
  if blanks < policy.min_blanks {
    global_issue(issues, "insufficient_blanks", "Required blank count not met.")
  }
  if standards < policy.min_standards {
    global_issue(
      issues, "insufficient_standards", "Required standard count not met.",
    )
  }
  if controls < policy.min_controls {
    global_issue(
      issues, "insufficient_controls", "Required control count not met.",
    )
  }
  let labels : Array[String] = []
  for well in accepted {
    if well.role != Sample {
      continue
    }
    let mut already = false
    for label in labels {
      if label == well.label {
        already = true
        break
      }
    }
    if already {
      continue
    }
    labels.push(well.label)
    let mut count = 0
    for candidate in accepted {
      if candidate.role == Sample && candidate.label == well.label {
        count = count + 1
      }
    }
    if count != policy.sample_replicates {
      add_issue(
        issues,
        "replicate_count",
        true,
        well,
        "Observed " +
        count.to_string() +
        "; expected " +
        policy.sample_replicates.to_string() +
        ".",
      )
    }
  }
  issues
}

///|
/// Deterministically assign sample replicates to currently unused positions,
/// preserving explicitly reserved non-sample control wells. The algorithm
/// cycles samples across the plate in column-major order, preferring interior
/// positions before the outer edge; this does not claim
/// randomization, biological validity or assay-specific optimization.
pub fn plan(
  samples : Array[String],
  reserved : Array[Well],
  replicates : Int32,
) -> Result[Array[Well], String] {
  if replicates <= 0 {
    return Err("replicates must be positive")
  }
  let occupied = Array::make(96, false)
  let wells : Array[Well] = []
  for well in reserved {
    if !valid_position(well.row, well.column) || well.role == Sample {
      return Err("invalid reserved well")
    }
    if well.role != Blank && well.label == "" {
      return Err("missing reserved label")
    }
    let p = position(well.row, well.column)
    if occupied[p] {
      return Err("duplicate reserved position")
    }
    occupied[p] = true
    wells.push(well)
  }
  let unique : Array[String] = []
  for sample in samples {
    if sample == "" {
      return Err("empty sample label")
    }
    for label in unique {
      if label == sample {
        return Err("duplicate sample label")
      }
    }
    unique.push(sample)
  }
  if samples.length() == 0 {
    return Ok(wells)
  }
  if replicates > (96 - reserved.length()) / samples.length() {
    return Err("not enough free wells")
  }
  let free : Array[Int32] = []
  let edge : Array[Int32] = []
  for column = 1; column <= 12; column = column + 1 {
    for row = 1; row <= 8; row = row + 1 {
      let p = position(row, column)
      if !occupied[p] {
        if row == 1 || row == 8 || column == 1 || column == 12 {
          edge.push(p)
        } else {
          free.push(p)
        }
      }
    }
  }
  for p in edge {
    free.push(p)
  }
  let mut index = 0
  for rep = 0; rep < replicates; rep = rep + 1 {
    for sample in samples {
      let p = free[index]
      index = index + 1
      wells.push({
        row: p / 12 + 1,
        column: p % 12 + 1,
        role: Sample,
        label: sample,
      })
    }
  }
  Ok(wells)
}

///|
/// Measurement attached to a position, independent of platform or instrument.
pub(all) struct Reading {
  row : Int32
  column : Int32
  value : Double
}

///|
/// Join instrument readings against a planned research plate. Reject duplicate,
/// unassigned, missing, and non-finite measurements. Optionally flag the
/// absolute spread across complete sample replicate groups. The threshold is
/// supplied by the researcher in the instrument's units; None disables it.
/// This is not a clinical or laboratory-method acceptance procedure.
pub fn audit_readings(
  wells : Array[Well],
  readings : Array[Reading],
  max_sample_spread : Double?,
) -> Array[Issue] {
  let issues : Array[Issue] = []
  match max_sample_spread {
    Some(limit) =>
      if !limit.is_finite() || limit < 0.0 {
        global_issue(
          issues, "invalid_spread_limit", "Spread threshold must be finite and nonnegative.",
        )
        return issues
      }
    None => ()
  }
  let planned : Array[Well?] = Array::make(96, None)
  for well in wells {
    if !valid_position(well.row, well.column) {
      add_issue(
        issues, "invalid_layout", true, well, "Cannot join readings to an invalid layout.",
      )
      continue
    }
    let p = position(well.row, well.column)
    if planned[p] is Some(_) {
      add_issue(
        issues, "invalid_layout", true, well, "Cannot join readings to duplicate planned positions.",
      )
    } else {
      planned[p] = Some(well)
    }
  }
  if issues.length() > 0 {
    return issues
  }
  let counts = Array::make(96, 0)
  let values : Array[Double?] = Array::make(96, None)
  for readout in readings {
    let placeholder : Well = {
      row: readout.row,
      column: readout.column,
      role: Blank,
      label: "",
    }
    if !valid_position(readout.row, readout.column) {
      add_issue(
        issues, "invalid_reading_position", true, placeholder, "Reading lies outside the plate.",
      )
      continue
    }
    let p = position(readout.row, readout.column)
    let well = match planned[p] {
      Some(w) => w
      None => {
        add_issue(
          issues, "unassigned_reading", true, placeholder, "Reading is not assigned in the plate map.",
        )
        continue
      }
    }
    counts[p] = counts[p] + 1
    if counts[p] > 1 {
      values[p] = None
      add_issue(
        issues, "duplicate_reading", true, well, "Multiple readings for the same position; none used.",
      )
      continue
    }
    if !readout.value.is_finite() {
      add_issue(
        issues, "nonfinite_reading", true, well, "Reading must be finite.",
      )
    } else {
      values[p] = Some(readout.value)
    }
  }
  for p = 0; p < 96; p = p + 1 {
    match planned[p] {
      Some(well) =>
        if counts[p] == 0 {
          add_issue(
            issues, "missing_reading", true, well, "No reading for assigned well.",
          )
        }
      None => ()
    }
  }
  match max_sample_spread {
    None => ()
    Some(limit) => {
      let labels : Array[String] = []
      for well in wells {
        if well.role != Sample || well.label == "" {
          continue
        }
        let mut done = false
        for label in labels {
          if label == well.label {
            done = true
            break
          }
        }
        if done {
          continue
        }
        labels.push(well.label)
        let mut min = 0.0
        let mut max = 0.0
        let mut count = 0
        let mut complete = true
        for replicate in wells {
          if replicate.role != Sample || replicate.label != well.label {
            continue
          }
          match values[position(replicate.row, replicate.column)] {
            Some(value) => {
              if count == 0 {
                min = value
                max = value
              } else {
                if value < min {
                  min = value
                }
                if value > max {
                  max = value
                }
              }
              count = count + 1
            }
            None => complete = false
          }
        }
        if complete && count >= 2 && max - min > limit {
          add_issue(
            issues, "replicate_spread", false, well, "Replicate spread exceeds the researcher-defined threshold.",
          )
        }
      }
    }
  }
  issues
}

///|
pub fn role_name(role : Role) -> String {
  match role {
    Sample => "sample"
    Blank => "blank"
    Standard => "standard"
    Control => "control"
  }
}

///|
pub fn well_name(well : Well) -> String {
  if !valid_position(well.row, well.column) {
    return "invalid"
  }
  let rows = ["A", "B", "C", "D", "E", "F", "G", "H"]
  rows[well.row - 1] + well.column.to_string()
}

///|
pub fn format_issue(issue : Issue) -> String {
  let level = if issue.error { "ERROR" } else { "REVIEW" }
  level +
  " " +
  issue.code +
  " (row=" +
  issue.row.to_string() +
  ", col=" +
  issue.column.to_string() +
  ", label=" +
  issue.label +
  "): " +
  issue.message
}
