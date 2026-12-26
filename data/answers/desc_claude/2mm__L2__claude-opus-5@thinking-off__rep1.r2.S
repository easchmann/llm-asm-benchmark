/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   D = alpha*A*B*C + beta*D

   System V AMD64 argument assignment:
     INTEGER class args in order: ni, nj, nk, nl, tmp, A, B, C, D
         rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
         B, C, D spill to the stack.
     SSE class args: xmm0=alpha, xmm1=beta
   After  pushq %rbp; movq %rsp,%rbp :
         16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D

   (Previous version wrongly assumed tmp/A were also on the stack,
    reading B as tmp and C as A, hence clobbering the inputs.)

   Strategy: two rank-1-update (axpy) passes with unit-stride inner loops.
     Pass 1: tmp[i][:] = sum_k (alpha*A[i][k]) * B[k][:]
     Pass 2: D[i][:]   = beta*D[i][:] + sum_j tmp[i][j] * C[j][:]
   AVX only (vmulpd/vaddpd); no FMA, no AVX-512.
*/

        .text
        .globl  mm2
        .type   mm2, @function

/* local slot map (relative to %rbp; below the 5 pushed regs at -8..-40) */
        .set    L_NI,   -48
        .set    L_NJ,   -56
        .set    L_NK,   -64
        .set    L_NL,   -72
        .set    L_ALPHA,-80
        .set    L_BETA, -88
        .set    L_TMP,  -96
        .set    L_A,    -104
        .set    L_B,    -112
        .set    L_C,    -120
        .set    L_D,    -128
        .set    L_SJ8,  -136          /* nj*8 */
        .set    L_SL8,  -144          /* nl*8 */

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                  /* -8(%rbp)  */
        pushq   %r12                  /* -16(%rbp) */
        pushq   %r13                  /* -24(%rbp) */
        pushq   %r14                  /* -32(%rbp) */
        pushq   %r15                  /* -40(%rbp) */
        subq    $160, %rsp            /* locals at -48(%rbp) .. -200(%rbp) */

/* ---- save all parameters into the local frame ---- */
        movq    %rdi, L_NI(%rbp)
        movq    %rsi, L_NJ(%rbp)
        movq    %rdx, L_NK(%rbp)
        movq    %rcx, L_NL(%rbp)
        movq    %r8,  L_TMP(%rbp)             /* tmp: 5th INTEGER arg */
        movq    %r9,  L_A(%rbp)               /* A:   6th INTEGER arg */
        vmovsd  %xmm0, L_ALPHA(%rbp)
        vmovsd  %xmm1, L_BETA(%rbp)

        movq    16(%rbp), %rax                /* B */
        movq    %rax, L_B(%rbp)
        movq    24(%rbp), %rax                /* C */
        movq    %rax, L_C(%rbp)
        movq    32(%rbp), %rax                /* D */
        movq    %rax, L_D(%rbp)

        /* byte strides */
        movq    L_NJ(%rbp), %rax
        shlq    $3, %rax
        movq    %rax, L_SJ8(%rbp)
        movq    L_NL(%rbp), %rax
        shlq    $3, %rax
        movq    %rax, L_SL8(%rbp)

/* ====================================================================
   PASS 1:   tmp (ni x nj) = alpha * A * B
   ==================================================================== */
        xorq    %r12, %r12                      /* i */
.LP1I:
        cmpq    L_NI(%rbp), %r12
        jge     .LP1END

        /* rbx = &tmp[i][0] = tmp + i*nj*8 */
        movq    %r12, %rax
        imulq   L_SJ8(%rbp), %rax
        addq    L_TMP(%rbp), %rax
        movq    %rax, %rbx

        /* ---- zero the tmp row ---- */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    L_NJ(%rbp), %rcx
        movq    %rbx, %rdi
.LP1Z8:
        cmpq    $8, %rcx
        jl      .LP1Z4
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        addq    $64, %rdi
        subq    $8, %rcx
        jmp     .LP1Z8
.LP1Z4:
        cmpq    $4, %rcx
        jl      .LP1Z1
        vmovupd %ymm1, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .LP1Z4
.LP1Z1:
        testq   %rcx, %rcx
        jle     .LP1ZD
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     .LP1Z1
.LP1ZD:

        /* r13 = &A[i][0] = A + i*nk*8 */
        movq    %r12, %rax
        imulq   L_NK(%rbp), %rax
        shlq    $3, %rax
        addq    L_A(%rbp), %rax
        movq    %rax, %r13

        movq    L_B(%rbp), %r14         /* r14 = &B[k][0], k=0 */
        xorq    %r15, %r15              /* k */

.LP1K:
        cmpq    L_NK(%rbp), %r15
        jge     .LP1KD

        /* ymm15 = broadcast( alpha * A[i][k] ) */
        vmovsd  L_ALPHA(%rbp), %xmm2
        vmulsd  (%r13), %xmm2, %xmm2
        vbroadcastsd %xmm2, %ymm15

        movq    L_NJ(%rbp), %rcx        /* j counter */
        movq    %rbx, %rdi              /* tmp row   */
        movq    %r14, %rsi              /* B row     */

