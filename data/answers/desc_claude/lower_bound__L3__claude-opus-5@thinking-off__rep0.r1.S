    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Branchless binary search per key.
 *
 *   base = 0; len = n;
 *   while (len > 0) {
 *       half = len >> 1;                 /* 0 <= half <= len-1 */
 *       if (sorted[base+half] < key) {   /* answer > base+half */
 *           base += half + 1;
 *           len  -= half + 1;
 *       } else {                         /* answer <= base+half */
 *           len   = half;
 *       }
 *   }
 *   idx = base;
 *
 * Invariant: the answer lies in [base, base+len], i.e. every element
 * below base is < key and (base+len == n or sorted[base+len] >= key).
 * Since half <= len-1, the probe index base+half <= n-1 is always in
 * range.  len strictly decreases (half < len and half+1 >= 1), so the
 * loop terminates with len == 0 and base == answer, which may be n.
 *
 * Both range updates are done with cmov, so the inner loop contains a
 * single predictable backward branch.
 */
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret                   /* q <= 0: nothing to do */

    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    movq    %rdi, %r12              /* r12 = n */
    testq   %r12, %r12
    cmovlq  %rdx, %r12              /* clamp: treat n < 0 as 0 ... */
    movq    $0, %rax
    testq   %rdi, %rdi
    cmovlq  %rax, %r12              /* ... r12 = max(n, 0) */

    xorq    %r9, %r9                /* r9 = query counter */

    .p2align 4
.Lquery:
    movq    (%rcx,%r9,8), %r10      /* r10 = key */
    xorq    %rax, %rax              /* rax = base */
    movq    %r12, %r11              /* r11 = len */
    testq   %r11, %r11
    jz      .Lstore

    .p2align 4
.Lsearch:
    movq    %r11, %rbx
    shrq    $1, %rbx                /* rbx = half = len >> 1 */

    leaq    (%rax,%rbx,1), %rbp     /* rbp = base + half   (probe index) */
    movq    %r11, %rdi
    subq    %rbx, %rdi
    decq    %rdi                    /* rdi = len - half - 1  (taken len) */
    leaq    1(%rbp), %r11           /* r11 = base + half + 1 (taken base) */

    cmpq    %r10, (%rsi,%rbp,8)     /* sorted[base+half] <=> key */
    cmovgeq %rax, %r11              /* not-taken: base unchanged */
    cmovgeq %rbx, %rdi              /* not-taken: len = half */
    movq    %r11, %rax              /* base = new base */
    movq    %rdi, %r11              /* len  = new len */

    testq   %r11, %r11
    jnz     .Lsearch

.Lstore:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lquery

    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
