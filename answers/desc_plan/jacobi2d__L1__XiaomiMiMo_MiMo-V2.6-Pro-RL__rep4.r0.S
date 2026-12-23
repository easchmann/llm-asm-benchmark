/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V AMD64 ABI, GNU as (AT&T syntax), Linux.
 *
 * A and B are n x n row-major matrices.  Each time step performs
 *      B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *      A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * over the interior 1 <= i,j <= n-2.  Implemented as 2*tsteps identical
 * "dst <- stencil(src)" sweeps, swapping src/dst after every sweep.
 *
 * Uses only AVX (256-bit) instructions; no calls are made.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d,@function
        .p2align 4
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* keep 16-byte stack alignment   */

        cmpq    $1, %rdi                /* tsteps < 1 ? nothing to do    */
        jl      .Lepilogue
        cmpq    $3, %rsi                /* n < 3 ? interior is empty     */
        jl      .Lepilogue

        movq    %rsi, %r12              /* r12 = n                       */
        leaq    0(,%rsi,8), %r13        /* r13 = stride S = 8*n bytes    */
        movq    %rdx, %r14              /* r14 = src  (starts at A)      */
        movq    %rcx, %r15              /* r15 = dst  (starts at B)      */
        leaq    (%rdi,%rdi), %rbx       /* rbx = 2*tsteps sweeps         */

        leaq    -2(%rsi), %r8           /* r8 = n-2                      */
        movq    %r8, %r9
        shrq    $2, %r8                 /* r8 = vcnt = (n-2)/4           */
        andq    $3, %r9                 /* r9 = rem  = (n-2)%4           */

        vbroadcastsd .Lfifth(%rip), %ymm0   /* ymm0 = [0.2 x 4], xmm0 = 0.2 */

        .p2align 4
.Lsweep:
        /* ---- set up four rolling row pointers ------------------------ */
        /* rdx = row i-1, rax = row i, rsi = row i+1, rdi = dst row i   */
        movq    %r14, %rdx              /* p_up   = src + 0*S            */
        leaq    (%r14,%r13), %rax       /* p_mid  = src + 1*S            */
        leaq    (%r14,%r13,2), %rsi     /* p_down = src + 2*S            */
        leaq    (%r15,%r13), %rdi       /* p_dst  = dst + 1*S            */

        movq    %r12, %rbp              /* rows = n-2                    */
        subq    $2, %rbp

        .p2align 4
.Lrow:
        movl    $8, %ecx                /* rcx = 8*j, first j = 1        */

        /* ---- 4-column vector loop ----------------------------------- */
        movq    %r8, %r10
        testq   %r10, %r10
        je      .Lscalar
        .p2align 4
.Lvec:
        vmovupd (%rax,%rcx), %ymm2              /* center  j..j+3       */
        vmovupd -8(%rax,%rcx), %ymm1            /* left    j-1..j+2     */
        vaddpd  %ymm1, %ymm2, %ymm2             /* center + left        */
        vmovupd 8(%rax,%rcx), %ymm1             /* right   j+1..j+4     */
        vaddpd  %ymm1, %ymm2, %ymm2             /* + right              */
        vmovupd (%rsi,%rcx), %ymm1              /* down    (i+1)        */
        vaddpd  %ymm1, %ymm2, %ymm2             /* + down               */
        vmovupd (%rdx,%rcx), %ymm1              /* up      (i-1)        */
        vaddpd  %ymm1, %ymm2, %ymm2             /* + up                 */
        vmulpd  %ymm0, %ymm2, %ymm2             /* * 0.2                */
        vmovupd %ymm2, (%rdi,%rcx)              /* store j..j+3         */
        addq    $32, %rcx
        decq    %r10
        jne     .Lvec

        /* ---- scalar tail, 0..3 elements ---------------------------- */
        .p2align 4
.Lscalar:
        movq    %r9, %r11
        testq   %r11, %r11
        je      .Lrow_next
        .p2align 4
.Lscal:
        vmovsd  (%rax,%rcx), %xmm2              /* center               */
        vmovsd  -8(%rax,%rcx), %xmm1            /* left                 */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  8(%rax,%rcx), %xmm1             /* right                */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rsi,%rcx), %xmm1              /* down                 */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rdx,%rcx), %xmm1              /* up                   */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2             /* * 0.2                */
        vmovsd  %xmm2, (%rdi,%rcx)
        addq    $8, %rcx
        decq    %r11
        jne     .Lscal

        /* ---- next row ---------------------------------------------- */
.Lrow_next:
        addq    %r13, %rdx
        addq    %r13, %rax
        addq    %r13, %rsi
        addq    %r13, %rdi
        decq    %rbp
        jne     .Lrow

        /* ---- next half-sweep: swap source and destination ----------- */
        xchgq   %r14, %r15
        decq    %rbx
        jne     .Lsweep

.Lepilogue:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section        .rodata
        .p2align 3
.Lfifth:
        .double 0.2
