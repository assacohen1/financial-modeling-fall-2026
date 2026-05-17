# DCF Valuation Module
# Discounted Cash Flow valuation with terminal value cross-check
# Version: 1.0.0

library(data.table)
library(yaml)

source("src/r/helpers.R")

# =============================================================================
# Calculate Free Cash Flow (FCF)
# =============================================================================

#' Calculate unlevered free cash flow for each period
#'
#' @param statements_dt Projected statements data table
#' @param tax_rate Effective tax rate
#' @return Data table with FCF by period
calculate_fcf <- function(statements_dt, tax_rate) {

  # Get projected periods
  periods <- unique(statements_dt[is_projected == TRUE, period])

  fcf_rows <- list()

  for (i in seq_along(periods)) {
    period <- periods[i]
    prev_period <- if (i == 1) {
      statements_dt[is_projected == FALSE, max(period)]
    } else {
      periods[i - 1]
    }

    # Get line items
    ebit <- get_line_item(statements_dt, "income_statement", "operating_income", period)
    depreciation <- get_line_item(statements_dt, "income_statement",
                                   "depreciation_and_amortization", period)
    capex <- abs(get_line_item(statements_dt, "cash_flow",
                                "capital_expenditures", period))

    # Net working capital (current assets - current liabilities ex debt)
    nwc_current <- calculate_nwc(statements_dt, period)
    nwc_prev <- calculate_nwc(statements_dt, prev_period)
    change_nwc <- nwc_current - nwc_prev

    # Calculate FCF
    nopat <- ebit * (1 - tax_rate)
    fcf <- nopat + depreciation - change_nwc - capex

    fcf_rows[[i]] <- data.table(
      period = period,
      period_date = as.Date(period),
      period_number = i,
      ebit = ebit,
      tax_rate = tax_rate,
      nopat = nopat,
      depreciation = depreciation,
      change_nwc = change_nwc,
      capex = capex,
      fcf = fcf
    )
  }

  fcf_dt <- rbindlist(fcf_rows)
  fcf_dt
}

#' Calculate net working capital
calculate_nwc <- function(statements_dt, period) {
  # Current assets
  ar <- get_line_item(statements_dt, "balance_sheet", "accounts_receivable", period)
  inventory <- get_line_item(statements_dt, "balance_sheet", "inventory", period)
  other_ca <- get_line_item(statements_dt, "balance_sheet", "other_current_assets", period)

  current_assets <- sum(c(ar, inventory, other_ca), na.rm = TRUE)

  # Current liabilities (excluding debt)
  ap <- get_line_item(statements_dt, "balance_sheet", "accounts_payable", period)
  accrued <- get_line_item(statements_dt, "balance_sheet", "accrued_expenses", period)
  other_cl <- get_line_item(statements_dt, "balance_sheet", "other_current_liabilities", period)

  current_liabilities <- sum(c(ap, accrued, other_cl), na.rm = TRUE)

  nwc <- current_assets - current_liabilities
  nwc
}

# =============================================================================
# Calculate Terminal Value
# =============================================================================

#' Calculate terminal value using Gordon Growth method
#'
#' @param fcf_terminal FCF in terminal year
#' @param wacc Weighted average cost of capital
#' @param terminal_growth Terminal growth rate
#' @return Terminal value
calculate_tv_gordon <- function(fcf_terminal, wacc, terminal_growth) {

  if (wacc <= terminal_growth) {
    stop(sprintf("WACC (%.2f%%) must be > terminal growth (%.2f%%)",
                 wacc * 100, terminal_growth * 100))
  }

  fcf_perpetuity <- fcf_terminal * (1 + terminal_growth)
  tv <- fcf_perpetuity / (wacc - terminal_growth)

  list(
    method = "gordon_growth",
    fcf_terminal = fcf_terminal,
    fcf_perpetuity = fcf_perpetuity,
    wacc = wacc,
    terminal_growth = terminal_growth,
    terminal_value = tv
  )
}

