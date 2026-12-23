/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
 *
 * Result: idx[t] = min{ i : i = n || sorted[i] >= keys[t] }
 *
 * Algorithm: branchless lower-bound binary search ("half-open shrinking
 * interval" form):
 *
 *     base = 0; len = n;
 *     while (len > 1) {
 *         half = len / 2;
 *         if (sorted[base + half - 1] < key) base += half;
 *         len -= half;              /* len = ceil(len/2) */
 *     }
 *     result = base + (sorted[base] < key);      /* base <= n-1 here */
 *
 * `len` evolves independently of the key, so 4 queries are advanced
 * through the same binary-search tree simultaneously (independent
 * dependency chains -> high memory level parallelism and good ILP).
 * The 4 remaining queries (q % 4) are handled by a scalar version.
 *
 * All comparisons are signed (elements / keys are `long`).
 */

    .text
    .p2align 4
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp

    movq    %rsi, 64(%rsp)      /* 64(%rsp) = a (sorted array base)      */
    movq    %rdi, 72(%rsp)      /* 72(%rsp) = n                          */
    movq    %rcx, %r13          /* keys pointer (walks forward)          */
    movq    %r8,  %r14          /* idx  pointer (walks forward)          */
    movq    %rdx, %rbx          /* number of queries still to do         */

    cmpq    $4, %rbx
    jb      .Ltail

    .p2align 4
.Lbatch:
    /* ---- load the 4 keys of this batch ---- */
    movq    0(%r13),  %rax
    movq    8(%r13),  %rcx
    movq    16(%r13), %r8
    movq    24(%r13), %r9

    /* ---- current positions (pointers into sorted) ---- */
    movq    64(%rsp), %rdx      /* p0 */
    movq    %rdx, %rsi          /* p1 */
    movq    %rdx, %rdi          /* p2 */
    movq    %rdx, %r12          /* p3 */

    movq    72(%rsp), %r15      /* len = n                                  */
    cmpq    $1, %r15
    jbe     .Lfinal             /* n == 1: only the final probe remains     */

    .p2align 4
.Lstep:
    movq    %r15, %rbp          /* half = len >> 1                          */
    shrq    $1, %rbp
    subq    %rbp, %r15          /* len = ceil(len / 2)                      */

    /* probe idx = base + half - 1, i.e. address p + half*8 - 8               */
    movq    -8(%rdx,%rbp,8), %r11
    leaq    (%rdx,%rbp,8), %r10
    cmpq    %rax, %r11
    cmovl   %r10, %rdx          /* if (val < key0) p0 += half               */

    movq    -8(%rsi,%rbp,8), %r11
    leaq    (%rsi,%rbp,8), %r10
    cmpq    %rcx, %r11
    cmovl   %r10, %rsi

    movq    -8(%rdi,%rbp,8), %r11
    leaq    (%rdi,%rbp,8), %r10
    cmpq    %r8, %r11
    cmovl   %r10, %rdi

    movq    -8(%r12,%rbp,8), %r11
    leaq    (%r12,%rbp,8), %r10
    cmpq    %r9, %r11
    cmovl   %r10, %r12

    cmpq    $1, %r15
    ja      .Lstep

.Lfinal:
    /* idx = ((p - a) >> 3) + (a[base] < key)                                */

    movq    %rdx, %r10
    subq    64(%rsp), %r10
    shrq    $3, %r10
    movq    (%rdx), %r11
    cmpq    %rax, %r11
    setl    %r11b
    movzbl  %r11b, %r11d
    addq    %r11, %r10
    movq    %r10, 0(%r14)

    movq    %rsi, %r10
    subq    64(%rsp), %r10
    shrq    $3, %r10
    movq    (%rsi), %r11
    cmpq    %rcx, %r11
    setl    %r11b
    movzbl  %r11b, %r11d
    addq    %r11, %r10
    movq    %r10, 8(%r14)

    movq    %rdi, %r10
    subq    64(%rsp), %r10
    shrq    $3, %r10
    movq    (%rdi), %r11
    cmpq    %r8, %r11
    setl    %r11b
    movzbl  %r11b, %r11d
    addq    %r11, %r10
    movq    %r10, 16(%r14)

    movq    %r12, %r10
    subq    64(%rsp), %r10
    shrq    $3, %r10
    movq    (%r12), %r11
    cmpq    %r9, %r11
    setl    %r11b
    movzbl  %r11b, %r11d
    addq    %r11, %r10
    movq    %r10, 24(%r14)

    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %rbx
    cmpq    $4, %rbx
    jae     .Lbatch

    .p2align 4
.Ltail:
    testq   %rbx, %rbx
    jz      .Ldone

    /* ------- scalar tail: the q % 4 remaining queries ------- */
.Lone:
    movq    64(%rsp), %rdx      /* p = a                                     */
    movq    72(%rsp), %r15      /* len = n                                   */
    movq    (%r13), %rax        /* key                                       */
    cmpq    $1, %r15
    jbe     .Lone_final

    .p2align 4
.Lone_step:
    movq    %r15, %rbp
    shrq    $1, %rbp
    subq    %rbp, %r15
    movq    -8(%rdx,%rbp,8), %r11
    leaq    (%rdx,%rbp,8), %r10
    cmpq    %rax, %r11
    cmovl   %r10, %rdx
    cmpq    $1, %r15
    ja      .Lone_step

.Lone_final:
    movq    %rdx, %r10
    subq    64(%rsp), %r10
    shrq    $3, %r10
    movq    (%rdx), %r11
    cmpq    %rax, %r11
    setl    %r11b
    movzbl  %r11b, %r11d
    addq    %r11, %r10
    movq    %r10, (%r14)

    addq    $8, %r13
    addq    $8, %r14
    decq    %rbx
    jnz     .Lone

.Ldone:
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
