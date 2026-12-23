/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A and B are n x n x n double arrays, element (i,j,k) at ((i*n)+j)*n + k.
 * Every step computes
 *      B = A + 0.125*(D_i A + D_j A + D_k A)      (interior only)
 *      A = B + 0.125*(D_i B + D_j B + D_k B)      (interior only)
 * with the evaluation order of the natural C expression, i.e. for every
 * interior point
 *      d_i = ( src[i+1][j][k] - 2*src[i][j][k] ) + src[i-1][j][k]
 *      d_j = ( src[i][j+1][k] - 2*src[i][j][k] ) + src[i][j-1][k]
 *      d_k = ( src[i][j][k+1] - 2*src[i][j][k] ) + src[i][j][k-1]
 *      dst = src[i][j][k] + 0.125*( (d_i + d_j) + d_k )
 *
 * The k dimension is contiguous, so it is vectorised with AVX (4 doubles
 * per ymm, unrolled by 2 = 8 points per iteration), with a 4-point and a
 * scalar tail.  Every source load stays strictly inside A / B (the k+1 load
 * of a vector chunk is always within the row, see bounds note below).
 *
 * Only AVX (VEX encoded) instructions are used; no calls, no AVX-512.
 */

        .text

        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $8, %rsp                /* one stack slot: i-loop counter    */

        movq    %rdi, %r14              /* r14 = tsteps                       */
        movq    %rsi, %r15              /* r15 = n                            */
        movq    %rdx, %r13              /* r13 = A  (current source base)     */
        movq    %rcx, %r12              /* r12 = B  (current dest   base)     */

        /* r11 = row  stride (bytes) = 8n      */
        leaq    (%r15,%r15), %r11
        salq    $3, %r11
        /* r10 = plane stride (bytes) = 8n^2   */
        movq    %r15, %r10
        imulq   %r11, %r10

        testq   %r14, %r14
        jle     .Ldone

        salq    $1, %r14                /* 2 * tsteps sweeps                  */

        .p2align 4
.Lsweeps:
        /*
         * Row pointers for i = 1 and j = 1 pointing at k = 1 :
         *   rax = &src[i+1][j  ][k]      rdi = &src[i-1][j  ][k]
         *   rcx = &src[i  ][j-1][k]      rsi = &src[i  ][j+1][k]
         *   rdx = &src[i  ][j  ][k]      rbx = &dst[i  ][j  ][k]
         * r8  = byte offset inside the current row (0 at every row start)
         */
        leaq    (%r13,%r10), %rdx       /* plane i = 1                        */
        leaq    8(%rdx,%r11), %rdx      /* rdx = &(1,1,1)                     */
        movq    %rdx, %rcx
        subq    %r11, %rcx              /* rcx = &(1,0,1)                     */
        movq    %rdx, %rsi
        addq    %r11, %rsi              /* rsi = &(1,2,1)                     */
        movq    %rdx, %rax
        addq    %r10, %rax              /* rax = &(2,1,1)                     */
        movq    %rdx, %rdi
        subq    %r10, %rdi              /* rdi = &(0,1,1)                     */
        leaq    (%r12,%r10), %rbx
        leaq    8(%rbx,%r11), %rbx      /* rbx = dst &(1,1,1)                 */

        leaq    -2(%r15), %rbp          /* i counter = n-2                    */
        movq    %rbp, (%rsp)

        .p2align 4
.Liloop:
        movq    %r15, %r9
        subq    $2, %r9                 /* j counter = n-2                    */

        .p2align 4
.Ljloop:
        leaq    -2(%r15), %rbp          /* k counter = n-2                    */
        xorl    %r8d, %r8d              /* byte offset in the row             */
        cmpq    $8, %rbp
        jb      .Lk4

        .p2align 4
.Lkvec8:
        /* ----- points k+0 .. k+3 (offset r8) ----- */
        vmovupd   (%rdx,%r8),        %ymm0       /* c                      */
        vaddpd    %ymm0,     %ymm0,  %ymm1       /* 2*c                    */
        vmovupd   (%rax,%r8),        %ymm2       /* src[i+1][j][k]         */
        vsubpd    %ymm1,     %ymm2,  %ymm2
        vmovupd   (%rdi,%r8),        %ymm3       /* src[i-1][j][k]         */
        vaddpd    %ymm3,     %ymm2,  %ymm2       /* d_i                    */
        vmovupd   (%rsi,%r8),        %ymm3       /* src[i][j+1][k]         */
        vsubpd    %ymm1,     %ymm3,  %ymm3
        vmovupd   (%rcx,%r8),        %ymm4       /* src[i][j-1][k]         */
        vaddpd    %ymm4,     %ymm3,  %ymm3       /* d_j                    */
        vmovupd   8(%rdx,%r8),       %ymm4       /* src[i][j][k+1]         */
        vsubpd    %ymm1,     %ymm4,  %ymm4
        vmovupd  -8(%rdx,%r8),       %ymm5       /* src[i][j][k-1]         */
        vaddpd    %ymm5,     %ymm4,  %ymm4       /* d_k                    */
        vaddpd    %ymm3,     %ymm2,  %ymm2       /* d_i + d_j              */
        vaddpd    %ymm4,     %ymm2,  %ymm2       /* (d_i + d_j) + d_k      */
        vmulpd    .L0125(%rip),      %ymm2, %ymm2
        vaddpd    %ymm2,     %ymm0,  %ymm0
        vmovupd   %ymm0,   (%rbx,%r8)

        /* ----- points k+4 .. k+7 (offset r8 + 64) ----- */
        vmovupd   64(%rdx,%r8),      %ymm6       /* c                      */
        vaddpd    %ymm6,     %ymm6,  %ymm7       /* 2*c                    */
        vmovupd   64(%rax,%r8),      %ymm8       /* src[i+1][j][k]         */
        vsubpd    %ymm7,     %ymm8,  %ymm8
        vmovupd   64(%rdi,%r8),      %ymm9       /* src[i-1][j][k]         */
        vaddpd    %ymm9,     %ymm8,  %ymm8       /* d_i                    */
        vmovupd   64(%rsi,%r8),      %ymm9       /* src[i][j+1][k]         */
        vsubpd    %ymm7,     %ymm9,  %ymm9
        vmovupd   64(%rcx,%r8),      %ymm10      /* src[i][j-1][k]         */
        vaddpd    %ymm10,    %ymm9,  %ymm9       /* d_j                    */
        vmovupd   72(%rdx,%r8),      %ymm10      /* src[i][j][k+1]         */
        vsubpd    %ymm7,     %ymm10, %ymm10
        vmovupd   56(%rdx,%r8),      %ymm11      /* src[i][j][k-1]         */
        vaddpd    %ymm11,    %ymm10, %ymm10      /* d_k                    */
        vaddpd    %ymm9,     %ymm8,  %ymm8       /* d_i + d_j              */
        vaddpd    %ymm10,    %ymm8,  %ymm8       /* (d_i + d_j) + d_k      */
        vmulpd    .L0125(%rip),      %ymm8, %ymm8
        vaddpd    %ymm8,     %ymm6,  %ymm6
        vmovupd   %ymm6,   64(%rbx,%r8)

        addq    $64, %r8
        subq    $8, %rbp
        cmpq    $8, %rbp
        jae     .Lkvec8

