/* call-id: 720570 */
/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * idx[t] = smallest i in 0..n with (i == n || sorted[i] >= keys[t])
 *        = number of elements of sorted[] that are < keys[t]
 *
 * Branchless binary search:
 *   base = sorted; len = n;
 *   while (len > 1) { half = len/2; if (base[half-1] < key) base += half; len -= half; }
 *   if (*base < key) base++;
 *   result = base - sorted;
 *
 * Invariant: the answer lies in [base-sorted, base-sorted+len], and
 * base-sorted+len <= n, so every access base[half-1] / *base is in bounds.
 * The length schedule depends only on n, so four queries share one loop.
 */

        .text
        .globl  lower_bound
        .type   lower_bound,@function
        .p2align 4
lower_bound:
        /* rdi=n  rsi=sorted  rdx=q  rcx=keys  r8=idx */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        movq    %rsi, 0(%rsp)           /* sorted            */
        movq    %rcx, 8(%rsp)           /* keys cursor       */
        movq    %r8, 16(%rsp)           /* idx cursor        */
        movq    %rdx, 24(%rsp)          /* queries remaining */
        movq    %rdi, 32(%rsp)          /* n                 */

        cmpq    $4, %rdx
        jb      .Ltail

/* ---------------- 4 queries at a time ---------------- */
/*  bases: r8,r9,r10,r11   keys: r12,r13,r14,r15
 *  temps: rax,rbx,rcx,rdx len: rsi  half: rbp            */
        .p2align 4
.Lquad:
        movq    8(%rsp), %rdi           /* keys   */
        movq    0(%rsp), %rax           /* sorted */
        movq    0(%rdi), %r12
        movq    8(%rdi), %r13
        movq    16(%rdi), %r14
        movq    24(%rdi), %r15
        movq    %rax, %r8
        movq    %rax, %r9
        movq    %rax, %r10
        movq    %rax, %r11
        movq    32(%rsp), %rsi          /* len = n */
        cmpq    $1, %rsi
        jbe     .Lqfinish

        .p2align 4
.Lqinner:
        movq    %rsi, %rbp
        shrq    $1, %rbp                /* half = len/2 (>=1) */
        subq    %rbp, %rsi              /* len -= half        */

        movq    -8(%r8,%rbp,8), %rax    /* four independent probes */
        movq    -8(%r9,%rbp,8), %rbx
        movq    -8(%r10,%rbp,8), %rcx
        movq    -8(%r11,%rbp,8), %rdx

        cmpq    %r12, %rax              /* probe < key ?  (lea keeps flags) */
        leaq    (%r8,%rbp,8), %rax
        cmovlq  %rax, %r8
        cmpq    %r13, %rbx
        leaq    (%r9,%rbp,8), %rbx
        cmovlq  %rbx, %r9
        cmpq    %r14, %rcx
        leaq    (%r10,%rbp,8), %rcx
        cmovlq  %rcx, %r10
        cmpq    %r15, %rdx
        leaq    (%r11,%rbp,8), %rdx
        cmovlq  %rdx, %r11

        cmpq    $1, %rsi
        ja      .Lqinner

.Lqfinish:
        movq    0(%r8), %rax            /* final one-element decision */
        movq    0(%r9), %rbx
        movq    0(%r10), %rcx
        movq    0(%r11), %rdx
        movq    0(%rsp), %rbp           /* sorted */

        cmpq    %r12, %rax
        leaq    8(%r8), %rax
        cmovlq  %rax, %r8
        cmpq    %r13, %rbx
        leaq    8(%r9), %rbx
        cmovlq  %rbx, %r9
        cmpq    %r14, %rcx
        leaq    8(%r10), %rcx
        cmovlq  %rcx, %r10
        cmpq    %r15, %rdx
        leaq    8(%r11), %rdx
        cmovlq  %rdx, %r11

        subq    %rbp, %r8
        subq    %rbp, %r9
        subq    %rbp, %r10
        subq    %rbp, %r11
        sarq    $3, %r8
        sarq    $3, %r9
        sarq    $3, %r10
        sarq    $3, %r11

        movq    16(%rsp), %rdi          /* idx */
        movq    %r8, 0(%rdi)
        movq    %r9, 8(%rdi)
        movq    %r10, 16(%rdi)
        movq    %r11, 24(%rdi)

        addq    $32, %rdi
        movq    %rdi, 16(%rsp)
        addq    $32, 8(%rsp)
        subq    $4, 24(%rsp)
        cmpq    $4, 24(%rsp)
        jae     .Lquad

/* ---------------- remaining 0..3 queries ---------------- */
.Ltail:
        movq    24(%rsp), %rdx          /* count  */
        testq   %rdx, %rdx
        jz      .Lret
        movq    0(%rsp), %rsi           /* sorted */
        movq    8(%rsp), %rcx           /* keys   */
        movq    16(%rsp), %r8           /* idx    */
        movq    32(%rsp), %rdi          /* n      */

        .p2align 4
.Lt_outer:
        movq    (%rcx), %r12            /* key    */
        movq    %rsi, %r9               /* base   */
        movq    %rdi, %rax              /* len    */
        cmpq    $1, %rax
        jbe     .Lt_fin

        .p2align 4
.Lt_inner:
        movq    %rax, %rbp
        shrq    $1, %rbp
        subq    %rbp, %rax
        movq    -8(%r9,%rbp,8), %r11
        cmpq    %r12, %r11
        leaq    (%r9,%rbp,8), %r11
        cmovlq  %r11, %r9
        cmpq    $1, %rax
        ja      .Lt_inner

.Lt_fin:
        movq    0(%r9), %r11
        cmpq    %r12, %r11
        leaq    8(%r9), %r11
        cmovlq  %r11, %r9
        subq    %rsi, %r9
        sarq    $3, %r9
        movq    %r9, (%r8)

        addq    $8, %rcx
        addq    $8, %r8
        subq    $1, %rdx
        jnz     .Lt_outer

.Lret:
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lower_bound,.-lower_bound

        .section .note.GNU-stack,"",@progbits