#' Calculate terminal value using exit multiple method
#'
#' @param statements_dt Statements data table
#' @param terminal_period Terminal period
#' @param exit_multiple Exit EV/EBITDA multiple
#' @return Terminal value
calculate_tv_exit_multiple <- function(statements_dt, terminal_period, exit_multiple) {

  # Get terminal EBITDA
  ebit <- get_line_item(statements_dt, "income_statement", "operating_income", terminal_period)
  depreciation <- get_line_item(statements_dt, "income_statement",
                                 "depreciation_and_amortization", terminal_period)

  ebitda <- ebit + depreciation

  tv <- ebitda * exit_multiple

  list(
    method = "exit_multiple",
    ebitda_terminal = ebitda,
    exit_multiple = exit_multiple,
    terminal_value = tv
  )
}

#' Calculate terminal value with cross-check
#'
#' @param fcf_dt FCF data table
#' @param statements_dt Statements data table
#' @param wacc WACC
#' @param terminal_growth Terminal growth rate
#' @param exit_multiple Exit EV/EBITDA multiple
#' @return List with both terminal value calculations
calculate_terminal_value <- function(fcf_dt,
                                      statements_dt,
                                      wacc,
                                      terminal_growth,
                                      exit_multiple) {

  terminal_period <- fcf_dt[.N, period]
  fcf_terminal <- fcf_dt[.N, fcf]

  # Gordon Growth
  tv_gordon <- calculate_tv_gordon(fcf_terminal, wacc, terminal_growth)

  # Exit Multiple
  tv_exit <- calculate_tv_exit_multiple(statements_dt, terminal_period, exit_multiple)

  # Cross-check: Flag if difference > 20%
  diff_pct <- abs(tv_gordon$terminal_value - tv_exit$terminal_value) /
              mean(c(tv_gordon$terminal_value, tv_exit$terminal_value))

  cross_check <- list(
    difference_pct = diff_pct,
    flag = diff_pct > 0.20,
    message = if (diff_pct > 0.20) {
      sprintf("Large divergence (%.1f%%) between Gordon and Exit Multiple - review assumptions",
              diff_pct * 100)
    } else {
      "Terminal value methods reconcile within 20%"
    }
  )

  # Use midpoint if close, else use Gordon as default
  tv_final <- if (diff_pct < 0.20) {
    mean(c(tv_gordon$terminal_value, tv_exit$terminal_value))
  } else {
    tv_gordon$terminal_value
  }

  list(
    gordon_growth = tv_gordon,
    exit_multiple = tv_exit,
    cross_check = cross_check,
    terminal_value_final = tv_final,
    method_used = if (diff_pct < 0.20) "midpoint" else "gordon_growth"
  )
}

# =============================================================================
# Discount Cash Flows
# =============================================================================

#' Discount projected cash flows to present value
#'
#' @param fcf_dt FCF data table
#' @param terminal_value Terminal value
#' @param wacc WACC
#' @param mid_year_convention Use mid-year discounting
#' @return Data table with PV calculations
discount_cash_flows <- function(fcf_dt,
                                  terminal_value,
                                  wacc,
                                  mid_year_convention = TRUE) {

  fcf_dt <- copy(fcf_dt)

  # Calculate discount factors
  if (mid_year_convention) {
    fcf_dt[, discount_period := period_number - 0.5]
  } else {
    fcf_dt[, discount_period := as.numeric(period_number)]
  }

  fcf_dt[, discount_factor := 1 / (1 + wacc)^discount_period]
  fcf_dt[, pv_fcf := fcf * discount_factor]

  # Add terminal value to last period
  terminal_period_number <- fcf_dt[.N, period_number]

  if (mid_year_convention) {
    terminal_discount_period <- terminal_period_number - 0.5
  } else {
    terminal_discount_period <- terminal_period_number
  }

  terminal_discount_factor <- 1 / (1 + wacc)^terminal_discount_period
  pv_terminal <- terminal_value * terminal_discount_factor

  # Enterprise value
  pv_fcf_sum <- sum(fcf_dt$pv_fcf, na.rm = TRUE)
  enterprise_value <- pv_fcf_sum + pv_terminal

  list(
    fcf_dt = fcf_dt,
    pv_fcf_sum = pv_fcf_sum,
    terminal_value = terminal_value,
    terminal_discount_factor = terminal_discount_factor,
    pv_terminal = pv_terminal,
    enterprise_value = enterprise_value
  )
}

