/* sort8(long n, long *a)
 *
 * Sorts each group of 8 consecutive longs in place using the fixed
 * 19-comparator sorting network given in the problem statement.
 *
 * System V ABI: n in %rdi, a in %rsi.  No calls are made.
 * The 8 elements of the current group are kept in
 *   %rax %rcx %rdx %r8 %r9 %r10 %r11 %rbx  (elements 0..7)
 * with %rbp as the swap temporary (both are callee-saved, hence saved
 * at entry and restored at exit).  %rdi becomes the group counter,
 * %rsi walks the array 64 bytes at a time.
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* Branchless compare-exchange: if *p > *q (signed), swap them.
 * cmov does not modify flags, so a single cmp feeds both moves. */
.macro CE p, q
    movq    \p, %rbp            /* save original p            */
    cmpq    \q, \p              /* flags from p - q (signed)  */
    cmovgq  \q, \p              /* p > q: p = q (the smaller) */
    cmovgq  %rbp, \q            /* p > q: q = old p (larger)  */
.endm

sort8:
    pushq   %rbp
    pushq   %rbx
    shrq    $3, %rdi            /* n is a positive multiple of 8,
                                   so rdi = number of groups >= 1 */

.Lgroup:
    /* load the 8 elements of the current group */
    movq     0(%rsi), %rax      /* v[0] */
    movq     8(%rsi), %rcx      /* v[1] */
    movq    16(%rsi), %rdx      /* v[2] */
    movq    24(%rsi), %r8       /* v[3] */
    movq    32(%rsi), %r9       /* v[4] */
    movq    40(%rsi), %r10      /* v[5] */
    movq    48(%rsi), %r11      /* v[6] */
    movq    56(%rsi), %rbx      /* v[7] */

    /* the sorting network, in the prescribed order */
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

    /* store the sorted group back */
    movq    %rax,  0(%rsi)
    movq    %rcx,  8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi           /* next group */
    decq    %rdi
    jnz     .Lgroup

    popq    %rbx
    popq    %rbp
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
