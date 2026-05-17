# WACC Calculator with Fama-French Four-Factor Model
# Industry and size-based beta estimation
# Version: 1.0.0

library(data.table)
library(yaml)

source("src/r/helpers.R")

# =============================================================================
# Load Industry Factor Loadings
# =============================================================================

#' Load industry factor loadings from YAML
#'
#' @return List with industry factors configuration
load_industry_factors <- function() {
  yaml::read_yaml("schemas/industry_factors.yaml")
}

# =============================================================================
# Determine Size Category
# =============================================================================

#' Determine size category based on market cap
#'
#' @param market_cap Market capitalization in dollars
#' @param size_categories Size category definitions from config
#' @return Size category name ("micro", "small", "mid", "large")
determine_size_category <- function(market_cap, size_categories) {

  for (cat_name in names(size_categories)) {
    cat_def <- size_categories[[cat_name]]

    min_val <- cat_def$min
    max_val <- cat_def$max

    # Handle infinity
    if (is.character(max_val) && max_val == ".inf") {
      max_val <- Inf
    }

    if (market_cap >= min_val && market_cap < max_val) {
      return(cat_name)
    }
  }

  # Default to "mid" if no match
  warning(sprintf("Market cap $%.1fM doesn't match any category, defaulting to 'mid'",
                  market_cap / 1e6))
  return("mid")
}

# =============================================================================
# Lookup Factor Loadings
# =============================================================================

#' Lookup factor loadings for company
#'
#' @param sic_code SIC code
#' @param market_cap Market capitalization
#' @param industry_config Industry factors configuration
#' @return List with beta loadings (beta_mkt, beta_smb, beta_hml, beta_wml)
lookup_factor_loadings <- function(sic_code, market_cap, industry_config) {

  # Determine size category
  size_cat <- determine_size_category(market_cap, industry_config$size_categories)

  # Find matching industry by SIC range
  matched_industry <- NULL

  for (industry in industry_config$industries) {
    if (sic_code >= industry$sic_min && sic_code <= industry$sic_max) {
      matched_industry <- industry
      break
    }
  }

  # Use default factors if no match
  if (is.null(matched_industry)) {
    warning(sprintf("No industry match for SIC %d, using default factors", sic_code))
    factors <- industry_config$default_factors[[size_cat]]

    return(list(
      beta_mkt = factors$beta_mkt,
      beta_smb = factors$beta_smb,
      beta_hml = factors$beta_hml,
      beta_wml = factors$beta_wml,
      industry_name = "Default",
      size_category = size_cat,
      source = "default"
    ))
  }

  # Extract factors for size category
  factors <- matched_industry$factors[[size_cat]]

  if (is.null(factors)) {
    warning(sprintf("No factors for %s/%s, using default",
                    matched_industry$name, size_cat))
    factors <- industry_config$default_factors[[size_cat]]
    source <- "default"
  } else {
    source <- "industry_lookup"
  }

  list(
    beta_mkt = factors$beta_mkt,
    beta_smb = factors$beta_smb,
    beta_hml = factors$beta_hml,
    beta_wml = factors$beta_wml,
    industry_name = matched_industry$name,
    sic_range = sprintf("%d-%d", matched_industry$sic_min, matched_industry$sic_max),
    size_category = size_cat,
    source = source
  )
}

# =============================================================================
# Calculate Cost of Equity (Fama-French Four-Factor)
# =============================================================================

#' Calculate cost of equity using Fama-French four-factor model
#'
#' @param beta_loadings List with beta loadings
#' @param risk_free_rate Risk-free rate (decimal)
#' @param factor_premiums List with factor premiums (market, smb, hml, wml)
#' @return List with cost of equity and component breakdown
calculate_cost_of_equity <- function(beta_loadings,
                                      risk_free_rate,
                                      factor_premiums) {

  # Extract components
  beta_mkt <- beta_loadings$beta_mkt
  beta_smb <- beta_loadings$beta_smb
  beta_hml <- beta_loadings$beta_hml
  beta_wml <- beta_loadings$beta_wml

  mkt_premium <- factor_premiums$market
  smb_premium <- factor_premiums$smb
  hml_premium <- factor_premiums$hml
  wml_premium <- factor_premiums$wml

  # Calculate components
  mkt_component <- beta_mkt * mkt_premium
  smb_component <- beta_smb * smb_premium
  hml_component <- beta_hml * hml_premium
  wml_component <- beta_wml * wml_premium

  # Total cost of equity
  r_e <- risk_free_rate + mkt_component + smb_component + hml_component + wml_component

  list(
    r_e = r_e,
    risk_free_rate = risk_free_rate,
    mkt_component = mkt_component,
    smb_component = smb_component,
    hml_component = hml_component,
    wml_component = wml_component,
    beta_mkt = beta_mkt,
    beta_smb = beta_smb,
    beta_hml = beta_hml,
    beta_wml = beta_wml
  )
}

