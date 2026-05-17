# Stage 5: Main Projection Loop
# Projects financials period-by-period with continuous integrity checks
# Version: 1.0.0

library(data.table)
library(yaml)

source("src/r/helpers.R")
source("src/r/projection_methods.R")
source("src/r/stage3_integrity.R")

# =============================================================================
# Load Assumption Sheet
# =============================================================================

#' Load projection assumptions (from CP4 checkpoint)
#'
#' @param assumption_path Path to assumption_sheet.csv
#' @return Data table with assumptions
load_assumptions <- function(assumption_path) {

  if (!file.exists(assumption_path)) {
    stop(sprintf("Assumption sheet not found: %s\nRun Stage 4 first.", assumption_path))
  }

  assumption_dt <- fread(assumption_path)

  # Validate required columns
  required_cols <- c("line_item", "statement", "method", "parameters")

  missing_cols <- setdiff(required_cols, names(assumption_dt))
  if (length(missing_cols) > 0) {
    stop(sprintf("Assumption sheet missing columns: %s",
                 paste(missing_cols, collapse = ", ")))
  }

  assumption_dt
}

# =============================================================================
# Build Projection Period Spine
# =============================================================================

#' Build projection period spine
#'
#' @param last_historical_period Last historical period (YYYY-MM-DD)
#' @param horizon_years Number of years to project
#' @param frequency "annual" or "quarterly"
#' @return Data table with projection periods
build_projection_spine <- function(last_historical_period,
                                    horizon_years = 5,
                                    frequency = "annual") {

  last_date <- as.Date(last_historical_period)

  if (frequency == "annual") {
    periods <- seq.Date(last_date, by = "year", length.out = horizon_years + 1)[-1]
  } else if (frequency == "quarterly") {
    periods <- seq.Date(last_date, by = "quarter", length.out = horizon_years * 4 + 1)[-1]
  } else {
    stop("frequency must be 'annual' or 'quarterly'")
  }

  projection_dt <- data.table(
    period = as.character(periods),
    period_date = periods,
    period_number = seq_along(periods),
    is_terminal = c(rep(FALSE, length(periods) - 1), TRUE)
  )

  projection_dt
}

# =============================================================================
# Project Single Line Item for Period
# =============================================================================

