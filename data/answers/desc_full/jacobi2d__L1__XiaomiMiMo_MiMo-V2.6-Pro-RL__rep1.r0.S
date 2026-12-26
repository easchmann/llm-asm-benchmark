/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  tsteps = rdi, n = rsi, A = rdx, B = rcx
 *
 * A and B are n x n, row major.  Only interior points (1 <= i,j <= n-2)
 * are updated, the boundary is read but never written.
 *
 *   repeat tsteps times:
 *       B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
 *       A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
 *
 * Register allocation
 *   rbx  = tsteps counter
 *   r15  = n
 *   r12  = row stride = 8*n
 *   r13  = A base, r14 = B base
 *   r11  = vcnt = (n-2) & ~3          (columns done in the vector loop)
 *   r10  = tail = (n-2) & 3           (columns done with scalar code)
 *   r9   = end byte offset = 8 + 8*vcnt  (= first tail column offset)
 *   ymm5 = broadcast 0.2 (xmm5 low lane = 0.2 as well)
 *
 * Inside a sweep:
 *   rax = src row i-1, rcx = src row i, rdx = src row i+1, rsi = dst row i
 *   rdi = byte offset of the current column j
 *   r8/r11 = scratch counters
 */

        .text

/* ---------------------------------------------------------------
 * SWEEP  SREG, DREG
 *   SREG = base of the matrix read, DREG = base of the matrix written
 * --------------------------------------------------------------- */
        .macro  SWEEP  SREG, DREG
        movq    \SREG, %rcx
        leaq    (%rcx,%r12), %rcx       /* src row i   (i = 1)      */
        movq    %rcx, %rax
        subq    %r12, %rax              /* src row i-1              */
        leaq    (%rcx,%r12), %rdx       /* src row i+1              */
        movq    \DREG, %rsi
        addq    %r12, %rsi              /* dst row i                */
        leaq    -2(%r15), %r11          /* # of interior rows       */

1:      /* ---------------- row loop ---------------- */
        movl    $8, %edi                /* offset of column j = 1   */

2:      /* ---------------- 4-wide inner loop ---------------- */
        cmpq    %r9, %rdi
        jae     3f
        vmovupd (%rcx,%rdi), %ymm0      /* src[i  ][j .. j+3]       */
        vmovupd -8(%rcx,%rdi), %ymm1    /* src[i  ][j-1 .. j+2]     */
        vmovupd 8(%rcx,%rdi), %ymm2     /* src[i  ][j+1 .. j+4]     */
        vmovupd (%rax,%rdi), %ymm3      /* src[i-1][j .. j+3]       */
        vmovupd (%rdx,%rdi), %ymm4      /* src[i+1][j .. j+3]       */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0     /* * 0.2                    */
        vmovupd %ymm0, (%rsi,%rdi)      /* dst[i][j .. j+3]         */
        addq    $32, %rdi
        jmp     2b

3:      /* ---------------- scalar tail ---------------- */
        movq    %r9, %rdi               /* first tail column offset */
        movq    %r10, %r8               /* tail column count        */
4:
        testq   %r8, %r8
        jz      5f
        vmovsd  (%rcx,%rdi), %xmm0      /* src[i][j]                */
        vaddsd  -8(%rcx,%rdi), %xmm0, %xmm0   /* src[i][j-1]       */
        vaddsd  8(%rcx,%rdi), %xmm0, %xmm0    /* src[i][j+1]       */
        vaddsd  (%rax,%rdi), %xmm0, %xmm0     /* src[i-1][j]       */
        vaddsd  (%rdx,%rdi), %xmm0, %xmm0     /* src[i+1][j]       */
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rdi)      /* dst[i][j]                */
        addq    $8, %rdi
        decq    %r8
        jmp     4b

5:      /* ---------------- next row ---------------- */
        addq    %r12, %rax
        addq    %r12, %rcx
        addq    %r12, %rdx
        addq    %r12, %rsi
        decq    %r11
        jnz     1b
        .endm


        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* tsteps                   */
        movq    %rsi, %r15              /* n                        */
        movq    %rdx, %r13              /* A                        */
        movq    %rcx, %r14              /* B                        */

        testq   %rbx, %rbx
        jle     .Lexit
        cmpq    $3, %r15
        jl      .Lexit

        leaq    (,%r15,8), %r12         /* row stride in bytes      */

        leaq    -2(%r15), %r10          /* c = n-2 interior cols    */
        movq    %r10, %r11
        andq    $-4, %r11               /* vcnt = c & ~3            */
        subq    %r11, %r10              /* tail = c & 3             */
        leaq    8(,%r11,8), %r9         /* end offset = 8+8*vcnt    */

        vbroadcastsd .LC0(%rip), %ymm5  /* 0.2                      */

.Ltstep:
        SWEEP   %r13, %r14              /* B <- f(A)                */
        SWEEP   %r14, %r13              /* A <- f(B)                */
        decq    %rbx
        jnz     .Ltstep

        vzeroupper
.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
