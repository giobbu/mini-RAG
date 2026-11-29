#!/bin/sh
set -eu

if [ $# -lt 1 ]; then
  echo "Usage: embed.sh <question> [<top-k>]"
  exit 1
fi

NAME_TMP_DIR="${NAME_TMP_DIR:-./tmp}"
TOP_K="${2:-4}"

# create venv once, then reuse it
if [ ! -d "venv" ]; then
  echo "Creating virtual environment..."
  python3 -m venv venv
fi

. venv/bin/activate
pip install -q --upgrade pip
pip install -q scikit-learn

echo "TF-IDF sparse embedding and retrieval of top $TOP_K context paragraphs, saved to $NAME_TMP_DIR/ctx."
python3 - "$1" "$TOP_K" "$NAME_TMP_DIR" <<'EOF' > "$NAME_TMP_DIR/ctx"
import sys,glob
from sklearn.feature_extraction.text import TfidfVectorizer as T
ch=[p for f in glob.glob(f'{sys.argv[3]}/*.md') for p in open(f).read().split('\n\n') if len(p)>40]
v=T().fit(ch); s=(v.transform(ch)@v.transform([sys.argv[1]]).T).toarray().ravel()
print('\n---\n'.join(ch[i] for i in s.argsort()[-int(sys.argv[2]):][::-1]))
EOF