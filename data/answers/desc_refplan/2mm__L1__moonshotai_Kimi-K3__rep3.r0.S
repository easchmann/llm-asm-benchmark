/* mm2: tmp = alpha * A * B ; D = beta * D + tmp * C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   B, C, D on stack (after 6 pushes: 56/64/72(%rsp))
 */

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

    movq    56(%rsp), %r10          /* r10 = B */
    movq    64(%rsp), %r11          /* r11 = C */
    movq    72(%rsp), %r12          /* r12 = D */

    vbroadcastsd %xmm1, %ymm3       /* ymm3 = beta in all lanes */
    vxorpd  %ymm7, %ymm7, %ymm7     /* ymm7 = 0 */

    /* ----------------------------------------------------------------
       Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
       rbx = i, r13 = &tmp[i][0], r14 = &A[i][0],
       rbp = k, r15 = &B[k][0], rax = j, r9 = nj & -4
       ---------------------------------------------------------------- */
    movq    %r9, %r14               /* r14 = &A[0][0] */
    movq    %rsi, %r9
    andq    $-4, %r9                /* nj rounded down to multiple of 4 */
    movq    %r8, %r13               /* r13 = &tmp[0][0] */
    xorl    %ebx, %ebx              /* i = 0 */

.Lp1_i:
    /* zero the tmp row (tmp contents are undefined) */
    xorl    %eax, %eax              /* j = 0 */
.Lp1_zero_vec:
    cmpq    %r9, %rax
    jae     .Lp1_zero_scalar
    vmovupd %ymm7, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
    cmpq    %rsi, %rax
    jae     .Lp1_kinit
    movq    $0, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lp1_zero_scalar

.Lp1_kinit:
    xorl    %ebp, %ebp              /* k = 0 */
    movq    %r10, %r15              /* r15 = &B[0][0] */
.Lp1_k:
    cmpq    %rdx, %rbp
    jae     .Lp1_inext
    vmovsd  (%r14,%rbp,8), %xmm2    /* A[i][k] */
    vmulsd  %xmm0, %xmm2, %xmm2     /* s = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax              /* j = 0 */
.Lp1_jvec:
    cmpq    %r9, %rax
    jae     .Lp1_jscalar
    vmovupd (%r15,%rax,8), %ymm4    /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_jvec
.Lp1_jscalar:
    cmpq    %rsi, %rax
    jae     .Lp1_knext
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lp1_jscalar
.Lp1_knext:
    addq    $1, %rbp
    leaq    (%r15,%rsi,8), %r15     /* advance B by one row (nj) */
    jmp     .Lp1_k

.Lp1_inext:
    addq    $1, %rbx
    leaq    (%r13,%rsi,8), %r13     /* advance tmp by one row (nj) */
    leaq    (%r14,%rdx,8), %r14     /* advance A by one row (nk) */
    cmpq    %rdi, %rbx
    jb      .Lp1_i

    /* ----------------------------------------------------------------
       Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
       rbx = i, r13 = &tmp[i][0], r14 = &D[i][0],
       rbp = j, r15 = &C[j][0], rax = l, r9 = nl & -4
       ---------------------------------------------------------------- */
    movq    %rcx, %r9
    andq    $-4, %r9                /* nl rounded down to multiple of 4 */
    movq    %r8, %r13               /* r13 = &tmp[0][0] */
    movq    %r12, %r14              /* r14 = &D[0][0] */
    xorl    %ebx, %ebx              /* i = 0 */

.Lp2_i:
    /* scale the D row by beta */
    xorl    %eax, %eax              /* l = 0 */
.Lp2_scale_vec:
    cmpq    %r9, %rax
    jae     .Lp2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq    %rcx, %rax
    jae     .Lp2_jinit
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    addq    $1, %rax
    jmp     .Lp2_scale_scalar

.Lp2_jinit:
    xorl    %ebp, %ebp              /* j = 0 */
    movq    %r11, %r15              /* r15 = &C[0][0] */
.Lp2_j:
    cmpq    %rsi, %rbp
    jae     .Lp2_inext
    vbroadcastsd (%r13,%rbp,8), %ymm2   /* tmp[i][j] in all lanes */
    xorl    %eax, %eax              /* l = 0 */
.Lp2_lvec:
    cmpq    %r9, %rax
    jae     .Lp2_lscalar
    vmovupd (%r15,%rax,8), %ymm4    /* C[j][l..l+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_lvec
.Lp2_lscalar:
    cmpq    %rcx, %rax
    jae     .Lp2_jnext
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    addq    $1, %rax
    jmp     .Lp2_lscalar
.Lp2_jnext:
    addq    $1, %rbp
    leaq    (%r15,%rcx,8), %r15     /* advance C by one row (nl) */
    jmp     .Lp2_j

.Lp2_inext:
    addq    $1, %rbx
    leaq    (%r13,%rsi,8), %r13     /* advance tmp by one row (nj) */
    leaq    (%r14,%rcx,8), %r14     /* advance D by one row (nl) */
    cmpq    %rdi, %rbx
    jb      .Lp2_i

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