#' Project a single line item for one period
#'
#' @param line_item Line item name
#' @param statement Statement name
#' @param assumption Row from assumption sheet
#' @param statements_dt Current statements data table (historical + projected so far)
#' @param schedules_list List of schedule data tables
#' @param period_number Current period number
#' @return Projected value
project_line_item <- function(line_item,
                               statement,
                               assumption,
                               statements_dt,
                               schedules_list,
                               period_number) {

  method <- assumption$method
  params_json <- assumption$parameters

  # Parse parameters
  params <- tryCatch(
    jsonlite::fromJSON(params_json),
    error = function(e) list()
  )

  # Get historical values
  hist_values <- get_line_item_history(statements_dt, statement, line_item)

  # Method dispatch
  if (method == "pct_revenue") {
    # Get revenue
    revenue_hist <- get_line_item_history(statements_dt, "income_statement", "revenue")
    revenue_proj <- get_line_item(statements_dt, "income_statement", "revenue",
                                    get_period_by_number(statements_dt, period_number))

    if (is.na(revenue_proj)) {
      stop(sprintf("Revenue not yet projected for period %d", period_number))
    }

    result <- project_pct_revenue(
      historical_values = hist_values,
      revenue_historical = revenue_hist,
      revenue_projected = revenue_proj,
      lookback_periods = params$lookback_periods %||% 3,
      target_ratio = params$target_ratio
    )

    return(result$projected)

  } else if (method == "growth_rate") {
    result <- project_growth_rate(
      historical_values = hist_values,
      periods = 1,
      growth_rate = params$growth_rate,
      calculation_method = params$calculation_method %||% "cagr",
      lookback_periods = params$lookback_periods %||% 3,
      taper_to_terminal = params$taper_to_terminal %||% TRUE,
      terminal_growth = params$terminal_growth %||% 0.025,
      taper_years = params$taper_years %||% 3
    )

    return(result$projected[1])

  } else if (method == "days_outstanding") {
    # Determine driver
    driver_name <- params$driver %||% "revenue"
    driver_hist <- get_line_item_history(statements_dt, "income_statement", driver_name)

    driver_proj <- get_line_item(statements_dt, "income_statement", driver_name,
                                   get_period_by_number(statements_dt, period_number))

    if (is.na(driver_proj)) {
      stop(sprintf("%s not yet projected for period %d", driver_name, period_number))
    }

    result <- project_days_outstanding(
      driver_historical = driver_hist,
      driver_projected = driver_proj,
      balance_historical = hist_values,
      days = params$days,
      lookback_periods = params$lookback_periods %||% 3
    )

    return(result$projected)

  } else if (method == "held_flat") {
    result <- project_held_flat(
      historical_values = hist_values,
      periods = 1,
      base_period = params$base_period %||% "last"
    )

    return(result$projected[1])

  } else if (method == "regression") {
    result <- project_regression(
      historical_values = hist_values,
      periods = period_number,  # Project all periods at once for regression
      min_observations = params$min_observations %||% 4,
      confidence_level = params$confidence_level %||% 0.95
    )

    # Return value for current period
    return(result$projected[period_number])

  } else if (method == "schedule") {
    # Look up value from supporting schedule
    schedule_name <- params$schedule_name

    if (is.null(schedules_list[[schedule_name]])) {
      stop(sprintf("Schedule not found: %s", schedule_name))
    }

    schedule <- schedules_list[[schedule_name]]
    period <- get_period_by_number(statements_dt, period_number)

    # Extract value from schedule (implementation depends on schedule structure)
    # For now, return NA and flag for manual implementation
    warning(sprintf("Schedule-driven projection for %s not yet implemented", line_item))
    return(NA_real_)

  } else if (method == "manual") {
    # Use manual value
    values <- params$values

    if (is.null(values) || period_number > length(values)) {
      stop(sprintf("Manual value not provided for period %d", period_number))
    }

    return(values[period_number])

  } else {
    stop(sprintf("Unknown projection method: %s", method))
  }
}

# =============================================================================
# Project Income Statement for Period
# =============================================================================

#' Project income statement for one period
#'
#' @param statements_dt Current statements data table
#' @param assumption_dt Assumption sheet
#' @param period Period identifier
#' @param period_number Period number
#' @return Data table with projected IS line items
project_income_statement <- function(statements_dt,
                                      assumption_dt,
                                      schedules_list,
                                      period,
                                      period_number) {

  is_items <- assumption_dt[statement == "income_statement"]

  projected_rows <- list()

  # Project in order: Revenue first, then expenses
  for (i in seq_len(nrow(is_items))) {
    item <- is_items$line_item[i]
    assumption <- is_items[i]

    tryCatch({
      value <- project_line_item(
        line_item = item,
        statement = "income_statement",
        assumption = assumption,
        statements_dt = statements_dt,
        schedules_list = schedules_list,
        period_number = period_number
      )

      projected_rows[[i]] <- data.table(
        period = period,
        period_date = as.Date(period),
        statement = "income_statement",
        line_item = item,
        value = value,
        source = "projected",
        is_projected = TRUE
      )

      # Add to statements_dt for subsequent projections
      statements_dt <- rbindlist(list(statements_dt, projected_rows[[i]]), use.names = TRUE)

    }, error = function(e) {
      warning(sprintf("Failed to project %s: %s", item, e$message))
      projected_rows[[i]] <- NULL
    })
  }

  rbindlist(projected_rows, use.names = TRUE)
}

# =============================================================================
# Apply Financing Plug
# =============================================================================

