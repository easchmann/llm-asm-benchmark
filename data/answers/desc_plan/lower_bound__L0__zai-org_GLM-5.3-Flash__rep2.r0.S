/* lower_bound.S
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query key, computes the index of the first element of `sorted`
 * that is not less than the key (binary search, strictly-increasing-style
 * halving so no 64-bit overflow in the midpoint computation).
 *
 * System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
 *
 * Register assignment:
 *   rdi = n                    (constant; initial upper bound)
 *   rsi = sorted base          (constant)
 *   rdx = q                    (outer loop counter, counts down)
 *   rcx = keys byte cursor     (advances 8 bytes per query)
 *   r8  = idx byte cursor      (advances 8 bytes per query)
 *   r9  = lo
 *   r10 = hi
 *   r11 = mid
 *   rax = scratch (sorted[mid])
 *
 * Fully scalar: the binary search has a serial data dependency, so SIMD
 * provides nothing here. Fits entirely in caller-saved registers; no
 * stack use, no calls.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
.Louter:
        xorl    %r9d, %r9d              /* lo = 0 */
        movq    %rdi, %r10              /* hi = n */
.Linner:
        cmpq    %r10, %r9               /* lo - hi */
        jge     .Ldone                  /* while (lo < hi) ... signed */
        movq    %r10, %r11
        subq    %r9, %r11               /* r11 = hi - lo, in [1, n] */
        shrq    %r11                    /* r11 >>= 1 (logical, value is positive) */
        addq    %r9, %r11               /* mid = lo + (hi - lo) / 2, no overflow */
        movq    (%rsi,%r11,8), %rax     /* rax = sorted[mid] */
        cmpq    (%rcx), %rax            /* compare sorted[mid] with keys[t] */
        jl      .Lright                 /* if sorted[mid] < key: lo = mid + 1 */
        movq    %r11, %r10              /* else: hi = mid */
        jmp     .Linner
.Lright:
        leaq    1(%r11), %r9            /* lo = mid + 1 */
        jmp     .Linner
.Ldone:
        movq    %r9, (%r8)              /* idx[t] = lo */
        addq    $8, %rcx                /* advance keys cursor */
        addq    $8, %r8                 /* advance idx cursor */
        decq    %rdx                    /* one query done */
        jnz     .Louter
        ret
        .size   lower_bound, .-lower_bound
