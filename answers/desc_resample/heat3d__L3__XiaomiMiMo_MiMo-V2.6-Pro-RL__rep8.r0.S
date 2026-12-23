/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  Layout: element (i,j,k) of an n x n x n array is at ((i*n)+j)*n + k,
 *  i.e. k is the contiguous (fastest) index.
 *
 *  One time step consists of two half steps:
 *
 *    B[i][j][k] =   0.125*(A[i+1][j][k] - 2.0*A[i][j][k] + A[i-1][j][k])
 *                 + 0.125*(A[i][j+1][k] - 2.0*A[i][j][k] + A[i][j-1][k])
 *                 + 0.125*(A[i][j][k+1] - 2.0*A[i][j][k] + A[i][j][k-1])
 *                 + A[i][j][k]
 *
 *  followed by the same stencil applied to B writing into A.  Only interior
 *  points 1 <= i,j,k <= n-2 are written, boundaries of both arrays stay as
 *  they were.
 *
 *  The greedy inner loop works on 4 doubles (256 bit AVX) at a time over k,
 *  with a short scalar (SSE) tail; a whole half step (A -> B or B -> A) is
 *  done by one pass of the sweep code, and the half steps alternate by
 *  swapping the source/destination pointers.
 *
 *  Register map used by the sweep:
 *    %rbp   n                     %r12  8*n*n  (plane stride, bytes)
 *    %r13   8*n   (row stride)    %rbx  number of half steps still to do
 *    %r14   source base           %r15  destination base
 *    %r10   source plane base     %r8   destination plane base
 *    %rdi   &src[i][j-1][k]       %r11  &src[i-1][j][k]
 *    %rsi   &dst[i][j][k]         %rax  i counter, %r9  j counter
 *    %rcx   vector counter        %rdx  scalar tail counter
 */

        .text
        .p2align 4,,15
        .globl  heat3d
        .type   heat3d,@function

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbp              /* rbp = n                        */
        leaq    (,%rsi,8), %r13         /* r13 = 8*n    row stride        */
        movq    %r13, %r12
        imulq   %rsi, %r12              /* r12 = 8*n*n  plane stride      */
        leaq    (%rdi,%rdi), %rbx       /* rbx = 2*tsteps half steps      */
        movq    %rdx, %r14              /* source array                   */
        movq    %rcx, %r15              /* destination array              */

        vbroadcastsd .Ltwo(%rip), %ymm8     /* ymm8 = 2.0                 */
        vbroadcastsd .Leighth(%rip), %ymm9  /* ymm9 = 0.125               */

        testq   %rbx, %rbx
        jz      .Ldone

        .p2align 4
/* ------------------------------------------------------------------ */
/*  one half step:  dst = f(src)   for all interior points              */
/* ------------------------------------------------------------------ */
.Lsweep:
        leaq    -2(%rbp), %rax          /* i = 1 .. n-2  planes          */
        movq    %r14, %r10              /* src plane accumulator          */
        movq    %r15, %r8               /* dst plane accumulator          */

.Liloop:
        addq    %r12, %r10              /* -> &src[i][0][0]               */
        addq    %r12, %r8               /* -> &dst[i][0][0]               */
        leaq    8(%r10), %rdi           /* &src[i][0][1]  (j-1 row, k=1)  */
        movq    %rdi, %r11
        subq    %r12, %r11              /* &src[i-1][0][1]                */
        leaq    8(%r8,%r13,1), %rsi     /* &dst[i][1][1]                  */
        leaq    -2(%rbp), %r9           /* j = 1 .. n-2  rows             */

