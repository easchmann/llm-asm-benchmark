/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A, B are n x n row-major matrices.
 *
 * for t = 1..tsteps:
 *     B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *     A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *   for 1 <= i,j <= n-2  (borders of both arrays stay unchanged)
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Uses only AVX instructions (packed 4x double, scalar 1x double).
 */

        /* -------- constant: 0.2 four times (32 bytes) -------- */
        .section        .rodata
        .align  32
.LC0:
        .double 0.2
        .double 0.2
        .double 0.2
        .double 0.2

        .text
        .p2align 4,,15
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r13              /* r13 = tsteps                       */
        leaq    0(,%rsi,8), %rbx        /* rbx = row stride in bytes = n*8    */
        leaq    -2(%rsi), %r12          /* r12 = m = n-2 (interior size)      */
        movq    %rdx, %r8               /* r8  = src  (A first)               */
        movq    %rcx, %r9               /* r9  = dst  (B first)               */

        vmovupd .LC0(%rip), %ymm15      /* ymm15 = [0.2 0.2 0.2 0.2]          */

        testq   %r13, %r13
        jle     .Lexit
        testq   %r12, %r12
        jle     .Lexit

        .p2align 4
.Ltstep:
        movl    $2, %r14d               /* two sweeps per time step           */

        .p2align 4
.Lsweep:
        /* ---- set up the row pointers for i = 1 ---- */
        leaq    -3(%r12), %r11          /* last j handled by the vector loop  */
        movq    %r8, %rsi               /* rsi = &src[0][0]      (row i-1)    */
        leaq    (%r8,%rbx), %rcx        /* rcx = &src[1][0]      (row i)      */
        leaq    (%rcx,%rbx), %r10       /* r10 = &src[2][0]      (row i+1)    */
        leaq    (%r9,%rbx), %rdi        /* rdi = &dst[1][0]      (row i)      */
        movq    %r12, %rax              /* rows left = m                     */

        .p2align 4
.Lrow:
        movl    $1, %edx                /* j = 1                             */

        /* -------- 4 columns at a time (indices j .. j+3) -------- */
        .p2align 4
.Lvec:
        cmpq    %r11, %rdx
        jg      .Lvecend

        vmovupd  0(%rcx,%rdx,8), %ymm1  /* a[i  ][j   .. j+3]  */
        vmovupd -8(%rcx,%rdx,8), %ymm0  /* a[i  ][j-1 .. j+2]  */
        vmovupd  8(%rcx,%rdx,8), %ymm2  /* a[i  ][j+1 .. j+4]  */
        vmovupd  0(%r10,%rdx,8), %ymm3  /* a[i+1][j   .. j+3]  */
        vmovupd  0(%rsi,%rdx,8), %ymm4  /* a[i-1][j   .. j+3]  */

        vaddpd  %ymm0, %ymm1, %ymm1     /* + a[i][j-1]         */
        vaddpd  %ymm2, %ymm1, %ymm1     /* + a[i][j+1]         */
        vaddpd  %ymm3, %ymm1, %ymm1     /* + a[i+1][j]         */
        vaddpd  %ymm4, %ymm1, %ymm1     /* + a[i-1][j]         */
        vmulpd  %ymm15, %ymm1, %ymm1    /* * 0.2               */
        vmovupd %ymm1, 0(%rdi,%rdx,8)   /* dst[i][j .. j+3]    */

        addq    $4, %rdx
        jmp     .Lvec

        /* -------- scalar tail: 0..3 columns left -------- */
        .p2align 4
.Lvecend:
.Ltail:
        cmpq    %r12, %rdx
        jg      .Lrowend

        vmovsd   0(%rcx,%rdx,8), %xmm0          /* a[i][j]     */
        vaddsd  -8(%rcx,%rdx,8), %xmm0, %xmm0   /* + a[i][j-1] */
        vaddsd   8(%rcx,%rdx,8), %xmm0, %xmm0   /* + a[i][j+1] */
        vaddsd   0(%r10,%rdx,8), %xmm0, %xmm0   /* + a[i+1][j] */
        vaddsd   0(%rsi,%rdx,8), %xmm0, %xmm0   /* + a[i-1][j] */
        vmulsd   .LC0(%rip), %xmm0, %xmm0       /* * 0.2       */
        vmovsd   %xmm0, 0(%rdi,%rdx,8)          /* dst[i][j]   */

        addq    $1, %rdx
        jmp     .Ltail

        /* -------- next row -------- */
.Lrowend:
        addq    %rbx, %rcx              /* src row i     -> i+1   */
        addq    %rbx, %rsi              /* src row i-1   -> i     */
        addq    %rbx, %r10              /* src row i+1   -> i+2   */
        addq    %rbx, %rdi              /* dst row i     -> i+1   */
        decq    %rax
        jnz     .Lrow

        /* -------- swap src/dst for the next sweep -------- */
        xchgq   %r8, %r9
        decq    %r14
        jnz     .Lsweep

        decq    %r13
        jnz     .Ltstep

.Lexit:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section        .note.GNU-stack,"",@progbits
