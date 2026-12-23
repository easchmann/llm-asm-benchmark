/*
 * void sort8(long n, long *a);
 *
 * Sort every consecutive group of 8 elements of a[] in place, ascending.
 * n is a positive multiple of 8, a[] holds 64-bit signed longs.
 *
 * GNU assembler, AT&T syntax, x86-64, System V ABI.
 *
 * Method: Batcher's odd-even mergesort network on 8 elements (19
 * comparators), executed on the 8 loaded values while they live in
 * general purpose registers; only after the network has run the results
 * are written back to memory.
 */

        /* Branchless compare-exchange:
         *   on output \a = min(\a,\b), \b = max(\a,\b)
         * (cmov does not modify the flags, so one cmp serves both moves) */
        .macro  CE a, b
        cmpq    \b, \a          /* flags = \a - \b (signed)          */
        movq    \a, %r11        /* r11 = old \a                      */
        cmovgq  \b, \a          /* if \a > \b:  \a = \b      (min)   */
        cmovgq  %r11, \b        /* if \a > \b:  \b = old \a  (max)   */
        .endm

        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        pushq   %rbx            /* callee-saved registers used below  */
        pushq   %r12

        shrq    $3, %rdi        /* rdi := n / 8  (number of blocks)   */
        testq   %rdi, %rdi
        je      .Ldone

        .p2align 4
.Lloop:
        /* register map:  0:%rax 1:%rcx 2:%rdx 3:%rbx
         *                4:%r8  5:%r9  6:%r10 7:%r12   temp: %r11     */

        movq     0(%rsi), %rax
        movq     8(%rsi), %rcx
        movq    16(%rsi), %rdx
        movq    24(%rsi), %rbx
        movq    32(%rsi), %r8
        movq    40(%rsi), %r9
        movq    48(%rsi), %r10
        movq    56(%rsi), %r12

        /* ---- sort the low half {0,1,2,3} ---- */
        CE      %rax, %rcx
        CE      %rdx, %rbx
        CE      %rax, %rdx
        CE      %rcx, %rbx
        CE      %rcx, %rdx

        /* ---- sort the high half {4,5,6,7} ---- */
        CE      %r8,  %r9
        CE      %r10, %r12
        CE      %r8,  %r10
        CE      %r9,  %r12
        CE      %r9,  %r10

        /* ---- odd-even merge of the two sorted halves ---- */
        CE      %rax, %r8       /* (0,4) */
        CE      %rdx, %r10      /* (2,6) */
        CE      %rdx, %r8       /* (2,4) */
        CE      %rcx, %r9       /* (1,5) */
        CE      %rbx, %r12      /* (3,7) */
        CE      %rbx, %r9       /* (3,5) */
        CE      %rcx, %rdx      /* (1,2) */
        CE      %rbx, %r8       /* (3,4) */
        CE      %r9,  %r10      /* (5,6) */

        movq    %rax,  0(%rsi)
        movq    %rcx,  8(%rsi)
        movq    %rdx, 16(%rsi)
        movq    %rbx, 24(%rsi)
        movq    %r8,  32(%rsi)
        movq    %r9,  40(%rsi)
        movq    %r10, 48(%rsi)
        movq    %r12, 56(%rsi)

        addq    $64, %rsi       /* next block of 8 longs               */
        decq    %rdi
        jne     .Lloop

.Ldone:
        popq    %r12
        popq    %rbx
        ret

        .size   sort8, .-sort8
