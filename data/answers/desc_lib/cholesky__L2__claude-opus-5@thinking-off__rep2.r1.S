/* Cholesky factorization: A = L*L^T, lower triangle, in-place.
 *
 *   long cholesky(long n, double *A)      rdi = n, rsi = A
 *
 * Cholesky-Crout (column by column); only A_ij with i >= j is read.
 *
 *   for j in 0..n-1:
 *       d = A[j][j] - sum over k<j of A[j][k]^2
 *       if (d <= 0) return j+1
 *       A[j][j] = sqrt(d)
 *       for i in j+1..n-1:
 *           A[i][j] = (A[i][j] - sum over k<j of A[i][k]*A[j][k]) / A[j][j]
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text

/* horizontal reduction of a ymm accumulator into a scalar accumulator */
    .macro RED ymmr, xmmr, sacc
    vextractf128 $1, \ymmr, %xmm0
    vaddpd      %xmm0, \xmmr, \xmmr
    vunpckhpd   \xmmr, \xmmr, %xmm0
    vaddsd      %xmm0, \xmmr, \xmmr
    vaddsd      \xmmr, \sacc, \sacc
    .endm

/* A[i][j] = (A[i][j] - sacc) / L[j][j]   (pointer = &A[i*n], xmm15 = L[j][j]) */
    .macro STORE ptr, sacc
    vmovsd      (\ptr,%r8,8), %xmm0
    vsubsd      \sacc, %xmm0, %xmm0
    vdivsd      %xmm15, %xmm0, %xmm0
    vmovsd      %xmm0, (\ptr,%r8,8)
    .endm

    .globl cholesky
    .type cholesky, @function
cholesky:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r9
    shlq    $3, %r9                 /* row stride in bytes = 8*n */
    xorq    %r8, %r8                /* j = 0 */
    movq    %rsi, %r10              /* &A[j*n] */

.Louter:
    cmpq    %rdi, %r8
    jge     .Lsuccess

/* ---------------- diagonal element ---------------- */
    vxorpd  %xmm1, %xmm1, %xmm1     /* scalar accumulator */
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    xorq    %rdx, %rdx               /* k = 0 */
    movq    %r8, %r12
    andq    $-8, %r12
    jz      .Ldiag4

    .p2align 4
.Ldiag8:
    vmovupd (%r10,%rdx,8), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 32(%r10,%rdx,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $8, %rdx
    cmpq    %r12, %rdx
    jb      .Ldiag8

.Ldiag4:
    movq    %r8, %r12
    andq    $-4, %r12
    cmpq    %r12, %rdx
    jae     .Ldiag_tail
    vmovupd (%r10,%rdx,8), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $4, %rdx

.Ldiag_tail:
    cmpq    %r8, %rdx
    jae     .Ldiag_reduce
.Ldiag_tail_loop:
    vmovsd  (%r10,%rdx,8), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jb      .Ldiag_tail_loop

.Ldiag_reduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    RED     %ymm2, %xmm2, %xmm1

    vmovsd  (%r10,%r8,8), %xmm0     /* A[j][j] */
    vsubsd  %xmm1, %xmm0, %xmm0     /* d */
    vxorpd  %xmm4, %xmm4, %xmm4
    vucomisd %xmm4, %xmm0
    jbe     .Lfail                  /* d <= 0 or NaN */
    vsqrtsd %xmm0, %xmm0, %xmm15    /* L[j][j] */
    vmovsd  %xmm15, (%r10,%r8,8)

/* ---------------- column below the diagonal ---------------- */
    leaq    1(%r8), %r11            /* i = j+1 */
    leaq    (%r10,%r9), %rcx        /* &A[i*n] */

.Lrow4_check:
    leaq    3(%r11), %rax
    cmpq    %rdi, %rax
    jge     .Lrow1_check

    leaq    (%rcx,%r9), %r13
    leaq    (%r13,%r9), %r14
    leaq    (%r14,%r9), %r15

    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9

    xorq    %rdx, %rdx
    movq    %r8, %r12
    andq    $-4, %r12
    jz      .Lq_tail

    .p2align 4
.Lq_vec:
    vmovupd (%r10,%rdx,8), %ymm0
    vmovupd (%rcx,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r13,%rdx,8), %ymm10
    vmulpd  %ymm0, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3
    vmovupd (%r14,%rdx,8), %ymm11
    vmulpd  %ymm0, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm4, %ymm4
    vmovupd (%r15,%rdx,8), %ymm12
    vmulpd  %ymm0, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm5, %ymm5
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jb      .Lq_vec

.Lq_tail:
    cmpq    %r8, %rdx
    jae     .Lq_reduce
.Lq_tail_loop:
    vmovsd  (%r10,%rdx,8), %xmm0
    vmovsd  (%rcx,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6
    vmovsd  (%r13,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    vmovsd  (%r14,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8
    vmovsd  (%r15,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm9, %xmm9
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jb      .Lq_tail_loop

.Lq_reduce:
    RED     %ymm2, %xmm2, %xmm6
    RED     %ymm3, %xmm3, %xmm7
    RED     %ymm4, %xmm4, %xmm8
    RED     %ymm5, %xmm5, %xmm9

    STORE   %rcx, %xmm6
    STORE   %r13, %xmm7
    STORE   %r14, %xmm8
    STORE   %r15, %xmm9

    addq    $4, %r11
    leaq    (%r15,%r9), %rcx
    jmp     .Lrow4_check

.Lrow1_check:
    cmpq    %rdi, %r11
    jge     .Lcol_done

    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm6, %xmm6, %xmm6
    xorq    %rdx, %rdx
    movq    %r8, %r12
    andq    $-8, %r12
    jz      .Ls4

    .p2align 4
.Ls8:
    vmovupd (%r10,%rdx,8), %ymm0
    vmovupd (%rcx,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd 32(%r10,%rdx,8), %ymm4
    vmovupd 32(%rcx,%rdx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $8, %rdx
    cmpq    %r12, %rdx
    jb      .Ls8

.Ls4:
    movq    %r8, %r12
    andq    $-4, %r12
    cmpq    %r12, %rdx
    jae     .Ls_tail
    vmovupd (%r10,%rdx,8), %ymm0
    vmovupd (%rcx,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    addq    $4, %rdx

.Ls_tail:
    cmpq    %r8, %rdx
    jae     .Ls_reduce
.Ls_tail_loop:
    vmovsd  (%r10,%rdx,8), %xmm0
    vmovsd  (%rcx,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jb      .Ls_tail_loop

.Ls_reduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    RED     %ymm2, %xmm2, %xmm6
    STORE   %rcx, %xmm6

    addq    $1, %r11
    addq    %r9, %rcx
    jmp     .Lrow1_check

.Lcol_done:
    addq    $1, %r8
    addq    %r9, %r10
    jmp     .Louter

.Lsuccess:
    vzeroupper
    xorl    %eax, %eax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.Lfail:
    vzeroupper
    leaq    1(%r8), %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
