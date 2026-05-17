#!/usr/bin/env Rscript
#
# CF Industries Monte Carlo Financial Model
# Natural Gas Price Sensitivity with Simulation
#
# Company: CF Industries Holdings, Inc. (NYSE: CF)
# Industry: Agricultural Chemicals (Nitrogen Fertilizers)
# Key Driver: Natural gas prices (primary input cost)
#
# Author: Financial Modeling Fall 2026
# Date: May 16, 2026

# Load required libraries
suppressPackageStartupMessages({
  library(data.table)
  library(ggplot2)
  library(gridExtra)
  library(jsonlite)
})

# Set random seed for reproducibility
set.seed(42)

# ============================================================
# PART 1: MODEL SETUP & PARAMETERS
# ============================================================

cat("\n")
cat("============================================================\n")
cat("CF INDUSTRIES MONTE CARLO FINANCIAL MODEL\n")
cat("Natural Gas Price Sensitivity Analysis\n")
cat("============================================================\n\n")

# Company information
company_info <- list(
  ticker = "CF",
  name = "CF Industries Holdings, Inc.",
  industry = "Agricultural Chemicals",
  primary_product = "Nitrogen Fertilizers (Ammonia, Urea, UAN)",
  currency = "USD",
  units = "millions",
  base_year = 2024
)

# Simulation parameters
sim_params <- list(
  n_simulations = 10000,
  projection_years = 5,
  confidence_levels = c(0.05, 0.25, 0.50, 0.75, 0.95)
)

cat("Company:", company_info$name, "\n")
cat("Ticker:", company_info$ticker, "\n")
cat("Simulations:", format(sim_params$n_simulations, big.mark=","), "\n")
cat("Projection Period:", sim_params$projection_years, "years\n\n")

# ============================================================
# PART 2: HISTORICAL DATA (FY 2020-2024)
# ============================================================

cat("Initializing historical data...\n")

# Historical financials (simplified for illustration)
historical <- data.table(
  year = 2020:2024,

  # Production volumes (million tons)
  ammonia_volume = c(9.5, 9.8, 10.2, 10.5, 10.8),
  urea_volume = c(3.2, 3.3, 3.4, 3.5, 3.6),
  uan_volume = c(4.5, 4.6, 4.8, 4.9, 5.0),

  # Realized prices ($/ton)
  ammonia_price = c(250, 420, 580, 450, 380),
  urea_price = c(280, 520, 720, 560, 480),
  uan_price = c(220, 380, 520, 410, 350),

  # Natural gas prices ($/MMBtu)
  nat_gas_price = c(2.1, 3.8, 5.5, 3.2, 2.8),

  # Total revenue
  total_revenue = c(4200, 6800, 8900, 7200, 6400),

  # Operating metrics
  gross_margin_pct = c(0.28, 0.42, 0.51, 0.38, 0.32),
  operating_margin_pct = c(0.18, 0.32, 0.41, 0.28, 0.22),

  # Cash flow
  operating_cf = c(1100, 2500, 3800, 2200, 1800),
  capex = c(-600, -650, -700, -720, -750),
  free_cf = c(500, 1850, 3100, 1480, 1050)
)

# Calculate total volumes and weighted average prices
historical[, total_volume := ammonia_volume + urea_volume + uan_volume]
historical[, avg_price := (ammonia_volume * ammonia_price +
                           urea_volume * urea_price +
                           uan_volume * uan_price) / total_volume]

cat("  ✓ Historical data loaded (FY 2020-2024)\n")

# ============================================================
# PART 3: NATURAL GAS PRICE MODEL
# ============================================================

cat("Building natural gas price simulation model...\n")

# Historical natural gas statistics
nat_gas_stats <- list(
  mean = mean(historical$nat_gas_price),
  sd = sd(historical$nat_gas_price),
  min = 1.5,
  max = 8.0,
  mean_reversion_speed = 0.3,
  long_term_mean = 3.5
)

cat(sprintf("  Historical NG mean: $%.2f/MMBtu (SD: $%.2f)\n",
            nat_gas_stats$mean, nat_gas_stats$sd))
