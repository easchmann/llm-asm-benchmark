/* mm2: D = alpha*A*B*C + beta*D
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * rdi=ni  rsi=nj  rdx=nk  rcx=nl
 * xmm0=alpha  xmm1=beta
 * r8=tmp  r9=A   8(%rsp)=B  16(%rsp)=C  24(%rsp)=D   (at entry)
 *
 * Step 1: tmp(ni x nj) = alpha * A(ni x nk) * B(nk x nj)
 * Step 2: D(ni x nl)   = tmp * C(nj x nl) + beta * D
 *
 * Both steps are built from row-wise AXPY kernels over contiguous
 * memory (SSE2/AVX/AVX2 only, no FMA, no AVX-512).
 */

    .text
    .globl  mm2
    .type   mm2, @function
    .align  16
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp
    /* entry 8(%rsp) is now at 8 + 48 + 112 = 168(%rsp) */

    movq    %rdi, 0(%rsp)           /* ni  */
    movq    %rsi, 8(%rsp)           /* nj  */
    movq    %rdx, 16(%rsp)          /* nk  */
    movq    %rcx, 24(%rsp)          /* nl  */
    movq    %r8,  32(%rsp)          /* tmp */
    movq    %r9,  40(%rsp)          /* A   */
    movq    168(%rsp), %rax
    movq    %rax, 48(%rsp)          /* B   */
    movq    176(%rsp), %rax
    movq    %rax, 56(%rsp)          /* C   */
    movq    184(%rsp), %rax
    movq    %rax, 64(%rsp)          /* D   */

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 72(%rsp)          /* nj*8 */
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, 80(%rsp)          /* nl*8 */
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, 88(%rsp)          /* nk*8 */

    vmovapd %xmm0, %xmm12           /* alpha (scalar)    */
    vbroadcastsd %xmm1, %ymm11      /* beta  (broadcast) */

    cmpq    $0, 0(%rsp)
    jle     .Ldone

/* ---------------------------------------------------------------- */
/* Phase 1:  tmp[i][*] = alpha * sum_k A[i][k] * B[k][*]            */
/* ---------------------------------------------------------------- */
    movq    32(%rsp), %r12          /* tmp row pointer */
    movq    40(%rsp), %r13          /* A row pointer   */
    movq    0(%rsp),  %rbp          /* i counter       */

.LP1_i:
    /* ---- zero tmp row (nj doubles) ---- */
    movq    8(%rsp), %rcx
    movq    %r12, %rdi
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %rdx
    shrq    $2, %rdx
    jz      .LP1_zt
.LP1_z4:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     .LP1_z4
.LP1_zt:
    andq    $3, %rcx
    jz      .LP1_zdone
.LP1_z1:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .LP1_z1
.LP1_zdone:

    cmpq    $0, 16(%rsp)
    jle     .LP1_inext

    movq    16(%rsp), %r15          /* k counter        */
    movq    48(%rsp), %r14          /* B row pointer    */
    movq    %r13, %rbx              /* &A[i][k]         */

.LP1_k:
    vmovsd  (%rbx), %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0    /* s = alpha*A[i][k] */
    vbroadcastsd %xmm0, %ymm13

    /* AXPY: tmp_row += s * B_row, nj elements */
    movq    %r12, %rdi
    movq    %r14, %rsi
    movq    8(%rsp), %rcx
    testq   %rcx, %rcx
    jle     .LA1_done

    movq    %rcx, %rdx
    shrq    $3, %rdx
    jz      .LA1_r4
.LA1_l8:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm13, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm1, %ymm1
    vaddpd  (%rdi), %ymm0, %ymm0
    vaddpd  32(%rdi), %ymm1, %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rdx
    jnz     .LA1_l8
.LA1_r4:
    testb   $4, %cl
    jz      .LA1_r1
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
.LA1_r1:
    andq    $3, %rcx
    jz      .LA1_done
.LA1_l1:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .LA1_l1
.LA1_done:

    addq    72(%rsp), %r14          /* B += nj  */
    addq    $8, %rbx                /* ++k      */
    decq    %r15
    jnz     .LP1_k

.LP1_inext:
    addq    72(%rsp), %r12          /* tmp += nj */
    addq    88(%rsp), %r13          /* A   += nk */
    decq    %rbp
    jnz     .LP1_i

/* ---------------------------------------------------------------- */
/* Phase 2:  D[i][*] = beta*D[i][*] + sum_j tmp[i][j] * C[j][*]     */
/* ---------------------------------------------------------------- */
    movq    64(%rsp), %r12          /* D row pointer   */
    movq    32(%rsp), %r13          /* tmp row pointer */
    movq    0(%rsp),  %rbp          /* i counter       */

.LP2_i:
    /* ---- D row *= beta (nl doubles) ---- */
    movq    24(%rsp), %rcx
    movq    %r12, %rdi
    movq    %rcx, %rdx
    shrq    $2, %rdx
    jz      .LP2_st
.LP2_s4:
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     .LP2_s4
.LP2_st:
    andq    $3, %rcx
    jz      .LP2_sdone
.LP2_s1:
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .LP2_s1
.LP2_sdone:

    cmpq    $0, 8(%rsp)
    jle     .LP2_inext

    movq    8(%rsp),  %r15          /* j counter     */
    movq    56(%rsp), %r14          /* C row pointer */
    movq    %r13, %rbx              /* &tmp[i][j]    */

.LP2_j:
    vbroadcastsd (%rbx), %ymm13     /* s = tmp[i][j] */

    /* AXPY: D_row += s * C_row, nl elements */
    movq    %r12, %rdi
    movq    %r14, %rsi
    movq    24(%rsp), %rcx
    testq   %rcx, %rcx
    jle     .LA2_done

    movq    %rcx, %rdx
    shrq    $3, %rdx
    jz      .LA2_r4
.LA2_l8:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm13, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm1, %ymm1
    vaddpd  (%rdi), %ymm0, %ymm0
    vaddpd  32(%rdi), %ymm1, %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rdx
    jnz     .LA2_l8
.LA2_r4:
    testb   $4, %cl
    jz      .LA2_r1
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
.LA2_r1:
    andq    $3, %rcx
    jz      .LA2_done
.LA2_l1:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .LA2_l1
.LA2_done:

    addq    80(%rsp), %r14          /* C += nl  */
    addq    $8, %rbx                /* ++j      */
    decq    %r15
    jnz     .LP2_j

.LP2_inext:
    addq    80(%rsp), %r12          /* D   += nl */
    addq    72(%rsp), %r13          /* tmp += nj */
    decq    %rbp
    jnz     .LP2_i

.Ldone:
    vzeroupper
    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
