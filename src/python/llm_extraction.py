"""
LLM-based extraction of financial flags from MD&A text.
Uses Claude API for structured extraction with defense-in-depth validation.
"""

import logging
import json
import re
from typing import Dict, List, Optional, Any
from anthropic import Anthropic
import os

logger = logging.getLogger(__name__)


class LLMExtractor:
    """Extract structured financial information from narrative text using LLMs."""

    def __init__(self, api_key: Optional[str] = None, model: str = "claude-sonnet-4-5-20250929"):
        """
        Initialize LLM extractor.

        Args:
            api_key: Anthropic API key (or from ANTHROPIC_API_KEY env var)
            model: Claude model to use
        """
        self.api_key = api_key or os.environ.get('ANTHROPIC_API_KEY')
        if not self.api_key:
            logger.warning("No Anthropic API key provided. LLM extraction will be skipped.")
            self.client = None
        else:
            self.client = Anthropic(api_key=self.api_key)

        self.model = model

    def extract_md_and_a_flags(self, md_and_a_text: str, ticker: str,
                              fiscal_year: int) -> Dict[str, Any]:
        """
        Extract financial flags from MD&A text.

        Args:
            md_and_a_text: MD&A section text
            ticker: Company ticker
            fiscal_year: Fiscal year

        Returns:
            Dictionary with extracted flags and metadata
        """
        if not self.client:
            logger.warning("LLM client not initialized. Returning empty flags.")
            return self._empty_result()

        # Truncate text if too long (keep first ~30k characters)
        if len(md_and_a_text) > 30000:
            logger.info(f"Truncating MD&A text from {len(md_and_a_text)} to 30000 characters")
            md_and_a_text = md_and_a_text[:30000] + "\n[...truncated]"

        # Create extraction prompt
        prompt = self._create_extraction_prompt(md_and_a_text, ticker, fiscal_year)

        try:
            logger.info("Sending MD&A text to LLM for extraction...")
            response = self.client.messages.create(
                model=self.model,
                max_tokens=4096,
                messages=[
                    {
                        "role": "user",
                        "content": prompt
                    }
                ]
            )

            # Extract JSON from response
            response_text = response.content[0].text

            # Try to parse JSON
            result = self._parse_llm_response(response_text)

            # Add metadata
            result['metadata'] = {
                'model': self.model,
                'ticker': ticker,
                'fiscal_year': fiscal_year,
                'md_and_a_length': len(md_and_a_text),
                'extraction_successful': True
            }

            # Validate and merge with keyword-based flags
            result = self._validate_and_merge(result, md_and_a_text)

            logger.info(f"LLM extraction complete. Found {len(result.get('one_time_items', []))} flags.")
            return result

        except Exception as e:
            logger.error(f"LLM extraction failed: {e}")
            return self._empty_result()

    def _create_extraction_prompt(self, md_and_a_text: str, ticker: str,
                                 fiscal_year: int) -> str:
        """Create extraction prompt for LLM."""
        return f"""You are a financial analyst extracting specific information from a company's MD&A section.

Company: {ticker}
Fiscal Year: {fiscal_year}

Extract the following information from the MD&A text below:

1. **One-time charges**: Non-recurring expenses like restructuring, impairments, litigation settlements
2. **Restructuring activities**: Layoffs, facility closures, business segment exits
3. **Asset impairments**: Goodwill impairments, PP&E write-downs, inventory write-offs
4. **Mergers & Acquisitions**: Completed or announced M&A transactions
5. **Restatements**: Any mentions of prior period restatements or accounting changes
6. **Significant non-cash items**: Stock-based compensation, deferred taxes, unusual accruals
7. **Business environment changes**: Major shifts in operations, markets, or strategy

For each item found, provide:
- **type**: Category (one_time_charge, restructuring, impairment, acquisition, restatement, non_cash, environment_change)
- **description**: Brief description (1-2 sentences)
- **amount**: Dollar amount if mentioned (or null)
- **period**: Which period affected (e.g., "Q4 2024", "FY 2024")
- **confidence**: High/Medium/Low based on clarity in text
- **quote**: Relevant excerpt from text (1-2 sentences)

Return ONLY a JSON object with this structure:
{{
  "one_time_items": [
    {{
      "type": "impairment",
      "description": "...",
      "amount": 150000000,
      "period": "Q2 2024",
      "confidence": "high",
      "quote": "..."
    }}
  ]
}}

If no items found, return: {{"one_time_items": []}}

MD&A Text:
---
{md_and_a_text}
---

Extract the information and return JSON only (no additional commentary):"""

    def _parse_llm_response(self, response_text: str) -> Dict[str, Any]:
        """Parse JSON from LLM response."""
        # Try to find JSON in response
        json_match = re.search(r'\{.*\}', response_text, re.DOTALL)

        if json_match:
            json_str = json_match.group(0)
            try:
                return json.loads(json_str)
            except json.JSONDecodeError as e:
                logger.warning(f"Failed to parse JSON from LLM response: {e}")
                return self._empty_result()

        logger.warning("No JSON found in LLM response")
        return self._empty_result()

    def _empty_result(self) -> Dict[str, Any]:
        """Return empty result structure."""
        return {
            'one_time_items': [],
            'metadata': {
                'extraction_successful': False
            }
        }

    def _validate_and_merge(self, llm_result: Dict, md_and_a_text: str) -> Dict:
        """
        Validate LLM results and merge with keyword-based extraction (defense in depth).

        Args:
            llm_result: Result from LLM extraction
            md_and_a_text: Original MD&A text

        Returns:
            Validated and merged result
        """
        # Perform keyword-based extraction
        keyword_flags = self._keyword_extraction(md_and_a_text)

        # Merge results
        llm_items = llm_result.get('one_time_items', [])
        keyword_items = keyword_flags.get('one_time_items', [])

        # Add keyword items not found by LLM
        merged_items = llm_items.copy()

        for kw_item in keyword_items:
            # Check if similar item already in LLM results
            if not self._is_duplicate(kw_item, llm_items):
                # Add with confidence flag
                kw_item['source'] = 'keyword_only'
                kw_item['confidence'] = 'medium'
                merged_items.append(kw_item)

        # Validate amounts
        for item in merged_items:
            if item.get('amount'):
                # Ensure amount is reasonable
                if item['amount'] < 0:
                    item['amount'] = abs(item['amount'])

                # Flag very large amounts for review
                if item['amount'] > 1e10:  # >$10B
                    item['review_flag'] = 'Very large amount - please verify'

        llm_result['one_time_items'] = merged_items
        llm_result['validation'] = {
            'llm_items': len(llm_items),
            'keyword_items': len(keyword_items),
            'total_merged': len(merged_items)
        }

        return llm_result

    def _keyword_extraction(self, text: str) -> Dict[str, Any]:
        """
        Keyword-based extraction as defense in depth.

        Args:
            text: MD&A text

        Returns:
            Dictionary with flags found by keywords
        """
        text_lower = text.lower()
        items = []

        # Impairment keywords
        impairment_patterns = [
            (r'impairment.*\$?([\d,\.]+)\s*(million|billion)', 'impairment'),
            (r'write[\s-]down.*\$?([\d,\.]+)\s*(million|billion)', 'impairment'),
            (r'asset.*impairment.*\$?([\d,\.]+)\s*(million|billion)', 'impairment'),
        ]

        # Restructuring keywords
        restructuring_patterns = [
            (r'restructuring.*\$?([\d,\.]+)\s*(million|billion)', 'restructuring'),
            (r'severance.*\$?([\d,\.]+)\s*(million|billion)', 'restructuring'),
            (r'workforce.*reduction.*\$?([\d,\.]+)\s*(million|billion)', 'restructuring'),
        ]

        # Litigation keywords
        litigation_patterns = [
            (r'settlement.*\$?([\d,\.]+)\s*(million|billion)', 'one_time_charge'),
            (r'litigation.*\$?([\d,\.]+)\s*(million|billion)', 'one_time_charge'),
        ]

        # Acquisition keywords
        acquisition_patterns = [
            (r'acquisition.*\$?([\d,\.]+)\s*(million|billion)', 'acquisition'),
            (r'acquired.*\$?([\d,\.]+)\s*(million|billion)', 'acquisition'),
        ]

        all_patterns = (
            impairment_patterns +
            restructuring_patterns +
            litigation_patterns +
            acquisition_patterns
        )

        # Search for patterns
        for pattern, item_type in all_patterns:
            matches = re.finditer(pattern, text_lower, re.IGNORECASE)
            for match in matches:
                try:
                    # Extract amount
                    amount_str = match.group(1).replace(',', '')
                    amount = float(amount_str)

                    # Convert to dollars
                    unit = match.group(2).lower()
                    if 'million' in unit:
                        amount *= 1e6
                    elif 'billion' in unit:
                        amount *= 1e9

                    # Extract quote context
                    quote_start = max(0, match.start() - 100)
                    quote_end = min(len(text), match.end() + 100)
                    quote = text[quote_start:quote_end].strip()

                    items.append({
                        'type': item_type,
                        'description': f'{item_type.replace("_", " ").title()} (keyword match)',
                        'amount': amount,
                        'period': None,
                        'confidence': 'medium',
                        'quote': quote[:200],  # Limit quote length
                        'source': 'keyword'
                    })

                except (ValueError, IndexError) as e:
                    logger.debug(f"Failed to extract amount from match: {e}")
                    continue

        return {
            'one_time_items': items
        }

    def _is_duplicate(self, item: Dict, items_list: List[Dict]) -> bool:
        """
        Check if item is duplicate of something in items_list.

        Args:
            item: Item to check
            items_list: List of items to check against

        Returns:
            True if duplicate found
        """
        for existing_item in items_list:
            # Check if types match
            if existing_item.get('type') == item.get('type'):
                # Check if amounts are similar (within 10%)
                amt1 = item.get('amount')
                amt2 = existing_item.get('amount')

                if amt1 and amt2:
                    ratio = min(amt1, amt2) / max(amt1, amt2)
                    if ratio > 0.9:
                        return True

        return False
