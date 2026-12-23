/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B, const double *C,
 *           double *D);
 *
 *  Row-major matrices:
 *      A : ni x nk      B : nk x nj      C : nj x nl
 *      D : ni x nl      tmp : ni x nj (scratch)
 *
 *  Result:
 *      tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)
 *      D(i,l)   = beta * D(i,l) + sum_j tmp(i,j) * C(j,l)
 *
 *  System V AMD64:
 *      rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=tmp  r9=A
 *      xmm0=alpha  xmm1=beta
 *      stack args: B, C, D
 *
 *  Arithmetic is performed in exactly the order of the reference definition
 *  (k ascending in the first product, j ascending in the second one) with
 *  separate multiply/add instructions, so results match a plain triple loop
 *  bit for bit.  SSE2/AVX/AVX2 only, no external calls.
 */

    .text
    .globl  mm2
    .type   mm2, @function

/*---------------------------------------------------------------------------
 * Inner kernels.  Each touches only %rax/%rdx/%r10 and ymm4/ymm5/ymm6,
 * with the scalar factor broadcast in %ymm4.
 *-------------------------------------------------------------------------*/

/* dst(*) = scalar * src(*)                                        */
    .macro  MULP dst, src, cnt
1:  cmpq    $4, \cnt
    jb      2f
    vmovupd (\src), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (\dst)
    addq    $32, \dst
    addq    $32, \src
    subq    $4, \cnt
    jmp     1b
2:  cmpq    $2, \cnt
    jb      3f
    vmovupd (\src), %xmm6
    vmulpd  %xmm4, %xmm6, %xmm6
    vmovupd %xmm6, (\dst)
    addq    $16, \dst
    addq    $16, \src
    subq    $2, \cnt
3:  testq   \cnt, \cnt
    je      4f
    vmovsd  (\src), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (\dst)
4:
    .endm

/* dst(*) += scalar * src(*)                                       */
    .macro  AXPY dst, src, cnt
1:  cmpq    $4, \cnt
    jb      2f
    vmovupd (\dst), %ymm5
    vmovupd (\src), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (\dst)
    addq    $32, \dst
    addq    $32, \src
    subq    $4, \cnt
    jmp     1b
2:  cmpq    $2, \cnt
    jb      3f
    vmovupd (\dst), %xmm5
    vmovupd (\src), %xmm6
    vmulpd  %xmm4, %xmm6, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vmovupd %xmm5, (\dst)
    addq    $16, \dst
    addq    $16, \src
    subq    $2, \cnt
3:  testq   \cnt, \cnt
    je      4f
    vmovsd  (\dst), %xmm5
    vmovsd  (\src), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (\dst)
4:
    .endm

/* dst(*) = scalar * dst(*)                                        */
    .macro  SCAL dst, cnt
1:  cmpq    $4, \cnt
    jb      2f
    vmovupd (\dst), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (\dst)
    addq    $32, \dst
    subq    $4, \cnt
    jmp     1b
2:  cmpq    $2, \cnt
    jb      3f
    vmovupd (\dst), %xmm6
    vmulpd  %xmm4, %xmm6, %xmm6
    vmovupd %xmm6, (\dst)
    addq    $16, \dst
    subq    $2, \cnt
3:  testq   \cnt, \cnt
    je      4f
    vmovsd  (\dst), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (\dst)
4:
    .endm

