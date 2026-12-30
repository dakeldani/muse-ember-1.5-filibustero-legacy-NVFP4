# SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0

"""Minimal recipe registry for local Muse Glimmer runner."""

from ignition.declaration import Checkpoint, Recipe  # noqa: F401
from ignition.registry import (  # noqa: F401
    ResolvedModel,
    _csf_container,
    _csf_stored_bytes,
    _hub_metadata,
    _replacement,
    _snapshot_cached,
    _stored_bytes,
    aliases as _aliases,
    resolve as _resolve,
    snapshot_directory,
)


def recipes() -> tuple[Recipe, ...]:
    from .muse_glimmer.recipe import RECIPE as muse_glimmer

    return (muse_glimmer,)


def aliases() -> tuple[str, ...]:
    return _aliases(recipes())


def resolve(model: str, hub_cache=None) -> ResolvedModel:
    return _resolve(model, hub_cache, recipes=recipes())
