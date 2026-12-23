/*
 * sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 elements (long / 64-bit signed)
 * of `a` into ascending order, in place.  n is a positive multiple
 * of 8 and is a runtime argument.
 *
 * Implementation: for every group of 8 values, load them into
 * general purpose registers and run a fixed 19-comparator
 * odd-even mergesort sorting network (the optimal network for
 * 8 elements), then store the results back.  Every comparator is
 * a branchless compare-exchange (cmp + cmov).
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * No external calls, no AVX-512.
 */

        .text
        .globl  sort8
        .p2align 4

/* CMPX r1, r2 : branchless compare-exchange of the sorting network.
 * On exit:     r1 <= r2  (registers exchanged if they were out of order)
 */
.macro CMPX r1, r2
    movq  \r1, %rax          /* rax = old r1                */
    cmpq  \r2, \r1           /* r1 - r2 ;  "greater" <=> r1 > r2 */
    cmovg \r2, \r1           /* r1 = min(old r1, r2)             */
    cmovg %rax, \r2          /* r2 = max(old r1, r2)             */
.endm

sort8:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rcx          /* n */
        shrq    $3, %rcx            /* number of groups = n / 8 (n is a
                                       positive multiple of 8) */

.Lgroup_loop:
        /* -------- load the 8 elements of the group -------- */
        movq    (%rsi),        %r8      /* e0 */
        movq    8(%rsi),       %r9      /* e1 */
        movq    16(%rsi),      %r10     /* e2 */
        movq    24(%rsi),      %r11     /* e3 */
        movq    32(%rsi),      %r12     /* e4 */
        movq    40(%rsi),      %r13     /* e5 */
        movq    48(%rsi),      %r14     /* e6 */
        movq    56(%rsi),      %r15     /* e7 */

        /* -------- 19-comparator sorting network for 8 elements ------- */

        /* stage 1: sort the four pairs */
        CMPX %r8,  %r9                /* (0,1) */
        CMPX %r10, %r11               /* (2,3) */
        CMPX %r12, %r13               /* (4,5) */
        CMPX %r14, %r15               /* (6,7) */

        /* stage 2: complete sorting of the first 4 elements */
        CMPX %r8,  %r10               /* (0,2) */
        CMPX %r9,  %r11               /* (1,3) */
        CMPX %r9,  %r10               /* (1,2) */

        /* stage 3: complete sorting of the last 4 elements */
        CMPX %r12, %r14               /* (4,6) */
        CMPX %r13, %r15               /* (5,7) */
        CMPX %r13, %r14               /* (5,6) */

        /* stage 4: merge the two sorted halves (distance-4 passes) */
        CMPX %r8,  %r12               /* (0,4) */
        CMPX %r10, %r14               /* (2,6) */
        CMPX %r9,  %r13               /* (1,5) */
        CMPX %r11, %r15               /* (3,7) */

        /* stage 5: distance-2 passes of the merge */
        CMPX %r10, %r12               /* (2,4) */
        CMPX %r11, %r13               /* (3,5) */

        /* stage 6: final distance-1 passes */
        CMPX %r9,  %r10               /* (1,2) */
        CMPX %r11, %r12               /* (3,4) */
        CMPX %r13, %r14               /* (5,6) */

        /* -------- store the sorted group back -------- */
        movq    %r8,   (%rsi)
        movq    %r9,   8(%rsi)
        movq    %r10,  16(%rsi)
        movq    %r11,  24(%rsi)
        movq    %r12,  32(%rsi)
        movq    %r13,  40(%rsi)
        movq    %r14,  48(%rsi)
        movq    %r15,  56(%rsi)

        addq    $64, %rsi            /* advance to next group of 8 */
        decq    %rcx
        jnz     .Lgroup_loop

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .type   sort8, @function
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
