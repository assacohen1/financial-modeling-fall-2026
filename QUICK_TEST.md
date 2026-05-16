# Quick Test Reference Card

## One-Command Test (Recommended)

```bash
./test_implementation.sh
```

This runs the complete test suite interactively.

---

## Manual Test (3 Commands)

### 1. Setup Credentials (One-Time)
```bash
./setup_credentials.sh
```

### 2. Run Stage 1
```bash
python3 orchestrator.py SM
```

Expected: Stops at CP1 checkpoint
Review: `output/SM/*/checkpoints/cp1_mapping/mapping_review.md`

### 3. Approve and Continue
```bash
python3 orchestrator.py SM --checkpoint-approve cp1
```

Expected: Runs Stages 2-3, completes with summary

---

## Check Results

```bash
# Find latest output
OUTPUT_DIR=$(ls -td output/SM/* | head -1)

# View integrity results
cat $OUTPUT_DIR/integrity_log.csv

# Count schedules built
ls $OUTPUT_DIR/schedules/*.csv | wc -l

# Should see: 6 schedules
```

---

## Success = ✅

- Zero HALT failures in integrity checks
- At least 4 schedules built
- No crashes or errors

---

## Troubleshooting

### "WRDS credentials not found"
```bash
export WRDS_USERNAME="your_username"
export WRDS_PASSWORD="your_password"
```

### "Python package missing"
```bash
pip install -r requirements.txt
```

### "R package missing"
```bash
Rscript -e "install.packages(c('arrow', 'data.table', 'yaml', 'optparse'))"
```

---

## Test Different Tickers

```bash
python3 orchestrator.py PAAS  # Pan American Silver
python3 orchestrator.py AAPL  # Apple
python3 orchestrator.py [YOUR_TICKER]
```

---

## Full Documentation

- **Complete guide**: See `TESTING_GUIDE.md`
- **Credentials setup**: See `CREDENTIALS_SETUP.md`
- **Implementation status**: See `IMPLEMENTATION_STATUS.md`

---

## Ready? Run This:

```bash
./test_implementation.sh
```

Good luck! 🚀
