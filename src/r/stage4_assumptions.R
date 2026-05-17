# Stage 4: Projection Assumptions Builder
# Generates assumption sheet with auto-calculated parameters and flags
# Version: 1.0.0

library(data.table)
library(yaml)

source("src/r/helpers.R")
source("src/r/projection_methods.R")

# =============================================================================
# Load Configuration
# =============================================================================

load_configs <- function() {
  list(
    defaults = yaml::read_yaml("config/defaults.yaml"),
    methods = yaml::read_yaml("config/projection_methods.yaml")
  )
}

# =============================================================================
# Auto-Calculate Parameters for Line Item
# =============================================================================

#' Calculate automatic projection parameters for a line item
#'
#' @param line_item Line item name
#' @param statement Statement name
#' @param statements_dt Data table with historical statements
#' @param method Projection method
#' @param config Configuration list
#' @return List with auto-calculated parameters
auto_calculate_parameters <- function(line_item,
                                       statement,
                                       statements_dt,
                                       method,
                                       config) {

  # Get historical values
  hist_values <- get_line_item_history(statements_dt, statement, line_item)

  if (length(hist_values) == 0 || all(is.na(hist_values))) {
    return(list(
      error = sprintf("No historical data for %s", line_item)
    ))
  }

  # Get revenue for ratio-based methods
  revenue_hist <- get_line_item_history(statements_dt, "income_statement", "revenue")

  params <- list()

  # Method-specific parameter calculation
  if (method == "pct_revenue") {
    if (length(revenue_hist) > 0) {
      ratios <- hist_values / revenue_hist
      ratios <- ratios[is.finite(ratios)]

      lookback <- config$defaults$projection$lookback_periods_default
      n <- min(lookback, length(ratios))

      params$target_ratio <- mean(tail(ratios, n), na.rm = TRUE)
      params$historical_ratios <- ratios
      params$lookback_periods <- lookback
      params$ratio_std <- sd(ratios, na.rm = TRUE)
    }

  } else if (method == "growth_rate") {
    valid_values <- hist_values[is.finite(hist_values)]
    n <- length(valid_values)

    if (n >= 2) {
      # Calculate CAGR
      lookback <- min(config$defaults$projection$lookback_periods_default, n - 1)
      start_val <- valid_values[n - lookback]
      end_val <- tail(valid_values, 1)

      if (start_val > 0 && end_val > 0) {
        params$growth_rate <- (end_val / start_val)^(1/lookback) - 1
      } else {
        params$growth_rate <- NA
      }

      params$calculation_method <- "cagr"
      params$lookback_periods <- lookback
      params$taper_to_terminal <- TRUE
      params$taper_years <- config$defaults$projection$taper_years
    }

  } else if (method == "days_outstanding") {
    # Determine driver (revenue or COGS)
    driver_name <- if(grepl("receivable", line_item, ignore.case = TRUE)) {
      "revenue"
    } else if(grepl("inventory", line_item, ignore.case = TRUE)) {
      "cost_of_goods_sold"
    } else if(grepl("payable", line_item, ignore.case = TRUE)) {
      "cost_of_goods_sold"
    } else {
      "revenue"  # default
    }

    driver_hist <- get_line_item_history(statements_dt, "income_statement", driver_name)

    if (length(driver_hist) > 0 && any(driver_hist > 0)) {
      days <- (hist_values / driver_hist) * 365
      days <- days[is.finite(days)]

      lookback <- config$defaults$projection$lookback_periods_default
      n <- min(lookback, length(days))

      params$days <- mean(tail(days, n), na.rm = TRUE)
      params$driver <- driver_name
      params$historical_days <- days
      params$lookback_periods <- lookback
    }

  } else if (method == "regression") {
    params$min_observations <- 4
    params$confidence_level <- 0.95

  } else if (method == "held_flat") {
    params$base_period <- "last"
    params$base_value <- tail(hist_values[is.finite(hist_values)], 1)

  } else if (method == "mean_reversion") {
    if (length(revenue_hist) > 0) {
      ratios <- hist_values / revenue_hist
      ratios <- ratios[is.finite(ratios)]

      params$base_ratio <- tail(ratios, 1)
      params$target_ratio <- mean(ratios, na.rm = TRUE)  # Revert to historical avg
      params$reversion_years <- 3
    }
  }

  params
}

# =============================================================================
# Generate Flags for Line Item
# =============================================================================