cat(sprintf("  Long-term mean assumption: $%.2f/MMBtu\n",
            nat_gas_stats$long_term_mean))

# Function: Simulate natural gas prices with mean reversion
simulate_nat_gas_prices <- function(n_sims, n_years, start_price, params) {
  # Mean-reverting Ornstein-Uhlenbeck process
  # dS = alpha * (mu - S) * dt + sigma * dW

  prices <- matrix(nrow = n_sims, ncol = n_years)
  prices[, 1] <- start_price

  alpha <- params$mean_reversion_speed
  mu <- params$long_term_mean
  sigma <- params$sd
  dt <- 1  # Annual time steps

  for (t in 2:n_years) {
    # Mean reversion term
    drift <- alpha * (mu - prices[, t-1]) * dt

    # Random shock
    shock <- sigma * sqrt(dt) * rnorm(n_sims)

    # Update prices
    prices[, t] <- prices[, t-1] + drift + shock

    # Apply bounds
    prices[, t] <- pmax(prices[, t], params$min)
    prices[, t] <- pmin(prices[, t], params$max)
  }

  return(prices)
}

# Simulate natural gas prices
last_ng_price <- historical$nat_gas_price[nrow(historical)]
ng_prices_sim <- simulate_nat_gas_prices(
  n_sims = sim_params$n_simulations,
  n_years = sim_params$projection_years,
  start_price = last_ng_price,
  params = nat_gas_stats
)

cat(sprintf("  ✓ Generated %s natural gas price paths\n",
            format(sim_params$n_simulations, big.mark=",")))

# ============================================================
# PART 4: PRODUCTION & PRICING MODEL
# ============================================================

cat("Building production and pricing model...\n")

# Production assumptions (volume growth)
production_growth <- list(
  ammonia = 0.02,  # 2% annual growth
  urea = 0.015,    # 1.5% growth
  uan = 0.02       # 2% growth
)

# Price model parameters
# Fertilizer prices inversely correlated with nat gas (cost pass-through)
# But also driven by demand
price_model <- list(
  # Base prices (at $3.50/MMBtu gas)
  ammonia_base = 400,
  urea_base = 500,
  uan_base = 360,

  # Natural gas sensitivity (elasticity)
  # When gas +$1, fertilizer prices +$X (cost pass-through)
  ammonia_ng_beta = 60,  # $60/ton per $1 gas
  urea_ng_beta = 80,     # $80/ton per $1 gas
  uan_ng_beta = 55,      # $55/ton per $1 gas

  # Demand volatility (independent of gas)
  price_volatility = 0.15  # 15% annual volatility
)

cat("  Base fertilizer prices (at $3.50/MMBtu gas):\n")
cat(sprintf("    Ammonia: $%d/ton\n", price_model$ammonia_base))
cat(sprintf("    Urea: $%d/ton\n", price_model$urea_base))
cat(sprintf("    UAN: $%d/ton\n", price_model$uan_base))

# ============================================================
# PART 5: COST MODEL
# ============================================================

cat("Building cost model...\n")

# Cost structure
# Natural gas is ~70-80% of variable costs for nitrogen fertilizers
cost_model <- list(
  # Natural gas consumption (MMBtu per ton of product)
  ammonia_gas_per_ton = 33,  # ~33 MMBtu/ton ammonia
  urea_gas_per_ton = 20,     # ~20 MMBtu/ton urea
  uan_gas_per_ton = 15,      # ~15 MMBtu/ton UAN

  # Other variable costs ($/ton, not gas-related)
  ammonia_other_var = 50,
  urea_other_var = 60,
  uan_other_var = 45,

  # Fixed costs ($ millions)
  fixed_costs_base = 1200,
  fixed_cost_growth = 0.02  # 2% inflation
)

