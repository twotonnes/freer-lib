#lang info

(define collection "freer-lib")
(define version "1.1.0")
(define scribblings '(("scribblings/manual.scrbl" (multi-page))))
(define deps '("base" "gregor" "rebellion" "multimethod"))
(define compile-omit-paths '("research" "benchmark"))
(define build-deps '("scribble-lib" "racket-doc" "rackunit-lib"))
(define pkg-desc "A collection of libraries for writing freer monads in Racket.")
(define pkg-authors '("Niels Nijholt"))
(define license "MIT")