# =============================================================================
# EV to Equity Bridge
# =============================================================================

#' Convert enterprise value to equity value
#'
#' @param enterprise_value Enterprise value
#' @param statements_dt Statements data table
#' @param terminal_period Terminal period
#' @return List with equity value and adjustments
ev_to_equity_bridge <- function(enterprise_value, statements_dt, terminal_period) {

  # Get adjustments from terminal period balance sheet
  cash <- get_line_item(statements_dt, "balance_sheet", "cash_and_equivalents", terminal_period)

  short_term_debt <- get_line_item(statements_dt, "balance_sheet", "short_term_debt", terminal_period)
  long_term_debt <- get_line_item(statements_dt, "balance_sheet", "long_term_debt", terminal_period)
  total_debt <- sum(c(short_term_debt, long_term_debt), na.rm = TRUE)

  net_debt <- total_debt - cash

  # Other adjustments
  nci <- get_line_item(statements_dt, "balance_sheet", "non_controlling_interest", terminal_period)
  preferred <- get_line_item(statements_dt, "balance_sheet", "preferred_stock", terminal_period)
  associates <- get_line_item(statements_dt, "balance_sheet", "investments_associates", terminal_period)

  # Calculate equity value
  equity_value <- enterprise_value - net_debt - (nci %||% 0) - (preferred %||% 0) + (associates %||% 0)

  list(
    enterprise_value = enterprise_value,
    adjustments = list(
      cash = cash,
      total_debt = total_debt,
      net_debt = net_debt,
      non_controlling_interest = nci %||% 0,
      preferred_stock = preferred %||% 0,
      associates = associates %||% 0
    ),
    equity_value = equity_value
  )
}

# =============================================================================
# Calculate Equity Value Per Share
# =============================================================================

#' Calculate equity value per share
#'
#' @param equity_value Total equity value
#' @param shares_outstanding Diluted shares outstanding
#' @return Equity value per share
calculate_per_share_value <- function(equity_value, shares_outstanding) {

  if (is.null(shares_outstanding) || shares_outstanding == 0) {
    stop("Shares outstanding required for per-share calculation")
  }

  value_per_share <- equity_value / shares_outstanding

  list(
    equity_value = equity_value,
    shares_outstanding = shares_outstanding,
    value_per_share = value_per_share
  )
}

# =============================================================================
# Reality Check: Implied Multiples
# =============================================================================

#' Calculate implied valuation multiples
#'
#' @param equity_value Equity value
#' @param enterprise_value Enterprise value
#' @param statements_dt Statements data table
#' @param terminal_period Terminal period (or NTM period)
#' @return Data table with implied multiples
calculate_implied_multiples <- function(equity_value,
                                         enterprise_value,
                                         statements_dt,
                                         terminal_period) {

  # Get metrics
  revenue <- get_line_item(statements_dt, "income_statement", "revenue", terminal_period)
  ebit <- get_line_item(statements_dt, "income_statement", "operating_income", terminal_period)
  depreciation <- get_line_item(statements_dt, "income_statement",
                                 "depreciation_and_amortization", terminal_period)
  net_income <- get_line_item(statements_dt, "income_statement", "net_income", terminal_period)

  ebitda <- ebit + depreciation

  # Calculate multiples
  multiples <- data.table(
    metric = c("EV/Revenue", "EV/EBITDA", "EV/EBIT", "P/E"),
    value = c(
      enterprise_value / revenue,
      enterprise_value / ebitda,
      enterprise_value / ebit,
      equity_value / net_income
    )
  )

  multiples[, metric_formatted := sprintf("%s: %.1fx", metric, value)]

  multiples
}

