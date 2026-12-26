/* gemver: BLAS-like vector multiplication / matrix-vector update
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * Integer/pointer args: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
 * Stack: w, x, y, z
 * FP args: xmm0=alpha, xmm1=beta
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 6 pushes = 48 bytes; return address at 48(%rsp) */

        movq    56(%rsp), %r10          /* w */
        movq    64(%rsp), %r11          /* x */
        movq    72(%rsp), %r12          /* y */
        movq    80(%rsp), %r13          /* z */

        vbroadcastsd %xmm0, %ymm14      /* alpha */
        vbroadcastsd %xmm1, %ymm15      /* beta  */

        testq   %rdi, %rdi
        jle     .Ldone

/* ------------------------------------------------------------------
 * Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
        xorq    %rbx, %rbx              /* i = 0 */
        movq    %rsi, %r14              /* row pointer */
.Lp1_i:
        vbroadcastsd (%rdx,%rbx,8), %ymm2   /* u1[i] */
        vbroadcastsd (%r8,%rbx,8), %ymm3    /* u2[i] */
        xorq    %rbp, %rbp                  /* j = 0 */
        movq    %rdi, %r15
        andq    $-4, %r15
.Lp1_j4:
        cmpq    %r15, %rbp
        jge     .Lp1_jt
        vmovupd (%rcx,%rbp,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r9,%rbp,8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  (%r14,%rbp,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rbp,8)
        addq    $4, %rbp
        jmp     .Lp1_j4
.Lp1_jt:
        cmpq    %rdi, %rbp
        jge     .Lp1_jd
        vmovsd  (%rcx,%rbp,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r9,%rbp,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%r14,%rbp,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rbp,8)
        incq    %rbp
        jmp     .Lp1_jt
.Lp1_jd:
        leaq    (%r14,%rdi,8), %r14
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .Lp1_i

/* ------------------------------------------------------------------
 * Phase 2:  x[i] += beta * sum_j A[j][i]*y[j]
 *           (row-wise axpy over x: x += (beta*y[j]) * A[j][:])
 * ------------------------------------------------------------------ */
        xorq    %rbx, %rbx              /* j = 0 */
        movq    %rsi, %r14              /* row pointer */
.Lp2_j:
        vbroadcastsd (%r12,%rbx,8), %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2    /* beta*y[j] */
        xorq    %rbp, %rbp              /* i = 0 */
        movq    %rdi, %r15
        andq    $-4, %r15
.Lp2_i4:
        cmpq    %r15, %rbp
        jge     .Lp2_it
        vmovupd (%r14,%rbp,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  (%r11,%rbp,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rbp,8)
        addq    $4, %rbp
        jmp     .Lp2_i4
.Lp2_it:
        cmpq    %rdi, %rbp
        jge     .Lp2_id
        vmovsd  (%r14,%rbp,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r11,%rbp,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rbp,8)
        incq    %rbp
        jmp     .Lp2_it
.Lp2_id:
        leaq    (%r14,%rdi,8), %r14
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .Lp2_j

/* ------------------------------------------------------------------
 * Phase 3:  x[i] += z[i]
 * ------------------------------------------------------------------ */
        xorq    %rbp, %rbp
        movq    %rdi, %r15
        andq    $-4, %r15
.Lp3_4:
        cmpq    %r15, %rbp
        jge     .Lp3_t
        vmovupd (%r11,%rbp,8), %ymm4
        vaddpd  (%r13,%rbp,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rbp,8)
        addq    $4, %rbp
        jmp     .Lp3_4
.Lp3_t:
        cmpq    %rdi, %rbp
        jge     .Lp3_d
        vmovsd  (%r11,%rbp,8), %xmm4
        vaddsd  (%r13,%rbp,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rbp,8)
        incq    %rbp
        jmp     .Lp3_t
.Lp3_d:

/* ------------------------------------------------------------------
 * Phase 4:  w[i] += alpha * sum_j A[i][j]*x[j]
 * ------------------------------------------------------------------ */
        xorq    %rbx, %rbx              /* i = 0 */
        movq    %rsi, %r14              /* row pointer */
.Lp4_i:
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        xorq    %rbp, %rbp              /* j = 0 */
        movq    %rdi, %r15
        andq    $-8, %r15
.Lp4_j8:
        cmpq    %r15, %rbp
        jge     .Lp4_j4p
        vmovupd (%r14,%rbp,8), %ymm6
        vmulpd  (%r11,%rbp,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd 32(%r14,%rbp,8), %ymm7
        vmulpd  32(%r11,%rbp,8), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        addq    $8, %rbp
        jmp     .Lp4_j8
.Lp4_j4p:
        vaddpd  %ymm5, %ymm4, %ymm4
        movq    %rdi, %r15
        andq    $-4, %r15
.Lp4_j4:
        cmpq    %r15, %rbp
        jge     .Lp4_red
        vmovupd (%r14,%rbp,8), %ymm6
        vmulpd  (%r11,%rbp,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        addq    $4, %rbp
        jmp     .Lp4_j4
.Lp4_red:
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
.Lp4_t:
        cmpq    %rdi, %rbp
        jge     .Lp4_fin
        vmovsd  (%r14,%rbp,8), %xmm6
        vmulsd  (%r11,%rbp,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        incq    %rbp
        jmp     .Lp4_t
.Lp4_fin:
        vmulsd  %xmm14, %xmm4, %xmm4    /* * alpha */
        vaddsd  (%r10,%rbx,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%rbx,8)
        leaq    (%r14,%rdi,8), %r14
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .Lp4_i

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