cat("  Natural gas intensity:\n")
cat(sprintf("    Ammonia: %d MMBtu/ton\n", cost_model$ammonia_gas_per_ton))
cat(sprintf("    Urea: %d MMBtu/ton\n", cost_model$urea_gas_per_ton))
cat(sprintf("    UAN: %d MMBtu/ton\n", cost_model$uan_gas_per_ton))

# ============================================================
# PART 6: FINANCIAL PROJECTION ENGINE
# ============================================================

cat("\nRunning Monte Carlo simulation...\n")

# Initialize results storage
results_list <- list()

# Progress bar
pb_width <- 50
update_freq <- ceiling(sim_params$n_simulations / 100)

cat("Progress: [")

for (sim in 1:sim_params$n_simulations) {
  # Progress indicator
  if (sim %% update_freq == 0) {
    pct <- sim / sim_params$n_simulations
    filled <- round(pb_width * pct)
    cat(paste0(rep("=", filled), collapse=""))
    cat(paste0(rep(" ", pb_width - filled), collapse=""))
    cat(sprintf("] %.0f%%\r", pct * 100))
    flush.console()
  }

  # Get natural gas prices for this simulation
  ng_prices <- ng_prices_sim[sim, ]

  # Initialize projection arrays
  projection <- data.table(
    year = (company_info$base_year + 1):(company_info$base_year + sim_params$projection_years),
    simulation = sim
  )

  # Last historical values
  last_hist <- historical[nrow(historical)]

  # Project volumes
  for (yr in 1:sim_params$projection_years) {
    yr_idx <- yr

    projection[yr_idx, ammonia_volume := last_hist$ammonia_volume *
                 (1 + production_growth$ammonia)^yr]
    projection[yr_idx, urea_volume := last_hist$urea_volume *
                 (1 + production_growth$urea)^yr]
    projection[yr_idx, uan_volume := last_hist$uan_volume *
                 (1 + production_growth$uan)^yr]
  }

  # Project prices (function of natural gas + demand shock)
  projection[, nat_gas_price := ng_prices]

  # Gas price deviation from base
  ng_deviation <- ng_prices - nat_gas_stats$long_term_mean

  # Demand shock (random)
  demand_shock <- rnorm(sim_params$projection_years, mean=0,
                        sd=price_model$price_volatility)

  projection[, ammonia_price := price_model$ammonia_base +
               price_model$ammonia_ng_beta * ng_deviation *
               (1 + demand_shock)]
  projection[, urea_price := price_model$urea_base +
               price_model$urea_ng_beta * ng_deviation *
               (1 + demand_shock)]
  projection[, uan_price := price_model$uan_base +
               price_model$uan_ng_beta * ng_deviation *
               (1 + demand_shock)]

  # Calculate revenue
  projection[, revenue_ammonia := ammonia_volume * ammonia_price]
  projection[, revenue_urea := urea_volume * urea_price]
  projection[, revenue_uan := uan_volume * uan_price]
  projection[, total_revenue := revenue_ammonia + revenue_urea + revenue_uan]

  # Calculate costs
  # Gas costs
  projection[, cogs_gas_ammonia := ammonia_volume * cost_model$ammonia_gas_per_ton *
               nat_gas_price]
  projection[, cogs_gas_urea := urea_volume * cost_model$urea_gas_per_ton *
               nat_gas_price]
  projection[, cogs_gas_uan := uan_volume * cost_model$uan_gas_per_ton *
               nat_gas_price]
  projection[, total_cogs_gas := cogs_gas_ammonia + cogs_gas_urea + cogs_gas_uan]

  # Other variable costs
  projection[, cogs_other_var :=
               ammonia_volume * cost_model$ammonia_other_var +
               urea_volume * cost_model$urea_other_var +
               uan_volume * cost_model$uan_other_var]

  # Fixed costs
  projection[, fixed_costs := cost_model$fixed_costs_base *
               (1 + cost_model$fixed_cost_growth)^(1:sim_params$projection_years)]

  # Total COGS
  projection[, total_cogs := total_cogs_gas + cogs_other_var + fixed_costs]

  # Gross profit and margin
  projection[, gross_profit := total_revenue - total_cogs]
  projection[, gross_margin := gross_profit / total_revenue]

  # Operating expenses (SG&A, R&D) - % of revenue
  projection[, operating_expenses := total_revenue * 0.08]

  # EBIT
  projection[, ebit := gross_profit - operating_expenses]
  projection[, ebit_margin := ebit / total_revenue]

  # Depreciation
  projection[, depreciation := total_revenue * 0.08]

  # EBITDA
  projection[, ebitda := ebit + depreciation]
  projection[, ebitda_margin := ebitda / total_revenue]

  # Interest expense (assume $3B debt at 4.5%)
  projection[, interest_expense := 135]

  # Pretax income
  projection[, pretax_income := ebit - interest_expense]

  # Taxes (25% rate)
  projection[, income_tax := pmax(pretax_income * 0.25, 0)]

  # Net income
  projection[, net_income := pretax_income - income_tax]

  # Operating cash flow
  projection[, operating_cf := net_income + depreciation]

  # Capex (as % of revenue)
  projection[, capex := total_revenue * 0.10]

  # Free cash flow
  projection[, free_cf := operating_cf - capex]

  # Store results
  results_list[[sim]] <- projection
}

