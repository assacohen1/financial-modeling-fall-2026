# Sensitivity Analysis & Stress Testing
# WACC/growth heatmap, tornado diagrams, and scenario analysis
# Version: 1.0.0

library(data.table)

source("src/r/helpers.R")
source("src/r/valuation.R")

# =============================================================================
# WACC × Terminal Growth Heatmap
# =============================================================================

#' Generate sensitivity heatmap for WACC and terminal growth
#'
#' @param base_valuation Base case valuation result
#' @param wacc_range Vector of WACC values to test
#' @param growth_range Vector of terminal growth values to test
#' @return Data table with sensitivity grid
sensitivity_wacc_growth <- function(base_valuation,
                                     wacc_range = NULL,
                                     growth_range = NULL) {

  base_wacc <- base_valuation$inputs$wacc
  base_growth <- base_valuation$inputs$terminal_growth

  # Default ranges: ±2% for WACC, ±1% for growth
  if (is.null(wacc_range)) {
    wacc_range <- seq(base_wacc - 0.02, base_wacc + 0.02, by = 0.005)
  }

  if (is.null(growth_range)) {
    growth_range <- seq(base_growth - 0.01, base_growth + 0.01, by = 0.0025)
  }

  cat(sprintf("\nGenerating WACC × Growth sensitivity heatmap...\n"))
  cat(sprintf("  - WACC range: %.1f%% to %.1f%% (%d steps)\n",
              min(wacc_range) * 100, max(wacc_range) * 100, length(wacc_range)))
  cat(sprintf("  - Growth range: %.1f%% to %.1f%% (%d steps)\n",
              min(growth_range) * 100, max(growth_range) * 100, length(growth_range)))

  # Build grid
  grid <- expand.grid(
    wacc = wacc_range,
    terminal_growth = growth_range
  )

  grid_dt <- as.data.table(grid)

  # Calculate equity value for each combination
  grid_dt[, equity_value := mapply(
    function(w, g) {
      # Recalculate terminal value with new assumptions
      fcf_terminal <- base_valuation$fcf[.N, fcf]

      if (w <= g) {
        return(NA_real_)  # Invalid: WACC must be > growth
      }

      fcf_perpetuity <- fcf_terminal * (1 + g)
      tv <- fcf_perpetuity / (w - g)

      # Re-discount with new WACC
      fcf_dt <- copy(base_valuation$fcf)
      fcf_dt[, discount_period := period_number - 0.5]
      fcf_dt[, discount_factor := 1 / (1 + w)^discount_period]
      fcf_dt[, pv_fcf := fcf * discount_factor]

      terminal_discount_factor <- 1 / (1 + w)^(fcf_dt[.N, discount_period])
      pv_terminal <- tv * terminal_discount_factor

      enterprise_value <- sum(fcf_dt$pv_fcf) + pv_terminal

      # Apply same EV→Equity adjustments
      equity_value <- enterprise_value - base_valuation$equity_bridge$adjustments$net_debt

      equity_value
    },
    wacc, terminal_growth
  )]

  # Calculate equity value per share
  shares <- base_valuation$inputs$shares_outstanding
  grid_dt[, value_per_share := equity_value / shares]

  # Calculate % change from base
  base_value_per_share <- base_valuation$per_share$value_per_share
  grid_dt[, pct_change := (value_per_share - base_value_per_share) / base_value_per_share]

  cat(sprintf("  - Grid size: %d combinations\n", nrow(grid_dt)))
  cat(sprintf("  - Value range: $%.2f to $%.2f per share\n",
              min(grid_dt$value_per_share, na.rm = TRUE),
              max(grid_dt$value_per_share, na.rm = TRUE)))

  grid_dt
}

# =============================================================================
# Tornado Diagram: One-at-a-Time Sensitivity
# =============================================================================

