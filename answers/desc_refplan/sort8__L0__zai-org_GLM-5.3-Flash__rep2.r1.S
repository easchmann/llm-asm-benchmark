/*
 * void sort8(long n, long *a)
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *
 * Sorts each consecutive group of 8 longs in place, using the
 * 19-step sorting network from NET.
 *
 * Element register mapping (indices 0..7 of a group):
 *   v0 = rax, v1 = rcx, v2 = rdx, v3 = r8,
 *   v4 = r9,  v5 = r10, v6 = r11, v7 = rbx
 * Temporary: rbp
 *
 * NOTE: only C-style comments are used so the C preprocessor
 * (run on .S files) never mistakes comment text for directives.
 */

    .text
    .globl  sort8
    .type   sort8, @function

/*
 * Branchless compare-exchange of two element registers:
 *   if (*p > *q) swap them.
 * One comparison serves both conditional moves, because cmov
 * does not modify the flags.
 */
.macro CE p, q
    movq    \p, %rbp
    cmpq    \q, \p
    cmovgq  \q, \p
    cmovgq  %rbp, \q
.endm

sort8:
    pushq   %rbx
    pushq   %rbp

    /* rdi = n, rsi = a */
    sarq    $3, %rdi            /* rdi = n / 8 (number of groups) */
    testq   %rdi, %rdi
    jz      .Ldone

.Lgroup_loop:
    movq    0(%rsi),  %rax      /* v0 */
    movq    8(%rsi),  %rcx      /* v1 */
    movq    16(%rsi), %rdx      /* v2 */
    movq    24(%rsi), %r8       /* v3 */
    movq    32(%rsi), %r9       /* v4 */
    movq    40(%rsi), %r10      /* v5 */
    movq    48(%rsi), %r11      /* v6 */
    movq    56(%rsi), %rbx      /* v7 */

    /* 19-step sorting network, steps in the given order */
    CE      %rax, %rcx          /* (0,1) */
    CE      %rdx, %r8           /* (2,3) */
    CE      %r9,  %r10          /* (4,5) */
    CE      %r11, %rbx          /* (6,7) */
    CE      %rax, %rdx          /* (0,2) */
    CE      %rcx, %r8           /* (1,3) */
    CE      %r9,  %r11          /* (4,6) */
    CE      %r10, %rbx          /* (5,7) */
    CE      %rcx, %rdx          /* (1,2) */
    CE      %r10, %r11          /* (5,6) */
    CE      %rax, %r9           /* (0,4) */
    CE      %r8,  %rbx          /* (3,7) */
    CE      %rcx, %r10          /* (1,5) */
    CE      %rdx, %r11          /* (2,6) */
    CE      %rcx, %r9           /* (1,4) */
    CE      %r8,  %r11          /* (3,6) */
    CE      %rdx, %r9           /* (2,4) */
    CE      %r8,  %r10          /* (3,5) */
    CE      %r8,  %r9           /* (3,4) */

    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    popq    %rbp
    popq    %rbx
    ret

    .size   sort8, . - sort8
