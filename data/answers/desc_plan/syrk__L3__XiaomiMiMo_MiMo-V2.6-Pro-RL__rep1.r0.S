        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        /*
         * void syrk(long n, long m, double alpha, double beta,
         *           double *C, const double *A);
         *
         * System V AMD64: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
         *                 rdx = C, rcx = A
         *
         * Lower triangle (j <= i) only:
         *    C[i][j] = alpha * (A[i] . A[j]) + beta * C[i][j]
         */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* --- persistent state ------------------------------------------------ */
        movq    %rcx, %rbx              /* rbx = A base                          */
        movq    %rdx, %rbp              /* rbp = C row pointer (Ci)              */
        movq    %rsi, %r15              /* r15 = m                               */
        movq    %rdi, %r14              /* r14 = remaining rows (i count)        */
        leaq    (,%rsi,8), %r12         /* r12 = strideA = 8*m  bytes            */
        leaq    (,%rdi,8), %r13         /* r13 = strideC = 8*n  bytes            */
        movq    %rsi, %rax
        andq    $-8, %rax               /* rax = m & ~7  (8-wide loop limit)     */

        vbroadcastsd %xmm0, %ymm8       /* ymm8  lane0 = alpha                   */
        vbroadcastsd %xmm1, %ymm9       /* ymm9  lane0 = beta                    */

        testq   %r14, %r14
        jle     .Ldone

        movq    %rbx, %r8               /* r8  = Ai = row i of A                 */
        movq    $1, %rdi                /* rdi = j iterations for this i (i+1)   */

        /* --- outer loop: i = 0 .. n-1 --------------------------------------- */
.Louter:
        movq    %rbx, %r10              /* r10 = Aj = row j of A  (j starts at 0)*/
        movq    %rbp, %r11              /* r11 = &C[i][0]                        */
        movq    %rdi, %rsi              /* rsi = inner loop counter              */

        /* --- inner loop: j = 0 .. i (lower triangle incl. diagonal) --------- */
.Lj:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm10, %xmm10, %xmm10
        xorq    %rcx, %rcx              /* rcx = k                               */
        cmpq    %rax, %rcx
        jge     .Ltail4

        .p2align 4
        /* 8 elements of the dot product per iteration */
.Ldot8:
        vmovupd (%r8,%rcx,8), %ymm2
        vmovupd (%r10,%rcx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovupd 32(%r8,%rcx,8), %ymm4
        vmovupd 32(%r10,%rcx,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        addq    $8, %rcx
        cmpq    %rax, %rcx
        jl      .Ldot8

        /* tail: 4 elements  (when m % 8 >= 4) */
.Ltail4:
        testq   $4, %r15
        jz      .Ltail2
        vmovupd (%r8,%rcx,8), %ymm2
        vmovupd (%r10,%rcx,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $4, %rcx

        /* tail: 2 elements  (when m % 2 == 2) */
.Ltail2:
        testq   $2, %r15
        jz      .Ltail1
        vmovupd (%r8,%rcx,8), %xmm2
        vmovupd (%r10,%rcx,8), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm6
        vaddpd  %xmm6, %xmm10, %xmm10
        addq    $2, %rcx

        /* tail: 1 element   (when m is odd) */
.Ltail1:
        testq   $1, %r15
        jz      .Lreduce
        vmovsd  (%r8,%rcx,8), %xmm2
        vmovsd  (%r10,%rcx,8), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm10, %xmm10

        /* --- horizontal sum of the four partial results --------------------- */
.Lreduce:
        vaddpd       %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm12
        vaddpd       %xmm0, %xmm12, %xmm12     /* [a0+a2, a1+a3]                */
        vunpckhpd    %xmm12, %xmm12, %xmm13    /* [a1+a3, a1+a3]                */
        vaddsd       %xmm13, %xmm12, %xmm14    /* scalar 4-lane sum             */
        vunpckhpd    %xmm10, %xmm10, %xmm15    /* tail lump sum                 */
        vaddsd       %xmm10, %xmm14, %xmm14
        vaddsd       %xmm15, %xmm14, %xmm14    /* xmm14 = full dot product      */

        /* --- C[i][j] = alpha*dot + beta*C[i][j] ---------------------------- */
        vmulsd  %xmm14, %xmm8, %xmm12          /* alpha * dot                   */
        vmovsd  (%r11), %xmm13
        vmulsd  %xmm13, %xmm9, %xmm13          /* beta * C[i][j]                */
        vaddsd  %xmm13, %xmm12, %xmm13
        vmovsd  %xmm13, (%r11)

        /* --- advance j ----------------------------------------------------- */
        addq    %r12, %r10                     /* next row of A                 */
        addq    $8, %r11                       /* next column of C              */
        decq    %rsi
        jnz     .Lj

        /* --- advance i ----------------------------------------------------- */
        addq    %r12, %r8                      /* next row of A                 */
        addq    %r13, %rbp                     /* next row of C                 */
        incq    %rdi                           /* j count grows by one each i   */
        decq    %r14
        jnz     .Louter

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