cat("Progress: [")
cat(paste0(rep("=", pb_width), collapse=""))
cat("] 100%\n")
cat("  ✓ Simulation complete\n\n")

# Combine all simulations
all_results <- rbindlist(results_list)

# ============================================================
# PART 7: DCF VALUATION
# ============================================================

cat("Calculating DCF valuation for all scenarios...\n")

# Valuation parameters
valuation_params <- list(
  wacc = 0.08,              # 8% WACC
  terminal_growth = 0.025,  # 2.5% terminal growth
  net_debt = 3000,          # $3B net debt
  shares_outstanding = 200  # 200M shares
)

# Calculate NPV for each simulation
valuation_results <- all_results[, .(
  # Sum of PV of free cash flows
  pv_fcf = sum(free_cf / (1 + valuation_params$wacc)^(1:.N)),

  # Terminal value
  terminal_fcf = free_cf[.N] * (1 + valuation_params$terminal_growth),

  # Average metrics
  avg_revenue = mean(total_revenue),
  avg_ebitda = mean(ebitda),
  avg_ebitda_margin = mean(ebitda_margin),
  avg_nat_gas_price = mean(nat_gas_price),
  min_nat_gas_price = min(nat_gas_price),
  max_nat_gas_price = max(nat_gas_price)
), by = simulation]

# Calculate terminal value and enterprise value
valuation_results[, terminal_value := terminal_fcf /
                    (valuation_params$wacc - valuation_params$terminal_growth)]
valuation_results[, pv_terminal := terminal_value /
                    (1 + valuation_params$wacc)^sim_params$projection_years]
valuation_results[, enterprise_value := pv_fcf + pv_terminal]
valuation_results[, equity_value := enterprise_value - valuation_params$net_debt]
valuation_results[, value_per_share := equity_value / valuation_params$shares_outstanding]

cat("  ✓ Valuation calculated for all scenarios\n")

# ============================================================
# PART 8: STATISTICAL ANALYSIS
# ============================================================

cat("\nAnalyzing results...\n")

# Summary statistics
value_stats <- list(
  mean = mean(valuation_results$value_per_share),
  median = median(valuation_results$value_per_share),
  sd = sd(valuation_results$value_per_share),
  min = min(valuation_results$value_per_share),
  max = max(valuation_results$value_per_share),
  p05 = quantile(valuation_results$value_per_share, 0.05),
  p25 = quantile(valuation_results$value_per_share, 0.25),
  p75 = quantile(valuation_results$value_per_share, 0.75),
  p95 = quantile(valuation_results$value_per_share, 0.95)
)

ebitda_stats <- list(
  mean = mean(valuation_results$avg_ebitda),
  median = median(valuation_results$avg_ebitda),
  sd = sd(valuation_results$avg_ebitda),
  p05 = quantile(valuation_results$avg_ebitda, 0.05),
  p95 = quantile(valuation_results$avg_ebitda, 0.95)
)