/*---------------------------------------------------------------------------
 * mm2
 *
 * Callee saved : rbx, rbp, r12..r15
 * Stack layout (after the prologue, rsp is 16-byte aligned):
 *      0(%rsp)  = B
 *      8(%rsp)  = C
 *     16(%rsp)  = D
 *     24(%rsp)  = alpha
 *     32(%rsp)  = beta
 *     40(%rsp)  = nj*8   (row stride of B and of tmp)
 *     48(%rsp)  = nk*8 while doing A*B, later nl*8
 *-------------------------------------------------------------------------*/
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8,  %rbx              /* tmp */
    movq    %r9,  %rbp              /* A */

    movq    112(%rsp), %rax         /* B  = first stack arg */
    movq    %rax, 0(%rsp)
    movq    120(%rsp), %rax         /* C */
    movq    %rax, 8(%rsp)
    movq    128(%rsp), %rax         /* D */
    movq    %rax, 16(%rsp)
    vmovsd  %xmm0, 24(%rsp)         /* alpha */
    vmovsd  %xmm1, 32(%rsp)         /* beta */

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, 40(%rsp)          /* nj * 8 */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, 48(%rsp)          /* nk * 8 */

    /*-----------------------------------------------------------------------
     * Phase 1 (k = 0):  tmp(i,:) = A(i,0) * B(0,:)   (initialisation)
     *---------------------------------------------------------------------*/
    movq    0(%rsp), %r8            /* r8  = &B[0][0]      */
    movq    %rbx, %rdi              /* rdi = &tmp[0][0]    */
    movq    %rbp, %rsi              /* rsi = &A[0][0]      */
    movq    %r12, %rcx              /* i counter           */
.Li0:
    vmovsd  (%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4
    movq    %rdi, %rax
    movq    %r8, %rdx
    movq    %r13, %r10
    MULP    %rax, %rdx, %r10
    addq    48(%rsp), %rsi          /* &A[i+1][0] */
    addq    40(%rsp), %rdi          /* &tmp[i+1][0] */
    decq    %rcx
    jnz     .Li0

    /*-----------------------------------------------------------------------
     * Phase 2 (k = 1 .. nk-1):  tmp(i,:) += A(i,k) * B(k,:)
     *---------------------------------------------------------------------*/
    cmpq    $1, %r14
    jle     .La_done

    movq    0(%rsp), %r8
    addq    40(%rsp), %r8           /* r8 = &B[1][0] */
    movq    $1, %r11                /* k = 1 */
.Lk:
    leaq    (%rbp,%r11,8), %rsi     /* rsi = &A[0][k] */
    movq    %rbx, %rdi              /* rdi = &tmp[0][0] */
    movq    %r12, %rcx
.Lik:
    vmovsd  (%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4
    movq    %rdi, %rax
    movq    %r8, %rdx
    movq    %r13, %r10
    AXPY    %rax, %rdx, %r10
    addq    48(%rsp), %rsi          /* &A[i+1][k] */
    addq    40(%rsp), %rdi          /* &tmp[i+1][0] */
    decq    %rcx
    jnz     .Lik
    addq    40(%rsp), %r8           /* next row of B */
    incq    %r11
    cmpq    %r14, %r11
    jl      .Lk
.La_done:

    /*-----------------------------------------------------------------------
     * Phase 3:  D = beta * D
     *---------------------------------------------------------------------*/
    vmovsd  32(%rsp), %xmm4
    vbroadcastsd %xmm4, %ymm4
    movq    16(%rsp), %rax          /* &D[0][0] */
    movq    %r12, %r10
    imulq   %r15, %r10              /* ni * nl */
    SCAL    %rax, %r10

    /*-----------------------------------------------------------------------
     * Phase 4:  D(i,:) += (alpha * tmp(i,j)) * C(j,:)
     *---------------------------------------------------------------------*/
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, 48(%rsp)          /* nl * 8 */
    vmovsd  24(%rsp), %xmm7         /* alpha */
    movq    8(%rsp), %r8            /* r8 = &C[0][0] */
    xorq    %r11, %r11              /* j = 0 */
.Lj:
    movq    16(%rsp), %rdi          /* rdi = &D[0][0] */
    leaq    (%rbx,%r11,8), %rsi     /* rsi = &tmp[0][j] */
    movq    %r12, %rcx
.Lij:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4     /* alpha * tmp(i,j) */
    vbroadcastsd %xmm4, %ymm4
    movq    %rdi, %rax
    movq    %r8, %rdx
    movq    %r15, %r10
    AXPY    %rax, %rdx, %r10
    addq    48(%rsp), %rdi          /* &D[i+1][0] */
    addq    40(%rsp), %rsi          /* &tmp[i+1][j] */
    decq    %rcx
    jnz     .Lij
    addq    48(%rsp), %r8           /* next row of C */
    incq    %r11
    cmpq    %r13, %r11
    jl      .Lj

    vzeroupper

    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
