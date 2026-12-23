/* mm3: G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *   E = A*B   (ni x nj)   A: ni x nk, B: nk x nj
 *   F = C*D   (nj x nl)   C: nj x nm, D: nm x nl
 *   G = E*F   (ni x nl)
 *
 * All matrices are row-major.  SSE2/AVX/AVX2 only (no AVX-512; FMA is
 * not assumed, so multiply and add are issued as separate ops).
 */

    .text

/* ------------------------------------------------------------------
 * MATMUL macro:  dst(M x N) = Ap(M x K) * Bp(K x N)
 *
 * Inputs (set up by the caller of the macro):
 *   %r10 = M, %r11 = N, %r12 = K
 *   %r13 = Ap, %r14 = Bp, %r15 = dst
 *
 * Loop order i-k-j: for each row i, zero the destination row, then for
 * each k broadcast A[i][k] and accumulate a*B[k][*] into it.  Both B
 * and dst are then streamed with unit stride.
 *
 * Clobbers rax, rbx, rcx, rdx, rsi, rdi, rbp, r8, r9, ymm0-ymm5.
 * Preserves r10-r15.
 * ------------------------------------------------------------------ */
    .macro  MATMUL  t

    testq   %r10, %r10
    jle     Ldone\t
    testq   %r11, %r11
    jle     Ldone\t

    movq    %r11, %rbx
    shlq    $3, %rbx                /* ldb = ldc = N*8 bytes */
    movq    %r12, %rbp
    shlq    $3, %rbp                /* lda       = K*8 bytes */

    movq    %r13, %rsi              /* arow = Ap   */
    movq    %r15, %rdi              /* crow = dst  */
    xorq    %r8,  %r8               /* i = 0       */

Lirow\t:
    /* ---------- zero the destination row ---------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %r11, %rcx
    andq    $-4, %rcx
    je      Lzt\t
Lzv\t:
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      Lzv\t
Lzt\t:
    cmpq    %r11, %rax
    jae     Lkbeg\t
Lzs\t:
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jb      Lzs\t

Lkbeg\t:
    testq   %r12, %r12
    jle     Lnexti\t
    movq    %r14, %rdx              /* brow = Bp */
    xorq    %r9,  %r9               /* k = 0     */

Lkloop\t:
    vbroadcastsd (%rsi,%r9,8), %ymm1        /* a = A[i][k] */

    xorq    %rax, %rax
    movq    %r11, %rcx
    andq    $-16, %rcx
    je      Lj4\t
Lj16\t:
    vmovupd   (%rdx,%rax,8), %ymm2
    vmovupd 32(%rdx,%rax,8), %ymm3
    vmovupd 64(%rdx,%rax,8), %ymm4
    vmovupd 96(%rdx,%rax,8), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd    (%rdi,%rax,8), %ymm2, %ymm2
    vaddpd  32(%rdi,%rax,8), %ymm3, %ymm3
    vaddpd  64(%rdi,%rax,8), %ymm4, %ymm4
    vaddpd  96(%rdi,%rax,8), %ymm5, %ymm5
    vmovupd %ymm2,   (%rdi,%rax,8)
    vmovupd %ymm3, 32(%rdi,%rax,8)
    vmovupd %ymm4, 64(%rdi,%rax,8)
    vmovupd %ymm5, 96(%rdi,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      Lj16\t

Lj4\t:
    movq    %r11, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     Lj1\t
Lj4l\t:
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rdi,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      Lj4l\t

Lj1\t:
    cmpq    %r11, %rax
    jae     Lknext\t
Lj1l\t:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jb      Lj1l\t

Lknext\t:
    addq    %rbx, %rdx              /* brow += ldb */
    incq    %r9
    cmpq    %r12, %r9
    jb      Lkloop\t

Lnexti\t:
    addq    %rbp, %rsi              /* arow += lda */
    addq    %rbx, %rdi              /* crow += ldc */
    incq    %r8
    cmpq    %r10, %r8
    jb      Lirow\t

Ldone\t:
    .endm

/* ------------------------------------------------------------------ */

    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp
    /* return address + 6 pushes (56 bytes) + 104 => stack args at 160 */

    /* copy every parameter into our own frame */
    movq    %rdi,  0(%rsp)          /* ni */
    movq    %rsi,  8(%rsp)          /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %rcx, 24(%rsp)          /* nl */
    movq    %r8,  32(%rsp)          /* nm */
    movq    %r9,  40(%rsp)          /* E  */
    movq    160(%rsp), %rax
    movq    %rax, 48(%rsp)          /* A  */
    movq    168(%rsp), %rax
    movq    %rax, 56(%rsp)          /* B  */
    movq    176(%rsp), %rax
    movq    %rax, 64(%rsp)          /* F  */
    movq    184(%rsp), %rax
    movq    %rax, 72(%rsp)          /* C  */
    movq    192(%rsp), %rax
    movq    %rax, 80(%rsp)          /* D  */
    movq    200(%rsp), %rax
    movq    %rax, 88(%rsp)          /* G  */

    /* ---- E = A * B      M=ni N=nj K=nk ---- */
    movq     0(%rsp), %r10
    movq     8(%rsp), %r11
    movq    16(%rsp), %r12
    movq    48(%rsp), %r13
    movq    56(%rsp), %r14
    movq    40(%rsp), %r15
    MATMUL  _ab

    /* ---- F = C * D      M=nj N=nl K=nm ---- */
    movq     8(%rsp), %r10
    movq    24(%rsp), %r11
    movq    32(%rsp), %r12
    movq    72(%rsp), %r13
    movq    80(%rsp), %r14
    movq    64(%rsp), %r15
    MATMUL  _cd

    /* ---- G = E * F      M=ni N=nl K=nj ---- */
    movq     0(%rsp), %r10
    movq    24(%rsp), %r11
    movq     8(%rsp), %r12
    movq    40(%rsp), %r13
    movq    64(%rsp), %r14
    movq    88(%rsp), %r15
    MATMUL  _ef

    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
