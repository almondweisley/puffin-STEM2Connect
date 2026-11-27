#!/usr/bin/env bash
set -o errexit    # stop at the first error, so a failed install never deploys

# 1. Every requirement, at the versions your tests passed on. Embeddings run on
#    Gemini's servers, so there is no PyTorch or local model to install.
pip install -r requirements.txt

# 2. Gather the admin's CSS/JS into staticfiles/ for WhiteNoise.
python manage.py collectstatic --no-input
