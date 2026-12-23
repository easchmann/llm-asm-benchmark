/* gemver: x86-64 AT&T syntax, SSE2/AVX/AVX2 (no AVX-512, no FMA)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * Register mapping on entry:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
 *   rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z
 */

    .text
    .globl  gemver
    .type   gemver,@function
    .p2align 4
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* w */
    movq    64(%rsp), %r11          /* x */
    movq    72(%rsp), %rbx          /* y */
    movq    80(%rsp), %r12          /* z */

    vbroadcastsd %xmm0, %ymm15      /* alpha */
    vbroadcastsd %xmm1, %ymm14      /* beta  */

    movq    %rdi, %rbp
    andq    $-8, %rbp               /* n8 = n & ~7 */
    movq    %rdi, %r15
    andq    $-4, %r15               /* n4 = n & ~3 */

    testq   %rdi, %rdi
    jle     .Ldone

/* ------------------------------------------------------------------ *
 * Fused loop 1 + loop 2:
 *   for i: row = A + i*n
 *          row[j] += u1[i]*v1[j] + u2[i]*v2[j]
 *          x[j]   += beta*row[j]*y[i]
 * (loop 2 is the original j-outer/i-inner traversal, so the summation
 *  order into x[] is unchanged)
 * ------------------------------------------------------------------ */
    xorq    %r13, %r13              /* i */
    movq    %rsi, %r14              /* row ptr */
    .p2align 4
.Lf_i:
    vbroadcastsd (%rdx,%r13,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%r13,8),  %ymm1   /* u2[i] */
    vbroadcastsd (%rbx,%r13,8), %ymm13  /* y[i]  */
    xorq    %rax, %rax
    cmpq    %rbp, %rax
    jge     .Lf_4
    .p2align 4
.Lf_8:
    vmulpd  (%rcx,%rax,8), %ymm0, %ymm2
    vmulpd  (%r9,%rax,8),  %ymm1, %ymm3
    vaddpd  (%r14,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    vmulpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2
    vaddpd  (%r11,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    vmulpd  32(%rcx,%rax,8), %ymm0, %ymm4
    vmulpd  32(%r9,%rax,8),  %ymm1, %ymm5
    vaddpd  32(%r14,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, 32(%r14,%rax,8)
    vmulpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm13, %ymm4, %ymm4
    vaddpd  32(%r11,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, 32(%r11,%rax,8)

    addq    $8, %rax
    cmpq    %rbp, %rax
    jl      .Lf_8
.Lf_4:
    cmpq    %r15, %rax
    jge     .Lf_1
    vmulpd  (%rcx,%rax,8), %ymm0, %ymm2
    vmulpd  (%r9,%rax,8),  %ymm1, %ymm3
    vaddpd  (%r14,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    vmulpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2
    vaddpd  (%r11,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
.Lf_1:
    cmpq    %rdi, %rax
    jge     .Lf_next
    .p2align 4
.Lf_1loop:
    vmulsd  (%rcx,%rax,8), %xmm0, %xmm2
    vmulsd  (%r9,%rax,8),  %xmm1, %xmm3
    vaddsd  (%r14,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  (%r11,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lf_1loop
.Lf_next:
    leaq    (%r14,%rdi,8), %r14
    incq    %r13
    cmpq    %rdi, %r13
    jl      .Lf_i

/* ------------------------------------------------------------------ *
 * Loop 3:  x[i] += z[i]
 * ------------------------------------------------------------------ */
    xorq    %rax, %rax
    cmpq    %r15, %rax
    jge     .L3_1
    .p2align 4
.L3_4:
    vmovupd (%r11,%rax,8), %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .L3_4
.L3_1:
    cmpq    %rdi, %rax
    jge     .L4start
    .p2align 4
.L3_1loop:
    vmovsd  (%r11,%rax,8), %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L3_1loop

/* ------------------------------------------------------------------ *
 * Loop 4:  w[i] += sum_j alpha*A[i*n+j]*x[j]
 * ------------------------------------------------------------------ */
.L4start:
    xorq    %r13, %r13              /* i */
    movq    %rsi, %r14              /* row ptr */
    .p2align 4
.L4_i:
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm6, %ymm6, %ymm6
    xorq    %rax, %rax
    cmpq    %rbp, %rax
    jge     .L4_4
    .p2align 4
.L4_8:
    vmulpd  (%r14,%rax,8), %ymm15, %ymm2
    vmulpd  (%r11,%rax,8), %ymm2,  %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  32(%r14,%rax,8), %ymm15, %ymm3
    vmulpd  32(%r11,%rax,8), %ymm3,  %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    addq    $8, %rax
    cmpq    %rbp, %rax
    jl      .L4_8
.L4_4:
    vaddpd  %ymm6, %ymm4, %ymm4
    cmpq    %r15, %rax
    jge     .L4_red
    vmulpd  (%r14,%rax,8), %ymm15, %ymm2
    vmulpd  (%r11,%rax,8), %ymm2,  %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rax
.L4_red:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    cmpq    %rdi, %rax
    jge     .L4_store
    .p2align 4
.L4_1:
    vmulsd  (%r14,%rax,8), %xmm15, %xmm2
    vmulsd  (%r11,%rax,8), %xmm2,  %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L4_1
.L4_store:
    vaddsd  (%r10,%r13,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%r13,8)
    leaq    (%r14,%rdi,8), %r14
    incq    %r13
    cmpq    %rdi, %r13
    jl      .L4_i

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
