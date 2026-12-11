#!/bin/bash
# Install the ProMIC environments (Linux, NVIDIA GPU, Python 3.8).
#
# Usage: ./install.sh [detectron2|sam2|all]      (default: all)
#   detectron2  venvs/detectron2: Faster R-CNN experiments on Lucchi++ / Kasthuri++ (torch 2.0.0, CUDA 11.7 wheels)
#   sam2        venvs/sam2:       YOLOv8 detection and SAM 2 segmentation on CVC-ClinicDB (torch 2.4.1)
# Environment variables:
#   PYTHON=python3.8      interpreter used to create the venvs (the published results used Python 3.8.10)
#   D2_CPU_OPS=1          build the Detectron2 C++ ops without CUDA (when the system CUDA toolkit does not match
#                         the torch CUDA version; the ops still run on the GPU through torch)
# The package versions are those of the environments that produced the paper's results (requirements/*.txt);
# the CDIP repositories are installed from repos/ (editable, --no-deps), at the commits pinned by this repository.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"
WHAT="${1:-all}"
PYTHON="${PYTHON:-python3.8}"
case "$WHAT" in detectron2|sam2|all) ;; *) sed -n '2,12p' "$0"; exit 1 ;; esac
command -v "$PYTHON" >/dev/null || { echo "$PYTHON not found (set PYTHON=/path/to/python3.8)"; exit 1; }

echo "== Submodules (repos/)"
git submodule update --init --recursive

make_venv() {   # make_venv <name>
    if [ ! -x "venvs/$1/bin/python" ]; then
        "$PYTHON" -m venv "venvs/$1"
    fi
    "venvs/$1/bin/python" -m pip install -q --upgrade "pip<25.1" wheel "setuptools<70"
}

if [ "$WHAT" = detectron2 ] || [ "$WHAT" = all ]; then
    echo "== venvs/detectron2"
    make_venv detectron2
    PIP="venvs/detectron2/bin/python -m pip"
    $PIP install -r requirements/detectron2.txt
    $PIP install --no-deps -e repos/cdip-core -e repos/cdip-detection
    if [ "${D2_CPU_OPS:-0}" = 1 ]; then
        CUDA_VISIBLE_DEVICES= FORCE_CUDA=0 $PIP install --no-deps --no-build-isolation -e repos/cdip-base_models/detectron2
    else
        $PIP install --no-deps --no-build-isolation -e repos/cdip-base_models/detectron2
    fi
    venvs/detectron2/bin/python -c "import detectron2, cdip_core, cdip_detection; print('detectron2 environment OK')"
fi

if [ "$WHAT" = sam2 ] || [ "$WHAT" = all ]; then
    echo "== venvs/sam2"
    make_venv sam2
    PIP="venvs/sam2/bin/python -m pip"
    $PIP install -r requirements/sam2.txt
    $PIP install --no-deps -e repos/cdip-core -e repos/cdip-detection -e repos/cdip-segmentation \
        -e repos/cdip-base_models/YOLO
    # SAM 2 is not installed: the code puts repos/cdip-base_models/SAM2 (CDIP_YOLO_SAM2) on sys.path
    if [ ! -f repos/cdip-base_models/SAM2/checkpoints/sam2_hiera_large.pt ]; then
        (cd repos/cdip-base_models/SAM2/checkpoints && bash download_ckpts.sh)
    fi
    venvs/sam2/bin/python -c "import ultralytics, cdip_core, cdip_segmentation; print('sam2 environment OK')"
fi

if [ ! -f cdip_paths.yaml ]; then
    sed "s#^YOLO_SAM2:.*#YOLO_SAM2: $ROOT/repos/cdip-base_models/SAM2#" cdip_paths.example.yaml > cdip_paths.yaml
    echo "== Wrote cdip_paths.yaml: fill in the data and results folders (see README.md, 'Data')"
fi
echo "Done."
