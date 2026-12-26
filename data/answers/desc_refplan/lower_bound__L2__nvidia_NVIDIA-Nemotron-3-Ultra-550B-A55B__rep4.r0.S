/* lower_bound.S - x86-64 implementation of lower_bound
 * 
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * 
 * System V AMD64 ABI calling convention:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */
.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    /* Outer loop over q keys */
    testq   %rdx, %rdx
    jz      .Lreturn              /* q == 0 (should not happen per spec) */

.Louter:
    /* Load current key */
    movq    (%rcx), %r10          /* r10 = key */

    /* Initialize binary search: lo = 0, hi = n */
    xorq    %r11, %r11            /* r11 = lo = 0 */
    movq    %rdi, %rax            /* rax = hi = n */

    /* Binary search while lo < hi */
.Linner:
    movq    %r11, %r9             /* mid = lo */
    addq    %rax, %r9             /* mid += hi */
    shrq    %r9                   /* mid >>= 1 (mid = (lo+hi)/2) */

    /* Compare key with sorted[mid] (signed) */
    cmpq    %r10, (%rsi, %r9, 8)  /* sorted[mid] - key */
    jl      .Lless                /* if sorted[mid] < key */

    /* sorted[mid] >= key: hi = mid */
    movq    %r9, %rax
    jmp     .Lcheck

.Lless:
    /* sorted[mid] < key: lo = mid + 1 */
    leaq    1(%r9), %r11

.Lcheck:
    /* Continue while lo < hi */
    cmpq    %r11, %rax            /* hi - lo */
    jg      .Linner               /* if hi > lo (signed, both non-negative) */

    /* Store result (lo == hi) */
    movq    %r11, (%r8)

    /* Advance to next key */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter

.Lreturn:
    ret

.size lower_bound, .-lower_bound
