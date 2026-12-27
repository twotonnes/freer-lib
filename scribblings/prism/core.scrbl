#lang scribble/manual

@(require
  scribble/eval
  (for-label (rename-in racket [do r:do] [set r:set])
             freer-lib))

@(define prism-eval (make-base-eval))
@interaction-eval[#:eval prism-eval (require freer-lib racket/list)]

@title{Core Prisms}

@defmodule[freer-lib/src/prism/main]

This module provides the core prism abstraction, a composable pair of
@emph{match} and @emph{build} functions that focuses on zero or one value
inside a data structure.

A prism views through @racket[preview-p], builds through @racket[review-p],
and modifies through @racket[over-p] and @racket[set-p]. When the structure
does not match, viewing returns @racket[no-match], and modifying returns the
structure unchanged.

@defstruct[prism ([match procedure?] [build procedure?]) #:transparent]{
  A first-class prism value pairing a matcher and a builder.

  @itemlist[
    @item{@racket[match]: A procedure @racket[(-> structure? any/c)] that
          returns the focused value, or @racket[no-match] when the structure
          does not match.}
    @item{@racket[build]: A procedure @racket[(-> any/c structure?)] that
          returns a structure for any focused value.}
  ]

  @examples[#:eval prism-eval
    (struct none () #:transparent)
    (struct some (value) #:transparent)
    (define some-prism
      (prism (lambda (s) (if (some? s) (some-value s) no-match))
             (lambda (v) (some v))))
    some-prism
  ]
}

@defthing[no-match any/c]{
  The unique no-match sentinel: the constructor of the exported
  @racket[no-match] structure type, used itself as the sentinel value. The
  match function returns it, and @racket[preview-p] returns it, when the
  structure does not match. Compare with @racket[eq?]. It is distinct from
  every value a prism can focus, including @racket[#f], except for the
  @racket[no-match] binding itself.

  @examples[#:eval prism-eval
    (eq? no-match #f)
    (preview-p some-prism (none))
  ]
}

@defproc[(no-match? [v any/c]) boolean?]{
  The predicate of the @racket[no-match] structure type. It recognizes
  instances built with @racket[(no-match)], not the sentinel itself, which is
  the constructor procedure.

  @examples[#:eval prism-eval
    (no-match? no-match)
    (no-match? (no-match))
  ]
}

@defproc[(preview-p [p prism?] [structure any/c]) any/c]{
  Returns the focused value, or @racket[no-match] when the structure does not
  match.

  @examples[#:eval prism-eval
    (preview-p some-prism (some 1))
    (preview-p some-prism (none))
  ]
}

@defproc[(review-p [p prism?] [value any/c]) any/c]{
  Returns a structure built from @racket[value].

  @examples[#:eval prism-eval
    (review-p some-prism 2)
  ]
}

@defproc[(over-p [p prism?] [update-fn procedure?] [structure any/c]) any/c]{
  Applies @racket[update-fn] to the focused value and rebuilds through the
  prism. Returns @racket[structure] unchanged when it does not match.

  @examples[#:eval prism-eval
    (over-p some-prism add1 (some 1))
    (over-p some-prism add1 (none))
  ]
}

@defproc[(set-p [p prism?] [new-value any/c] [structure any/c]) any/c]{
  Replaces the focused value with @racket[new-value]. Returns
  @racket[structure] unchanged when it does not match.

  @examples[#:eval prism-eval
    (set-p some-prism 9 (some 1))
    (set-p some-prism 9 (none))
  ]
}

@defproc[(compose-prism [inner prism?] [outer prism?]) prism?]{
  Composes an inner prism with an outer prism and applies the outer one
  first. The result views through the outer prism and then the inner one,
  returning @racket[no-match] when either part does not match, and builds
  through the inner one and then the outer one.

  @examples[#:eval prism-eval
    (define inner (compose-prism some-prism some-prism))
    (preview-p inner (some (some 3)))
    (preview-p inner (some 3))
    (review-p inner 5)
  ]
}

@defform[(prism-compose p1 p2 ...)]{
  Composes two or more prisms. The chain applies @racket[p1] first: the first
  prism is the outermost, and each later prism focuses inside the value the
  previous one reaches.

  @examples[#:eval prism-eval
    (define chained (prism-compose some-prism some-prism some-prism))
    (preview-p chained (some (some (some 4))))
    (review-p chained 8)
  ]
}

@defproc[(compose-prism-iso [inner prism?] [outer iso?]) prism?]{
  Composes an inner prism with an outer iso. The iso converts the structure
  first, and the prism matches the converted value. Building applies the
  prism's build function and then the iso back.

  @examples[#:eval prism-eval
    (define maybe-iso
      (iso (lambda (s) (if (none? s) 'nothing (list 'just (some-value s))))
           (lambda (s) (if (eq? s 'nothing) (none) (some (cadr s))))))
    (define just-prism
      (prism (lambda (s) (if (and (pair? s) (eq? (car s) 'just)) (cadr s) no-match))
             (lambda (v) (list 'just v))))
    (define maybe-via-just (compose-prism-iso just-prism maybe-iso))
    (preview-p maybe-via-just (some 3))
    (preview-p maybe-via-just (none))
    (review-p maybe-via-just 5)
  ]
}

@defproc[(compose-iso-prism [inner iso?] [outer prism?]) prism?]{
  Composes an inner iso with an outer prism. The prism matches first, and the
  iso converts the focused value. Building applies the iso back and then the
  prism's build function.

  @examples[#:eval prism-eval
    (define double (iso (lambda (x) (* 2 x)) (lambda (y) (/ y 2))))
    (define doubled-some (compose-iso-prism double some-prism))
    (preview-p doubled-some (some 3))
    (preview-p doubled-some (none))
    (review-p doubled-some 6)
  ]
}