#' Generate warnings and flags for a line item projection
#'
#' @param line_item Line item name
#' @param statement Statement name
#' @param method Projection method
#' @param params Auto-calculated parameters
#' @param config Configuration list
#' @return Vector of flag messages
generate_flags <- function(line_item, statement, method, params, config) {

  flags <- character()

  # High variance ratio flag
  if (!is.null(params$ratio_std) && params$ratio_std > 0.15) {
    flags <- c(flags,
      sprintf("HIGH_VARIANCE: CV=%.2f - consider segment analysis or different method",
              params$ratio_std))
  }

  # Trending ratio flag
  if (!is.null(params$historical_ratios) && length(params$historical_ratios) >= 3) {
    x <- seq_along(params$historical_ratios)
    slope <- coef(lm(params$historical_ratios ~ x))[2]

    if (abs(slope) > 0.05) {
      direction <- if(slope > 0) "upward" else "downward"
      flags <- c(flags,
        sprintf("TRENDING: Ratio trending %s (slope=%.4f) - consider mean reversion",
                direction, slope))
    }
  }

  # High growth rate flag
  if (!is.null(params$growth_rate) && abs(params$growth_rate) > 0.15) {
    flags <- c(flags,
      sprintf("HIGH_GROWTH: %.1f%% growth rate - verify sustainability",
              params$growth_rate * 100))
  }

  # Negative growth flag
  if (!is.null(params$growth_rate) && params$growth_rate < -0.05) {
    flags <- c(flags,
      sprintf("NEGATIVE_GROWTH: %.1f%% - verify business model",
              params$growth_rate * 100))
  }

  # Days changed significantly
  if (!is.null(params$days) && !is.null(params$historical_days)) {
    historical_avg <- mean(params$historical_days, na.rm = TRUE)
    if (abs(params$days - historical_avg) > 10) {
      flags <- c(flags,
        sprintf("DAYS_CHANGED: %.0f days vs historical avg %.0f days",
                params$days, historical_avg))
    }
  }

  # Insufficient history
  if (!is.null(params$historical_ratios) && length(params$historical_ratios) < 3) {
    flags <- c(flags,
      sprintf("INSUFFICIENT_HISTORY: Only %d periods - statistical methods not recommended",
              length(params$historical_ratios)))
  }

  # Poor regression fit (would need to run regression to check)
  if (method == "regression" && !is.null(params$error)) {
    flags <- c(flags, sprintf("ERROR: %s", params$error))
  }

  flags
}

# =============================================================================
# Build Assumption Sheet
# =============================================================================

#' Build complete assumption sheet for all line items
#'
#' @param statements_dt Data table with historical statements
#' @param config Configuration list
#' @return Data table with assumption sheet
build_assumption_sheet <- function(statements_dt, config) {

  # Get unique line items grouped by statement
  line_items <- statements_dt[is_projected == FALSE,
                               .(statement = unique(statement)),
                               by = line_item]

  # Auto-selection rules from config
  auto_rules <- config$methods$auto_selection_rules

  assumption_rows <- list()

  for (i in seq_len(nrow(line_items))) {
    item <- line_items$line_item[i]
    stmt <- line_items$statement[i]

    # Determine method (from auto-rules or default)
    if (!is.null(auto_rules[[item]])) {
      method <- auto_rules[[item]]$primary
    } else {
      # Default by statement type
      if (stmt == "income_statement") {
        method <- "pct_revenue"
      } else if (stmt == "balance_sheet") {
        if (grepl("receivable", item, ignore.case = TRUE) ||
            grepl("inventory", item, ignore.case = TRUE) ||
            grepl("payable", item, ignore.case = TRUE)) {
          method <- "days_outstanding"
        } else {
          method <- "pct_revenue"
        }
      } else if (stmt == "cash_flow") {
        method <- "schedule"
      } else {
        method <- "held_flat"
      }
    }

    # Calculate parameters
    params <- auto_calculate_parameters(item, stmt, statements_dt, method, config)

    # Generate flags
    flags <- generate_flags(item, stmt, method, params, config)

    # Format parameters as JSON string
    params_str <- jsonlite::toJSON(params, auto_unbox = TRUE, pretty = FALSE)

    # Create row
    assumption_rows[[i]] <- data.table(
      line_item = item,
      statement = stmt,
      method = method,
      parameters = as.character(params_str),
      source = "auto",
      flags = paste(flags, collapse = "; ")
    )
  }

  assumption_dt <- rbindlist(assumption_rows)
  assumption_dt
}

# =============================================================================
# Format Assumption Sheet for Human Review
# =============================================================================

