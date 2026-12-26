/*  jacobi2d — x86-64, AT&T syntax, System V AMD64 ABI
 *
 *      void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *  A, B : n x n matrices, row-major: element (i,j) is at index i*n + j.
 *  Both are inputs and outputs; only the interior 1 <= i,j <= n-2 is
 *  stored to, the border rows/columns are fixed boundary values and are
 *  never written.  A and B do not overlap.  n >= 3, tsteps >= 1.
 *
 *  Uses AVX 256-bit packed doubles plus VEX scalar doubles.
 *  No AVX-512, no FMA, no calls to other functions.
 *
 *  NOTE (fix w.r.t. the draft plan): after a row has been handled the
 *  three source row pointers and the destination pointer stand at column
 *  n-1 of the row just finished (they advanced 8*(n-2) bytes).  Advancing
 *  to column 1 of the next row therefore costs
 *          8*n - 8*(n-2) = 16  bytes,
 *  not 8*n bytes.  Hence the row step below is `addq $16, ...`.
 */

        .section .rodata
        .align 8
.Lconst02:
        .double 0.2                      /* 0x3FC999999999999A */

        .text

/* ==================== one sweep (phase) ==============================
 *   jacobi_sweep src dst
 *
 *   src, dst : base registers (written without '%') of the source and of
 *              the destination matrix.
 *   Live in  : %rbx = n-2   (interior row/column count)
 *              %r13 = 8*n   (row stride in bytes)
 *   Clobbers : %rax, %rdx, %rsi, %r10, %r8, %r9, %r11, %ymm0/%xmm0
 *              (%rdi and the callee-saved registers are left alone)
 *
 *   Row pointers maintained in lock-step:
 *      %rax = pC  = &src[  i ][j]      (centre)
 *      %rdx = pUp = &src[ i-1 ][j]     (upper row)
 *      %rsi = pDn = &src[ i+1 ][j]     (lower row)
 *      %r10 = pR  = &dst[  i ][j]
 *   left/up-right neighbours are taken from pC-8 / pC+8.
 *   Per chunk 4 columns are covered (32 bytes), leftover columns
 *   0..3 per row are done one double at a time (scalar tail).
 * =================================================================== */

        .macro jacobi_sweep src dst
        leaq    8(%\src,%r13), %rax              /* pC  = &src[1][1] */
        leaq    8(%\src), %rdx                   /* pUp = &src[0][1] */
        leaq    (%rax,%r13), %rsi                /* pDn = &src[2][1] */
        leaq    8(%\dst,%r13), %r10              /* pR  = &dst[1][1] */
        movq    %rbx, %r8                        /* rows left = n-2  */

1:      movq    %rbx, %r9
        shrq    $2, %r9                          /* vector chunks    */
        jz      3f

2:      vmovupd (%rax), %ymm0                    /* cols  j .. j+3   */
        vaddpd  -8(%rax), %ymm0, %ymm0           /* + cols j-1..j+2  */
        vaddpd  8(%rax), %ymm0, %ymm0            /* + cols j+1..j+4  */
        vaddpd  (%rsi), %ymm0, %ymm0             /* + row  i+1       */
        vaddpd  (%rdx), %ymm0, %ymm0             /* + row  i-1       */
        vmulpd  %ymm15, %ymm0, %ymm0             /* * 0.2            */
        vmovupd %ymm0, (%r10)                    /* store to dst     */
        addq    $32, %rax
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %r10
        decq    %r9
        jnz     2b

3:      movq    %rbx, %r11
        andq    $3, %r11                         /* 0..3 leftover    */
        jz      5f

4:      vmovsd  (%rax), %xmm0
        vaddsd  -8(%rax), %xmm0, %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0
        vaddsd  (%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10)
        addq    $8, %rax
        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %r10
        decq    %r11
        jnz     4b

        /* pointers are now at column n-1 of the row just finished;
           step to column 1 of the next row:  8*n - 8*(n-2) = 16 bytes */
5:      addq    $16, %rax
        addq    $16, %rdx
        addq    $16, %rsi
        addq    $16, %r10
        decq    %r8
        jnz     1b
        .endm

        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* tsteps <= 0 : leave both matrices untouched (C loop semantics) */
        testq   %rdi, %rdi
        jle     .Lreturn

        movq    %rdx, %r14                       /* A               */
        movq    %rcx, %r15                       /* B               */
        leaq    -2(%rsi), %rbx                   /* n-2             */
        movq    %rsi, %r13
        salq    $3, %r13                         /* 8*n = stride    */
        vbroadcastsd .Lconst02(%rip), %ymm15     /* 0.2 in all lanes */

        .p2align 4
.Ltime:
        jacobi_sweep r14 r15                     /* phase 1: B <- A */
        jacobi_sweep r15 r14                     /* phase 2: A <- B */
        decq    %rdi
        jnz     .Ltime

.Lreturn:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