.Ljloop:
        leaq    -2(%rbp), %rcx          /* k elements per row: n-2        */
        movq    %rcx, %rdx
        andq    $3, %rdx                /* scalar tail count              */
        shrq    $2, %rcx                /* 256 bit vector count           */
        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lvloop:
        /* ---- gather the seven neighbouring values ------------------- */
        vmovupd  -8(%rdi,%r13,1), %ymm1    /* A[i  ][j  ][k-1]          */
        vmovupd   0(%rdi,%r13,1), %ymm0    /* A[i  ][j  ][k  ]  = c     */
        vmovupd   8(%rdi,%r13,1), %ymm2    /* A[i  ][j  ][k+1]          */
        vmovupd   0(%rdi),        %ymm3    /* A[i  ][j-1][k  ]          */
        vmovupd   0(%rdi,%r13,2), %ymm4    /* A[i  ][j+1][k  ]          */
        vmovupd   0(%r11),        %ymm5    /* A[i-1][j  ][k  ]          */
        vmovupd   0(%r11,%r12,2), %ymm6    /* A[i+1][j  ][k  ]          */

        /* ---- 0.125*(a[i+1] - 2c + a[i-1]) ------------------------- */
        vmulpd %ymm8, %ymm0, %ymm7         /* 2*c                       */
        vsubpd %ymm7, %ymm6, %ymm10        /* a[i+1] - 2c               */
        vaddpd %ymm5, %ymm10, %ymm10       /*            + a[i-1]       */
        vmulpd %ymm9, %ymm10, %ymm10       /* *0.125                    */

        /* ---- 0.125*(a[j+1] - 2c + a[j-1]) ------------------------- */
        vsubpd %ymm7, %ymm4, %ymm11
        vaddpd %ymm3, %ymm11, %ymm11
        vmulpd %ymm9, %ymm11, %ymm11
        vaddpd %ymm11, %ymm10, %ymm10

        /* ---- 0.125*(a[k+1] - 2c + a[k-1]) ------------------------- */
        vsubpd %ymm7, %ymm2, %ymm11
        vaddpd %ymm1, %ymm11, %ymm11
        vmulpd %ymm9, %ymm11, %ymm11
        vaddpd %ymm11, %ymm10, %ymm10

        /* ---- + c  and store -------------------------------------- */
        vaddpd %ymm0, %ymm10, %ymm10
        vmovupd %ymm10, 0(%rsi)

        addq    $32, %rdi
        addq    $32, %r11
        addq    $32, %rsi
        decq    %rcx
        jnz     .Lvloop

        /* ---- scalar tail of 0..3 elements ------------------------ */
.Ltail:
        testq   %rdx, %rdx
        jz      .Lrowdone

        .p2align 4
.Lsloop:
        vmovsd  -8(%rdi,%r13,1), %xmm1     /* A[i][j][k-1]              */
        vmovsd   0(%rdi,%r13,1), %xmm0     /* A[i][j][k  ]              */
        vmovsd   8(%rdi,%r13,1), %xmm2     /* A[i][j][k+1]              */
        vmovsd   0(%rdi),        %xmm3     /* A[i][j-1][k]              */
        vmovsd   0(%rdi,%r13,2), %xmm4     /* A[i][j+1][k]              */
        vmovsd   0(%r11),        %xmm5     /* A[i-1][j][k]              */
        vmovsd   0(%r11,%r12,2), %xmm6     /* A[i+1][j][k]              */

        vmulsd %xmm8, %xmm0, %xmm7
        vsubsd %xmm7, %xmm6, %xmm10
        vaddsd %xmm5, %xmm10, %xmm10
        vmulsd %xmm9, %xmm10, %xmm10

        vsubsd %xmm7, %xmm4, %xmm11
        vaddsd %xmm3, %xmm11, %xmm11
        vmulsd %xmm9, %xmm11, %xmm11
        vaddsd %xmm11, %xmm10, %xmm10

        vsubsd %xmm7, %xmm2, %xmm11
        vaddsd %xmm1, %xmm11, %xmm11
        vmulsd %xmm9, %xmm11, %xmm11
        vaddsd %xmm11, %xmm10, %xmm10

        vaddsd %xmm0, %xmm10, %xmm10
        vmovsd %xmm10, 0(%rsi)

        addq    $8, %rdi
        addq    $8, %r11
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lsloop

        /* ---- next row of the j loop ------------------------------- */
        /*  the pointers advanced by 8*(n-2) bytes inside the row,      */
        /*  the next row is 8*n bytes away, so 16 bytes are left.       */
.Lrowdone:
        addq    $16, %rdi
        addq    $16, %r11
        addq    $16, %rsi
        decq    %r9
        jnz     .Ljloop

        decq    %rax
        jnz     .Liloop

        /* ---- half step finished: swap source and destination ------- */
        xchgq   %r14, %r15
        decq    %rbx
        jnz     .Lsweep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

/* ------------------------------------------------------------------ */
        .section .rodata
        .align 32
.Ltwo:
        .double 2.0
.Leighth:
        .double 0.125
