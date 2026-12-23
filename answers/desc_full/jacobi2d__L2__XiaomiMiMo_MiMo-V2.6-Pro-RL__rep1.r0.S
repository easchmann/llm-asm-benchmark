/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A and B are n x n row-major matrices (element (i,j) at i*n + j).
 * For every time step:
 *     B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
 *     A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
 * for 1 <= i,j <= n-2.  Border elements are never written.
 *
 * One generic "sweep" block computes  dst[i,j] = 0.2 * (5-point sum over src)
 * and is executed twice per step with the roles of A and B exchanged.
 *
 * Inner loops use AVX2 (4 doubles at a time) plus a scalar tail.  The sum is
 * evaluated in the same left-to-right order as written above.
 *
 * Register use inside a sweep:
 *   r13 = n                rbp = 8*n (row bytes)
 *   r14 = src pointer      r15 = dst pointer   (exchanged after every sweep)
 *   rsi = src base of row i       rcx = src base of row i-1
 *   rdx = src base of row i+1     rdi = dst base of row i
 *   r11 = byte offset of column j within the row
 *   r10 = n-2 (row/column count)  r9 = row counter
 *   rax = vector iterations       r8  = scalar tail iterations
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* tsteps                       */
        movq    %rsi, %r13              /* n                            */
        movq    %rdx, %r14              /* A  -> src of the first sweep */
        movq    %rcx, %r15              /* B  -> dst of the first sweep */

        testq   %r12, %r12
        jle     .Lexit

        movq    %r13, %rbp
        salq    $3, %rbp                /* rbp = row bytes = 8*n        */

        vbroadcastsd .LC0(%rip), %ymm15 /* ymm15 = [0.2 0.2 0.2 0.2]    */

        /* ------------------- loop over time steps ------------------- */
.Ltstep:
        movl    $2, %ebx                /* two sweeps per time step     */
.Lphase:

        /* ============ one sweep:  dst <- 0.2 * 5-point(src) ============ */
        movq    %r13, %r10
        subq    $2, %r10                /* W = n-2 (updated columns)    */
        jle     .Lsweep_done
        movq    %r10, %r9               /* W rows to update             */

        leaq    (%r14,%rbp), %rsi       /* src row i   (i = 1)          */
        movq    %r14, %rcx              /* src row i-1                  */
        leaq    (%r14,%rbp,2), %rdx     /* src row i+1                  */
        leaq    (%r15,%rbp), %rdi       /* dst row i                    */

.Lrow:
        xorq    %r11, %r11              /* column offset, j = 1         */
        movq    %r10, %rax
        shrq    $2, %rax                /* W / 4 vector iterations      */
        movq    %r10, %r8
        andq    $3, %r8                 /* W % 4 scalar iterations      */
        testq   %rax, %rax
        jz      .Lscalar

        .p2align 4
.Lvector:
        /* element t of the result: src[i][j+t] + src[i][j+t-1]
                                 + src[i][j+t+1] + src[i+1][j+t] + src[i-1][j+t] */
        vmovupd 8(%rsi,%r11), %ymm1     /* src[i][j .. j+3]             */
        vaddpd  (%rsi,%r11), %ymm1, %ymm1       /* + src[i][j-1 .. j+2] */
        vaddpd  16(%rsi,%r11), %ymm1, %ymm1     /* + src[i][j+1 .. j+4] */
        vaddpd  8(%rdx,%r11), %ymm1, %ymm1      /* + src[i+1][j .. j+3] */
        vaddpd  8(%rcx,%r11), %ymm1, %ymm1      /* + src[i-1][j .. j+3] */
        vmulpd  %ymm15, %ymm1, %ymm1            /* * 0.2                */
        vmovupd %ymm1, 8(%rdi,%r11)     /* dst[i][j .. j+3]             */
        addq    $32, %r11
        decq    %rax
        jnz     .Lvector

.Lscalar:
        testq   %r8, %r8
        jz      .Lrow_done
.Lscalar_loop:
        vmovsd  8(%rsi,%r11), %xmm1     /* src[i][j]                    */
        vaddsd  (%rsi,%r11), %xmm1, %xmm1       /* + src[i][j-1]        */
        vaddsd  16(%rsi,%r11), %xmm1, %xmm1     /* + src[i][j+1]        */
        vaddsd  8(%rdx,%r11), %xmm1, %xmm1      /* + src[i+1][j]        */
        vaddsd  8(%rcx,%r11), %xmm1, %xmm1      /* + src[i-1][j]        */
        vmulsd  %xmm15, %xmm1, %xmm1            /* * 0.2                */
        vmovsd  %xmm1, 8(%rdi,%r11)     /* dst[i][j]                    */
        addq    $8, %r11
        decq    %r8
        jnz     .Lscalar_loop

.Lrow_done:
        addq    %rbp, %rsi              /* next row                     */
        addq    %rbp, %rcx
        addq    %rbp, %rdx
        addq    %rbp, %rdi
        decq    %r9
        jnz     .Lrow

.Lsweep_done:
        xchgq   %r14, %r15              /* swap src and dst             */
        decl    %ebx
        jnz     .Lphase
        decq    %r12
        jnz     .Ltstep

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.LC0:
        .quad   0x3fc999999999999a      /* 0.2 (round-to-nearest) */

        .section .note.GNU-stack,"",@progbits
