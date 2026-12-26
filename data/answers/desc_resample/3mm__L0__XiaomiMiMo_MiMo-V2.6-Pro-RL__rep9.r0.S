/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 *   E = A(ni x nk) * B(nk x nj)      (row-major)
 *   F = C(nj x nm) * D(nm x nl)      (row-major)
 *   G = E(ni x nj) * F(nj x nl)      (row-major)
 *
 * GNU assembler, AT&T syntax, SysV AMD64 ABI, SSE2/AVX/AVX2 only.
 *
 * Strategy: one generic row-major matmul micro-kernel that keeps one
 * accumulator per output element and walks the inner dimension in order,
 * so every element is produced exactly as the naive triple loop would
 * (sum accumulated in k == 0,1,2,... order, plain mul + add, no FMA).
 * Accumulators are vectorised over output columns (8 accumulators of
 * 4 doubles = 32 columns, then 8, then 4, then scalar tail).
 */

    .text

/*
 * MATMUL Mt, Kt, Nt, At, Bt, Ot
 *   Mt, Kt, Nt, At, Bt, Ot are memory operands (stack slots of mm3)
 *   holding M, K, N, pointer A, pointer B, pointer Out.
 *
 *   Out(M x N) = A(M x K) * B(K x N), all row-major.
 *
 * Registers: rdi = M counter, rsi = K, rdx = N, rcx = A row pointer,
 *            r8 = B base, r9 = Out row pointer, r11 = N*8, r13 = K*8,
 *            rbp = moving column pointer in the Out row, r14 = row end,
 *            rax/r10/rbx = A ptr, B ptr, k counter.
 *   Clobbers all GPRs except r15 (r15 is not used here) and ymm0-9, xmm0/8.
 */
.macro MATMUL Mt, Kt, Nt, At, Bt, Ot
    movq    \Mt, %rdi               /* M: rows                    */
    movq    \Kt, %rsi               /* K: inner dimension         */
    movq    \Nt, %rdx               /* N: columns                 */
    movq    \At, %rcx               /* A                          */
    movq    \Bt, %r8                /* B                          */
    movq    \Ot, %r9                /* Out                        */

    movq    %rsi, %r13
    shlq    $3, %r13                /* r13 = K * 8  (stride of A) */
    movq    %rdx, %r11
    shlq    $3, %r11                /* r11 = N * 8  (stride of B and Out) */

1:                                  /* over rows i = 0 .. M-1     */
    movq    %r9, %rbp               /* column pointer in Out row  */
    leaq    (%r9,%r11), %r14        /* end of Out row             */

2:                                  /* 32 column blocks           */
    leaq    256(%rbp), %rax
    cmpq    %r14, %rax
    ja      4f                      /* not enough for 32 columns  */
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpxor   %ymm6, %ymm6, %ymm6
    vpxor   %ymm7, %ymm7, %ymm7
    movq    %rcx, %rax
    movq    %r8, %r10
    movq    %rsi, %rbx
3:                                  /* k = 0 .. K-1               */
    vbroadcastsd (%rax), %ymm8
    vmulpd       0(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm0, %ymm0
    vmulpd      32(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm1, %ymm1
    vmulpd      64(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm2, %ymm2
    vmulpd      96(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm3, %ymm3
    vmulpd     128(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm4, %ymm4
    vmulpd     160(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm5, %ymm5
    vmulpd     192(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm6, %ymm6
    vmulpd     224(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm7, %ymm7
    addq    $8, %rax
    addq    %r11, %r10
    decq    %rbx
    jnz     3b
    vmovupd %ymm0,   0(%rbp)
    vmovupd %ymm1,  32(%rbp)
    vmovupd %ymm2,  64(%rbp)
    vmovupd %ymm3,  96(%rbp)
    vmovupd %ymm4, 128(%rbp)
    vmovupd %ymm5, 160(%rbp)
    vmovupd %ymm6, 192(%rbp)
    vmovupd %ymm7, 224(%rbp)
    addq    $256, %rbp
    jmp     2b

4:                                  /* 8 column blocks            */
    leaq    64(%rbp), %rax
    cmpq    %r14, %rax
    ja      6f
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    movq    %rcx, %rax
    movq    %r8, %r10
    movq    %rsi, %rbx
5:
    vbroadcastsd (%rax), %ymm8
    vmulpd       0(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm0, %ymm0
    vmulpd      32(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm1, %ymm1
    addq    $8, %rax
    addq    %r11, %r10
    decq    %rbx
    jnz     5b
    vmovupd %ymm0,  0(%rbp)
    vmovupd %ymm1, 32(%rbp)
    addq    $64, %rbp
    jmp     4b

6:                                  /* 4 column block             */
    leaq    32(%rbp), %rax
    cmpq    %r14, %rax
    ja      8f
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rcx, %rax
    movq    %r8, %r10
    movq    %rsi, %rbx
7:
    vbroadcastsd (%rax), %ymm8
    vmulpd       0(%r10), %ymm8, %ymm9
    vaddpd       %ymm9, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r11, %r10
    decq    %rbx
    jnz     7b
    vmovupd %ymm0, (%rbp)
    addq    $32, %rbp

8:                                  /* scalar leftovers           */
    cmpq    %rbp, %r14
    jbe     9f
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rcx, %rax
    movq    %r8, %r10
    movq    %rsi, %rbx
0:
    vmovsd  (%rax), %xmm8
    vmulsd  (%r10), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r11, %r10
    decq    %rbx
    jnz     0b
    vmovsd  %xmm0, (%rbp)
    addq    $8, %rbp
    jmp     8b

9:                                  /* next row                   */
    addq    %r13, %rcx
    addq    %r11, %r9
    decq    %rdi
    jnz     1b
.endm


    .p2align 4
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $120, %rsp

    /* register arguments */
    movq    %rdi,  0(%rsp)          /* ni */
    movq    %rsi,  8(%rsp)          /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %rcx, 24(%rsp)          /* nl */
    movq    %r8,  32(%rsp)          /* nm */
    movq    %r9,  40(%rsp)          /* E  */

    /* stack arguments (original frame + 168 bytes) */
    movq    176(%rsp), %rax         /* A */
    movq    %rax, 48(%rsp)
    movq    184(%rsp), %rax         /* B */
    movq    %rax, 56(%rsp)
    movq    192(%rsp), %rax         /* F */
    movq    %rax, 64(%rsp)
    movq    200(%rsp), %rax         /* C */
    movq    %rax, 72(%rsp)
    movq    208(%rsp), %rax         /* D */
    movq    %rax, 80(%rsp)
    movq    216(%rsp), %rax         /* G */
    movq    %rax, 88(%rsp)

    /* E = A * B   (ni x nk) * (nk x nj) -> (ni x nj) */
    MATMUL  0(%rsp), 16(%rsp),  8(%rsp), 48(%rsp), 56(%rsp), 40(%rsp)

    /* F = C * D   (nj x nm) * (nm x nl) -> (nj x nl) */
    MATMUL  8(%rsp), 32(%rsp), 24(%rsp), 72(%rsp), 80(%rsp), 64(%rsp)

    /* G = E * F   (ni x nj) * (nj x nl) -> (ni x nl) */
    MATMUL  0(%rsp),  8(%rsp), 24(%rsp), 40(%rsp), 64(%rsp), 88(%rsp)

    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