# =============================================================================
# Calculate After-Tax Cost of Debt
# =============================================================================

#' Calculate after-tax cost of debt from debt schedule
#'
#' @param debt_schedule Data table with debt schedule
#' @param tax_rate Effective tax rate (decimal)
#' @return List with cost of debt calculation
calculate_cost_of_debt <- function(debt_schedule, tax_rate) {

  # Get most recent period
  latest <- debt_schedule[.N]

  interest_expense <- latest$interest_expense
  avg_debt <- latest$average_balance

  if (is.na(avg_debt) || avg_debt == 0) {
    warning("Average debt balance is zero or NA, using total balance")
    avg_debt <- latest$ending_balance
  }

  if (avg_debt > 0) {
    implied_rate <- interest_expense / avg_debt
  } else {
    warning("Cannot calculate implied debt rate, using default 5%")
    implied_rate <- 0.05
  }

  # After-tax
  r_d_after_tax <- implied_rate * (1 - tax_rate)

  list(
    r_d_pretax = implied_rate,
    r_d_after_tax = r_d_after_tax,
    interest_expense = interest_expense,
    average_debt = avg_debt,
    tax_rate = tax_rate
  )
}

# =============================================================================
# Calculate Market Value Weights
# =============================================================================

#' Calculate market value weights for WACC
#'
#' @param equity_value Market value of equity
#' @param debt_value Market or book value of debt
#' @return List with weights
calculate_weights <- function(equity_value, debt_value) {

  total_value <- equity_value + debt_value

  if (total_value == 0) {
    stop("Total enterprise value is zero")
  }

  w_e <- equity_value / total_value
  w_d <- debt_value / total_value

  list(
    equity_value = equity_value,
    debt_value = debt_value,
    total_value = total_value,
    w_e = w_e,
    w_d = w_d
  )
}

# =============================================================================
# Calculate WACC
# =============================================================================

#' Calculate weighted average cost of capital
#'
#' @param r_e Cost of equity
#' @param r_d_after_tax After-tax cost of debt
#' @param w_e Weight of equity
#' @param w_d Weight of debt
#' @return WACC (decimal)
calculate_wacc <- function(r_e, r_d_after_tax, w_e, w_d) {
  wacc <- (w_e * r_e) + (w_d * r_d_after_tax)
  wacc
}

# =============================================================================
# Main WACC Calculation
# =============================================================================

#' Calculate full WACC with Fama-French four-factor model
#'
#' @param sic_code Company SIC code
#' @param market_cap Market capitalization
#' @param shares_outstanding Shares outstanding
#' @param current_price Current share price (optional, for market cap calc)
#' @param debt_schedule Data table with debt schedule
#' @param tax_rate Effective tax rate
#' @param config_defaults Defaults configuration
#' @return List with complete WACC calculation
calculate_wacc_full <- function(sic_code,
                                 market_cap = NULL,
                                 shares_outstanding = NULL,
                                 current_price = NULL,
                                 debt_schedule,
                                 tax_rate,
                                 config_defaults) {

  # Calculate market cap if not provided
  if (is.null(market_cap)) {
    if (!is.null(shares_outstanding) && !is.null(current_price)) {
      market_cap <- shares_outstanding * current_price
    } else {
      stop("Must provide market_cap or (shares_outstanding + current_price)")
    }
  }

  # Load industry factors
  industry_config <- load_industry_factors()

  # Get factor premiums and risk-free rate from config
  risk_free_rate <- config_defaults$wacc$risk_free_rate
  factor_premiums <- config_defaults$wacc$factor_premiums

  # Lookup beta loadings
  beta_loadings <- lookup_factor_loadings(sic_code, market_cap, industry_config)

  # Calculate cost of equity
  cost_of_equity <- calculate_cost_of_equity(beta_loadings,
                                               risk_free_rate,
                                               factor_premiums)

  # Calculate cost of debt
  cost_of_debt <- calculate_cost_of_debt(debt_schedule, tax_rate)

  # Get debt value from latest period
  debt_value <- debt_schedule[.N]$ending_balance

  # Calculate weights
  weights <- calculate_weights(market_cap, debt_value)

  # Calculate WACC
  wacc <- calculate_wacc(
    cost_of_equity$r_e,
    cost_of_debt$r_d_after_tax,
    weights$w_e,
    weights$w_d
  )

  # Assemble full result
  list(
    wacc = wacc,

    # Cost of equity
    cost_of_equity = cost_of_equity,

    # Cost of debt
    cost_of_debt = cost_of_debt,

    # Weights
    weights = weights,

    # Beta loadings
    beta_loadings = beta_loadings,

    # Inputs
    inputs = list(
      sic_code = sic_code,
      market_cap = market_cap,
      shares_outstanding = shares_outstanding,
      current_price = current_price,
      debt_value = debt_value,
      tax_rate = tax_rate,
      risk_free_rate = risk_free_rate,
      factor_premiums = factor_premiums
    )
  )
}

