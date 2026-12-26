/* call-id: 054572 */
/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E = A*B   (ni x nj) = (ni x nk) * (nk x nj)
 *   F = C*D   (nj x nl) = (nj x nm) * (nm x nl)
 *   G = E*F   (ni x nl) = (ni x nj) * (nj x nl)
 *
 * Register arguments: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * Stack arguments (entry relative): 8=A 16=B 24=F 32=C 40=D 48=G
 *
 * SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text

/*
 * MATMUL macro: dst[M x N] = srcA[M x K] * srcB[K x N]  (row major)
 *
 * inputs:   %rdi = M      %rsi = N      %rdx = K
 *           %r8  = dst    %r9  = srcA   %r10 = srcB
 *
 * clobbers: %rax %rbx %rcx %rdi %rbp %r8 %r11 %r12 %r13 %r14 %r15,
 *           %ymm0-%ymm7.   %rsi, %rdx, %r9, %r10 are preserved.
 *
 * Loop order: for each row i, for each block of columns j, accumulate
 * the whole k-reduction in vector registers (4 x ymm = 16 doubles wide),
 * so the destination is written exactly once.
 */
        .macro  MATMUL
        testq   %rdi, %rdi
        jle     90f                     /* M <= 0 : nothing to do        */
        testq   %rsi, %rsi
        jle     90f                     /* N <= 0 : nothing to do        */
        testq   %rdx, %rdx
        jle     80f                     /* K <= 0 : result is all zeros   */

        movq    %rsi, %r13
        shlq    $3, %r13                /* r13 = N*8  (dst/srcB stride)  */
        movq    %rdx, %r14
        shlq    $3, %r14                /* r14 = K*8  (srcA stride)      */
        movq    %r8, %r15               /* r15 = dst row pointer         */
        movq    %r9, %rbx               /* rbx = srcA row pointer        */
        movq    %rdi, %r11              /* r11 = remaining rows          */

10:                                     /* ---- row loop ---- */
        movq    %r15, %rdi              /* rdi = dst element pointer     */
        movq    %r10, %rcx              /* rcx = srcB column base        */
        movq    %rsi, %rbp              /* rbp = remaining columns       */

20:                                     /* ---- 16 columns at a time --- */
        cmpq    $16, %rbp
        jl      30f
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %rbx, %rax              /* &A[i][0]                      */
        movq    %rcx, %r8               /* &B[0][j]                      */
        movq    %rdx, %r12              /* k counter                     */
21:
        vbroadcastsd (%rax), %ymm0
        vmulpd  (%r8), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        vmulpd  32(%r8), %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  64(%r8), %ymm0, %ymm3
        vaddpd  %ymm3, %ymm6, %ymm6
        vmulpd  96(%r8), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm7, %ymm7
        addq    $8, %rax
        addq    %r13, %r8
        decq    %r12
        jne     21b
        vmovupd %ymm4, (%rdi)
        vmovupd %ymm5, 32(%rdi)
        vmovupd %ymm6, 64(%rdi)
        vmovupd %ymm7, 96(%rdi)
        addq    $128, %rdi
        addq    $128, %rcx
        subq    $16, %rbp
        jmp     20b

30:                                     /* ---- 4 columns at a time ---- */
        cmpq    $4, %rbp
        jl      40f
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %rbx, %rax
        movq    %rcx, %r8
        movq    %rdx, %r12
31:
        vbroadcastsd (%rax), %ymm0
        vmulpd  (%r8), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm4, %ymm4
        addq    $8, %rax
        addq    %r13, %r8
        decq    %r12
        jne     31b
        vmovupd %ymm4, (%rdi)
        addq    $32, %rdi
        addq    $32, %rcx
        subq    $4, %rbp
        jmp     30b

40:                                     /* ---- leftover columns ------- */
        testq   %rbp, %rbp
        je      50f
41:
        vxorpd  %xmm4, %xmm4, %xmm4
        movq    %rbx, %rax
        movq    %rcx, %r8
        movq    %rdx, %r12
42:
        vmovsd  (%rax), %xmm0
        vmulsd  (%r8), %xmm0, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        addq    $8, %rax
        addq    %r13, %r8
        decq    %r12
        jne     42b
        vmovsd  %xmm4, (%rdi)
        addq    $8, %rdi
        addq    $8, %rcx
        decq    %rbp
        jne     41b

50:                                     /* next row */
        addq    %r13, %r15
        addq    %r14, %rbx
        decq    %r11
        jne     10b
        jmp     90f

80:                                     /* K <= 0 : zero fill M*N doubles */
        movq    %rdi, %rax
        imulq   %rsi, %rax
        testq   %rax, %rax
        jle     90f
        movq    %r8, %rcx
        vxorpd  %xmm0, %xmm0, %xmm0
81:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jne     81b
90:
        .endm


        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72, %rsp
/*
 * local frame (relative to %rsp):
 *    0 : ni      8 : nj     16 : nk     24 : nl
 *   32 : nm     40 : E      48 : F      56 : G
 * incoming stack arguments:
 *  128 : A     136 : B     144 : F     152 : C     160 : D     168 : G
 */
        movq    %rdi, 0(%rsp)           /* ni */
        movq    %rsi, 8(%rsp)           /* nj */
        movq    %rdx, 16(%rsp)          /* nk */
        movq    %rcx, 24(%rsp)          /* nl */
        movq    %r8,  32(%rsp)          /* nm */
        movq    %r9,  40(%rsp)          /* E  */
        movq    144(%rsp), %rax
        movq    %rax, 48(%rsp)          /* F  */
        movq    168(%rsp), %rax
        movq    %rax, 56(%rsp)          /* G  */

        /* ---- E = A * B      (ni x nj) = (ni x nk)*(nk x nj) ---- */
        movq    0(%rsp), %rdi           /* M = ni */
        movq    8(%rsp), %rsi           /* N = nj */
        movq    16(%rsp), %rdx          /* K = nk */
        movq    40(%rsp), %r8           /* dst  = E */
        movq    128(%rsp), %r9          /* srcA = A */
        movq    136(%rsp), %r10         /* srcB = B */
        MATMUL

        /* ---- F = C * D      (nj x nl) = (nj x nm)*(nm x nl) ---- */
        movq    8(%rsp), %rdi           /* M = nj */
        movq    24(%rsp), %rsi          /* N = nl */
        movq    32(%rsp), %rdx          /* K = nm */
        movq    48(%rsp), %r8           /* dst  = F */
        movq    152(%rsp), %r9          /* srcA = C */
        movq    160(%rsp), %r10         /* srcB = D */
        MATMUL

        /* ---- G = E * F      (ni x nl) = (ni x nj)*(nj x nl) ---- */
        movq    0(%rsp), %rdi           /* M = ni */
        movq    24(%rsp), %rsi          /* N = nl */
        movq    8(%rsp), %rdx           /* K = nj */
        movq    56(%rsp), %r8           /* dst  = G */
        movq    40(%rsp), %r9           /* srcA = E */
        movq    48(%rsp), %r10          /* srcB = F */
        MATMUL

        vzeroupper
        addq    $72, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section        .note.GNU-stack,"",@progbits
