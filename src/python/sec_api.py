"""
SEC EDGAR API client for fetching text filings and XBRL data.
"""

import time
import logging
import requests
from typing import Dict, List, Optional, Any
from bs4 import BeautifulSoup
import re
from pathlib import Path

logger = logging.getLogger(__name__)


class SECClient:
    """Client for accessing SEC EDGAR data."""

    BASE_URL = "https://www.sec.gov"
    COMPANY_FACTS_URL = "https://data.sec.gov/api/xbrl/companyfacts"

    def __init__(self, user_agent: str = "Financial Modeling Fall 2026 assa@yu.edu"):
        """
        Initialize SEC client.

        Args:
            user_agent: User agent string (SEC requires identification)
        """
        self.user_agent = user_agent
        self.session = requests.Session()
        self.session.headers.update({
            'User-Agent': self.user_agent,
            'Accept-Encoding': 'gzip, deflate',
            'Host': 'www.sec.gov'
        })
        self.rate_limit_delay = 0.1  # SEC rate limit: 10 requests per second

    def _rate_limit(self) -> None:
        """Enforce rate limiting."""
        time.sleep(self.rate_limit_delay)

    def _format_cik(self, cik: str) -> str:
        """
        Format CIK to 10-digit string with leading zeros.

        Args:
            cik: CIK number (can be string or int)

        Returns:
            Formatted CIK string
        """
        return str(cik).zfill(10)

    def get_company_filings(self, cik: str, filing_type: str = "10-K",
                           count: int = 5) -> List[Dict[str, Any]]:
        """
        Get recent filings for a company.

        Args:
            cik: Company CIK number
            filing_type: Filing type (e.g., '10-K', '10-Q')
            count: Number of filings to retrieve

        Returns:
            List of filing dictionaries with metadata
        """
        cik_formatted = self._format_cik(cik)

        url = f"{self.BASE_URL}/cgi-bin/browse-edgar"
        params = {
            'action': 'getcompany',
            'CIK': cik_formatted,
            'type': filing_type,
            'dateb': '',
            'owner': 'exclude',
            'count': count,
            'search_text': ''
        }

        self._rate_limit()
        logger.info(f"Fetching {filing_type} filings for CIK {cik_formatted}")

        try:
            response = self.session.get(url, params=params, timeout=30)
            response.raise_for_status()
        except requests.RequestException as e:
            logger.error(f"Failed to fetch filings: {e}")
            return []

        # Parse HTML response
        soup = BeautifulSoup(response.text, 'html.parser')

        filings = []
        rows = soup.find_all('tr')

        for row in rows:
            cells = row.find_all('td')
            if len(cells) >= 4:
                # Check if this is a filing row
                filing_type_cell = cells[0].get_text(strip=True)
                if filing_type_cell == filing_type:
                    # Extract filing info
                    documents_link = cells[1].find('a', {'id': 'documentsbutton'})
                    if documents_link:
                        accession_number = documents_link['href'].split('/')[-1]

                        filing = {
                            'filing_type': filing_type_cell,
                            'filing_date': cells[3].get_text(strip=True),
                            'accession_number': accession_number.replace('-', ''),
                            'documents_url': self.BASE_URL + documents_link['href']
                        }
                        filings.append(filing)

        logger.info(f"Found {len(filings)} {filing_type} filings")
        return filings

    def get_filing_document_url(self, cik: str, accession_number: str,
                                doc_type: str = 'htm') -> Optional[str]:
        """
        Get URL for specific filing document.

        Args:
            cik: Company CIK
            accession_number: Filing accession number
            doc_type: Document type extension (htm, xml, etc.)

        Returns:
            URL to document or None if not found
        """
        cik_formatted = self._format_cik(cik)

        # Format accession number (remove hyphens)
        acc_clean = accession_number.replace('-', '')

        # Build URL to filing index
        url = f"{self.BASE_URL}/cgi-bin/viewer"
        params = {
            'action': 'view',
            'cik': cik_formatted,
            'accession_number': acc_clean,
            'xbrl_type': 'v'
        }

        self._rate_limit()

        try:
            response = self.session.get(url, params=params, timeout=30)
            response.raise_for_status()

            # Parse to find main document
            soup = BeautifulSoup(response.text, 'html.parser')

            # Look for document links
            links = soup.find_all('a', href=True)
            for link in links:
                href = link['href']
                if f".{doc_type}" in href.lower() and 'Archives' in href:
                    return self.BASE_URL + href

        except requests.RequestException as e:
            logger.warning(f"Failed to get document URL: {e}")

        return None

    def extract_md_and_a(self, html_content: str) -> Optional[str]:
        """
        Extract MD&A section from 10-K/10-Q HTML.

        Args:
            html_content: HTML content of filing

        Returns:
            MD&A text or None if not found
        """
        soup = BeautifulSoup(html_content, 'html.parser')

        # Common MD&A section patterns
        patterns = [
            r'item\s*[27][\.\s]*management[\s\']s\s+discussion\s+and\s+analysis',
            r'md\s*&\s*a',
            r'management\s+discussion',
        ]

        # Search for section headers
        all_text = soup.get_text()

        for pattern in patterns:
            match = re.search(pattern, all_text, re.IGNORECASE)
            if match:
                # Found MD&A section
                start_pos = match.start()

                # Find end (next section - typically Item 3 or Item 8)
                end_patterns = [
                    r'item\s*[38][\.\s]',
                    r'quantitative\s+and\s+qualitative\s+disclosures',
                    r'financial\s+statements\s+and\s+supplementary'
                ]

                end_pos = len(all_text)
                for end_pattern in end_patterns:
                    end_match = re.search(end_pattern, all_text[start_pos:], re.IGNORECASE)
                    if end_match:
                        end_pos = start_pos + end_match.start()
                        break

                # Extract text between start and end
                md_and_a = all_text[start_pos:end_pos]

                # Clean up
                md_and_a = re.sub(r'\s+', ' ', md_and_a)  # Normalize whitespace
                md_and_a = md_and_a.strip()

                logger.info(f"Extracted MD&A section ({len(md_and_a)} characters)")
                return md_and_a

        logger.warning("Could not locate MD&A section in filing")
        return None

    def get_md_and_a_for_filing(self, cik: str, accession_number: str) -> Optional[str]:
        """
        Get MD&A section for a specific filing.

        Args:
            cik: Company CIK
            accession_number: Filing accession number

        Returns:
            MD&A text or None
        """
        # Get document URL
        doc_url = self.get_filing_document_url(cik, accession_number, 'htm')

        if not doc_url:
            logger.warning(f"Could not find document URL for accession {accession_number}")
            return None

        # Fetch document
        self._rate_limit()

        try:
            response = self.session.get(doc_url, timeout=30)
            response.raise_for_status()

            # Extract MD&A
            return self.extract_md_and_a(response.text)

        except requests.RequestException as e:
            logger.error(f"Failed to fetch filing document: {e}")
            return None

    def get_company_facts(self, cik: str) -> Optional[Dict[str, Any]]:
        """
        Get company facts from SEC XBRL API.

        Args:
            cik: Company CIK

        Returns:
            Dictionary with XBRL facts or None
        """
        cik_formatted = self._format_cik(cik)
        url = f"{self.COMPANY_FACTS_URL}/CIK{cik_formatted}.json"

        # Update headers for data.sec.gov
        headers = {
            'User-Agent': self.user_agent,
            'Accept-Encoding': 'gzip, deflate',
            'Host': 'data.sec.gov'
        }

        self._rate_limit()
        logger.info(f"Fetching XBRL company facts for CIK {cik_formatted}")

        try:
            response = requests.get(url, headers=headers, timeout=30)
            response.raise_for_status()

            data = response.json()
            logger.info(f"Retrieved company facts ({len(data.get('facts', {}))} taxonomies)")
            return data

        except requests.RequestException as e:
            logger.error(f"Failed to fetch company facts: {e}")
            return None

    def extract_xbrl_fact(self, company_facts: Dict, taxonomy: str,
                         tag: str, year: Optional[int] = None) -> Optional[List[Dict]]:
        """
        Extract specific XBRL fact from company facts.

        Args:
            company_facts: Company facts dictionary from get_company_facts
            taxonomy: XBRL taxonomy (e.g., 'us-gaap', 'dei')
            tag: XBRL tag name (e.g., 'Assets', 'Revenue')
            year: Optional year filter

        Returns:
            List of fact values or None
        """
        try:
            facts = company_facts.get('facts', {})
            taxonomy_facts = facts.get(taxonomy, {})
            tag_data = taxonomy_facts.get(tag, {})

            if not tag_data:
                return None

            # Get units (typically USD)
            units = tag_data.get('units', {})

            # Prefer USD if available
            if 'USD' in units:
                values = units['USD']
            elif units:
                # Take first available unit
                values = list(units.values())[0]
            else:
                return None

            # Filter by year if specified
            if year:
                values = [v for v in values if v.get('fy') == year]

            return values

        except Exception as e:
            logger.warning(f"Error extracting XBRL fact {taxonomy}:{tag}: {e}")
            return None

    def get_latest_10k_md_and_a(self, cik: str) -> Optional[str]:
        """
        Get MD&A from most recent 10-K.

        Args:
            cik: Company CIK

        Returns:
            MD&A text or None
        """
        filings = self.get_company_filings(cik, filing_type='10-K', count=1)

        if not filings:
            logger.warning(f"No 10-K filings found for CIK {cik}")
            return None

        latest = filings[0]
        logger.info(f"Extracting MD&A from 10-K filed {latest['filing_date']}")

        return self.get_md_and_a_for_filing(cik, latest['accession_number'])
