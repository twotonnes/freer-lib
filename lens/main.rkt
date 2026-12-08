#lang racket/base

(provide
 (all-from-out "lens.rkt")
 (all-from-out "common-lenses.rkt")
 (all-from-out "struct-lens.rkt")
 (all-from-out "record-lens.rkt"))

(require
 "lens.rkt"
 "common-lenses.rkt"
 "struct-lens.rkt"
 "record-lens.rkt")


;; struct/lens-out is tested here rather than in struct-lens.rkt: its test needs a
;; module that requires struct-lens.rkt, and a module inside struct-lens.rkt would cycle.
(module+ test
  (require rackunit
           (only-in rebellion/type/record/descriptor record-descriptor?))

  (module struct-lens-out-provider racket/base
    (require (only-in "struct-lens.rkt" struct/lens struct/lens-out))
    (struct/lens pair2 (left right) #:transparent)
    (provide (struct/lens-out pair2)))

  (require (submod "." struct-lens-out-provider))

  (test-case "struct/lens-out: should export the struct, its accessors, and its lenses"
    ;; When / Then
    (check-equal? (pair2-left (pair2 1 2)) 1)
    (check-equal? (view-l pair2->right (pair2 1 2)) 2)
    (check-equal? (set-l pair2->left 9 (pair2 1 2)) (pair2 9 2)))

  (module record-lens-out-provider racket/base
    (require (only-in "record-lens.rkt" record/lens record/lens-out))
    (record/lens pair3 (left right))
    (provide (record/lens-out pair3)))

  (require (submod "." record-lens-out-provider))

  (test-case "record/lens-out: should give a requiring module the record type's bindings and every field lens when the provide form exports a record"
    ;; When / Then
    (check-true (pair3? (pair3 #:left 1 #:right 2)))
    (check-equal? (pair3-left (pair3 #:left 1 #:right 2)) 1)
    (check-true (record-descriptor? descriptor:pair3))
    (check-equal? (view-l pair3->right (pair3 #:left 1 #:right 2)) 2)
    (check-equal? (set-l pair3->left 9 (pair3 #:left 1 #:right 2))
                  (pair3 #:left 9 #:right 2))))