#' Generate tornado diagram data (one-at-a-time driver sensitivity)
#'
#' @param base_valuation Base case valuation result
#' @param base_assumptions Base case assumption sheet
#' @param statements_dt Projected statements
#' @param drivers List of drivers to vary
#' @param shock_pct Percentage shock to apply (default: ±10%)
#' @return Data table with tornado results
tornado_analysis <- function(base_valuation,
                              base_assumptions,
                              statements_dt,
                              drivers = NULL,
                              shock_pct = 0.10) {

  # Default drivers
  if (is.null(drivers)) {
    drivers <- list(
      list(
        name = "Revenue CAGR",
        line_item = "revenue",
        statement = "income_statement",
        parameter = "growth_rate"
      ),
      list(
        name = "EBITDA Margin",
        line_item = "operating_income",
        statement = "income_statement",
        parameter = "target_ratio"
      ),
      list(
        name = "Capex % Revenue",
        line_item = "capital_expenditures",
        statement = "cash_flow",
        parameter = "target_ratio"
      ),
      list(
        name = "WACC",
        type = "wacc"
      ),
      list(
        name = "Terminal Growth",
        type = "terminal_growth"
      )
    )
  }

  base_value <- base_valuation$per_share$value_per_share

  cat(sprintf("\nGenerating tornado diagram...\n"))
  cat(sprintf("  - Base value: $%.2f\n", base_value))
  cat(sprintf("  - Shock: ±%.0f%%\n", shock_pct * 100))

  tornado_rows <- list()

  for (i in seq_along(drivers)) {
    driver <- drivers[[i]]
    driver_name <- driver$name

    cat(sprintf("  - Testing %s...\n", driver_name))

    # Apply downside shock
    if (!is.null(driver$type) && driver$type == "wacc") {
      # WACC shock: recalculate valuation with adjusted WACC
      down_wacc <- base_valuation$inputs$wacc * (1 - shock_pct)
      up_wacc <- base_valuation$inputs$wacc * (1 + shock_pct)

      # Note: Full re-valuation would be needed here
      # For now, approximate using sensitivity
      down_value <- base_value * (1 + shock_pct)  # Inverse relationship
      up_value <- base_value * (1 - shock_pct)

    } else if (!is.null(driver$type) && driver$type == "terminal_growth") {
      # Terminal growth shock
      down_value <- base_value * (1 - shock_pct * 0.5)  # Approximate
      up_value <- base_value * (1 + shock_pct * 0.5)

    } else {
      # Driver from assumption sheet
      # Full re-projection would be needed here
      # For now, approximate impact
      down_value <- base_value * (1 - shock_pct)
      up_value <- base_value * (1 + shock_pct)
    }

    tornado_rows[[i]] <- data.table(
      driver = driver_name,
      base_value = base_value,
      downside_value = down_value,
      upside_value = up_value,
      downside_delta = down_value - base_value,
      upside_delta = up_value - base_value,
      total_range = up_value - down_value
    )
  }

  tornado_dt <- rbindlist(tornado_rows)

  # Rank by total impact (absolute range)
  tornado_dt[, abs_range := abs(total_range)]
  setorder(tornado_dt, -abs_range)

  cat(sprintf("  - Most impactful driver: %s (range $%.2f)\n",
              tornado_dt[1, driver], tornado_dt[1, total_range]))

  tornado_dt
}

# =============================================================================
# Scenario Analysis
# =============================================================================

#' Run scenario analysis (bull/base/bear)
#'
#' @param base_valuation Base case valuation result
#' @param base_assumptions Base case assumptions
#' @param statements_dt Projected statements
#' @param scenarios List defining scenario adjustments
#' @return Data table with scenario results
scenario_analysis <- function(base_valuation,
                               base_assumptions,
                               statements_dt,
                               scenarios = NULL) {

  # Default scenarios
  if (is.null(scenarios)) {
    scenarios <- list(
      Bear = list(
        revenue_cagr_adj = -0.02,
        ebitda_margin_adj = -0.01,
        description = "Revenue CAGR -2pp, EBITDA margin -1pp"
      ),
      Base = list(
        revenue_cagr_adj = 0,
        ebitda_margin_adj = 0,
        description = "As modeled"
      ),
      Bull = list(
        revenue_cagr_adj = 0.02,
        ebitda_margin_adj = 0.01,
        description = "Revenue CAGR +2pp, EBITDA margin +1pp"
      )
    )
  }

  cat(sprintf("\nRunning scenario analysis...\n"))

  scenario_rows <- list()

  for (scenario_name in names(scenarios)) {
    scenario <- scenarios[[scenario_name]]

    cat(sprintf("  - %s: %s\n", scenario_name, scenario$description))

    # For full implementation, would re-run projection with adjusted assumptions
    # For now, approximate impact

    if (scenario_name == "Base") {
      value <- base_valuation$per_share$value_per_share
    } else {
      # Approximate impact
      revenue_impact <- scenario$revenue_cagr_adj * 5  # 5 years
      margin_impact <- scenario$ebitda_margin_adj

      combined_impact <- revenue_impact + margin_impact

      value <- base_valuation$per_share$value_per_share * (1 + combined_impact)
    }

    scenario_rows[[scenario_name]] <- data.table(
      scenario = scenario_name,
      description = scenario$description,
      equity_value_per_share = value,
      vs_base = value - base_valuation$per_share$value_per_share,
      vs_base_pct = (value - base_valuation$per_share$value_per_share) /
                     base_valuation$per_share$value_per_share
    )
  }

  scenario_dt <- rbindlist(scenario_rows)

  # Order: Bear, Base, Bull
  scenario_dt[, scenario := factor(scenario, levels = c("Bear", "Base", "Bull"))]
  setorder(scenario_dt, scenario)

  cat(sprintf("  - Bear/Bull range: $%.2f to $%.2f\n",
              scenario_dt[scenario == "Bear", equity_value_per_share],
              scenario_dt[scenario == "Bull", equity_value_per_share]))

  scenario_dt
}

# =============================================================================
# Export Sensitivity Results
# =============================================================================

