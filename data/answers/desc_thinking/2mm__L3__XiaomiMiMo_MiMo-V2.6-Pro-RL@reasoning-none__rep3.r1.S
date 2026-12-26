/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Algorithm:
 *   tmp[i][j] = alpha * sum_k  A[i][k] * B[k][j]      (ni x nk * nk x nj)
 *   D[i][l]   = beta * D[i][l]
 *              + sum_j  tmp[i][j] * C[j][l]            (ni x nj * nj x nl)
 *
 * All matrices row-major.  tmp is scratch only.
 *
 * SysV args:
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl
 *   xmm0=alpha, xmm1=beta
 *   stack (after ret addr): tmp, A, B, C, D
 */
    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $64, %rsp

    /*
     * Stack layout after 6 pushes (48) + subq 64:
     *   rsp+0   ni
     *   rsp+8   nj
     *   rsp+16  nk
     *   rsp+24  nl
     *   rsp+32  alpha
     *   rsp+40  beta
     *   rsp+48  scratch (double)
     *   rsp+56  (spare)
     *   rsp+112 return address
     *   rsp+120 tmp
     *   rsp+128 A
     *   rsp+136 B
     *   rsp+144 C
     *   rsp+152 D
     */
    movq    %rdi,   0(%rsp)         /* ni    */
    movq    %rsi,   8(%rsp)         /* nj    */
    movq    %rdx,  16(%rsp)         /* nk    */
    movq    %rcx,  24(%rsp)         /* nl    */
    movsd   %xmm0, 32(%rsp)         /* alpha */
    movsd   %xmm1, 40(%rsp)         /* beta  */

    movq   120(%rsp), %r15          /* tmp */
    movq   128(%rsp), %r14          /* A   */
    movq   136(%rsp), %r13          /* B   */
    movq   144(%rsp), %r12          /* C   */
    movq   152(%rsp), %rbp          /* D   */

    /* Pre-broadcast beta once (AVX1 memory-broadcast; safe). */
    vbroadcastsd 40(%rsp), %ymm8

    /* =========================================================
     * Phase 1: for i, k: tmp[i][*] += alpha*A[i][k] * B[k][*]
     * ========================================================= */
    xorq    %rbx, %rbx                  /* i = 0 */
.P1_i:
    movq     0(%rsp), %rax
    cmpq     %rax, %rbx
    jge      .P1_i_end

    /* r8 = &tmp[i][0] = tmp + i*nj*8  */
    movq    %rbx, %rax
    imulq    8(%rsp), %rax
    leaq    (%r15, %rax, 8), %r8

    /* r9 = &A[i][0] = A + i*nk*8  */
    movq    %rbx, %rax
    imulq   16(%rsp), %rax
    leaq    (%r14, %rax, 8), %r9

    /* --- zero out tmp[i][0..nj) --- */
    movq     8(%rsp), %rcx              /* nj */
    vpxor   %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.P1_zero_vec:
    movq    %rcx, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .P1_zero_tail
    vmovupd %ymm0, (%r8, %rax, 8)
    addq    $4, %rax
    jmp     .P1_zero_vec
.P1_zero_tail:
    cmpq    %rcx, %rax
    jge     .P1_zero_done
    movq    $0, (%r8, %rax, 8)
    incq    %rax
    jmp     .P1_zero_tail
.P1_zero_done:

    /* --- accumulate over k --- */
    xorq    %r10, %r10                  /* k = 0 */
.P1_k:
    movq    16(%rsp), %rax
    cmpq    %rax, %r10
    jge     .P1_k_end

    /* s = A[i][k] * alpha, broadcast to ymm0 */
    vmovsd  (%r9, %r10, 8), %xmm1       /* A[i][k]                  */
    vmulsd  32(%rsp), %xmm1, %xmm1      /* * alpha                  */
    vmovsd  %xmm1, 48(%rsp)             /* scratch slot             */
    vbroadcastsd 48(%rsp), %ymm0        /* ymm0 = [s,s,s,s]  AVX1  */

    /* r11 = &B[k][0] = B + k*nj*8  */
    movq    %r10, %rax
    imulq    8(%rsp), %rax
    leaq    (%r13, %rax, 8), %r11

    xorq    %rax, %rax                  /* j = 0 */