#' Format assumption sheet as markdown
#'
#' @param assumption_dt Data table with assumptions
#' @return Markdown string
format_assumptions_markdown <- function(assumption_dt) {

  md <- c(
    "# Projection Assumptions Sheet",
    "",
    sprintf("Generated: %s", Sys.time()),
    "",
    "## Summary",
    "",
    sprintf("- Total line items: %d", nrow(assumption_dt)),
    sprintf("- Items with flags: %d", sum(assumption_dt$flags != "")),
    "",
    "## Instructions",
    "",
    "1. Review each line item's projection method and parameters",
    "2. Edit `assumption_sheet.csv` to override methods or parameters",
    "3. Pay attention to items with FLAGS",
    "4. Re-run with `--checkpoint-approve cp4` when ready",
    "",
    "---",
    ""
  )

  # Group by statement
  for (stmt in unique(assumption_dt$statement)) {
    stmt_items <- assumption_dt[statement == stmt]

    md <- c(md,
      sprintf("## %s (%d items)", toupper(gsub("_", " ", stmt)), nrow(stmt_items)),
      ""
    )

    for (i in seq_len(nrow(stmt_items))) {
      row <- stmt_items[i]

      md <- c(md,
        sprintf("### %s", row$line_item),
        sprintf("- **Method**: %s", row$method),
        sprintf("- **Source**: %s", row$source)
      )

      # Parse and format parameters
      params <- tryCatch(
        jsonlite::fromJSON(row$parameters),
        error = function(e) list()
      )

      if (length(params) > 0) {
        md <- c(md, "- **Parameters**:")
        for (pname in names(params)) {
          pval <- params[[pname]]

          if (is.numeric(pval) && length(pval) == 1) {
            md <- c(md, sprintf("  - %s: %.4f", pname, pval))
          } else if (is.character(pval) && length(pval) == 1) {
            md <- c(md, sprintf("  - %s: %s", pname, pval))
          } else if (is.logical(pval) && length(pval) == 1) {
            md <- c(md, sprintf("  - %s: %s", pname, as.character(pval)))
          }
        }
      }

      if (row$flags != "") {
        md <- c(md,
          sprintf("- **FLAGS**: %s", row$flags)
        )
      }

      md <- c(md, "")
    }
  }

  paste(md, collapse = "\n")
}

# =============================================================================
# Helper: Get line item history
# =============================================================================

get_line_item_history <- function(statements_dt, statement, line_item) {
  vals <- statements_dt[
    statement == !!statement & line_item == !!line_item & is_projected == FALSE,
    .(period, value)
  ]

  if (nrow(vals) == 0) {
    return(numeric(0))
  }

  setorder(vals, period)
  vals$value
}

# =============================================================================
# Main: Run Stage 4
# =============================================================================

#' Run Stage 4: Build projection assumptions
#'
#' @param output_dir Output directory path
#' @return List with paths to generated files
run_stage4_assumptions <- function(output_dir = ".") {

  cat("\n")
  cat("="*60, "\n")
  cat("STAGE 4: PROJECTION ASSUMPTIONS\n")
  cat("="*60, "\n\n")

  # Load configuration
  cat("Loading configuration...\n")
  config <- load_configs()

  # Load historical statements
  cat("Loading historical statements...\n")
  statements_path <- file.path(output_dir, "statements_historical.parquet")

  if (!file.exists(statements_path)) {
    stop("Historical statements not found. Run Stage 1 first.")
  }

  statements_dt <- read_statements(statements_path)

  # Build assumption sheet
  cat("Building assumption sheet...\n")
  assumption_dt <- build_assumption_sheet(statements_dt, config)

  cat(sprintf("- Generated assumptions for %d line items\n", nrow(assumption_dt)))
  cat(sprintf("- Items with flags: %d\n", sum(assumption_dt$flags != "")))

  # Write CSV
  csv_path <- file.path(output_dir, "checkpoints", "cp4_assumptions", "assumption_sheet.csv")
  dir.create(dirname(csv_path), recursive = TRUE, showWarnings = FALSE)

  fwrite(assumption_dt, csv_path)
  cat(sprintf("\nSaved: %s\n", csv_path))

  # Write markdown
  md_content <- format_assumptions_markdown(assumption_dt)
  md_path <- file.path(output_dir, "checkpoints", "cp4_assumptions", "assumption_sheet.md")

  writeLines(md_content, md_path)
  cat(sprintf("Saved: %s\n", md_path))

  # Write summary
  summary <- list(
    total_items = nrow(assumption_dt),
    items_with_flags = sum(assumption_dt$flags != ""),
    methods_used = table(assumption_dt$method),
    timestamp = as.character(Sys.time())
  )

  summary_path <- file.path(output_dir, "checkpoints", "cp4_assumptions", "summary.json")
  jsonlite::write_json(summary, summary_path, auto_unbox = TRUE, pretty = TRUE)

  cat("\n")
  cat("="*60, "\n")
  cat("CHECKPOINT CP4: ASSUMPTION SIGN-OFF REQUIRED\n")
  cat("="*60, "\n")
  cat(sprintf("Review files:\n"))
  cat(sprintf("  - %s\n", csv_path))
  cat(sprintf("  - %s\n", md_path))
  cat("\nEdit assumption_sheet.csv if needed, then re-run with:\n")
  cat("  --checkpoint-approve cp4\n")
  cat("="*60, "\n\n")

  list(
    csv_path = csv_path,
    md_path = md_path,
    summary_path = summary_path,
    assumption_dt = assumption_dt
  )
}

# Run if called directly
if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  output_dir <- if(length(args) > 0) args[1] else "."

  tryCatch({
    result <- run_stage4_assumptions(output_dir)
    cat("\nStage 4 completed successfully.\n")
  }, error = function(e) {
    cat(sprintf("\nERROR in Stage 4: %s\n", e$message))
    quit(status = 1)
  })
}
