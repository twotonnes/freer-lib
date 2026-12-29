#lang scribble/manual

@(require
  scribble/eval
  (for-label (rename-in racket [do r:do] [set r:set])
             freer-lib))

@title{Algebraic Effects}

@defmodule[freer-lib]

This library implements a lightweight system for extensible algebraic effects. It allows computations to perform effectful operations that are decoupled from their implementations. The system is built around a free monad structure where computations are represented as sequences of suspended effects.

@local-table-of-contents[]

@include-section["eff-monad/core.scrbl"]
@include-section["eff-monad/syntax.scrbl"]
@include-section["effects/overview.scrbl"]
@include-section["errors/overview.scrbl"]
@include-section["performance/overview.scrbl"]
@include-section["lens/overview.scrbl"]
@include-section["iso/overview.scrbl"]
@include-section["prism/overview.scrbl"]
@include-section["traversal/overview.scrbl"]