# =============================================================================
# Format WACC Calculation as Markdown
# =============================================================================

#' Format WACC calculation as markdown report
#'
#' @param wacc_result Result from calculate_wacc_full()
#' @return Markdown string
format_wacc_markdown <- function(wacc_result) {

  md <- c(
    "# WACC Calculation",
    "",
    sprintf("**WACC: %.2f%%**", wacc_result$wacc * 100),
    "",
    "---",
    "",
    "## Inputs",
    "",
    sprintf("- SIC Code: %d", wacc_result$inputs$sic_code),
    sprintf("- Market Cap: $%.1fM", wacc_result$inputs$market_cap / 1e6),
    sprintf("- Debt Value: $%.1fM", wacc_result$inputs$debt_value / 1e6),
    sprintf("- Tax Rate: %.1f%%", wacc_result$inputs$tax_rate * 100),
    sprintf("- Risk-Free Rate: %.2f%%", wacc_result$inputs$risk_free_rate * 100),
    "",
    "---",
    "",
    "## Factor Loadings (Fama-French Four-Factor Model)",
    "",
    sprintf("**Industry**: %s (%s)", wacc_result$beta_loadings$industry_name,
            ifelse(is.null(wacc_result$beta_loadings$sic_range), "Default",
                   wacc_result$beta_loadings$sic_range)),
    sprintf("**Size Category**: %s", wacc_result$beta_loadings$size_category),
    sprintf("**Source**: %s", wacc_result$beta_loadings$source),
    "",
    "| Factor | Beta | Premium | Component |",
    "|--------|------|---------|-----------|"
  )

  coe <- wacc_result$cost_of_equity
  fp <- wacc_result$inputs$factor_premiums

  md <- c(md,
    sprintf("| Market (Mkt-RF) | %.3f | %.1f%% | %.2f%% |",
            coe$beta_mkt, fp$market * 100, coe$mkt_component * 100),
    sprintf("| Size (SMB) | %.3f | %.1f%% | %.2f%% |",
            coe$beta_smb, fp$smb * 100, coe$smb_component * 100),
    sprintf("| Value (HML) | %.3f | %.1f%% | %.2f%% |",
            coe$beta_hml, fp$hml * 100, coe$hml_component * 100),
    sprintf("| Momentum (WML) | %.3f | %.1f%% | %.2f%% |",
            coe$beta_wml, fp$wml * 100, coe$wml_component * 100),
    "",
    sprintf("**Cost of Equity**: %.2f%%", coe$r_e * 100),
    "",
    "---",
    "",
    "## Cost of Debt",
    ""
  )

  cod <- wacc_result$cost_of_debt

  md <- c(md,
    sprintf("- Interest Expense: $%.1fM", cod$interest_expense / 1e6),
    sprintf("- Average Debt: $%.1fM", cod$average_debt / 1e6),
    sprintf("- Implied Pre-Tax Rate: %.2f%%", cod$r_d_pretax * 100),
    sprintf("- Tax Rate: %.1f%%", cod$tax_rate * 100),
    sprintf("- **After-Tax Cost of Debt**: %.2f%%", cod$r_d_after_tax * 100),
    "",
    "---",
    "",
    "## Capital Structure",
    ""
  )

  w <- wacc_result$weights

  md <- c(md,
    "| Component | Value | Weight |",
    "|-----------|-------|--------|",
    sprintf("| Equity | $%.1fM | %.1f%% |", w$equity_value / 1e6, w$w_e * 100),
    sprintf("| Debt | $%.1fM | %.1f%% |", w$debt_value / 1e6, w$w_d * 100),
    sprintf("| **Total** | **$%.1fM** | **100.0%%** |", w$total_value / 1e6),
    "",
    "---",
    "",
    "## WACC Calculation",
    "",
    sprintf("WACC = (w_e × r_e) + (w_d × r_d × (1 − tax))"),
    "",
    sprintf("     = (%.3f × %.2f%%) + (%.3f × %.2f%%)",
            w$w_e, coe$r_e * 100, w$w_d, cod$r_d_after_tax * 100),
    "",
    sprintf("     = **%.2f%%**", wacc_result$wacc * 100),
    "",
    "---",
    "",
    "## Sensitivity Analysis",
    "",
    "### WACC Sensitivity to Beta (±20%)",
    ""
  )

  # Beta sensitivity
  beta_adj <- c(0.8, 0.9, 1.0, 1.1, 1.2)
  md <- c(md, "| Beta Adj | Market Beta | WACC |", "|---------|-------------|------|")

  for (adj in beta_adj) {
    adj_beta_mkt <- coe$beta_mkt * adj
    adj_mkt_comp <- adj_beta_mkt * fp$market
    adj_r_e <- coe$risk_free_rate + adj_mkt_comp + coe$smb_component +
               coe$hml_component + coe$wml_component
    adj_wacc <- (w$w_e * adj_r_e) + (w$w_d * cod$r_d_after_tax)

    md <- c(md,
      sprintf("| %.0f%% | %.3f | %.2f%% |", adj * 100, adj_beta_mkt, adj_wacc * 100))
  }

  md <- c(md,
    "",
    "### WACC Sensitivity to Debt/Equity Mix",
    "",
    "| D/E Ratio | w_e | w_d | WACC |",
    "|-----------|-----|-----|------|"
  )

  # D/E sensitivity
  for (de_ratio in c(0.25, 0.50, 0.75, 1.00, 1.25)) {
    w_e_adj <- 1 / (1 + de_ratio)
    w_d_adj <- de_ratio / (1 + de_ratio)
    wacc_adj <- (w_e_adj * coe$r_e) + (w_d_adj * cod$r_d_after_tax)

    md <- c(md,
      sprintf("| %.2f | %.3f | %.3f | %.2f%% |",
              de_ratio, w_e_adj, w_d_adj, wacc_adj * 100))
  }

  md <- c(md, "")

  paste(md, collapse = "\n")
}