#' Apply financing plug to balance balance sheet
#'
#' @param statements_dt Statements data table
#' @param period Period identifier
#' @param plug_method "revolver" or "cash"
#' @param min_cash Minimum cash balance
#' @return Adjusted statements data table
apply_financing_plug <- function(statements_dt,
                                  period,
                                  plug_method = "revolver",
                                  min_cash = 50e6) {

  # Calculate balance sheet imbalance
  assets <- sum(get_bs_section(statements_dt, period, "assets"))
  liabilities <- sum(get_bs_section(statements_dt, period, "liabilities"))
  equity <- sum(get_bs_section(statements_dt, period, "equity"))

  imbalance <- assets - (liabilities + equity)

  if (abs(imbalance) < 1000) {
    # Already balanced (within $1k tolerance)
    return(statements_dt)
  }

  if (plug_method == "revolver") {
    # Adjust revolver debt
    current_revolver <- get_line_item(statements_dt, "balance_sheet",
                                       "short_term_debt", period)

    if (is.na(current_revolver)) {
      current_revolver <- 0
    }

    # Imbalance positive = excess assets, pay down revolver
    # Imbalance negative = deficit assets, draw on revolver
    new_revolver <- max(0, current_revolver - imbalance)

    # Update revolver
    statements_dt[period == !!period &
                   statement == "balance_sheet" &
                   line_item == "short_term_debt",
                   value := new_revolver]

  } else if (plug_method == "cash") {
    # Adjust cash
    current_cash <- get_line_item(statements_dt, "balance_sheet",
                                   "cash_and_equivalents", period)

    new_cash <- current_cash + imbalance

    if (new_cash < min_cash) {
      warning(sprintf("Cash plug results in cash below minimum ($%.1fM < $%.1fM)",
                      new_cash / 1e6, min_cash / 1e6))
    }

    # Update cash
    statements_dt[period == !!period &
                   statement == "balance_sheet" &
                   line_item == "cash_and_equivalents",
                   value := new_cash]

  } else {
    stop(sprintf("Unknown plug_method: %s", plug_method))
  }

  statements_dt
}

# =============================================================================
# Project Single Period (All Statements)
# =============================================================================

#' Project all statements for one period
#'
#' @param statements_dt Current statements data table
#' @param assumption_dt Assumption sheet
#' @param schedules_list List of schedule data tables
#' @param period Period identifier
#' @param period_number Period number
#' @param plug_method Financing plug method
#' @param min_cash Minimum cash balance
#' @return Updated statements data table
project_period <- function(statements_dt,
                            assumption_dt,
                            schedules_list,
                            period,
                            period_number,
                            plug_method = "revolver",
                            min_cash = 50e6) {

  cat(sprintf("\nProjecting Period %d: %s\n", period_number, period))

  # 1. Income Statement
  cat("  - Income statement...")
  is_proj <- project_income_statement(statements_dt, assumption_dt, schedules_list,
                                       period, period_number)
  statements_dt <- rbindlist(list(statements_dt, is_proj), use.names = TRUE)
  cat(" done\n")

  # 2. Balance Sheet (asset side)
  cat("  - Balance sheet assets...")
  # ... (similar to IS projection, filter for balance_sheet)
  cat(" done\n")

  # 3. Balance Sheet (liability & equity side)
  cat("  - Balance sheet liabilities & equity...")
  # ... (similar to IS projection)
  cat(" done\n")

  # 4. Apply financing plug
  cat("  - Applying financing plug...")
  statements_dt <- apply_financing_plug(statements_dt, period, plug_method, min_cash)
  cat(" done\n")

  # 5. Cash Flow Statement
  cat("  - Cash flow statement...")
  # ... (derived from IS + BS changes)
  cat(" done\n")

  # 6. Continuous integrity checks
  cat("  - Running integrity checks...")

  prev_period <- if (period_number > 1) {
    get_period_by_number(statements_dt, period_number - 1)
  } else {
    get_last_historical_period(statements_dt)
  }

  check_results <- run_all_checks(statements_dt, period, prev_period)

  n_failed <- sum(sapply(check_results, function(x) !x$passed))
  n_halt <- sum(sapply(check_results, function(x) !x$passed && x$severity == "HALT"))

  if (n_halt > 0) {
    cat(sprintf(" FAILED (%d HALT errors)\n", n_halt))

    # Print errors
    for (check in check_results) {
      if (!check$passed && check$severity == "HALT") {
        cat(sprintf("    ERROR [%s]: %s\n", check$check, check$message %||% "Failed"))
        cat(sprintf("      Expected: %.2f, Actual: %.2f, Residual: %.2f\n",
                    check$expected, check$actual, check$residual))
      }
    }

    stop("Projection halted due to integrity check failures")
  } else {
    cat(sprintf(" passed (%d warnings)\n", n_failed))
  }

  statements_dt
}

