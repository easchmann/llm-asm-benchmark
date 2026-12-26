    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Per key, branchless binary search over a shrinking range:
 *
 *   base = 0; len = n;
 *   while (len > 1) {
 *       half  = len >> 1;
 *       pivot = base + half - 1;
 *       base += (sorted[pivot] < key) ? (len - half) : 0;
 *       len   = half;
 *   }
 *   idx = base + (sorted[base] < key ? 1 : 0);
 *
 * Invariant: the answer lies in [base, base+len].  Each iteration halves
 * len; when len == 1 one more compare picks between base and base+1.
 * All range updates use cmov, so the inner loop has one predictable
 * backward branch only.
 */
lower_bound:
    testq   %rdx, %rdx
    jle     .Lret                   /* q <= 0: nothing to do */
    testq   %rdi, %rdi
    jle     .Lzeros                 /* n <= 0: answer is 0 for all keys */

    pushq   %rbx
    pushq   %rbp

    xorq    %r9, %r9                /* r9 = query counter */

.Lquery:
    movq    (%rcx,%r9,8), %r10      /* r10 = key */
    xorq    %rax, %rax              /* rax = base */
    movq    %rdi, %r11              /* r11 = len */
    jmp     .Lcheck

    .p2align 4
.Lsearch:
    movq    %r11, %rbx
    shrq    $1, %rbx                /* rbx = half = len >> 1  (len >= 2) */
    movq    %r11, %rbp
    subq    %rbx, %rbp              /* rbp = len - half  (the step) */

    leaq    (%rax,%rbx,1), %r11     /* r11 = base + half */
    cmpq    %r10, -8(%rsi,%r11,8)   /* sorted[base+half-1] <=> key */
    leaq    (%rax,%rbp,1), %rbp     /* rbp = base + step (taken branch) */
    cmovlq  %rbp, %rax              /* if sorted[pivot] < key: base += step */
    movq    %rbx, %r11              /* len = half */

.Lcheck:
    cmpq    $1, %r11
    ja      .Lsearch

    /* len == 1: decide between base and base+1 */
    leaq    1(%rax), %rbx
    cmpq    %r10, (%rsi,%rax,8)     /* sorted[base] <=> key */
    cmovlq  %rbx, %rax              /* if sorted[base] < key: base+1 */

    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lquery

    popq    %rbp
    popq    %rbx
.Lret:
    ret

.Lzeros:
    xorq    %rax, %rax
    xorq    %r9, %r9
.Lzloop:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lzloop
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