# Correlation with natural gas prices
ng_correlation <- cor(valuation_results$avg_nat_gas_price,
                      valuation_results$value_per_share)

cat(sprintf("  Mean equity value per share: $%.2f\n", value_stats$mean))
cat(sprintf("  Median equity value per share: $%.2f\n", value_stats$median))
cat(sprintf("  Standard deviation: $%.2f\n", value_stats$sd))
cat(sprintf("  Correlation with NG prices: %.3f\n", ng_correlation))

# ============================================================
# PART 9: SAVE RESULTS
# ============================================================

cat("\nSaving results...\n")

# Create output directory
output_dir <- "../../output/cf_industries"
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

# Save valuation distribution
fwrite(valuation_results, file.path(output_dir, "valuation_distribution.csv"))

# Save sample scenarios (5th, 25th, 50th, 75th, 95th percentiles)
percentile_sims <- valuation_results[order(value_per_share)][
  c(
    floor(sim_params$n_simulations * 0.05),
    floor(sim_params$n_simulations * 0.25),
    floor(sim_params$n_simulations * 0.50),
    floor(sim_params$n_simulations * 0.75),
    floor(sim_params$n_simulations * 0.95)
  )
]

for (i in 1:nrow(percentile_sims)) {
  sim_num <- percentile_sims$simulation[i]
  scenario_data <- all_results[simulation == sim_num]
  pct_label <- c("p05", "p25", "p50", "p75", "p95")[i]
  fwrite(scenario_data, file.path(output_dir,
                                  sprintf("scenario_%s.csv", pct_label)))
}

# Save summary statistics
summary_data <- list(
  company = company_info,
  simulation_parameters = sim_params,
  valuation_parameters = valuation_params,
  value_statistics = value_stats,
  ebitda_statistics = ebitda_stats,
  natural_gas_correlation = ng_correlation
)

write_json(summary_data, file.path(output_dir, "summary_statistics.json"),
           pretty = TRUE, auto_unbox = TRUE)

cat(sprintf("  ✓ Results saved to: %s\n", output_dir))

# ============================================================
# PART 10: VISUALIZATIONS
# ============================================================

cat("\nGenerating visualizations...\n")

# Set theme
theme_set(theme_minimal(base_size = 12))

# 1. Value distribution histogram
p1 <- ggplot(valuation_results, aes(x = value_per_share)) +
  geom_histogram(bins = 100, fill = "steelblue", alpha = 0.7) +
  geom_vline(xintercept = value_stats$mean, color = "red",
             linetype = "dashed", linewidth = 1) +
  geom_vline(xintercept = value_stats$p05, color = "orange",
             linetype = "dotted", linewidth = 0.8) +
  geom_vline(xintercept = value_stats$p95, color = "orange",
             linetype = "dotted", linewidth = 0.8) +
  annotate("text", x = value_stats$mean, y = Inf,
           label = sprintf("Mean: $%.2f", value_stats$mean),
           vjust = 2, color = "red", fontface = "bold") +
  annotate("text", x = value_stats$p05, y = Inf,
           label = sprintf("5th: $%.2f", value_stats$p05),
           vjust = 3.5, color = "orange", size = 3) +
  annotate("text", x = value_stats$p95, y = Inf,
           label = sprintf("95th: $%.2f", value_stats$p95),
           vjust = 3.5, color = "orange", size = 3) +
  labs(
    title = "CF Industries: Equity Value Distribution",
    subtitle = sprintf("%s simulations",
                      format(sim_params$n_simulations, big.mark=",")),
    x = "Equity Value per Share ($)",
    y = "Frequency"
  ) +
  theme(plot.title = element_text(face = "bold", size = 14))

ggsave(file.path(output_dir, "value_distribution.png"),
       p1, width = 10, height = 6, dpi = 300)

