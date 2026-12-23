/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * A and B are n x n x n arrays of doubles, element (i,j,k) stored at
 * ((i*n+j)*n+k).  Only interior points (1 <= i,j,k <= n-2) are written;
 * every read of a neighbour of an interior point stays inside the
 * allocated arrays.  The two sweeps of every time step are performed
 * alternately with the roles of src and dst exchanged, so 2*tsteps
 * sweeps are executed with src in %r14 and dst in %r15.
 *
 * The k dimension is processed with AVX2 (4 doubles per instruction),
 * a scalar SSE2 loop handles the remaining 0..3 elements of each row.
 *
 * The arithmetic reproduces the given C expression strictly left to
 * right (t1 = (A[i+1]-2*A) + A[i-1], ..., res = A + 0.125*t1 + 0.125*t2
 * + 0.125*t3), so the rounding is identical to a C implementation.
 *
 * Register use
 *   persistent : %r12 = n, %r13 = n*n*8 (plane stride),
 *                %rbx = n*8 (row stride), %r14 = src, %r15 = dst,
 *                %rbp = remaining sweeps, 16(%rsp) = bytes of the
 *                4-wide part of a row
 *   row loops  : %r8 = i counter, %r9 = j counter, %r10 = byte offset
 *                of the current row
 *   row body   : %rax = &src[i][j][k], %rcx = &src[i-1][j][k],
 *                %rdx = &src[i][j-1][k], %rsi = &dst[i][j][k],
 *                %rdi = end pointer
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
        subq    $24, %rsp               /* %rsp stays 16-byte aligned */

        leaq    (%rdi,%rdi,1), %rbp     /* number of sweeps = 2*tsteps */
        movq    %rsi, %r12              /* %r12 = n                    */
        movq    %rdx, %r14              /* %r14 = src = A              */
        movq    %rcx, %r15              /* %r15 = dst = B              */

        movq    %r12, %r13
        imulq   %r12, %r13              /* n*n                          */
        shlq    $3, %r13                /* plane stride in bytes = n*n*8*/
        movq    %r12, %rbx
        shlq    $3, %rbx                /* row stride in bytes = n*8    */

        leaq    -2(%r12), %rax          /* n-2 interior points per row  */
        andq    $-4, %rax               /* round down to multiple of 4  */
        shlq    $3, %rax                /* bytes covered by 4-wide code */
        movq    %rax, 16(%rsp)

        vbroadcastsd  .LC0(%rip), %ymm15        /* ymm15 = 0.125 */

/* ------------------------------------------------------------------ */
/*  all sweeps:  *(r15) = f(*(r14))   for the interior points         */
/* ------------------------------------------------------------------ */
.Lsweep:
        leaq    -2(%r12), %r8                   /* i = 1 .. n-2       */
        leaq    (%r13,%rbx), %r10               /* offset of [1][1][0] */
.Li:
        leaq    -2(%r12), %r9                   /* j = 1 .. n-2       */
.Lj:
        /* ---- per-row pointer set-up -------------------------------- */
        leaq    8(%r14,%r10,1), %rax            /* &src[i][j][1]      */
        movq    %rax, %rcx
        subq    %r13, %rcx                      /* == &src[i-1][j][1] */
        movq    %rax, %rdx
        subq    %rbx, %rdx                      /* == &src[i][j-1][1] */
        leaq    8(%r15,%r10,1), %rsi            /* &dst[i][j][1]      */
        movq    16(%rsp), %rdi
        leaq    (%rax,%rdi,1), %rdi             /* end of 4-wide part */
        cmpq    %rdi, %rax
        jae     .Lscalar                        /* nothing to vectorise */

        .p2align 4
/* ---- 4 elements at a time ---------------------------------------- */
.Lvec:
        vmovupd (%rax), %ymm0                   /* c                 */
        vmovupd 8(%rax), %ymm1                  /* src[i][j][k+1..]  */
        vmovupd -8(%rax), %ymm2                 /* src[i][j][k-1..]  */
        vmovupd (%rcx,%r13,2), %ymm3            /* src[i+1][j][k..]  */
        vmovupd (%rcx), %ymm4                   /* src[i-1][j][k..]  */
        vmovupd (%rdx,%rbx,2), %ymm5            /* src[i][j+1][k..]  */
        vmovupd (%rdx), %ymm6                   /* src[i][j-1][k..]  */

        vaddpd  %ymm0, %ymm0, %ymm7             /* 2*c               */
        vsubpd  %ymm7, %ymm3, %ymm3             /* a[i+1] - 2*c      */
        vaddpd  %ymm4, %ymm3, %ymm3             /*       + a[i-1]    */
        vmulpd  %ymm15, %ymm3, %ymm3            /* *0.125            */
        vaddpd  %ymm0, %ymm3, %ymm3             /* c + 0.125*t1      */

        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3             /* + 0.125*t2        */

        vsubpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3             /* + 0.125*t3        */

        vmovupd %ymm3, (%rsi)

        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rdx
        addq    $32, %rsi
        cmpq    %rdi, %rax
        jb      .Lvec

/* ---- scalar tail (0 .. 3 elements) -------------------------------- */
.Lscalar:
        leaq    (%r14,%r10,1), %rdi             /* &src[i][j][0]     */
        leaq    -8(%rdi,%rbx,1), %rdi           /* end = &src[i][j][n-2] + 8 */
        cmpq    %rdi, %rax
        jae     .Lrowdone
.Lsloop:
        vmovsd  (%rax), %xmm0
        vmovsd  8(%rax), %xmm1
        vmovsd  -8(%rax), %xmm2
        vmovsd  (%rcx,%r13,2), %xmm3
        vmovsd  (%rcx), %xmm4
        vmovsd  (%rdx,%rbx,2), %xmm5
        vmovsd  (%rdx), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3

        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3

        vmovsd  %xmm3, (%rsi)

        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        cmpq    %rdi, %rax
        jb      .Lsloop

/* ---- next row / next plane ---------------------------------------- */
.Lrowdone:
        addq    %rbx, %r10                      /* next j            */
        decq    %r9
        jnz     .Lj
        leaq    (%r10,%rbx,2), %r10             /* skip j = n-1 and j = 0  */
        decq    %r8
        jnz     .Li

        /* exchange source and destination for the next sweep          */
        movq    %r14, %rax
        movq    %r15, %r14
        movq    %rax, %r15
        decq    %rbp
        jnz     .Lsweep

        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LC0:
        .double 0.125
