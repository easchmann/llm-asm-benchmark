/* call-id: 050565 */
/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key, branch-free binary search for the first index i in
 * [0, n] with i == n or sorted[i] >= key.  The result is stored to idx.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret               /* nothing to do if q <= 0 */
    pushq   %rbx
.Louter:
    movq    (%rcx), %rax        /* rax = keys[t] */
    xorl    %r10d, %r10d        /* r10 = lo = 0 */
    movq    %rdi, %r11          /* r11 = hi = n (>= 1, so lo < hi) */
.Linner:
    movq    %r11, %r9
    subq    %r10, %r9           /* hi - lo */
    shrq    $1, %r9
    addq    %r10, %r9           /* r9 = mid = lo + (hi - lo) / 2 */
    leaq    1(%r9), %rbx        /* rbx = mid + 1 */
    cmpq    (%rsi,%r9,8), %rax  /* compare key vs sorted[mid] */
    cmovg   %rbx, %r10          /* sorted[mid] <  key -> lo = mid + 1 */
    cmovle  %r9, %r11           /* sorted[mid] >= key -> hi = mid     */
    cmpq    %r10, %r11
    jne     .Linner
    movq    %r10, (%r8)         /* idx[t] = lo */
    addq    $8, %rcx            /* next key */
    addq    $8, %r8             /* next output slot */
    subq    $1, %rdx
    jne     .Louter
    popq    %rbx
.Lret:
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
