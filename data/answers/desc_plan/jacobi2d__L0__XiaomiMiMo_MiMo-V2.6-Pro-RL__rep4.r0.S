/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Row-major n x n matrices.  Each time step performs two sweeps:
 *
 *   B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
 *   A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
 *
 * for 1 <= i,j <= n-2 (borders are never written, only read).
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 * SSE2 only (movupd/addpd/mulpd/movsd/addsd/mulsd); no AVX / no VEX,
 * hence no vzeroupper and no CPU feature test is needed.  All packed
 * memory operands are 16 bytes wide and are NEVER 16-byte aligned
 * (row offsets are 8 + 16*k into rows that start at arbitrary 8-byte
 * aligned addresses), so every packed access is done with instructions
 * that do not require alignment, and the arithmetic uses register forms.
 *
 * Per element the additions happen in exactly the order of the C source
 * (((centre+left)+right)+down)+up and then one multiply by 0.2, so the
 * result is bit-for-bit identical to a naive C double implementation.
 *
 * callee-saved registers used: rbx, r12, r13, r14, r15, rbp (saved/restored);
 * everything else is caller-saved and may be clobbered.  No calls, no
 * external references.
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        testq   %rdi, %rdi
        jle     .Lreturn                /* no time steps: nothing to do */
        cmpq    $2, %rsi
        jle     .Lreturn                /* n <= 2: no interior points    */

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp

        movq    %rdi, %r13              /* remaining time steps          */
        movq    %rsi, %r14              /* n                             */
        movq    %rsi, %r15
        shlq    $3, %r15                /* row stride in bytes = 8*n     */
        movq    %rdx, %rbx              /* array read   (starts as A)    */
        movq    %rcx, %r12              /* array written (starts as B)   */

        .p2align 4
.Ltstep:
        movl    $2, %ebp                /* 2 sweeps per time step        */

        .p2align 4
.Lsweep:
        /* ---- per-sweep setup ---------------------------------------- */
        /* read from (rbx), write to (r12); interior rows i = 1..n-2     */
        leaq    -2(%r14), %rdi          /* row counter = n-2  (>= 1)     */
        leaq    -2(%r14), %rdx          /* cols = n-2                    */
        movq    %rdx, %rax
        andq    $1, %rax
        negq    %rax                    /* mask: -1 if cols odd else 0   */
        movq    %rdx, %rsi
        shlq    $3, %rsi
        andq    %rax, %rsi              /* tail col offset, 0 if none    */
        andq    $-2, %rdx               /* vec_cols = cols & ~1          */
        leaq    1(%rdx), %rcx
        shlq    $3, %rcx                /* end offset 8*(vec_cols+1)     */
        movupd  .LC0(%rip), %xmm5       /* (0.2, 0.2)                    */

        movq    %rbx, %r8               /* row i-1 = src                 */
        leaq    (%rbx,%r15), %r9        /* row i   = src + stride        */
        leaq    (%rbx,%r15,2), %r10     /* row i+1 = src + 2*stride      */
        leaq    (%r12,%r15), %r11       /* out row i = dst + stride      */

        /* ---- row loop ----------------------------------------------- */
.Lrow:
        movl    $8, %eax                /* offset of column j = 1        */
        cmpq    %rcx, %rax
        jae     .Ltail                  /* vec_cols == 0                 */

        .p2align 4
.Lcol:  /* two interior columns per iteration: lanes j and j+1           */
        movupd  (%r9,%rax), %xmm0       /* centre:  [j],[j+1]            */
        movupd  -8(%r9,%rax), %xmm1     /* left:    [j-1],[j]            */
        movupd  8(%r9,%rax), %xmm2      /* right:   [j+1],[j+2]          */
        addpd   %xmm1, %xmm0            /* centre + left                 */
        addpd   %xmm2, %xmm0            /*       + right                 */
        movupd  (%r10,%rax), %xmm3      /* i+1 row                       */
        movupd  (%r8,%rax), %xmm4       /* i-1 row                       */
        addpd   %xmm3, %xmm0            /*       + down                  */
        addpd   %xmm4, %xmm0            /*       + up                    */
        mulpd   %xmm5, %xmm0            /*       * 0.2                   */
        movupd  %xmm0, (%r11,%rax)      /* write row i, columns j, j+1   */
        addq    $16, %rax
        cmpq    %rcx, %rax
        jb      .Lcol

.Ltail: /* at most one scalar column (j = n-2) when cols is odd          */
        testq   %rsi, %rsi
        jz      .Lnextrow
        movsd   (%r9,%rsi), %xmm0       /* centre  [n-2]                 */
        movsd   -8(%r9,%rsi), %xmm1     /* left    [n-3]                 */
        addsd   %xmm1, %xmm0
        movsd   8(%r9,%rsi), %xmm1      /* right   [n-1]                 */
        addsd   %xmm1, %xmm0
        movsd   (%r10,%rsi), %xmm1      /* down                          */
        addsd   %xmm1, %xmm0
        movsd   (%r8,%rsi), %xmm1       /* up                            */
        addsd   %xmm1, %xmm0
        mulsd   %xmm5, %xmm0
        movsd   %xmm0, (%r11,%rsi)

.Lnextrow:
        addq    %r15, %r8
        addq    %r15, %r9
        addq    %r15, %r10
        addq    %r15, %r11
        decq    %rdi
        jnz     .Lrow

        /* ---- swap source and destination, next sweep ---------------- */
        xchgq   %r12, %rbx
        decl    %ebp
        jnz     .Lsweep

        decq    %r13
        jnz     .Ltstep

        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
.Lreturn:
        ret
        .size   jacobi2d, .-jacobi2d

        .section        .rodata
        .p2align 4
.LC0:
        .double 0.2                     /* low  lane / scalar constant   */
        .double 0.2                     /* high lane, used by mulpd      */