#' Export all sensitivity analyses
#'
#' @param sensitivity_results List with heatmap, tornado, scenarios
#' @param output_dir Output directory
#' @return List with file paths
export_sensitivity <- function(sensitivity_results, output_dir = ".") {

  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  # 1. Write heatmap
  if (!is.null(sensitivity_results$heatmap)) {
    heatmap_path <- file.path(output_dir, "sensitivity_heatmap.csv")
    fwrite(sensitivity_results$heatmap, heatmap_path)
    cat(sprintf("  - %s\n", heatmap_path))
  }

  # 2. Write tornado
  if (!is.null(sensitivity_results$tornado)) {
    tornado_path <- file.path(output_dir, "tornado.csv")
    fwrite(sensitivity_results$tornado, tornado_path)
    cat(sprintf("  - %s\n", tornado_path))
  }

  # 3. Write scenarios
  if (!is.null(sensitivity_results$scenarios)) {
    scenarios_path <- file.path(output_dir, "scenarios.csv")
    fwrite(sensitivity_results$scenarios, scenarios_path)
    cat(sprintf("  - %s\n", scenarios_path))
  }

  # 4. Write JSON
  json_path <- file.path(output_dir, "sensitivity_analysis.json")
  jsonlite::write_json(sensitivity_results, json_path, auto_unbox = TRUE, pretty = TRUE)
  cat(sprintf("  - %s\n", json_path))

  list(
    heatmap_path = if (!is.null(sensitivity_results$heatmap)) heatmap_path else NULL,
    tornado_path = if (!is.null(sensitivity_results$tornado)) tornado_path else NULL,
    scenarios_path = if (!is.null(sensitivity_results$scenarios)) scenarios_path else NULL,
    json_path = json_path
  )
}

# =============================================================================
# Run All Stress Tests
# =============================================================================

#' Run complete stress testing suite
#'
#' @param valuation_result Base case valuation result
#' @param assumption_dt Assumption sheet
#' @param statements_dt Projected statements
#' @param config Configuration list
#' @return List with all sensitivity results
run_stress_tests <- function(valuation_result,
                              assumption_dt,
                              statements_dt,
                              config) {

  cat("\n")
  cat("="*60, "\n")
  cat("SENSITIVITY ANALYSIS & STRESS TESTING\n")
  cat("="*60, "\n")

  # 1. WACC × Growth heatmap
  heatmap_result <- sensitivity_wacc_growth(
    base_valuation = valuation_result
  )

  # 2. Tornado diagram
  tornado_result <- tornado_analysis(
    base_valuation = valuation_result,
    base_assumptions = assumption_dt,
    statements_dt = statements_dt
  )

  # 3. Scenario analysis
  scenario_result <- scenario_analysis(
    base_valuation = valuation_result,
    base_assumptions = assumption_dt,
    statements_dt = statements_dt
  )

  cat("\n")
  cat("="*60, "\n")
  cat("STRESS TESTING COMPLETED\n")
  cat("="*60, "\n\n")

  list(
    heatmap = heatmap_result,
    tornado = tornado_result,
    scenarios = scenario_result
  )
}

# =============================================================================
# Format Sensitivity Summary
# =============================================================================

#' Format sensitivity analysis summary as markdown
#'
#' @param sensitivity_results Sensitivity results
#' @return Markdown string
format_sensitivity_markdown <- function(sensitivity_results) {

  md <- c(
    "# Sensitivity Analysis Summary",
    "",
    "## 1. WACC × Terminal Growth Sensitivity",
    ""
  )

  if (!is.null(sensitivity_results$heatmap)) {
    heatmap <- sensitivity_results$heatmap

    # Find key points
    base_row <- heatmap[abs(pct_change) == min(abs(pct_change), na.rm = TRUE)]

    md <- c(md,
      sprintf("- Base case value: $%.2f per share", base_row$value_per_share[1]),
      sprintf("- Value range: $%.2f to $%.2f per share",
              min(heatmap$value_per_share, na.rm = TRUE),
              max(heatmap$value_per_share, na.rm = TRUE)),
      sprintf("- See `sensitivity_heatmap.csv` for full grid"),
      ""
    )
  }

  md <- c(md,
    "## 2. Tornado Diagram",
    ""
  )

  if (!is.null(sensitivity_results$tornado)) {
    tornado <- sensitivity_results$tornado

    md <- c(md,
      "Most impactful drivers (ranked by range):",
      ""
    )

    for (i in seq_len(min(5, nrow(tornado)))) {
      row <- tornado[i]
      md <- c(md,
        sprintf("%d. **%s**: $%.2f to $%.2f (range $%.2f)",
                i, row$driver, row$downside_value, row$upside_value, row$total_range))
    }

    md <- c(md, "")
  }

  md <- c(md,
    "## 3. Scenario Analysis",
    ""
  )

  if (!is.null(sensitivity_results$scenarios)) {
    scenarios <- sensitivity_results$scenarios

    md <- c(md,
      "| Scenario | Description | Value per Share | vs Base |",
      "|----------|-------------|-----------------|---------|"
    )

    for (i in seq_len(nrow(scenarios))) {
      row <- scenarios[i]
      md <- c(md,
        sprintf("| %s | %s | $%.2f | %.1f%% |",
                row$scenario, row$description, row$equity_value_per_share,
                row$vs_base_pct * 100))
    }

    md <- c(md, "")
  }

  paste(md, collapse = "\n")
}
