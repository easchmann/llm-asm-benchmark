/*
 * mvt -- PolyBench-style matrix-vector kernel.
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A)
 *
 *     for i in [0,n):  x1[i] += sum_j A[i*n+j] * y_1[j]
 *     for i in [0,n):  x2[i] += sum_j A[j*n+i] * y_2[j]
 *
 * x86-64 Linux, System V ABI, GNU as (AT&T syntax).
 * Uses 256-bit AVX plus FMA instructions only (no AVX-512),
 * no calls, no static data, n is a runtime argument (n >= 1),
 * no alignment assumptions are made on any array.
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        endbr64
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Stash arguments in callee-saved registers. */
        movq    %rdi, %rbx              /* rbx = n                        */
        movq    %rsi, %rbp              /* rbp = x1                       */
        movq    %rdx, %r12              /* r12 = x2                       */
        movq    %rcx, %r15              /* r15 = y_1                      */
        movq    %r8,  %r13              /* r13 = y_2                      */
        movq    %r9,  %r14              /* r14 = A                        */

/* ==================================================================== */
/* Part 1: x1[i] += dot(A row i, y_1)                                    */
/* ==================================================================== */
        movq    %r14, %r9               /* r9 = current A row pointer     */
        xorl    %r10d, %r10d            /* i = 0                          */
.Lrow:
        movq    %r15, %rcx              /* rcx = y_1 element pointer      */
        vpxor   %xmm0, %xmm0, %xmm0     /* acc0 = 0                       */
        vpxor   %xmm1, %xmm1, %xmm1     /* acc1 = 0                       */
        vpxor   %xmm5, %xmm5, %xmm5     /* scalar tail accumulator        */
        movq    %rbx, %rdx              /* rdx = doubles left in the row  */
        .p2align 4
.Lvec1:                                 /* 8 doubles per iteration        */
        cmpq    $8, %rdx
        jl      .Ltail1
        vmovupd (%r9), %ymm2            /* A[i][j..j+3]                   */
        vfmadd231pd (%rcx), %ymm2, %ymm0    /* acc0 += A * y_1            */
        vmovupd 32(%r9), %ymm2
        vfmadd231pd 32(%rcx), %ymm2, %ymm1  /* acc1 += A * y_1            */
        addq    $64, %r9
        addq    $64, %rcx
        subq    $8, %rdx
        jmp     .Lvec1
.Ltail1:                                /* 0..7 doubles, scalar           */
        testq   %rdx, %rdx
        je      .Lred1
.Ltail1_loop:
        vmovsd  (%r9), %xmm2            /* A[i][j]                        */
        vfmadd231sd (%rcx), %xmm2, %xmm5    /* tail += A * y_1            */
        addq    $8, %r9
        addq    $8, %rcx
        decq    %rdx
        jne     .Ltail1_loop
.Lred1:                                 /* horizontal reduction           */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0             /* add scalar tail        */
        vaddsd  (%rbp,%r10,8), %xmm0, %xmm0     /* add existing x1[i]     */
        vmovsd  %xmm0, (%rbp,%r10,8)            /* store x1[i]            */
        incq    %r10                    /* r9 already points to next row  */
        cmpq    %rbx, %r10
        jl      .Lrow

/* ==================================================================== */
/* Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]                              */
/*  Same per-element accumulation order over j as the plain nested      */
/*  loop, reordered to be cache friendly and vectorizable:              */
/*      for each row j of A:   x2[:] += A row j * y_2[j]                 */
/* ==================================================================== */
        movq    %r14, %r11              /* r11 = current A row pointer    */
        movq    %r13, %rcx              /* rcx = y_2 element pointer      */
        xorl    %r10d, %r10d            /* j = 0                          */
.Lcol:
        movq    %r12, %rdx              /* rdx = x2 element pointer       */
        vbroadcastsd (%rcx), %ymm4      /* y4 = y_2[j] in every lane      */
        movq    %rbx, %rdi              /* rdi = doubles left in the row  */
        .p2align 4
.Lvec2:                                 /* 8 doubles per iteration        */
        cmpq    $8, %rdi
        jl      .Ltail2
        vmovupd (%rdx), %ymm0
        vfmadd231pd (%r11), %ymm4, %ymm0    /* x2 += y_2[j] * A[j][i..i+3] */
        vmovupd 32(%rdx), %ymm1
        vfmadd231pd 32(%r11), %ymm4, %ymm1
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm1, 32(%rdx)
        addq    $64, %rdx
        addq    $64, %r11
        subq    $8, %rdi
        jmp     .Lvec2
.Ltail2:                                /* 0..7 doubles, scalar           */
        testq   %rdi, %rdi
        je      .Lnext
.Ltail2_loop:
        vmovsd  (%rdx), %xmm0
        vfmadd231sd (%r11), %xmm4, %xmm0    /* xmm0 += y_2[j] * A[j][k]   */
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        addq    $8, %r11
        decq    %rdi
        jne     .Ltail2_loop
.Lnext:
        addq    $8, %rcx                /* next y_2 element               */
        incq    %r10                    /* r11 has advanced one full row  */
        cmpq    %rbx, %r10
        jl      .Lcol

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