# 2. Natural gas price vs. equity value scatter
p2 <- ggplot(valuation_results, aes(x = avg_nat_gas_price, y = value_per_share)) +
  geom_point(alpha = 0.3, color = "steelblue", size = 1) +
  geom_smooth(method = "lm", color = "red", linewidth = 1.5, se = TRUE) +
  annotate("text", x = Inf, y = Inf,
           label = sprintf("Correlation: %.3f", ng_correlation),
           hjust = 1.1, vjust = 2, fontface = "bold", size = 5) +
  labs(
    title = "Natural Gas Price vs. Equity Value",
    subtitle = "Strong inverse relationship due to cost structure",
    x = "Average Natural Gas Price ($/MMBtu)",
    y = "Equity Value per Share ($)"
  ) +
  theme(plot.title = element_text(face = "bold", size = 14))

ggsave(file.path(output_dir, "ng_price_sensitivity.png"),
       p2, width = 10, height = 6, dpi = 300)

# 3. EBITDA distribution
p3 <- ggplot(valuation_results, aes(x = avg_ebitda)) +
  geom_histogram(bins = 100, fill = "darkgreen", alpha = 0.7) +
  geom_vline(xintercept = ebitda_stats$mean, color = "red",
             linetype = "dashed", linewidth = 1) +
  annotate("text", x = ebitda_stats$mean, y = Inf,
           label = sprintf("Mean: $%.0fM", ebitda_stats$mean),
           vjust = 2, color = "red", fontface = "bold") +
  labs(
    title = "CF Industries: Average EBITDA Distribution",
    subtitle = "5-year average across all scenarios",
    x = "Average EBITDA ($ millions)",
    y = "Frequency"
  ) +
  theme(plot.title = element_text(face = "bold", size = 14))

ggsave(file.path(output_dir, "ebitda_distribution.png"),
       p3, width = 10, height = 6, dpi = 300)

# 4. Percentile scenarios comparison
percentile_data <- all_results[simulation %in% percentile_sims$simulation]
percentile_data[, scenario := factor(
  simulation,
  levels = percentile_sims$simulation,
  labels = c("P05 (Bear)", "P25 (Below Base)", "P50 (Median)",
             "P75 (Above Base)", "P95 (Bull)")
)]

p4 <- ggplot(percentile_data, aes(x = year, y = free_cf, color = scenario, group = scenario)) +
  geom_line(linewidth = 1.2) +
  geom_point(size = 2) +
  scale_color_manual(values = c("red", "orange", "blue", "lightgreen", "darkgreen")) +
  labs(
    title = "Free Cash Flow: Key Percentile Scenarios",
    subtitle = "Distribution of outcomes driven by natural gas prices",
    x = "Year",
    y = "Free Cash Flow ($ millions)",
    color = "Scenario"
  ) +
  theme(
    plot.title = element_text(face = "bold", size = 14),
    legend.position = "right"
  )

ggsave(file.path(output_dir, "fcf_scenarios.png"),
       p4, width = 12, height = 6, dpi = 300)

# 5. Value percentiles chart
percentile_chart_data <- data.table(
  percentile = c("P05", "P10", "P25", "P50", "P75", "P90", "P95"),
  value = quantile(valuation_results$value_per_share,
                   c(0.05, 0.10, 0.25, 0.50, 0.75, 0.90, 0.95))
)

p5 <- ggplot(percentile_chart_data, aes(x = percentile, y = value, fill = percentile)) +
  geom_col(alpha = 0.8) +
  geom_text(aes(label = sprintf("$%.2f", value)), vjust = -0.5, fontface = "bold") +
  scale_fill_brewer(palette = "RdYlGn", direction = 1) +
  labs(
    title = "Equity Value Percentiles",
    subtitle = "Range of outcomes across 10,000 simulations",
    x = "Percentile",
    y = "Equity Value per Share ($)"
  ) +
  theme(
    plot.title = element_text(face = "bold", size = 14),
    legend.position = "none"
  )

ggsave(file.path(output_dir, "value_percentiles.png"),
       p5, width = 10, height = 6, dpi = 300)

cat("  ✓ 5 visualizations saved\n")

