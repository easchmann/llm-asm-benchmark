/*
 * mm3: G = (A * B) * (C * D)
 *
 *   E = A*B : (ni x nk)*(nk x nj)  -> ni x nj
 *   F = C*D : (nj x nm)*(nm x nl)  -> nj x nl
 *   G = E*F : (ni x nj)*(nj x nl)  -> ni x nl
 *
 * System V AMD64:
 *   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *   [rbp+16]=A [rbp+24]=B [rbp+32]=F [rbp+40]=C [rbp+48]=D [rbp+56]=G
 *
 * The MATMUL macro computes Z = X*Y with sizes M,N,K held in registers.
 * The j loop is vectorized 16 doubles wide (4 ymm accumulators); every
 * accumulator sums k in strictly ascending order, so results match a
 * plain scalar triple loop bit for bit.
 */

.macro MATMUL Mreg, Nreg, Kreg, Xloc, Yloc, Zloc
    movq    \Xloc, %rdi             /* X row pointer (row i)          */
    movq    \Yloc, %rsi             /* Y base                         */
    movq    \Zloc, %rdx             /* Z row pointer (row i)          */
    movq    \Nreg, %r11
    shlq    $3, %r11                /* row stride of Y and Z in bytes */
    xorl    %r8d, %r8d              /* i = 0                          */
1:
    cmpq    \Mreg, %r8
    jge     9f
    xorl    %r9d, %r9d              /* j = 0                          */
2:  /* ---------------- 16-wide vector block ---------------- */
    leaq    16(%r9), %rax
    cmpq    \Nreg, %rax
    jg      3f
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    leaq    (%rsi,%r9,8), %rax      /* &Y[0][j]                       */
    xorl    %r10d, %r10d            /* k = 0                          */
4:
    vbroadcastsd (%rdi,%r10,8), %ymm4
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  64(%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  96(%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    %r11, %rax              /* next row of Y                  */
    incq    %r10
    cmpq    \Kreg, %r10
    jl      4b
    vmovupd %ymm0, (%rdx,%r9,8)
    vmovupd %ymm1, 32(%rdx,%r9,8)
    vmovupd %ymm2, 64(%rdx,%r9,8)
    vmovupd %ymm3, 96(%rdx,%r9,8)
    addq    $16, %r9
    jmp     2b
3:  /* ---------------- 4-wide vector block ---------------- */
    leaq    4(%r9), %rax
    cmpq    \Nreg, %rax
    jg      5f
    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%rsi,%r9,8), %rax
    xorl    %r10d, %r10d
6:
    vbroadcastsd (%rdi,%r10,8), %ymm4
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r11, %rax
    incq    %r10
    cmpq    \Kreg, %r10
    jl      6b
    vmovupd %ymm0, (%rdx,%r9,8)
    addq    $4, %r9
    jmp     3b
5:  /* ---------------- scalar remainder ------------------- */
    cmpq    \Nreg, %r9
    jge     7f
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%rsi,%r9,8), %rax
    xorl    %r10d, %r10d
8:
    vmovsd  (%rdi,%r10,8), %xmm1
    vmulsd  (%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r11, %rax
    incq    %r10
    cmpq    \Kreg, %r10
    jl      8b
    vmovsd  %xmm0, (%rdx,%r9,8)
    incq    %r9
    jmp     5b
7:  /* advance to next row of X and Z */
    movq    \Kreg, %rax
    shlq    $3, %rax
    addq    %rax, %rdi              /* Xrow += K*8                    */
    addq    %r11, %rdx              /* Zrow += N*8                    */
    incq    %r8
    jmp     1b
9:
    vzeroupper
.endm

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* local slot for E pointer       */

    movq    %rdi, %rbx              /* rbx = ni                       */
    movq    %rsi, %r12              /* r12 = nj                       */
    movq    %rdx, %r13              /* r13 = nk                       */
    movq    %rcx, %r14              /* r14 = nl                       */
    movq    %r8,  %r15              /* r15 = nm                       */
    movq    %r9,  -48(%rbp)         /* save E                         */

    /* E = A * B : M=ni, N=nj, K=nk */
    MATMUL  %rbx, %r12, %r13, 16(%rbp), 24(%rbp), -48(%rbp)

    /* F = C * D : M=nj, N=nl, K=nm */
    MATMUL  %r12, %r14, %r15, 40(%rbp), 48(%rbp), 32(%rbp)

    /* G = E * F : M=ni, N=nl, K=nj */
    MATMUL  %rbx, %r14, %r12, -48(%rbp), 32(%rbp), 56(%rbp)

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