.Lk4:
        cmpq    $4, %rbp
        jb      .Lksc

        /* ----- 4 points left ----- */
        vmovupd   (%rdx,%r8),        %ymm0
        vaddpd    %ymm0,     %ymm0,  %ymm1
        vmovupd   (%rax,%r8),        %ymm2
        vsubpd    %ymm1,     %ymm2,  %ymm2
        vmovupd   (%rdi,%r8),        %ymm3
        vaddpd    %ymm3,     %ymm2,  %ymm2
        vmovupd   (%rsi,%r8),        %ymm3
        vsubpd    %ymm1,     %ymm3,  %ymm3
        vmovupd   (%rcx,%r8),        %ymm4
        vaddpd    %ymm4,     %ymm3,  %ymm3
        vmovupd   8(%rdx,%r8),       %ymm4
        vsubpd    %ymm1,     %ymm4,  %ymm4
        vmovupd  -8(%rdx,%r8),       %ymm5
        vaddpd    %ymm5,     %ymm4,  %ymm4
        vaddpd    %ymm3,     %ymm2,  %ymm2
        vaddpd    %ymm4,     %ymm2,  %ymm2
        vmulpd    .L0125(%rip),      %ymm2, %ymm2
        vaddpd    %ymm2,     %ymm0,  %ymm0
        vmovupd   %ymm0,   (%rbx,%r8)

        addq    $32, %r8
        subq    $4, %rbp

.Lksc:
        testq   %rbp, %rbp
        jz      .Ljnext

        .p2align 4
.Lkscloop:
        /* ----- scalar tail ----- */
        vmovsd    (%rdx,%r8),        %xmm0       /* c                      */
        vaddsd    %xmm0,     %xmm0,  %xmm1       /* 2*c                    */
        vmovsd    (%rax,%r8),        %xmm2
        vsubsd    %xmm1,     %xmm2,  %xmm2
        vmovsd    (%rdi,%r8),        %xmm3
        vaddsd    %xmm3,     %xmm2,  %xmm2       /* d_i                    */
        vmovsd    (%rsi,%r8),        %xmm3
        vsubsd    %xmm1,     %xmm3,  %xmm3
        vmovsd    (%rcx,%r8),        %xmm4
        vaddsd    %xmm4,     %xmm3,  %xmm3       /* d_j                    */
        vmovsd    8(%rdx,%r8),       %xmm4
        vsubsd    %xmm1,     %xmm4,  %xmm4
        vmovsd   -8(%rdx,%r8),       %xmm5
        vaddsd    %xmm5,     %xmm4,  %xmm4       /* d_k                    */
        vaddsd    %xmm3,     %xmm2,  %xmm2
        vaddsd    %xmm4,     %xmm2,  %xmm2
        vmulsd    .L0125(%rip),      %xmm2, %xmm2
        vaddsd    %xmm2,     %xmm0,  %xmm0
        vmovsd    %xmm0,   (%rbx,%r8)

        addq    $8, %r8
        decq    %rbp
        jnz     .Lkscloop

.Ljnext:
        /* next j row: every row pointer moves forward by one row */
        addq    %r11, %rax
        addq    %r11, %rcx
        addq    %r11, %rdx
        addq    %r11, %rsi
        addq    %r11, %rdi
        addq    %r11, %rbx
        decq    %r9
        jnz     .Ljloop

        /*
         * The row loops have moved every pointer to row j = n-1 (k = 1).
         * The next plane needs row j = 1, i.e. delta = 8n^2 - (n-2)*8n = 16n
         * = 2 * row_stride.
         */
        leaq    (%rax,%r11,2), %rax
        leaq    (%rcx,%r11,2), %rcx
        leaq    (%rdx,%r11,2), %rdx
        leaq    (%rsi,%r11,2), %rsi
        leaq    (%rdi,%r11,2), %rdi
        leaq    (%rbx,%r11,2), %rbx
        decq    (%rsp)
        jnz     .Liloop

        /* second half-step of one time step: swap source and destination */
        xchgq   %r12, %r13
        decq    %r14
        jnz     .Lsweeps

.Ldone:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.L0125: .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125

        .section .note.GNU-stack,"",@progbits
