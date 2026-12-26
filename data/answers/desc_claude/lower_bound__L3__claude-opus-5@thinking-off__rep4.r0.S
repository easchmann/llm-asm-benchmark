    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8  = idx
 *
 * Branchless binary search per key:
 *
 *   base = sorted; len = n;
 *   while (len > 1) {
 *       half = len >> 1;
 *       base += (base[half-1] < key) ? half : 0;   /* cmov */
 *       len  -= half;
 *   }
 *   /* len == 1 */
 *   pos = (base - sorted) + (base[0] < key);
 *
 * This is the standard "partition point" shrinking loop.  Note that at
 * every step len >= 1, and half = len>>1 <= len-1 when len >= 2, so the
 * probe index half-1 is in [0, len-2] and is always a valid element of
 * the current range.  The number of iterations is ceil(log2(n)), the
 * same for all keys, so no data-dependent branching occurs inside.
 */
lower_bound:
        testq   %rdx, %rdx
        jle     .Ldone                  /* q <= 0: nothing to do */
        testq   %rdi, %rdi
        jle     .Lzeros                 /* n <= 0: all results are 0 (==n) */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13

        movq    %rsi, %r12              /* r12 = sorted (fixed base)      */
        xorl    %r13d, %r13d            /* r13 = 0, for the cmov "no move" */

        xorl    %r9d, %r9d              /* r9 = key index */

.Lkey_loop:
        movq    (%rcx,%r9,8), %rbx      /* rbx = key               */
        movq    %r12, %rax              /* rax = base              */
        movq    %rdi, %r10              /* r10 = len               */

.Lstep:
        cmpq    $1, %r10
        jle     .Lfinish

        movq    %r10, %r11
        shrq    $1, %r11                /* half = len >> 1         */
        subq    %r11, %r10              /* len -= half             */

        leaq    (%rax,%r11,8), %rbp     /* candidate base + half   */
        cmpq    %rbx, -8(%rbp)          /* base[half-1] <? key     */
        cmovl   %rbp, %rax              /* taken when base[half-1] < key */
        jmp     .Lstep

.Lfinish:
        /* rax points at the single remaining candidate element */
        movq    %rax, %r11
        subq    %r12, %r11
        sarq    $3, %r11                /* r11 = base - sorted     */

        xorl    %ebp, %ebp
        cmpq    %rbx, (%rax)            /* *base <? key            */
        setl    %bpl
        addq    %rbp, %r11              /* += (*base < key)        */

        movq    %r11, (%r8,%r9,8)

        incq    %r9
        cmpq    %rdx, %r9
        jb      .Lkey_loop

        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Ldone:
        ret

.Lzeros:
        /* n <= 0 -> every answer is n (clamped to 0 here) */
        xorl    %eax, %eax
        xorl    %r9d, %r9d
.Lzero_loop:
        movq    %rax, (%r8,%r9,8)
        incq    %r9
        cmpq    %rdx, %r9
        jb      .Lzero_loop
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
