# Projection Methods Library
# Implements 13+ projection methods defined in config/projection_methods.yaml
# Version: 1.0.0

library(data.table)
library(stats)

# =============================================================================
# Method 1: Percentage of Revenue
# =============================================================================

#' Project as percentage of revenue
#'
#' @param historical_values Vector of historical values
#' @param revenue_historical Vector of historical revenue
#' @param revenue_projected Vector of projected revenue
#' @param lookback_periods Number of periods to average (default: 3)
#' @param target_ratio Optional fixed ratio override
#' @return List with projected values and metadata
project_pct_revenue <- function(historical_values,
                                 revenue_historical,
                                 revenue_projected,
                                 lookback_periods = 3,
                                 target_ratio = NULL) {

  # Calculate historical ratios
  ratios <- historical_values / revenue_historical
  ratios <- ratios[is.finite(ratios)]

  if (length(ratios) == 0) {
    stop("No valid historical ratios available")
  }

  # Use target_ratio if provided, else average lookback periods
  if (!is.null(target_ratio)) {
    ratio <- target_ratio
  } else {
    n <- min(lookback_periods, length(ratios))
    ratio <- mean(tail(ratios, n), na.rm = TRUE)
  }

  # Project
  projected <- revenue_projected * ratio

  # Generate warnings
  warnings <- character()

  # High variance check
  if (sd(ratios, na.rm = TRUE) > 0.05) {
    warnings <- c(warnings,
      sprintf("High variance in historical ratios (SD=%.3f) - consider different method",
              sd(ratios, na.rm = TRUE)))
  }

  # Trending check
  if (length(ratios) >= 3) {
    x <- seq_along(ratios)
    slope <- coef(lm(ratios ~ x))[2]
    if (abs(slope) > 0.01) {
      direction <- if(slope > 0) "upward" else "downward"
      warnings <- c(warnings,
        sprintf("Ratio shows %s trend (slope=%.4f) - consider mean reversion", direction, slope))
    }
  }

  list(
    projected = projected,
    method = "pct_revenue",
    ratio_used = ratio,
    historical_ratios = ratios,
    warnings = warnings
  )
}

# =============================================================================
# Method 2: Growth Rate
# =============================================================================

#' Project using growth rate
#'
#' @param historical_values Vector of historical values
#' @param periods Number of periods to project
#' @param growth_rate Annual growth rate (if NULL, computed from history)
#' @param calculation_method One of: "cagr", "average", "most_recent"
#' @param lookback_periods Periods for growth calculation
#' @param taper_to_terminal Taper to terminal growth rate
#' @param terminal_growth Terminal growth rate (default: 0.025)
#' @param taper_years Years over which to taper
#' @return List with projected values and metadata
project_growth_rate <- function(historical_values,
                                 periods,
                                 growth_rate = NULL,
                                 calculation_method = "cagr",
                                 lookback_periods = 3,
                                 taper_to_terminal = TRUE,
                                 terminal_growth = 0.025,
                                 taper_years = 3) {

  last_value <- tail(historical_values[is.finite(historical_values)], 1)

  if (length(last_value) == 0) {
    stop("No valid historical values available")
  }

  # Calculate growth rate if not provided
  if (is.null(growth_rate)) {
    valid_values <- historical_values[is.finite(historical_values)]
    n <- min(lookback_periods, length(valid_values) - 1)

    if (calculation_method == "cagr") {
      start_val <- valid_values[length(valid_values) - n]
      end_val <- tail(valid_values, 1)
      growth_rate <- (end_val / start_val)^(1/n) - 1
    } else if (calculation_method == "average") {
      period_growths <- diff(valid_values) / head(valid_values, -1)
      growth_rate <- mean(tail(period_growths, n), na.rm = TRUE)
    } else if (calculation_method == "most_recent") {
      growth_rate <- tail(diff(valid_values) / head(valid_values, -1), 1)
    }
  }

  # Build taper path if requested
  if (taper_to_terminal && periods > 1) {
    taper_periods <- min(taper_years, periods)

    # Linear taper from initial growth to terminal growth
    growth_path <- numeric(periods)
    growth_path[1:taper_periods] <- seq(growth_rate, terminal_growth,
                                         length.out = taper_periods)
    if (periods > taper_periods) {
      growth_path[(taper_periods+1):periods] <- terminal_growth
    }
  } else {
    growth_path <- rep(growth_rate, periods)
  }

  # Project values
  projected <- numeric(periods)
  projected[1] <- last_value * (1 + growth_path[1])

  if (periods > 1) {
    for (i in 2:periods) {
      projected[i] <- projected[i-1] * (1 + growth_path[i])
    }
  }

  # Generate warnings
  warnings <- character()

  if (abs(growth_rate) > 0.15) {
    warnings <- c(warnings,
      sprintf("Growth rate %.1f%% >15%% - verify sustainability", growth_rate * 100))
  }

  if (growth_rate < -0.05) {
    warnings <- c(warnings,
      sprintf("Negative growth %.1f%% - verify business model", growth_rate * 100))
  }

  list(
    projected = projected,
    method = "growth_rate",
    growth_rate = growth_rate,
    growth_path = growth_path,
    calculation_method = calculation_method,
    warnings = warnings
  )
}

