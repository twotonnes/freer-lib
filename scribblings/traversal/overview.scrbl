#lang scribble/manual

@title{Traversals}

This section documents traversals, composable and purely functional optics
that focus on zero or more values inside a data structure, and
@racket[compose-optics], which composes any two optics by dispatching on
their types.

@local-table-of-contents[]

@include-section["core.scrbl"]
@include-section["compose.scrbl"]