# =============================================================================
# Main DCF Valuation
# =============================================================================

#' Run complete DCF valuation
#'
#' @param statements_dt Projected statements data table
#' @param wacc_result WACC calculation result
#' @param tax_rate Effective tax rate
#' @param terminal_growth Terminal growth rate
#' @param exit_multiple Exit EV/EBITDA multiple
#' @param shares_outstanding Diluted shares outstanding
#' @param current_price Current share price (for comparison)
#' @return List with complete valuation results
run_dcf_valuation <- function(statements_dt,
                               wacc_result,
                               tax_rate,
                               terminal_growth,
                               exit_multiple,
                               shares_outstanding,
                               current_price = NULL) {

  cat("\n")
  cat("="*60, "\n")
  cat("DCF VALUATION\n")
  cat("="*60, "\n\n")

  # 1. Calculate FCF
  cat("Calculating free cash flows...\n")
  fcf_dt <- calculate_fcf(statements_dt, tax_rate)
  cat(sprintf("  - Projected %d periods\n", nrow(fcf_dt)))
  cat(sprintf("  - Average FCF: $%.1fM\n", mean(fcf_dt$fcf, na.rm = TRUE) / 1e6))

  # 2. Calculate terminal value
  cat("\nCalculating terminal value...\n")
  terminal_period <- fcf_dt[.N, period]

  tv_result <- calculate_terminal_value(
    fcf_dt = fcf_dt,
    statements_dt = statements_dt,
    wacc = wacc_result$wacc,
    terminal_growth = terminal_growth,
    exit_multiple = exit_multiple
  )

  cat(sprintf("  - Gordon Growth: $%.1fM\n",
              tv_result$gordon_growth$terminal_value / 1e6))
  cat(sprintf("  - Exit Multiple (%.1fx): $%.1fM\n",
              exit_multiple, tv_result$exit_multiple$terminal_value / 1e6))
  cat(sprintf("  - Method used: %s\n", tv_result$method_used))

  if (tv_result$cross_check$flag) {
    cat(sprintf("  - WARNING: %s\n", tv_result$cross_check$message))
  }

  # 3. Discount cash flows
  cat("\nDiscounting cash flows...\n")
  dcf_result <- discount_cash_flows(
    fcf_dt = fcf_dt,
    terminal_value = tv_result$terminal_value_final,
    wacc = wacc_result$wacc,
    mid_year_convention = TRUE
  )

  cat(sprintf("  - PV of FCF: $%.1fM\n", dcf_result$pv_fcf_sum / 1e6))
  cat(sprintf("  - PV of Terminal Value: $%.1fM\n", dcf_result$pv_terminal / 1e6))
  cat(sprintf("  - Enterprise Value: $%.1fM\n", dcf_result$enterprise_value / 1e6))

  # 4. EV to Equity bridge
  cat("\nEV to Equity bridge...\n")
  equity_result <- ev_to_equity_bridge(
    enterprise_value = dcf_result$enterprise_value,
    statements_dt = statements_dt,
    terminal_period = terminal_period
  )

  cat(sprintf("  - Enterprise Value: $%.1fM\n", equity_result$enterprise_value / 1e6))
  cat(sprintf("  - Less: Net Debt: $%.1fM\n", equity_result$adjustments$net_debt / 1e6))
  cat(sprintf("  - Equity Value: $%.1fM\n", equity_result$equity_value / 1e6))

  # 5. Per-share value
  cat("\nPer-share value...\n")
  per_share_result <- calculate_per_share_value(
    equity_value = equity_result$equity_value,
    shares_outstanding = shares_outstanding
  )

  cat(sprintf("  - Shares Outstanding: %.1fM\n", shares_outstanding / 1e6))
  cat(sprintf("  - Equity Value per Share: $%.2f\n", per_share_result$value_per_share))

  if (!is.null(current_price)) {
    upside <- (per_share_result$value_per_share - current_price) / current_price
    cat(sprintf("  - Current Price: $%.2f\n", current_price))
    cat(sprintf("  - Implied Upside/(Downside): %.1f%%\n", upside * 100))
  }

  # 6. Implied multiples
  cat("\nImplied valuation multiples...\n")
  multiples <- calculate_implied_multiples(
    equity_value = equity_result$equity_value,
    enterprise_value = dcf_result$enterprise_value,
    statements_dt = statements_dt,
    terminal_period = terminal_period
  )

  for (i in seq_len(nrow(multiples))) {
    cat(sprintf("  - %s\n", multiples$metric_formatted[i]))
  }

  cat("\n")
  cat("="*60, "\n")
  cat("VALUATION COMPLETED\n")
  cat("="*60, "\n\n")

  # Return complete results
  list(
    fcf = fcf_dt,
    terminal_value = tv_result,
    dcf = dcf_result,
    equity_bridge = equity_result,
    per_share = per_share_result,
    implied_multiples = multiples,
    inputs = list(
      wacc = wacc_result$wacc,
      tax_rate = tax_rate,
      terminal_growth = terminal_growth,
      exit_multiple = exit_multiple,
      shares_outstanding = shares_outstanding,
      current_price = current_price
    )
  )
}