# =============================================================================
# Method 3: Days Outstanding
# =============================================================================

#' Project using days outstanding (DSO, DIO, DPO)
#'
#' @param driver_historical Historical driver (revenue or COGS)
#' @param driver_projected Projected driver
#' @param balance_historical Historical balance
#' @param days Optional target days outstanding
#' @param lookback_periods Periods to average historical days
#' @return List with projected values and metadata
project_days_outstanding <- function(driver_historical,
                                     driver_projected,
                                     balance_historical,
                                     days = NULL,
                                     lookback_periods = 3) {

  # Calculate historical days
  historical_days <- (balance_historical / driver_historical) * 365
  historical_days <- historical_days[is.finite(historical_days)]

  if (length(historical_days) == 0) {
    stop("No valid historical days available")
  }

  # Use target days if provided, else average
  if (is.null(days)) {
    n <- min(lookback_periods, length(historical_days))
    days <- mean(tail(historical_days, n), na.rm = TRUE)
  }

  # Project balance
  projected <- (driver_projected / 365) * days

  # Generate warnings
  warnings <- character()

  historical_avg <- mean(historical_days, na.rm = TRUE)
  if (abs(days - historical_avg) > 10) {
    warnings <- c(warnings,
      sprintf("Days outstanding changed by %.0f days from historical average",
              days - historical_avg))
  }

  list(
    projected = projected,
    method = "days_outstanding",
    days_used = days,
    historical_days = historical_days,
    warnings = warnings
  )
}

# =============================================================================
# Method 4: Held Flat
# =============================================================================

#' Hold at last historical value
#'
#' @param historical_values Vector of historical values
#' @param periods Number of periods to project
#' @param base_period "last" or "average"
#' @return List with projected values and metadata
project_held_flat <- function(historical_values,
                               periods,
                               base_period = "last") {

  valid_values <- historical_values[is.finite(historical_values)]

  if (length(valid_values) == 0) {
    stop("No valid historical values available")
  }

  if (base_period == "last") {
    base_value <- tail(valid_values, 1)
  } else if (base_period == "average") {
    base_value <- mean(valid_values, na.rm = TRUE)
  } else {
    stop("base_period must be 'last' or 'average'")
  }

  projected <- rep(base_value, periods)

  warnings <- character()
  if (periods > 3) {
    warnings <- c(warnings,
      "Holding flat for >3 years may be unrealistic")
  }

  list(
    projected = projected,
    method = "held_flat",
    base_value = base_value,
    base_period = base_period,
    warnings = warnings
  )
}

# =============================================================================
# Method 5: Regression (Linear)
# =============================================================================

