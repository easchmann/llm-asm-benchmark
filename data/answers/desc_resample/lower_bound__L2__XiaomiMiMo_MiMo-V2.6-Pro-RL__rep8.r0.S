/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * For every t in [0, q) computes
 *
 *     idx[t] = min { i in [0, n] : i == n || sorted[i] >= keys[t] }
 *
 * and stores it into idx[t].
 *
 * System V AMD64 argument registers:
 *     %rdi = n      %rsi = sorted   %rdx = q
 *     %rcx = keys   %r8  = idx
 *
 * Algorithm: one branchless binary search per query, maintaining the
 * classic window invariant "the answer lies in [i, i+len]" with
 *
 *     half  = len >> 1                 (0 <= half < len, so i+half is in range)
 *     mid   = i + half
 *     if sorted[mid] < key  ->  i = mid + 1,  len = (len - 1) >> 1
 *     else                  ->  i unchanged,  len = len >> 1
 *
 * For both branches one can check that (i + len) never grows and stays
 * <= n, so every access sorted[mid] is inside the array.  When len becomes
 * 0 the answer is exactly i.
 *
 * No other function is called; only %rbx and %r15 (callee-saved) are used
 * beyond the caller-saved registers.  No AVX-512 is used.
 *
 * GNU as, AT&T syntax.
 */

        .text

        .globl  lower_bound
        .type   lower_bound, @function

        .p2align 4

lower_bound:
        pushq   %rbx                    /* callee-saved: i                    */
        pushq   %r15                    /* callee-saved: len / half           */

        testq   %rdx, %rdx
        jz      .Lexit                  /* q == 0: nothing to do              */
        testq   %rdi, %rdi
        jz      .Lzero                  /* n == 0: every answer is 0          */

        .p2align 4
.Lquery:
        movq    (%rcx), %r11            /* r11 = keys[t]                      */
        xorl    %ebx, %ebx              /* i   = 0                            */
        movq    %rdi, %r15              /* len = n  (window length)           */

        .p2align 4
.Lsearch:
        /* invariant: answer in [i, i+len], len >= 1, i + len <= n            */
        leaq    -1(%r15), %rax
        shrq    %rax                    /* rax  = (len - 1) >> 1  (less case)  */
        shrq    %r15                    /* r15  = half = len >> 1   (ge case)  */
        leaq    1(%rbx,%r15,1), %r10    /* r10  = i + half + 1 = mid + 1       */
        cmpq    %r11, -8(%rsi,%r10,8)   /* flags for sorted[mid] - key         */
                                        /* -8(%rsi,%r10,8) == %rsi + (mid)*8   */
        cmovl   %r10, %rbx              /* sorted[mid] < key ? i = mid + 1     */
        cmovl   %rax, %r15              /* len = (less ? (len-1)>>1 : len>>1)  */
        testq   %r15, %r15
        jnz     .Lsearch

        movq    %rbx, (%r8)             /* idx[t] = i                          */
        addq    $8, %rcx                /* advance keys                        */
        addq    $8, %r8                 /* advance idx                         */
        decq    %rdx                    /* --q                                 */
        jnz     .Lquery

        .p2align 4
.Lexit:
        popq    %r15
        popq    %rbx
        ret

/* n == 0: there are no elements, so every lower bound is 0.                 */
        .p2align 4
.Lzero:
        xorl    %eax, %eax
.Lzeroloop:
        movq    %rax, (%r8)             /* idx[t] = 0                          */
        addq    $8, %r8
        decq    %rdx
        jnz     .Lzeroloop
        jmp     .Lexit

        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