.P1_j:
    cmpq     8(%rsp), %rax
    jge     .P1_j_end
    movq     8(%rsp), %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .P1_j_scalar
    vmovupd (%r11, %rax, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,  %rax, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8, %rax, 8)
    addq    $4, %rax
    jmp     .P1_j_scalar_inner
.P1_j_scalar_inner:
    cmpq     8(%rsp), %rax
    jl      .P1_j                        /* re-enter top for next chunk */
    jmp     .P1_j_end
.P1_j_scalar:
    vmovsd  (%r11, %rax, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,  %rax, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %rax, 8)
    incq    %rax
    jmp     .P1_j
.P1_j_end:

    incq    %r10
    jmp     .P1_k
.P1_k_end:

    incq    %rbx
    jmp     .P1_i
.P1_i_end:

    /* =========================================================
     * Phase 2: for i, j: D[i][*] += tmp[i][j] * C[j][*]
     *          with D[i][*] *= beta before the j loop
     * ========================================================= */
    xorq    %rbx, %rbx                  /* i = 0 */
.P2_i:
    movq     0(%rsp), %rax
    cmpq     %rax, %rbx
    jge     .P2_i_end

    /* rdi = &D[i][0] = D + i*nl*8  */
    movq    %rbx, %rax
    imulq   24(%rsp), %rax
    leaq    (%rbp, %rax, 8), %rdi

    /* r9  = &tmp[i][0] = tmp + i*nj*8  */
    movq    %rbx, %rax
    imulq    8(%rsp), %rax
    leaq    (%r15, %rax, 8), %r9

    /* --- scale D[i][*] by beta --- */
    movq    24(%rsp), %rcx              /* nl */
    xorq    %rax, %rax
.P2_sc_vec:
    movq    %rcx, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .P2_sc_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi, %rax, 8)
    addq    $4, %rax
    jmp     .P2_sc_vec
.P2_sc_tail:
    cmpq    %rcx, %rax
    jge     .P2_sc_done
    vmovsd  (%rdi, %rax, 8), %xmm1
    vmulsd  40(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi, %rax, 8)
    incq    %rax
    jmp     .P2_sc_tail
.P2_sc_done:

    /* --- accumulate over j --- */
    xorq    %r10, %r10                  /* j = 0 */
.P2_j:
    movq     8(%rsp), %rax
    cmpq     %rax, %r10
    jge     .P2_j_end

    /* v = tmp[i][j], broadcast to ymm0 */
    vmovsd  (%r9, %r10, 8), %xmm1
    vmovsd  %xmm1, 48(%rsp)
    vbroadcastsd 48(%rsp), %ymm0

    /* r11 = &C[j][0] = C + j*nl*8  */
    movq    %r10, %rax
    imulq   24(%rsp), %rax
    leaq    (%r12, %rax, 8), %r11

    xorq    %rax, %rax                  /* l = 0 */
.P2_l:
    cmpq    24(%rsp), %rax
    jge     .P2_l_end
    movq    24(%rsp), %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .P2_l_scalar
    vmovupd (%r11, %rax, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdi, %rax, 8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi, %rax, 8)
    addq    $4, %rax
    jmp     .P2_l_inner
.P2_l_inner:
    cmpq    24(%rsp), %rax
    jl      .P2_l
    jmp     .P2_l_end
.P2_l_scalar:
    vmovsd  (%r11, %rax, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi, %rax, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi, %rax, 8)
    incq    %rax
    jmp     .P2_l
.P2_l_end:

    incq    %r10
    jmp     .P2_j
.P2_j_end:

    incq    %rbx
    jmp     .P2_i
.P2_i_end:

    vzeroupper

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
