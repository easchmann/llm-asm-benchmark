/*
 * void sort8(long n, long *a);
 *
 * Sorts each consecutive block of 8 64-bit signed values in place.
 * n is a positive multiple of 8, 'a' may have any alignment.
 *
 * Implementation: a 19-comparator sorting network for 8 elements,
 * expressed as compare-exchange between general purpose registers
 * (4 instructions each, fully branch free).
 *
 * Register assignment inside one group of 8:
 *    r0 = %rax   r1 = %rcx   r2 = %rdx   r3 = %r8
 *    r4 = %r9    r5 = %r10   r6 = %r11   r7 = %rbx
 *    %rbp is scratch, %rdi = remaining count, %rsi = pointer
 */

        .text
        .globl  sort8
        .type   sort8, @function

/*
 * MINMAX x, y
 *   \x = min(x,y)  and  \y = max(x,y)   after 4 instructions.
 *   Uses %rbp as scratch.  cmov does not modify flags, so one cmp is enough.
 */
        .macro  MINMAX x, y
        movq    \x, %rbp                /* t  = x                */
        cmpq    \y, \x                  /* flags from x - y      */
        cmovg   \y, \x                  /* x  = min(x,y)         */
        cmovg   %rbp, \y                /* y  = max(x,y)         */
        .endm

        .p2align 4
sort8:
        pushq   %rbx
        pushq   %rbp

        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lgroup:
        /* ---- load the group of 8 longs ------------------------------ */
        movq     0(%rsi), %rax
        movq     8(%rsi), %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %r8
        movq    32(%rsi), %r9
        movq    40(%rsi), %r10
        movq    48(%rsi), %r11
        movq    56(%rsi), %rbx

        /* ---- sort r0..r3  (5 comparators) --------------------------- */
        MINMAX %rax, %rcx               /* (0,1) */
        MINMAX %rdx, %r8                /* (2,3) */
        MINMAX %rax, %rdx               /* (0,2) */
        MINMAX %rcx, %r8                /* (1,3) */
        MINMAX %rcx, %rdx               /* (1,2) */

        /* ---- sort r4..r7  (5 comparators) --------------------------- */
        MINMAX %r9,  %r10               /* (4,5) */
        MINMAX %r11, %rbx               /* (6,7) */
        MINMAX %r9,  %r11               /* (4,6) */
        MINMAX %r10, %rbx               /* (5,7) */
        MINMAX %r10, %r11               /* (5,6) */

        /* ---- odd-even merge of the two sorted halves (9 comparators)  */
        MINMAX %rax, %r9                /* (0,4) */
        MINMAX %rdx, %r11               /* (2,6) */
        MINMAX %rdx, %r9                /* (2,4) */
        MINMAX %rcx, %r10               /* (1,5) */
        MINMAX %r8,  %rbx               /* (3,7) */
        MINMAX %r8,  %r10               /* (3,5) */
        MINMAX %rcx, %rdx               /* (1,2) */
        MINMAX %r8,  %r9                /* (3,4) */
        MINMAX %r10, %r11               /* (5,6) */

        /* ---- store the sorted group --------------------------------- */
        movq    %rax,  0(%rsi)
        movq    %rcx,  8(%rsi)
        movq    %rdx, 16(%rsi)
        movq    %r8,  24(%rsi)
        movq    %r9,  32(%rsi)
        movq    %r10, 40(%rsi)
        movq    %r11, 48(%rsi)
        movq    %rbx, 56(%rsi)

        addq    $64, %rsi               /* next group                   */
        subq    $8, %rdi                /* 8 elements handled           */
        jne     .Lgroup

.Ldone:
        popq    %rbp
        popq    %rbx
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