#' Project using linear regression
#'
#' @param historical_values Vector of historical values
#' @param periods Number of periods to project
#' @param min_observations Minimum historical periods required
#' @param confidence_level Confidence level for projection
#' @return List with projected values and metadata
project_regression <- function(historical_values,
                                periods,
                                min_observations = 4,
                                confidence_level = 0.95) {

  valid_values <- historical_values[is.finite(historical_values)]
  n <- length(valid_values)

  if (n < min_observations) {
    stop(sprintf("Insufficient data for regression (need %d, have %d)",
                 min_observations, n))
  }

  # Fit linear model
  x <- seq_along(valid_values)
  fit <- lm(valid_values ~ x)

  # Project
  x_proj <- (n + 1):(n + periods)
  projected <- predict(fit, newdata = data.frame(x = x_proj))

  # Model statistics
  r_squared <- summary(fit)$r.squared

  # Generate warnings
  warnings <- character()

  if (r_squared < 0.7) {
    warnings <- c(warnings,
      sprintf("Poor regression fit (R²=%.3f < 0.7) - consider alternative method", r_squared))
  }

  if (max(x_proj) > max(x) + 2) {
    warnings <- c(warnings,
      "Extrapolating beyond reasonable range")
  }

  list(
    projected = as.numeric(projected),
    method = "regression",
    r_squared = r_squared,
    coefficients = coef(fit),
    warnings = warnings
  )
}

# =============================================================================
# Method 6: Mean Reversion
# =============================================================================

#' Converge to target ratio over time
#'
#' @param driver_historical Historical driver (e.g., revenue)
#' @param driver_projected Projected driver
#' @param balance_historical Historical balance
#' @param target_ratio Target ratio to converge to
#' @param reversion_years Years to reach target
#' @param base_ratio Starting ratio (defaults to last historical)
#' @return List with projected values and metadata
project_mean_reversion <- function(driver_historical,
                                    driver_projected,
                                    balance_historical,
                                    target_ratio,
                                    reversion_years = 3,
                                    base_ratio = NULL) {

  # Calculate historical ratios
  historical_ratios <- balance_historical / driver_historical
  historical_ratios <- historical_ratios[is.finite(historical_ratios)]

  if (length(historical_ratios) == 0) {
    stop("No valid historical ratios available")
  }

  # Base ratio
  if (is.null(base_ratio)) {
    base_ratio <- tail(historical_ratios, 1)
  }

  # Build convergence path
  n_periods <- length(driver_projected)
  convergence_periods <- min(reversion_years, n_periods)

  ratio_path <- numeric(n_periods)
  ratio_path[1:convergence_periods] <- seq(base_ratio, target_ratio,
                                             length.out = convergence_periods)

  if (n_periods > convergence_periods) {
    ratio_path[(convergence_periods+1):n_periods] <- target_ratio
  }

  # Project
  projected <- driver_projected * ratio_path

  # Generate warnings
  warnings <- character()

  if (abs(target_ratio - base_ratio) > 0.10) {
    warnings <- c(warnings,
      sprintf("Large mean reversion (%.1fpp) - justify in notes",
              (target_ratio - base_ratio) * 100))
  }

  list(
    projected = projected,
    method = "mean_reversion",
    base_ratio = base_ratio,
    target_ratio = target_ratio,
    ratio_path = ratio_path,
    warnings = warnings
  )
}

# =============================================================================
# Method 7: Cyclical Average
# =============================================================================

