/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in [0..q):
 *     idx[t] = min { i in [0..n] : i == n or sorted[i] >= keys[t] }
 *
 * This rewrite drops the AVX2-gather multi-query scheme, which produced
 * wrong results, in favor of a straightforward scalar binary search that
 * is easy to verify completely:
 *
 *     base = 0, len = n
 *     while (len > 1) {
 *         half = len >> 1;
 *         if (sorted[base + half - 1] < key) base += half;
 *         len -= half;
 *     }
 *     idx[t] = base + (sorted[base] < key);
 *
 * Invariant: base + len <= n (base and len each change by the same `half`
 * in one iteration), so both probes, sorted[base+half-1] and sorted[base],
 * are always inside sorted[0..n).  All comparisons are signed (values are
 * long), and idx[t] is exactly the lower bound of keys[t] in sorted[0..n).
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        /* SysV args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
        testq   %rdx, %rdx
        je      .Ldone

        .p2align 4
.Lquery:                                /* one query per outer iteration */
        xorl    %r9d, %r9d              /* base = 0 */
        movq    %rdi, %r10              /* len = n */

        .p2align 4
.Lsearch:                               /* while (len > 1) */
        cmpq    $1, %r10
        jbe     .Lfinish
        movq    %r10, %r11
        shrq    $1, %r11                /* half = len >> 1 */
        leaq    (%r9,%r11), %rax        /* base + half */
        movq    -8(%rsi,%rax,8), %rax   /* v = sorted[base + half - 1] */
        cmpq    (%rcx), %rax            /* v vs keys[t] (signed) */
        jl      .Ltake
        subq    %r11, %r10              /* len -= half */
        jmp     .Lsearch

.Ltake:
        addq    %r11, %r9               /* base += half */
        subq    %r11, %r10              /* len -= half */
        jmp     .Lsearch

        .p2align 4
.Lfinish:                               /* len <= 1: answer in {base, base+1} */
        testq   %r10, %r10              /* defensive: n == 0 -> idx = 0 */
        jz      .Lstore
        movq    (%rsi,%r9,8), %rax      /* v = sorted[base] */
        cmpq    (%rcx), %rax            /* v vs keys[t] (signed) */
        leaq    1(%r9), %r11
        cmovl   %r11, %r9               /* result = base + (v < key) */
.Lstore:
        movq    %r9, (%r8)
        addq    $8, %r8                 /* next idx */
        addq    $8, %rcx                /* next key */
        decq    %rdx
        jnz     .Lquery

.Ldone:
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
