/*
 * gemm(ni, nj, nk, alpha, beta, C, A, B)
 *
 *   C = alpha * A * B + beta * C
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major doubles.
 *
 * System V AMD64 args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
 *                      rcx=C, r8=A, r9=B
 *
 * Uses AVX/AVX2 (256-bit = 4 doubles, no FMA).  Rows are processed in
 * pairs and columns in chunks of 16 (4 ymm accumulators per row); the
 * k-accumulation order for every output element matches a plain scalar
 * implementation, so results agree exactly with the naive C loop.
 * Leftover rows: the second row of the pair is clamped onto the last
 * real row (its results are never stored).  Leftover columns (nj % 16)
 * are handled with scalar code.
 */

        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        /* callee-saved registers we clobber */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* persistent register map:
         *   rbx : A row base (advances by 2*8*nk per outer iteration)
         *   r12 : B base
         *   r13 : 8*nj        (row stride of B and C)
         *   r14 : A row1 offset (normally 8*nk, forced 0 for last odd row)
         *   r15 : 8*nk        (row stride of A)
         *   rdi : bytes of vectorized part of a row (multiple of 128)
         *   rsi : column byte offset within the current row
         *   rcx : C cursor (row0 base of current 2-row pair)
         *   rdx : nk         (kept for k-loop counters)
         *   r8  : rows still to do
         */
        movq    %r8, %rbx               /* rbx = A */
        movq    %rdi, %r8               /* r8 = ni */
        movq    %r9, %r12               /* r12 = B */
        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = 8*nj */
        movq    %rsi, %rdi
        andq    $-16, %rdi
        shlq    $3, %rdi                /* rdi = (nj - nj%16)*8 */
        movq    %rdx, %r15
        shlq    $3, %r15                /* r15 = 8*nk */
        movq    %r15, %r14              /* r14 = offset of row1 in A */
        xorl    %esi, %esi              /* colpos = 0 */

        vbroadcastsd %xmm0, %ymm10     /* alpha4 */
        vbroadcastsd %xmm1, %ymm11     /* beta4  */
        /* rcx already holds C */

.Lrows:
        testq   %r8, %r8
        je      .Ldone
        cmpq    $2, %r8
        jae     .Lchunk
        /* only one row left: clamp row1 onto row0, its results are
         * never stored (guarded by "r8 >= 2" tests everywhere) */
        xorl    %r14d, %r14d

.Lchunk:
        cmpq    %rdi, %rsi              /* colpos >= fullbytes ? */
        jae     .Ltail

        /* ---- accumulate a 16-wide column panel for two rows ---- */
        movq    %rbx, %r9               /* r9 = &A[row0][0] */
        leaq    (%r12,%rsi), %r10       /* r10 = &B[0][j0]  */
        movq    %rdx, %rax              /* k counter = nk */
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
.Lkloop:
        vbroadcastsd (%r9), %ymm2        /* a0 = A[row0][k]   */
        vbroadcastsd (%r9,%r14), %ymm12  /* a1 = A[row1][k]   */
        addq    $8, %r9
        vmulpd  (%r10), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmulpd  32(%r10), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        vmulpd  64(%r10), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        vmulpd  96(%r10), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmulpd  (%r10), %ymm12, %ymm7
        vaddpd  %ymm7, %ymm8, %ymm8
        vmulpd  32(%r10), %ymm12, %ymm7
        vaddpd  %ymm7, %ymm9, %ymm9
        vmulpd  64(%r10), %ymm12, %ymm7
        vaddpd  %ymm7, %ymm13, %ymm13
        vmulpd  96(%r10), %ymm12, %ymm7
        vaddpd  %ymm7, %ymm14, %ymm14
        addq    %r13, %r10              /* next row of B */
        decq    %rax
        jne     .Lkloop

        /* ---- C = alpha*acc + beta*C ---- */
        vmulpd  (%rcx), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm3, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, (%rcx)
        vmulpd  32(%rcx), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm4, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 32(%rcx)
        vmulpd  64(%rcx), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm5, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 64(%rcx)
        vmulpd  96(%rcx), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm6, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 96(%rcx)

        cmpq    $2, %r8                 /* is row1 of the pair real? */
        jb      .Lskip_row1
        vmulpd  (%rcx,%r13), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm8, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, (%rcx,%r13)
        vmulpd  32(%rcx,%r13), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm9, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 32(%rcx,%r13)
        vmulpd  64(%rcx,%r13), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm13, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 64(%rcx,%r13)
        vmulpd  96(%rcx,%r13), %ymm11, %ymm7
        vmulpd  %ymm10, %ymm14, %ymm15
        vaddpd  %ymm15, %ymm7, %ymm7
        vmovupd %ymm7, 96(%rcx,%r13)
.Lskip_row1:
        addq    $128, %rcx
        addq    $128, %rsi
        jmp     .Lchunk

        /* ---- scalar tail columns (nj % 16) ---- */
.Ltail:
        movq    %r13, %r11
        subq    %rdi, %r11
        shrq    $3, %r11                /* number of tail columns */
        je      .Lrowdone
.Ltcol:
        leaq    (%r12,%rsi), %r10       /* r10 = &B[0][j] */
        movq    %rbx, %r9               /* r9 = &A[row0][0] */
        movq    %rdx, %rax              /* k = nk */
        vxorpd  %xmm4, %xmm4, %xmm4     /* s0 = 0 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* s1 = 0 */
.Ltkloop:
        vmovsd  (%r9), %xmm5            /* A[row0][k] */
        vmovsd  (%r9,%r14), %xmm7       /* A[row1][k] */
        vmovsd  (%r10), %xmm3           /* B[k][j] */
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        addq    $8, %r9
        addq    %r13, %r10
        decq    %rax
        jne     .Ltkloop
        vmovsd  (%rcx), %xmm7           /* C[row0][j] */
        vmulsd  %xmm1, %xmm7, %xmm7
        vmulsd  %xmm0, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7
        vmovsd  %xmm7, (%rcx)
        cmpq    $2, %r8
        jb      .Lskip_row1t
        vmovsd  (%rcx,%r13), %xmm7      /* C[row1][j] */
        vmulsd  %xmm1, %xmm7, %xmm7
        vmulsd  %xmm0, %xmm6, %xmm5
        vaddsd  %xmm5, %xmm7, %xmm7
        vmovsd  %xmm7, (%rcx,%r13)
.Lskip_row1t:
        addq    $8, %rcx
        addq    $8, %rsi
        decq    %r11
        jne     .Ltcol

.Lrowdone:
        xorl    %esi, %esi              /* colpos = 0 for the next rows */
        /* Within this iteration rcx advanced by exactly one row
         * (rdi + 8*(nj%16) == 8*nj bytes); skip past the second row of
         * the finished pair as well, so rcx again points at the row0
         * of the next pair. */
        addq    %r13, %rcx
        addq    %r15, %rbx              /* advance A by two rows */
        addq    %r15, %rbx
        subq    $2, %r8
        jg      .Lrows

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