#' Project at business cycle average
#'
#' @param historical_values Vector of historical values
#' @param driver_projected Optional driver for ratio-based projection
#' @param cycle_length Length of business cycle in years
#' @param metric One of: "ratio", "absolute", "growth"
#' @return List with projected values and metadata
project_cyclical_average <- function(historical_values,
                                      driver_projected = NULL,
                                      cycle_length,
                                      metric = "ratio") {

  valid_values <- historical_values[is.finite(historical_values)]
  n <- length(valid_values)

  if (n < cycle_length) {
    warning(sprintf("Insufficient data for full cycle (have %d, need %d)", n, cycle_length))
  }

  if (metric == "ratio" && is.null(driver_projected)) {
    stop("driver_projected required for ratio-based cyclical average")
  }

  # Calculate cycle average
  if (metric == "ratio") {
    # Not implemented in this simplified version - would need driver_historical
    stop("Ratio-based cyclical average requires additional implementation")
  } else if (metric == "absolute") {
    cycle_avg <- mean(tail(valid_values, cycle_length), na.rm = TRUE)
    projected <- rep(cycle_avg, length(driver_projected))
  } else if (metric == "growth") {
    growth_rates <- diff(valid_values) / head(valid_values, -1)
    cycle_avg_growth <- mean(tail(growth_rates, cycle_length - 1), na.rm = TRUE)

    # Project using average growth
    projected <- numeric(length(driver_projected))
    projected[1] <- tail(valid_values, 1) * (1 + cycle_avg_growth)

    if (length(projected) > 1) {
      for (i in 2:length(projected)) {
        projected[i] <- projected[i-1] * (1 + cycle_avg_growth)
      }
    }
  }

  warnings <- character()
  if (n < cycle_length) {
    warnings <- c(warnings,
      sprintf("Insufficient data for full cycle - use with caution"))
  }

  list(
    projected = projected,
    method = "cyclical_average",
    cycle_length = cycle_length,
    metric = metric,
    warnings = warnings
  )
}

# =============================================================================
# Method 8: ARIMA Time Series
# =============================================================================

#' ARIMA time series forecast
#'
#' @param historical_values Vector of historical values
#' @param periods Number of periods to project
#' @param seasonal Include seasonal component
#' @param confidence_interval Confidence interval for forecast
#' @param min_observations Minimum data points required
#' @return List with projected values and metadata
project_arima <- function(historical_values,
                          periods,
                          seasonal = FALSE,
                          confidence_interval = 0.80,
                          min_observations = 8) {

  # Check for forecast package
  if (!requireNamespace("forecast", quietly = TRUE)) {
    stop("forecast package required for ARIMA projection")
  }

  valid_values <- historical_values[is.finite(historical_values)]
  n <- length(valid_values)

  if (n < min_observations) {
    stop(sprintf("Insufficient data for ARIMA (need %d, have %d)",
                 min_observations, n))
  }

  # Fit auto.arima
  ts_data <- ts(valid_values)
  fit <- forecast::auto.arima(ts_data, seasonal = seasonal)

  # Forecast
  fc <- forecast::forecast(fit, h = periods, level = confidence_interval * 100)
  projected <- as.numeric(fc$mean)

  # Generate warnings
  warnings <- character()

  cv <- sd(valid_values, na.rm = TRUE) / mean(valid_values, na.rm = TRUE)
  if (cv > 0.30) {
    warnings <- c(warnings,
      sprintf("High volatility (CV=%.2f) may reduce forecast accuracy", cv))
  }

  list(
    projected = projected,
    method = "arima",
    model = capture.output(fit),
    confidence_interval = confidence_interval,
    warnings = warnings
  )
}

# =============================================================================
# Method 9: Manual Override
# =============================================================================

#' Use user-provided values
#'
#' @param values Vector of manual values for each period
#' @return List with projected values and metadata
project_manual <- function(values) {

  warnings <- character("Manual inputs not validated - ensure reasonableness")

  list(
    projected = values,
    method = "manual",
    warnings = warnings
  )
}

# =============================================================================
# Helper: Dispatch projection method
# =============================================================================

#' Dispatch to appropriate projection method
#'
#' @param method Method name
#' @param params List of parameters
#' @return Result from projection method
dispatch_projection <- function(method, params) {

  result <- switch(
    method,
    "pct_revenue" = do.call(project_pct_revenue, params),
    "growth_rate" = do.call(project_growth_rate, params),
    "days_outstanding" = do.call(project_days_outstanding, params),
    "held_flat" = do.call(project_held_flat, params),
    "regression" = do.call(project_regression, params),
    "mean_reversion" = do.call(project_mean_reversion, params),
    "cyclical_average" = do.call(project_cyclical_average, params),
    "arima" = do.call(project_arima, params),
    "manual" = do.call(project_manual, params),
    stop(sprintf("Unknown projection method: %s", method))
  )

  result
}