.LP1J16:
        cmpq    $16, %rcx
        jl      .LP1J8
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm2
        vmovupd 64(%rsi), %ymm4
        vmovupd 96(%rsi), %ymm6
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm6, %ymm6
        vmovupd (%rdi), %ymm1
        vmovupd 32(%rdi), %ymm3
        vmovupd 64(%rdi), %ymm5
        vmovupd 96(%rdi), %ymm7
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm3, 32(%rdi)
        vmovupd %ymm5, 64(%rdi)
        vmovupd %ymm7, 96(%rdi)
        addq    $128, %rsi
        addq    $128, %rdi
        subq    $16, %rcx
        jmp     .LP1J16

.LP1J8:
        cmpq    $8, %rcx
        jl      .LP1J4
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%rdi), %ymm1
        vmovupd 32(%rdi), %ymm3
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm3, 32(%rdi)
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %rcx
        jmp     .LP1J8

.LP1J4:
        cmpq    $4, %rcx
        jl      .LP1J1
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd (%rdi), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .LP1J4

.LP1J1:
        testq   %rcx, %rcx
        jle     .LP1JD
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  (%rdi), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jmp     .LP1J1
.LP1JD:

        addq    $8, %r13                /* next A element in row i */
        addq    L_SJ8(%rbp), %r14       /* next B row (nj*8 bytes)  */
        incq    %r15
        jmp     .LP1K
.LP1KD:
        incq    %r12
        jmp     .LP1I
.LP1END:

/* ====================================================================
   PASS 2:   D (ni x nl) = tmp * C + beta * D
   ==================================================================== */
        xorq    %r12, %r12                      /* i */
.LP2I:
        cmpq    L_NI(%rbp), %r12
        jge     .LP2END

        /* rbx = &D[i][0] = D + i*nl*8 */
        movq    %r12, %rax
        imulq   L_SL8(%rbp), %rax
        addq    L_D(%rbp), %rax
        movq    %rax, %rbx

        /* ---- D[i][:] *= beta ---- */
        vbroadcastsd L_BETA(%rbp), %ymm14
        movq    L_NL(%rbp), %rcx
        movq    %rbx, %rdi
.LP2B8:
        cmpq    $8, %rcx
        jl      .LP2B4
        vmovupd (%rdi), %ymm0
        vmovupd 32(%rdi), %ymm1
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        addq    $64, %rdi
        subq    $8, %rcx
        jmp     .LP2B8
.LP2B4:
        cmpq    $4, %rcx
        jl      .LP2B1
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .LP2B4
.LP2B1:
        testq   %rcx, %rcx
        jle     .LP2BD
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     .LP2B1
.LP2BD:

        /* r13 = &tmp[i][0] */
        movq    %r12, %rax
        imulq   L_SJ8(%rbp), %rax
        addq    L_TMP(%rbp), %rax
        movq    %rax, %r13

        movq    L_C(%rbp), %r14         /* r14 = &C[j][0], j=0 */
        xorq    %r15, %r15              /* j */

.LP2J:
        cmpq    L_NJ(%rbp), %r15
        jge     .LP2JD

        vbroadcastsd (%r13), %ymm15     /* tmp[i][j] */

        movq    L_NL(%rbp), %rcx        /* l counter */
        movq    %rbx, %rdi              /* D row     */
        movq    %r14, %rsi              /* C row     */

.LP2L16:
        cmpq    $16, %rcx
        jl      .LP2L8
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm2
        vmovupd 64(%rsi), %ymm4
        vmovupd 96(%rsi), %ymm6
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm6, %ymm6
        vmovupd (%rdi), %ymm1
        vmovupd 32(%rdi), %ymm3
        vmovupd 64(%rdi), %ymm5
        vmovupd 96(%rdi), %ymm7
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm3, 32(%rdi)
        vmovupd %ymm5, 64(%rdi)
        vmovupd %ymm7, 96(%rdi)
        addq    $128, %rsi
        addq    $128, %rdi
        subq    $16, %rcx
        jmp     .LP2L16

.LP2L8:
        cmpq    $8, %rcx
        jl      .LP2L4
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%rdi), %ymm1
        vmovupd 32(%rdi), %ymm3
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm3, 32(%rdi)
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %rcx
        jmp     .LP2L8

.LP2L4:
        cmpq    $4, %rcx
        jl      .LP2L1
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd (%rdi), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .LP2L4

.LP2L1:
        testq   %rcx, %rcx
        jle     .LP2LD
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  (%rdi), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jmp     .LP2L1
.LP2LD:

        addq    $8, %r13                /* next tmp[i][j] */
        addq    L_SL8(%rbp), %r14       /* next C row (nl*8 bytes) */
        incq    %r15
        jmp     .LP2J
.LP2JD:
        incq    %r12
        jmp     .LP2I
.LP2END:

        vzeroupper
        addq    $160, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
