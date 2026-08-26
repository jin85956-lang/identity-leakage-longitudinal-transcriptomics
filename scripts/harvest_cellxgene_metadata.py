#!/usr/bin/env python3
"""Harvest public CELLxGENE collection and dataset metadata without matrices."""

from __future__ import annotations

import csv
import gzip
import hashlib
import http.client
import json
import random
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
URL = "https://api.cellxgene.cziscience.com/curation/v1/collections"
RAW = ROOT / "data" / "raw_metadata" / "cellxgene_collections_2026-08-22.json"
COLLECTION_OUTPUT = ROOT / "results" / "repository_collection_registry_cellxgene_2026-08-22.tsv.gz"
DATASET_OUTPUT = ROOT / "results" / "repository_dataset_registry_cellxgene_2026-08-22.tsv.gz"
MANIFEST = ROOT / "data" / "provenance" / "CELLXGENE_METADATA_HARVEST_MANIFEST_2026-08-22.json"
USER_AGENT = "CodexBioinformaticsScout/1.0 (metadata-only research audit)"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def get_payload() -> bytes:
    request = urllib.request.Request(URL, headers={"User-Agent": USER_AGENT})
    for attempt in range(6):
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                return response.read()
        except (
            urllib.error.HTTPError,
            urllib.error.URLError,
            TimeoutError,
            http.client.IncompleteRead,
            http.client.RemoteDisconnected,
            ConnectionError,
        ) as error:
            if attempt == 5:
                raise RuntimeError("CELLxGENE collection metadata download failed") from error
            time.sleep(min(30, 1.5 * 2**attempt) + random.random())
    raise AssertionError("unreachable")


def labels(values) -> str:
    if not isinstance(values, list):
        return ""
    result = []
    for value in values:
        if isinstance(value, dict):
            result.append(str(value.get("label", "")))
        elif value is not None:
            result.append(str(value))
    return " | ".join(dict.fromkeys(item for item in result if item))


def ontology_ids(values) -> str:
    if not isinstance(values, list):
        return ""
    return " | ".join(dict.fromkeys(
        str(value.get("ontology_term_id", "")) for value in values
        if isinstance(value, dict) and value.get("ontology_term_id")
    ))


started = datetime.now(timezone.utc)
payload = get_payload()
RAW.write_bytes(payload)
collections = json.loads(payload)
if not isinstance(collections, list) or not collections:
    raise RuntimeError("CELLxGENE API did not return a nonempty collection list")

retrieved_utc = datetime.now(timezone.utc).isoformat()
collection_rows = []
dataset_rows = []
for collection in collections:
    datasets = collection.get("datasets") or []
    human_dataset_count = 0
    for dataset in datasets:
        organisms = labels(dataset.get("organism"))
        human_dataset_count += int("Homo sapiens" in organisms)
        dataset_rows.append({
            "repository": "CELLxGENE",
            "collection_id": collection.get("collection_id", ""),
            "collection_name": collection.get("name", ""),
            "collection_doi": collection.get("doi", ""),
            "dataset_id": dataset.get("dataset_id", ""),
            "dataset_version_id": dataset.get("dataset_version_id", ""),
            "organisms": organisms,
            "organism_ontology_ids": ontology_ids(dataset.get("organism")),
            "diseases": labels(dataset.get("disease")),
            "disease_ontology_ids": ontology_ids(dataset.get("disease")),
            "tissues": labels(dataset.get("tissue")),
            "tissue_ontology_ids": ontology_ids(dataset.get("tissue")),
            "assays": labels(dataset.get("assay")),
            "assay_ontology_ids": ontology_ids(dataset.get("assay")),
            "suspension_types": labels(dataset.get("suspension_type")),
            "perturbation_types": labels(dataset.get("perturbation_types")),
            "genetic_perturbation_strategy": dataset.get("genetic_perturbation_strategy") or "",
            "is_pre_analysis": dataset.get("is_pre_analysis", ""),
            "retrieved_utc": retrieved_utc,
        })
    links = collection.get("links") or []
    link_text = " | ".join(
        str(link.get("link_url") or link.get("url") or link) if isinstance(link, dict) else str(link)
        for link in links
    )
    collection_rows.append({
        "repository": "CELLxGENE",
        "collection_id": collection.get("collection_id", ""),
        "collection_version_id": collection.get("collection_version_id", ""),
        "name": collection.get("name", ""),
        "description": collection.get("description", ""),
        "doi": collection.get("doi", ""),
        "consortia": " | ".join(collection.get("consortia") or []),
        "dataset_count": len(datasets),
        "human_dataset_count": human_dataset_count,
        "is_pre_analysis": collection.get("is_pre_analysis", ""),
        "created_at": collection.get("created_at", ""),
        "published_at": collection.get("published_at", ""),
        "revised_at": collection.get("revised_at", ""),
        "collection_url": collection.get("collection_url", ""),
        "related_links": link_text,
        "retrieved_utc": retrieved_utc,
    })

collection_fields = list(collection_rows[0])
dataset_fields = list(dataset_rows[0])
with gzip.open(COLLECTION_OUTPUT, "wt", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=collection_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(collection_rows)
with gzip.open(DATASET_OUTPUT, "wt", newline="", encoding="utf-8") as handle:
    writer = csv.DictWriter(handle, fieldnames=dataset_fields, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    writer.writerows(dataset_rows)

finished = datetime.now(timezone.utc)
manifest = {
    "stage": "CELLxGENE collection and dataset metadata harvest",
    "metadata_only": True,
    "source_url": URL,
    "started_utc": started.isoformat(),
    "finished_utc": finished.isoformat(),
    "collections": len(collection_rows),
    "datasets": len(dataset_rows),
    "collections_with_human_datasets": sum(int(row["human_dataset_count"]) > 0 for row in collection_rows),
    "human_datasets": sum("Homo sapiens" in row["organisms"] for row in dataset_rows),
    "outputs": {
        str(path.relative_to(ROOT)): {"bytes": path.stat().st_size, "sha256": sha256(path)}
        for path in (RAW, COLLECTION_OUTPUT, DATASET_OUTPUT)
    },
}
MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(json.dumps({
    "collections": manifest["collections"],
    "datasets": manifest["datasets"],
    "human_datasets": manifest["human_datasets"],
    "manifest": str(MANIFEST),
}, ensure_ascii=False))
