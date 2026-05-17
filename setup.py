#!/usr/bin/env python3
"""
Setup script for three-statement-model skill
Installs the skill as a global command: financial-model
"""

from setuptools import setup, find_packages
from pathlib import Path

# Read README for long description
readme_file = Path(__file__).parent / "README.md"
long_description = readme_file.read_text(encoding="utf-8") if readme_file.exists() else ""

# Read requirements
requirements_file = Path(__file__).parent / "requirements.txt"
requirements = []
if requirements_file.exists():
    requirements = [
        line.strip()
        for line in requirements_file.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.startswith("#")
    ]

setup(
    name="three-statement-model",
    version="1.0.0",
    description="Three-statement financial model builder with DCF valuation",
    long_description=long_description,
    long_description_content_type="text/markdown",
    author="Financial Modeling Fall 2026",
    author_email="",
    url="",

    # Package discovery
    packages=find_packages(where="src/python"),
    package_dir={"": "src/python"},

    # Include non-Python files
    include_package_data=True,
    package_data={
        "": [
            "../../schemas/*.yaml",
            "../../schemas/parquet_schemas/*.py",
            "../../config/*.yaml",
            "../../src/r/*.R",
            "../../src/quarto/*.qmd",
        ]
    },

    # Dependencies
    install_requires=requirements,

    # Python version requirement
    python_requires=">=3.9",

    # Console scripts - creates global command
    entry_points={
        "console_scripts": [
            "financial-model=financial_model_cli:main",
        ],
    },

    # Classifiers
    classifiers=[
        "Development Status :: 5 - Production/Stable",
        "Intended Audience :: Education",
        "Intended Audience :: Financial and Insurance Industry",
        "Topic :: Office/Business :: Financial",
        "License :: Other/Proprietary License",
        "Programming Language :: Python :: 3",
        "Programming Language :: Python :: 3.9",
        "Programming Language :: Python :: 3.10",
        "Programming Language :: Python :: 3.11",
        "Programming Language :: Python :: 3.12",
        "Programming Language :: R",
    ],

    # Keywords
    keywords="financial modeling dcf valuation three-statement",

    # Project URLs
    project_urls={
        "Documentation": "",
        "Source": "",
    },
)
