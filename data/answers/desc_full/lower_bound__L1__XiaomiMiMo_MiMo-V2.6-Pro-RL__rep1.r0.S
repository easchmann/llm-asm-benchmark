/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For query keys[t] the answer is the smallest i in [0,n] with
 * i == n || sorted[i] >= keys[t]; sorted is non-decreasing (duplicates ok).
 *
 * The search is the classic shrinking-half-open-interval binary search
 *
 *     base = 0, len = n + 1;              // answer is in [base, base + len)
 *     while (len > 1) {
 *         half = len >> 1;
 *         p    = base + half - 1;         // always 0 <= p <= n-1
 *         if (sorted[p] < key) base += half;
 *         len -= half;                    // = ceil(len/2), data independent
 *     }
 *     answer = base;
 *
 * len evolves independently of the data, so every query needs exactly the
 * same number of steps; this lets two adjacent queries advance together and
 * keeps both dependent load chains in flight at the same time.  Both child
 * nodes one level down are known before the current comparison finishes, so
 * we prefetch them in the preceding step which removes almost all cache-miss
 * latency from the dependent access chain.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbp              /* rbp = n                 */
        movq    %rsi, %rbx              /* rbx = sorted            */
        movq    %rcx, %r12              /* r12 = keys (running)    */
        movq    %r8,  %r13              /* r13 = idx (running)     */
        movq    %rdx, %r14              /* r14 = queries remaining */

        .p2align 4
.Lgroup_loop:
        cmpq    $2, %r14                /* want pairs of queries   */
        jb      .Ltail

        /* lane 0: base in r8,  key in r9
           lane 1: base in r10, key in r11                           */
        movq    (%r12), %r9
        movq    8(%r12), %r11
        addq    $16, %r12

        xorl    %r8d, %r8d              /* base = 0                */
        xorl    %r10d, %r10d
        leaq    1(%rbp), %r15           /* len = n + 1             */

        .p2align 4
.Lgroup_search:
        cmpq    $1, %r15                /* len <= 1 -> converged   */
        jbe     .Lgroup_store

        movq    %r15, %rdx
        shrq    $1, %rdx                /* rdx  = half             */
        movq    %r15, %rax
        subq    %rdx, %rax              /* rax  = newlen = len-half*/
        movq    %rax, %rsi
        shrq    $1, %rsi                /* rsi  = newhalf          */

        /* ---- query 0 (base r8, key r9) ---- */
        leaq    -1(%r8,%rdx), %rcx      /* probe index             */
        leaq    -1(%r8,%rsi), %rdi      /* left child of next level*/
        prefetcht0 (%rbx,%rdi,8)
        leaq    -1(%r8,%rdx), %rdi
        addq    %rsi, %rdi              /* right child of next lv. */
        prefetcht0 (%rbx,%rdi,8)
        movq    (%rbx,%rcx,8), %rdi     /* sorted[probe]           */
        cmpq    %r9, %rdi               /* flags for val < key     */
        leaq    (%r8,%rdx), %rcx        /* candidate base + half   */
        cmovl   %rcx, %r8

        /* ---- query 1 (base r10, key r11) ---- */
        leaq    -1(%r10,%rdx), %rcx
        leaq    -1(%r10,%rsi), %rdi
        prefetcht0 (%rbx,%rdi,8)
        leaq    -1(%r10,%rdx), %rdi
        addq    %rsi, %rdi
        prefetcht0 (%rbx,%rdi,8)
        movq    (%rbx,%rcx,8), %rdi
        cmpq    %r11, %rdi
        leaq    (%r10,%rdx), %rcx
        cmovl   %rcx, %r10

        movq    %rax, %r15              /* len = newlen            */
        jmp     .Lgroup_search

.Lgroup_store:
        movq    %r8, (%r13)             /* idx[t] = base           */
        movq    %r10, 8(%r13)
        addq    $16, %r13
        subq    $2, %r14
        jmp     .Lgroup_loop

.Ltail:                                 /* 0 or 1 queries left     */
        testq   %r14, %r14
        jz      .Ldone

        movq    (%r12), %r9             /* the single leftover key */
        xorl    %r8d, %r8d
        leaq    1(%rbp), %r15

        .p2align 4
.Ltail_search:
        cmpq    $1, %r15
        jbe     .Ltail_store

        movq    %r15, %rdx
        shrq    $1, %rdx
        movq    %r15, %rax
        subq    %rdx, %rax
        movq    %rax, %rsi
        shrq    $1, %rsi

        leaq    -1(%r8,%rdx), %rcx
        leaq    -1(%r8,%rsi), %rdi
        prefetcht0 (%rbx,%rdi,8)
        leaq    -1(%r8,%rdx), %rdi
        addq    %rsi, %rdi
        prefetcht0 (%rbx,%rdi,8)
        movq    (%rbx,%rcx,8), %rdi
        cmpq    %r9, %rdi
        leaq    (%r8,%rdx), %rcx
        cmovl   %rcx, %r8

        movq    %rax, %r15
        jmp     .Ltail_search

.Ltail_store:
        movq    %r8, (%r13)

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