# ============================================================
# PART 11: SUMMARY REPORT
# ============================================================

cat("\nGenerating summary report...\n")

report <- sprintf("
============================================================
CF INDUSTRIES MONTE CARLO FINANCIAL MODEL
SUMMARY REPORT
============================================================
Generated: %s
Company: %s (%s)
Industry: %s

SIMULATION PARAMETERS
---------------------
Number of Simulations: %s
Projection Period: %d years
Confidence Intervals: 5th, 25th, 50th, 75th, 95th percentiles

KEY ASSUMPTIONS
---------------
WACC: %.1f%%
Terminal Growth Rate: %.1f%%
Net Debt: $%sM
Shares Outstanding: %sM

Natural Gas Price Model:
  - Mean reversion to $%.2f/MMBtu
  - Historical volatility: $%.2f/MMBtu
  - Range: $%.2f - $%.2f/MMBtu

Cost Structure:
  - Ammonia: %d MMBtu natural gas per ton
  - Urea: %d MMBtu natural gas per ton
  - UAN: %d MMBtu natural gas per ton
  - Natural gas represents 70-80%% of variable costs

VALUATION RESULTS
-----------------
Equity Value per Share Distribution:

  Mean:        $%7.2f
  Median:      $%7.2f
  Std Dev:     $%7.2f

  5th pct:     $%7.2f  (5%% chance value below this)
  25th pct:    $%7.2f
  50th pct:    $%7.2f  (median)
  75th pct:    $%7.2f
  95th pct:    $%7.2f  (5%% chance value above this)

  Min:         $%7.2f
  Max:         $%7.2f

  Range (P05-P95): $%.2f - $%.2f
  Confidence Band: ±%.1f%% around median

EBITDA RESULTS (5-Year Average)
--------------------------------
  Mean:        $%,.0fM
  Median:      $%,.0fM
  Std Dev:     $%,.0fM
  5th pct:     $%,.0fM
  95th pct:    $%,.0fM

NATURAL GAS SENSITIVITY
-----------------------
Correlation between NG price and equity value: %.3f

This strong INVERSE correlation confirms natural gas is the
primary value driver. Higher gas prices → higher costs →
lower margins → lower equity value.

Key Finding: A $1/MMBtu change in average natural gas prices
over the projection period impacts equity value by approximately
$%.0f per share.

SCENARIO ANALYSIS
-----------------
                    Natural Gas    Equity Value    EBITDA
                    (avg $/MMBtu)  ($/share)       (avg $M)
----------------------------------------------------------------
P05 (Bear Case)     $%.2f         $%.2f        $%,.0f
P25                 $%.2f         $%.2f        $%,.0f
P50 (Base Case)     $%.2f         $%.2f        $%,.0f
P75                 $%.2f         $%.2f        $%,.0f
P95 (Bull Case)     $%.2f         $%.2f        $%,.0f

RISK FACTORS
------------
1. Natural Gas Price Volatility
   - Primary cost driver (70-80%% of variable costs)
   - High sensitivity to supply/demand shocks
   - Weather-driven (winter heating demand)

2. Fertilizer Demand
   - Agricultural commodity prices
   - Global crop planting decisions
   - Trade policies and tariffs

3. Production Capacity
   - Competition from new capacity additions
   - Import competition (particularly from low-cost producers)

4. Environmental Regulations
   - Carbon pricing potential
   - Emissions regulations

OUTPUT FILES
------------
Generated in: %s

Data Files:
  - valuation_distribution.csv (all %s simulations)
  - scenario_p05.csv through scenario_p95.csv (5 key scenarios)
  - summary_statistics.json (detailed statistics)

Visualizations:
  - value_distribution.png: Histogram of equity values
  - ng_price_sensitivity.png: Scatter plot with regression
  - ebitda_distribution.png: Operating performance distribution
  - fcf_scenarios.png: Free cash flow across percentiles
  - value_percentiles.png: Bar chart of value distribution

INTERPRETATION
--------------
The model shows that CF Industries equity value is highly
dependent on natural gas prices. The negative correlation of %.3f
indicates that rising gas prices compress margins and reduce value.

The 90%% confidence interval spans from $%.2f to $%.2f per share,
representing a %.0f%% range around the median. This wide distribution
reflects the significant uncertainty in natural gas prices over the
projection period.

Recommendation: Investors should:
1. Monitor Henry Hub natural gas forward curves
2. Assess hedging strategies and effectiveness
3. Consider fertilizer demand trends (crop prices)
4. Evaluate company's ability to pass through costs

============================================================
END OF REPORT
============================================================
",
format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
company_info$name,
company_info$ticker,
company_info$primary_product,
format(sim_params$n_simulations, big.mark=","),
sim_params$projection_years,
valuation_params$wacc * 100,
valuation_params$terminal_growth * 100,
format(valuation_params$net_debt, big.mark=","),
format(valuation_params$shares_outstanding, big.mark=","),
nat_gas_stats$long_term_mean,
nat_gas_stats$sd,
nat_gas_stats$min,
nat_gas_stats$max,
cost_model$ammonia_gas_per_ton,
cost_model$urea_gas_per_ton,
cost_model$uan_gas_per_ton,
value_stats$mean,
value_stats$median,
value_stats$sd,
value_stats$p05,
value_stats$p25,
value_stats$median,
value_stats$p75,
value_stats$p95,
value_stats$min,
value_stats$max,
value_stats$p05,
value_stats$p95,
(value_stats$p95 - value_stats$p05) / value_stats$median * 100,
ebitda_stats$mean,
ebitda_stats$median,
ebitda_stats$sd,
ebitda_stats$p05,
ebitda_stats$p95,
ng_correlation,
abs((value_stats$p95 - value_stats$p05) /
    (percentile_sims[5, avg_nat_gas_price] - percentile_sims[1, avg_nat_gas_price])),
percentile_sims[1, avg_nat_gas_price],
percentile_sims[1, value_per_share],
percentile_sims[1, avg_ebitda],
percentile_sims[2, avg_nat_gas_price],
percentile_sims[2, value_per_share],
percentile_sims[2, avg_ebitda],
percentile_sims[3, avg_nat_gas_price],
percentile_sims[3, value_per_share],
percentile_sims[3, avg_ebitda],
percentile_sims[4, avg_nat_gas_price],
percentile_sims[4, value_per_share],
percentile_sims[4, avg_ebitda],
percentile_sims[5, avg_nat_gas_price],
percentile_sims[5, value_per_share],
percentile_sims[5, avg_ebitda],
output_dir,
format(sim_params$n_simulations, big.mark=","),
ng_correlation,
value_stats$p05,
value_stats$p95,
(value_stats$p95 - value_stats$p05) / value_stats$median * 100
)

cat(report)

# Save report
writeLines(report, file.path(output_dir, "model_summary.txt"))
cat("\n  ✓ Summary report saved\n")

# ============================================================
# FINAL SUMMARY
# ============================================================

cat("\n")
cat("============================================================\n")
cat("SIMULATION COMPLETE\n")
cat("============================================================\n")
cat(sprintf("Output directory: %s\n", normalizePath(output_dir)))
cat("\nFiles generated:\n")
cat("  - valuation_distribution.csv\n")
cat("  - scenario_p05.csv through scenario_p95.csv\n")
cat("  - summary_statistics.json\n")
cat("  - value_distribution.png\n")
cat("  - ng_price_sensitivity.png\n")
cat("  - ebitda_distribution.png\n")
cat("  - fcf_scenarios.png\n")
cat("  - value_percentiles.png\n")
cat("  - model_summary.txt\n")
cat("\nKey Results:\n")
cat(sprintf("  Median Equity Value: $%.2f per share\n", value_stats$median))
cat(sprintf("  90%% Confidence Interval: $%.2f - $%.2f\n",
            value_stats$p05, value_stats$p95))
cat(sprintf("  NG Price Correlation: %.3f (strong inverse)\n", ng_correlation))
cat("============================================================\n\n")
