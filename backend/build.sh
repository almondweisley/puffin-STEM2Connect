#!/usr/bin/env bash
set -o errexit    # stop at the first error, so a failed install never deploys

# Keep the embedding model inside the project folder, which Render keeps from build to run.
export HF_HOME="$PWD/.hf_cache"

# 1. CPU-only PyTorch. The default Linux wheel pulls gigabytes of GPU libraries we can't use.
pip install torch --index-url https://download.pytorch.org/whl/cpu

# 2. Everything else, at the versions your tests passed on.
pip install -r requirements.txt

# 3. Download the embedding model now, so the first request doesn't have to.
python -c "from sentence_transformers import SentenceTransformer; SentenceTransformer('sentence-transformers/all-MiniLM-L6-v2')"

# 4. Gather the admin's CSS/JS into staticfiles/ for WhiteNoise.
python manage.py collectstatic --no-input