# =============================================================================
# Export WACC Calculation
# =============================================================================

#' Export WACC calculation to files
#'
#' @param wacc_result Result from calculate_wacc_full()
#' @param output_dir Output directory
#' @return List with file paths
export_wacc_calculation <- function(wacc_result, output_dir = ".") {

  # Create output directory
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  # Write markdown
  md_content <- format_wacc_markdown(wacc_result)
  md_path <- file.path(output_dir, "wacc_calculation.md")
  writeLines(md_content, md_path)

  # Write JSON
  json_path <- file.path(output_dir, "wacc_calculation.json")
  jsonlite::write_json(wacc_result, json_path, auto_unbox = TRUE, pretty = TRUE)

  # Write summary CSV
  summary_dt <- data.table(
    metric = c("WACC", "Cost of Equity", "Cost of Debt (After-Tax)",
               "Equity Weight", "Debt Weight", "Market Beta", "Size Beta",
               "Value Beta", "Momentum Beta"),
    value = c(
      wacc_result$wacc,
      wacc_result$cost_of_equity$r_e,
      wacc_result$cost_of_debt$r_d_after_tax,
      wacc_result$weights$w_e,
      wacc_result$weights$w_d,
      wacc_result$cost_of_equity$beta_mkt,
      wacc_result$cost_of_equity$beta_smb,
      wacc_result$cost_of_equity$beta_hml,
      wacc_result$cost_of_equity$beta_wml
    )
  )

  csv_path <- file.path(output_dir, "wacc_summary.csv")
  fwrite(summary_dt, csv_path)

  cat(sprintf("\nWACC calculation exported:\n"))
  cat(sprintf("  - %s\n", md_path))
  cat(sprintf("  - %s\n", json_path))
  cat(sprintf("  - %s\n", csv_path))

  list(
    md_path = md_path,
    json_path = json_path,
    csv_path = csv_path
  )
}
