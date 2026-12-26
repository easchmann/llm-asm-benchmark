/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 * AVX / AVX2 (256-bit packed doubles) only, no AVX-512, no external calls.
 *
 * Layout:  A[i,j,k] == ((i * n) + j) * n + k        (k is fastest)
 *
 * Per sweep (reading SRC, writing DST), for interior points:
 *   B = 0.125*((A[i+1,j,k] - 2*A[i,j,k]) + A[i-1,j,k])
 *     + 0.125*((A[i,j+1,k] - 2*A[i,j,k]) + A[i,j-1,k])
 *     + 0.125*((A[i,j,k+1] - 2*A[i,j,k]) + A[i,j,k-1])
 *     + A[i,j,k]
 * which is evaluated in exactly this (left to right) order below.
 *
 * Vectorisation is along k (4 doubles per AVX vector).
 *
 * Illustration of the pointers used inside a row:
 *   %r8  -> src[i  , j-1, k]      (k runs 1 .. n-2)
 *   %r9  -> src[i-1, j  , k]
 *   %r10 -> src[i+1, j  , k]
 *   centre row (i,j) is reached via %r8 + R    (R = 8*n)
 *   row (i,j+1)      via %r8 + 2*R
 *   store address    = %r8 + %r11  with %r11 = (dst-src) + R
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

/* --------------------------------------------------------------------
 * PASS SRC, DST : one complete sweep  (SRC, DST are registers)
 * -------------------------------------------------------------------- */
        .macro  PASS  SRC, DST

        movq    %r12, %rax
        subq    $2, %rax                /* rax = n - 2                */
        leaq    (%rbx,%rbx), %rsi       /* rsi = 2*R  = i-step        */
        movq    \DST, %r11
        subq    \SRC, %r11
        addq    %rbx, %r11              /* r11 = (dst - src) + R      */

        leaq    8(\SRC), %r8            /* src[i, 0, 1]               */
        leaq    (%r8,%rbx), %r9         /* src[i-1, 1, 1]             */
        leaq    (%r9,%rbp,2), %r10      /* src[i+1, 1, 1]             */

        movq    %rax, %rdi              /* i loop counter             */
.Li\@:
        movq    %rax, %rcx              /* j loop counter             */
.Lj\@:
        movq    %rax, %rdx              /* k loop counter             */

        /* ---------------- packed part: 4 k at a time ----------- */
        .p2align 4
.Lvec\@:
        cmpq    $4, %rdx
        jb      .Lsc\@

        vmovupd (%r8,%rbx,1),  %ymm0           /* c                */
        vmovupd -8(%r8,%rbx,1),%ymm1           /* c(k-1)           */
        vmovupd 8(%r8,%rbx,1), %ymm2           /* c(k+1)           */
        vmovupd (%r8),         %ymm3           /* src[i,j-1,k]     */
        vmovupd (%r8,%rbx,2),  %ymm4           /* src[i,j+1,k]     */
        vmovupd (%r9),         %ymm5           /* src[i-1,j,k]     */
        vmovupd (%r10),        %ymm6           /* src[i+1,j,k]     */

        vaddpd  %ymm0, %ymm0, %ymm7            /* 2*c              */

        vsubpd  %ymm7, %ymm6, %ymm9            /* i+1 - 2c         */
        vaddpd  %ymm5, %ymm9, %ymm9            /*      + i-1       */
        vmulpd  %ymm8, %ymm9, %ymm9            /* 0.125 * ...      */

        vsubpd  %ymm7, %ymm4, %ymm10           /* j+1 - 2c         */
        vaddpd  %ymm3, %ymm10,%ymm10           /*      + j-1       */
        vmulpd  %ymm8, %ymm10,%ymm10           /* 0.125 * ...      */

        vsubpd  %ymm7, %ymm2, %ymm11           /* k+1 - 2c         */
        vaddpd  %ymm1, %ymm11,%ymm11           /*      + k-1       */
        vmulpd  %ymm8, %ymm11,%ymm11           /* 0.125 * ...      */

        vaddpd  %ymm10, %ymm9, %ymm9           /* t1 + t2          */
        vaddpd  %ymm11, %ymm9, %ymm9           /*      + t3        */
        vaddpd  %ymm0,  %ymm9, %ymm9           /*      + c         */

        vmovupd %ymm9, (%r8,%r11,1)            /* dst[i,j,k]       */

        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %rdx
        jmp     .Lvec\@

        /* ---------------- scalar tail: 0 .. 3 values ---------- */
        .p2align 4
.Lsc\@:
        testq   %rdx, %rdx
        jz      .Lrow\@
.Lscloop\@:
        vmovsd  (%r8,%rbx,1),  %xmm0           /* c                */
        vmovapd %xmm0, %xmm7
        vaddsd  %xmm0, %xmm7, %xmm7            /* 2*c              */

        vmovsd  8(%r8,%rbx,1), %xmm2           /* c(k+1)           */
        vsubsd  %xmm7, %xmm2, %xmm2
        vmovsd  -8(%r8,%rbx,1),%xmm1           /* c(k-1)           */
        vaddsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm8, %xmm2, %xmm2            /* t3 (k direction) */

        vmovsd  (%r10), %xmm6                  /* src[i+1,j,k]     */
        vsubsd  %xmm7, %xmm6, %xmm6
        vmovsd  (%r9),  %xmm5                  /* src[i-1,j,k]     */
        vaddsd  %xmm5, %xmm6, %xmm6
        vmulsd  %xmm8, %xmm6, %xmm6            /* t1 (i direction) */

        vmovsd  (%r8,%rbx,2), %xmm4            /* src[i,j+1,k]     */
        vsubsd  %xmm7, %xmm4, %xmm4
        vmovsd  (%r8), %xmm3                   /* src[i,j-1,k]     */
        vaddsd  %xmm3, %xmm4, %xmm4
        vmulsd  %xmm8, %xmm4, %xmm4            /* t2 (j direction) */

        vaddsd  %xmm4, %xmm6, %xmm6            /* t1 + t2          */
        vaddsd  %xmm2, %xmm6, %xmm6            /*      + t3        */
        vaddsd  %xmm0, %xmm6, %xmm6            /*      + c         */
        vmovsd  %xmm6, (%r8,%r11,1)            /* dst[i,j,k]       */

        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        decq    %rdx
        jnz     .Lscloop\@

        /* ---- row is done: move all pointers to the next row --- */
.Lrow\@:
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        decq    %rcx
        jnz     .Lj\@

        /* ---- slice is done: move to the next i ---------------- */
        addq    %rsi, %r8
        addq    %rsi, %r9
        addq    %rsi, %r10
        decq    %rdi
        jnz     .Li\@
        .endm

/* -------------------------------------------------------------------- */
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* tsteps             */
        movq    %rsi, %r12              /* n                  */
        movq    %rdx, %r13              /* A                  */
        movq    %rcx, %r14              /* B                  */

        testq   %r15, %r15
        jz      .Lret

        leaq    (,%r12,8), %rbx         /* R = 8*n            */
        movq    %r12, %rbp
        imulq   %rbx, %rbp              /* P = 8*n*n          */

        vbroadcastsd .LC0(%rip), %ymm8  /* 0.125              */

.Ltdr:
        PASS    %r13, %r14              /* B = f(A)           */
        PASS    %r14, %r13              /* A = f(B)           */
        decq    %r15
        jnz     .Ltdr

        vzeroupper
.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
