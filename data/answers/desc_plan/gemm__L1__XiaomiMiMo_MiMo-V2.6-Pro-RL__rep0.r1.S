/*
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * A : ni x nk, B : nk x nj, C : ni x nj, all row-major.
 * C <- beta * C + alpha * A * B   (accumulated in k order 0..nk-1)
 *
 * System V AMD64:
 *   ni=rdi  nj=rsi  nk=rdx  alpha=xmm0  beta=xmm1  C=rcx  A=r8  B=r9
 *
 * Uses only AVX/AVX2 (no AVX-512, no FMA, so multiply and add keep the
 * rounding of a plain double-precision reference). All accesses to C, A and
 * B are unaligned-safe (vmovupd / vmovsd).
 *
 * Note on syntax: for VEX 3-operand arithmetic the AT&T form is
 *     vaddpd  mem, src, dst     (= Intel: vaddpd dst, src, mem)
 * i.e. a memory operand goes in the FIRST position when one source is memory.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi  = ni  (remaining rows)
           r12  = nj  (C/B row stride in elements)
           r13  = nk  (A row stride in elements, k count)
           rbx  = &C[i][0] , r14 = &A[i][0] , r15 = &B[0][0] */
        movq    %rsi, %r12
        movq    %rdx, %r13
        movq    %rcx, %rbx
        movq    %r8,  %r14
        movq    %r9,  %r15

        vbroadcastsd %xmm1, %ymm7          /* ymm7 = 4 x beta        */

        testq   %rdi, %rdi
        jz      .Ldone

/* ============================ row loop i ============================ */
.Lrow:

/* ---------- phase 1: C row = beta * C row ---------- */
        movq    %rbx, %rax                  /* pC = &C[i][0]        */
        movq    %r12, %rdx
        shrq    $3, %rdx                    /* # of 8-wide blocks   */
        testq   %rdx, %rdx
        jz      .Lbeta_vec_done
.Lbeta_vec:
        vmulpd  (%rax), %ymm7, %ymm3
        vmulpd  32(%rax), %ymm7, %ymm4
        vmovupd %ymm3, (%rax)
        vmovupd %ymm4, 32(%rax)
        addq    $64, %rax
        decq    %rdx
        jnz     .Lbeta_vec
.Lbeta_vec_done:
        testl   $4, %r12d                   /* 4-wide tile left?    */
        jz      .Lbeta_tile_done
        vmulpd  (%rax), %ymm7, %ymm3
        vmovupd %ymm3, (%rax)
        addq    $32, %rax
.Lbeta_tile_done:
        movq    %r12, %rdx
        andq    $3, %rdx                    /* scalar tail count    */
        testq   %rdx, %rdx
        jz      .Lbeta_tail_done
.Lbeta_tail:
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm3, %xmm1, %xmm3         /* beta * C[i][j]       */
        vmovsd  %xmm3, (%rax)
        addq    $8, %rax
        decq    %rdx
        jnz     .Lbeta_tail
.Lbeta_tail_done:

/* ---------- phase 2: C row += alpha * A[i][k] * B row k ---------- */
        movq    %r13, %r10                  /* k counter = nk       */
        movq    %r14, %r11                  /* r11 = &A[i][k]       */
        movq    %r15, %r9                   /* r9  = &B[k][0]       */
        testq   %r10, %r10
        jz      .Lk_done
.Lk:
        vmulsd  (%r11), %xmm0, %xmm2        /* s = alpha * A[i][k]  */
        vbroadcastsd %xmm2, %ymm6           /* ymm6 = 4 x s         */

        movq    %rbx, %rax                  /* pC = &C[i][0]        */
        movq    %r9,  %rcx                  /* pB = &B[k][0]        */
        movq    %r12, %rdx
        shrq    $3, %rdx
        testq   %rdx, %rdx
        jz      .Lacc_vec_done
.Lacc_vec:
        vmulpd  (%rcx), %ymm6, %ymm3        /* s * B[k][j..j+3]     */
        vmulpd  32(%rcx), %ymm6, %ymm4
        vaddpd  (%rax), %ymm3, %ymm3        /* + C[i][j..j+3]       */
        vaddpd  32(%rax), %ymm4, %ymm4
        vmovupd %ymm3, (%rax)
        vmovupd %ymm4, 32(%rax)
        addq    $64, %rax
        addq    $64, %rcx
        decq    %rdx
        jnz     .Lacc_vec
.Lacc_vec_done:
        testl   $4, %r12d
        jz      .Lacc_tile_done
        vmulpd  (%rcx), %ymm6, %ymm3
        vaddpd  (%rax), %ymm3, %ymm3
        vmovupd %ymm3, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
.Lacc_tile_done:
        movq    %r12, %rdx
        andq    $3, %rdx
        testq   %rdx, %rdx
        jz      .Lacc_tail_done
.Lacc_tail:
        vmulsd  (%rcx), %xmm2, %xmm3        /* t = s * B[k][j]      */
        vmovsd  (%rax), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4         /* C[i][j] + t          */
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lacc_tail
.Lacc_tail_done:
        addq    $8, %r11                    /* next A[i][k]         */
        leaq    (%r9,%r12,8), %r9           /* next row of B        */
        decq    %r10
        jnz     .Lk
.Lk_done:

        leaq    (%rbx,%r12,8), %rbx         /* next row of C        */
        leaq    (%r14,%r13,8), %r14         /* next row of A        */
        decq    %rdi
        jnz     .Lrow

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
