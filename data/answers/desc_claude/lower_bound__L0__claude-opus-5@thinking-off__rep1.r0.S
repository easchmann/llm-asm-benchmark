    .text
    .globl lower_bound
    .type lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8  = idx
 *
 * Branchless binary search using conditional moves.
 *
 * Standard branchless lower_bound:
 *   base = sorted; len = n;
 *   while (len > 1) {
 *       half = len / 2;
 *       base = (base[half-1] < key) ? base + half : base;   // keep lower half-ish
 *       len -= half;
 *   }
 *   result = base - sorted + (len == 1 && *base < key ? 1 : 0)
 *
 * Careful derivation: classic formulation
 *   len = n, base = 0
 *   while (len > 1) {
 *       half = len >> 1;
 *       base += (sorted[base + half - 1] < key) ? half : 0;
 *       len -= half;
 *   }
 *   base += (sorted[base] < key) ? 1 : 0;     // len == 1 here
 * This yields the lower bound index in [0, n].
 */

lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdx, %rdx
    jle     .Ldone

    /* r9 = query counter index (t), loop over q queries */
    xorq    %r9, %r9

.Lquery_loop:
    movq    (%rcx,%r9,8), %r10          /* key = keys[t] */
    xorq    %rax, %rax                  /* base = 0 */
    movq    %rdi, %r11                  /* len = n */

    cmpq    $1, %r11
    jle     .Lfinal

.Lsearch_loop:
    movq    %r11, %rbx
    shrq    $1, %rbx                    /* half = len >> 1  (len >= 2 so half >= 1) */
    leaq    (%rax,%rbx,1), %r12         /* base + half */
    leaq    -1(%r12), %r13              /* base + half - 1 */
    movq    (%rsi,%r13,8), %r14         /* sorted[base+half-1] */
    subq    %rbx, %r11                  /* len -= half */
    cmpq    %r10, %r14
    cmovl   %r12, %rax                  /* if (val < key) base = base + half */
    cmpq    $1, %r11
    jg      .Lsearch_loop

.Lfinal:
    /* len == 1 (n >= 1 guaranteed), base in [0, n-1] */
    movq    (%rsi,%rax,8), %r14
    leaq    1(%rax), %r12
    cmpq    %r10, %r14
    cmovl   %r12, %rax                  /* if (sorted[base] < key) base++ */

    movq    %rax, (%r8,%r9,8)           /* idx[t] = base */

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lquery_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
