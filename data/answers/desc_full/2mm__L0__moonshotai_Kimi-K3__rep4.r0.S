/* ------------------------------------------------------------------
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D   (at entry)
 *
 *   tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)      (ni x nj)
 *   D(i,j)   = beta*D(i,j) + sum_k tmp(i,k)*C(k,j)  (ni x nl)
 *
 * Row-major layout, no aliasing, all sizes >= 1.
 * AVX/AVX2, 4 doubles per vector; main j-loop 16-wide, then 4-wide,
 * then scalar remainder.
 * ------------------------------------------------------------------ */
    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          /* B */
    movq    64(%rsp), %r11          /* C */
    movq    72(%rsp), %rbx          /* D */

    vbroadcastsd %xmm0, %ymm0       /* alpha x4 */
    vbroadcastsd %xmm1, %ymm1       /* beta  x4 */

/* ==================================================================
 * Pass 1: tmp = alpha * A * B
 * r12=i, r13=&tmp[i*nj], r14=&A[i*nk], r15=j, rbp=k, rax=scratch
 * ================================================================== */
    xorq    %r12, %r12
.L1_i:
    cmpq    %rdi, %r12
    jge     .L1_done
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r13      /* tmp row i */
    movq    %r12, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %r14      /* A row i   */

    xorq    %r15, %r15              /* j = 0 */
.L1_j:
    movq    %rsi, %rax
    subq    %r15, %rax              /* remaining = nj - j */
    cmpq    $16, %rax
    jl      .L1_j4

    /* ---- 16 doubles at once, 4 independent accumulators ---- */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xorq    %rbp, %rbp              /* k = 0 */
    leaq    (%r10,%r15,8), %rax     /* &B[j], stride nj*8 */
.L1_k16:
    cmpq    %rdx, %rbp
    jge     .L1_k16_done
    vbroadcastsd (%r14,%rbp,8), %ymm3   /* A[i,k] */
    vmulpd  %ymm0, %ymm3, %ymm3         /* alpha*A[i,k] */
    vmovupd (%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 32(%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd 64(%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd 96(%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm7, %ymm7
    leaq    (%rax,%rsi,8), %rax
    incq    %rbp
    jmp     .L1_k16
.L1_k16_done:
    vmovupd %ymm2, (%r13,%r15,8)
    vmovupd %ymm5, 32(%r13,%r15,8)
    vmovupd %ymm6, 64(%r13,%r15,8)
    vmovupd %ymm7, 96(%r13,%r15,8)
    addq    $16, %r15
    jmp     .L1_j

.L1_j4:
    cmpq    $4, %rax
    jl      .L1_jtail
    /* ---- 4 doubles ---- */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rbp, %rbp
    leaq    (%r10,%r15,8), %rax
.L1_k4:
    cmpq    %rdx, %rbp
    jge     .L1_k4_done
    vbroadcastsd (%r14,%rbp,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd (%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    leaq    (%rax,%rsi,8), %rax
    incq    %rbp
    jmp     .L1_k4
.L1_k4_done:
    vmovupd %ymm2, (%r13,%r15,8)
    addq    $4, %r15
    jmp     .L1_j

.L1_jtail:
    cmpq    %rsi, %r15
    jge     .L1_i_next
    /* ---- scalar remainder ---- */
    vxorpd  %xmm2, %xmm2, %xmm2
    xorq    %rbp, %rbp
    leaq    (%r10,%r15,8), %rax
.L1_kt:
    cmpq    %rdx, %rbp
    jge     .L1_kt_done
    vmovsd  (%r14,%rbp,8), %xmm3    /* A[i,k] */
    vmulsd  %xmm0, %xmm3, %xmm3     /* alpha*A[i,k] */
    vmulsd  (%rax), %xmm3, %xmm3    /* * B[k,j] */
    vaddsd  %xmm3, %xmm2, %xmm2
    leaq    (%rax,%rsi,8), %rax
    incq    %rbp
    jmp     .L1_kt
.L1_kt_done:
    vmovsd  %xmm2, (%r13,%r15,8)
    incq    %r15
    jmp     .L1_jtail

.L1_i_next:
    incq    %r12
    jmp     .L1_i
.L1_done:

/* ==================================================================
 * Pass 2: D = beta*D + tmp * C
 * r12=i, r13=&D[i*nl], r14=&tmp[i*nj], r15=j, rbp=k, rax=scratch
 * ================================================================== */
    xorq    %r12, %r12
.L2_i:
    cmpq    %rdi, %r12
    jge     .L2_done
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%rbx,%rax,8), %r13     /* D row i   */
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r14      /* tmp row i */

    xorq    %r15, %r15              /* j = 0 */
.L2_j:
    movq    %rcx, %rax
    subq    %r15, %rax              /* remaining = nl - j */
    cmpq    $16, %rax
    jl      .L2_j4

    /* ---- 16 doubles ---- */
    vmovupd (%r13,%r15,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2     /* beta*D */
    vmovupd 32(%r13,%r15,8), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5
    vmovupd 64(%r13,%r15,8), %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6
    vmovupd 96(%r13,%r15,8), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    xorq    %rbp, %rbp
    leaq    (%r11,%r15,8), %rax     /* &C[j], stride nl*8 */
.L2_k16:
    cmpq    %rsi, %rbp
    jge     .L2_k16_done
    vbroadcastsd (%r14,%rbp,8), %ymm3   /* tmp[i,k] */
    vmovupd (%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 32(%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd 64(%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd 96(%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm7, %ymm7
    leaq    (%rax,%rcx,8), %rax
    incq    %rbp
    jmp     .L2_k16
.L2_k16_done:
    vmovupd %ymm2, (%r13,%r15,8)
    vmovupd %ymm5, 32(%r13,%r15,8)
    vmovupd %ymm6, 64(%r13,%r15,8)
    vmovupd %ymm7, 96(%r13,%r15,8)
    addq    $16, %r15
    jmp     .L2_j

.L2_j4:
    cmpq    $4, %rax
    jl      .L2_jtail
    /* ---- 4 doubles ---- */
    vmovupd (%r13,%r15,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    xorq    %rbp, %rbp
    leaq    (%r11,%r15,8), %rax
.L2_k4:
    cmpq    %rsi, %rbp
    jge     .L2_k4_done
    vbroadcastsd (%r14,%rbp,8), %ymm3
    vmovupd (%rax), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    leaq    (%rax,%rcx,8), %rax
    incq    %rbp
    jmp     .L2_k4
.L2_k4_done:
    vmovupd %ymm2, (%r13,%r15,8)
    addq    $4, %r15
    jmp     .L2_j

.L2_jtail:
    cmpq    %rcx, %r15
    jge     .L2_i_next
    /* ---- scalar remainder ---- */
    vmovsd  (%r13,%r15,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     /* beta*D */
    xorq    %rbp, %rbp
    leaq    (%r11,%r15,8), %rax
.L2_kt:
    cmpq    %rsi, %rbp
    jge     .L2_kt_done
    vmovsd  (%r14,%rbp,8), %xmm3    /* tmp[i,k] */
    vmulsd  (%rax), %xmm3, %xmm3    /* * C[k,j] */
    vaddsd  %xmm3, %xmm2, %xmm2
    leaq    (%rax,%rcx,8), %rax
    incq    %rbp
    jmp     .L2_kt
.L2_kt_done:
    vmovsd  %xmm2, (%r13,%r15,8)
    incq    %r15
    jmp     .L2_jtail

.L2_i_next:
    incq    %r12
    jmp     .L2_i
.L2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