# =============================================================================
# Export Valuation Results
# =============================================================================

#' Export valuation results to files
#'
#' @param valuation_result Result from run_dcf_valuation()
#' @param output_dir Output directory
#' @return List with file paths
export_valuation <- function(valuation_result, output_dir = ".") {

  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  # 1. Write FCF table
  fcf_path <- file.path(output_dir, "fcf_table.csv")
  fwrite(valuation_result$fcf, fcf_path)

  # 2. Write valuation summary
  summary_dt <- data.table(
    metric = c(
      "Enterprise Value",
      "Equity Value",
      "Equity Value per Share",
      "Current Price",
      "Implied Upside/(Downside)",
      "WACC",
      "Terminal Growth",
      "Exit Multiple"
    ),
    value = c(
      valuation_result$dcf$enterprise_value,
      valuation_result$equity_bridge$equity_value,
      valuation_result$per_share$value_per_share,
      valuation_result$inputs$current_price %||% NA,
      if (!is.null(valuation_result$inputs$current_price)) {
        (valuation_result$per_share$value_per_share -
         valuation_result$inputs$current_price) /
        valuation_result$inputs$current_price
      } else NA,
      valuation_result$inputs$wacc,
      valuation_result$inputs$terminal_growth,
      valuation_result$inputs$exit_multiple
    )
  )

  summary_path <- file.path(output_dir, "valuation_summary.csv")
  fwrite(summary_dt, summary_path)

  # 3. Write implied multiples
  multiples_path <- file.path(output_dir, "implied_multiples.csv")
  fwrite(valuation_result$implied_multiples, multiples_path)

  # 4. Write JSON
  json_path <- file.path(output_dir, "valuation.json")
  jsonlite::write_json(valuation_result, json_path, auto_unbox = TRUE, pretty = TRUE)

  cat(sprintf("\nValuation results exported:\n"))
  cat(sprintf("  - %s\n", fcf_path))
  cat(sprintf("  - %s\n", summary_path))
  cat(sprintf("  - %s\n", multiples_path))
  cat(sprintf("  - %s\n", json_path))

  list(
    fcf_path = fcf_path,
    summary_path = summary_path,
    multiples_path = multiples_path,
    json_path = json_path
  )
}

# Null-coalescing operator
`%||%` <- function(a, b) if (is.null(a)) b else a