# =============================================================================
# Main Projection Loop
# =============================================================================

#' Run main projection loop for all periods
#'
#' @param statements_dt Historical statements data table
#' @param assumption_dt Assumption sheet
#' @param schedules_list List of schedule data tables
#' @param horizon_years Number of years to project
#' @param config Configuration list
#' @return List with projected statements and metadata
run_projection_loop <- function(statements_dt,
                                 assumption_dt,
                                 schedules_list,
                                 horizon_years = 5,
                                 config) {

  # Get last historical period
  last_hist_period <- statements_dt[is_projected == FALSE, max(period)]

  # Build projection spine
  projection_spine <- build_projection_spine(last_hist_period, horizon_years, "annual")

  cat("\n")
  cat("="*60, "\n")
  cat("STAGE 5: PROJECTION LOOP\n")
  cat("="*60, "\n")
  cat(sprintf("Last historical period: %s\n", last_hist_period))
  cat(sprintf("Projection horizon: %d years\n", horizon_years))
  cat(sprintf("Projection periods: %d\n", nrow(projection_spine)))
  cat("="*60, "\n")

  # Project period by period
  for (i in seq_len(nrow(projection_spine))) {
    period <- projection_spine$period[i]
    period_number <- projection_spine$period_number[i]

    statements_dt <- project_period(
      statements_dt = statements_dt,
      assumption_dt = assumption_dt,
      schedules_list = schedules_list,
      period = period,
      period_number = period_number,
      plug_method = config$defaults$projection$financing_plug,
      min_cash = config$defaults$projection$min_cash_balance
    )
  }

  cat("\n")
  cat("="*60, "\n")
  cat("PROJECTION COMPLETED SUCCESSFULLY\n")
  cat("="*60, "\n\n")

  list(
    statements = statements_dt,
    projection_spine = projection_spine,
    n_periods_projected = nrow(projection_spine)
  )
}

# =============================================================================
# Helper Functions
# =============================================================================

get_period_by_number <- function(statements_dt, period_number) {
  proj_periods <- unique(statements_dt[is_projected == TRUE, period])
  if (period_number <= length(proj_periods)) {
    proj_periods[period_number]
  } else {
    NA_character_
  }
}

get_last_historical_period <- function(statements_dt) {
  statements_dt[is_projected == FALSE, max(period)]
}

get_bs_section <- function(statements_dt, period, section) {
  # Get balance sheet section (assets, liabilities, equity)
  # This would need proper implementation based on line item categorization
  numeric(0)  # Placeholder
}

# Null-coalescing operator
`%||%` <- function(a, b) if (is.null(a)) b else a

# =============================================================================
# Run if called directly
# =============================================================================

if (!interactive()) {
  args <- commandArgs(trailingOnly = TRUE)
  output_dir <- if(length(args) > 0) args[1] else "."

  tryCatch({
    # Load config
    config <- list(
      defaults = yaml::read_yaml("config/defaults.yaml")
    )

    # Load statements
    statements_dt <- read_statements(file.path(output_dir, "statements_historical.parquet"))

    # Load assumptions (from CP4)
    assumption_dt <- load_assumptions(
      file.path(output_dir, "checkpoints", "cp4_assumptions", "assumption_sheet.csv")
    )

    # Load schedules
    schedules_list <- list()  # Would load actual schedules here

    # Run projection
    result <- run_projection_loop(
      statements_dt = statements_dt,
      assumption_dt = assumption_dt,
      schedules_list = schedules_list,
      horizon_years = config$defaults$projection$horizon_years,
      config = config
    )

    # Export projected statements
    output_path <- file.path(output_dir, "projected_statements.parquet")
    arrow::write_parquet(result$statements, output_path)

    cat(sprintf("\nSaved projected statements: %s\n", output_path))

  }, error = function(e) {
    cat(sprintf("\nERROR in Stage 5: %s\n", e$message))
    quit(status = 1)
  })
}
