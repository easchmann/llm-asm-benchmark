/* ---------------------------------------------------------------------------
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A, B are n x n x n arrays, element (i,j,k) at index (i*n + j)*n + k
 * (i.e. the last index runs fastest).
 *
 * Repeat tsteps times:
 *      B[i][j][k] <- f(A)   for 1 <= i,j,k <= n-2
 *      A[i][j][k] <- f(B)   for 1 <= i,j,k <= n-2
 *
 * where   f(X) = X[i][j][k]
 *              + 0.125*(X[i+1][j][k] - 2*X[i][j][k] + X[i-1][j][k])
 *              + 0.125*(X[i][j+1][k] - 2*X[i][j][k] + X[i][j-1][k])
 *              + 0.125*(X[i][j][k+1] - 2*X[i][j][k] + X[i][j][k-1])
 *
 * (algebraically  f(X) = X[i][j][k] * (1 - 6*0.125) + 0.125 * sum(6 neighbours))
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.  AVX2 / SSE2 only.
 * ------------------------------------------------------------------------ */

        .text

/* ---------------------------------------------------------------------------
 * SWEEP SRC, DEL
 *
 * SRC : register with the base address of the source array
 * DEL : register with (destination base - source base)
 *
 * Writes every interior element of the destination array.
 * Clobbers: rax, rcx, rdx, rsi, rdi, r10, r11, xmm0..xmm7 / ymm0..ymm7
 * ------------------------------------------------------------------------ */
        .macro SWEEP SRC, DEL

        movq    \SRC, %rdi
        addq    %r12, %rdi              /* i = 1 : src + i*nplane           */
        movq    %rbx, %rax
        subq    $2, %rax                /* i counter = n-2                  */
1:
        movq    %rdi, %rsi
        addq    %r13, %rsi              /* j = 1 : row start (src)          */
        movq    %rbx, %rcx
        subq    $2, %rcx                /* j counter = n-2                  */
2:
        leaq    8(%rsi), %r10           /* k = 1 : source pointer           */
        movq    %r10, %r11
        addq    \DEL, %r11              /* k = 1 : destination pointer      */
        movq    %rbx, %rdx
        subq    $2, %rdx                /* number of points along k         */
        cmpq    $4, %rdx
        jb      4f

3:      /* -------- 4 points (AVX2) ---------------------------------- */
        vmovupd  (%r10),         %ymm0  /* c                               */
        vmovupd -8(%r10),        %ymm1  /* k-1                             */
        vmovupd  8(%r10),        %ymm2  /* k+1                             */
        vmovupd  (%r10,%r13,1),  %ymm3  /* j+1                             */
        vmovupd  (%r10,%r8,1),   %ymm4  /* j-1                             */
        vmovupd  (%r10,%r12,1),  %ymm5  /* i+1                             */
        vmovupd  (%r10,%r9,1),   %ymm6  /* i-1                             */

        vaddpd   %ymm1, %ymm2, %ymm1
        vaddpd   %ymm4, %ymm3, %ymm3
        vaddpd   %ymm6, %ymm5, %ymm5
        vaddpd   %ymm3, %ymm1, %ymm1
        vaddpd   %ymm5, %ymm1, %ymm1    /* sum of the 6 neighbours         */
        vmulpd   %ymm9, %ymm0, %ymm7    /* 6 * c                           */
        vsubpd   %ymm7, %ymm1, %ymm1    /* sum(neighbours) - 6*c           */
        vmulpd   %ymm8, %ymm1, %ymm1    /* * 0.125                         */
        vaddpd   %ymm0, %ymm1, %ymm1    /* + c                             */
        vmovupd  %ymm1, (%r11)

        addq     $32, %r10
        addq     $32, %r11
        subq     $4, %rdx
        cmpq     $4, %rdx
        jae      3b
        je       5f

4:      /* -------- one point at a time (tail) ----------------------- */
        vmovsd   (%r10),         %xmm0
        vmovsd  -8(%r10),        %xmm1
        vmovsd   8(%r10),        %xmm2
        vmovsd   (%r10,%r13,1),  %xmm3
        vmovsd   (%r10,%r8,1),   %xmm4
        vmovsd   (%r10,%r12,1),  %xmm5
        vmovsd   (%r10,%r9,1),   %xmm6

        vaddsd   %xmm1, %xmm2, %xmm1
        vaddsd   %xmm4, %xmm3, %xmm3
        vaddsd   %xmm6, %xmm5, %xmm5
        vaddsd   %xmm3, %xmm1, %xmm1
        vaddsd   %xmm5, %xmm1, %xmm1
        vmulsd   %xmm9, %xmm0, %xmm7
        vsubsd   %xmm7, %xmm1, %xmm1
        vmulsd   %xmm8, %xmm1, %xmm1
        vaddsd   %xmm0, %xmm1, %xmm1
        vmovsd   %xmm1, (%r11)

        addq     $8, %r10
        addq     $8, %r11
        decq     %rdx
        jnz      4b

5:      /* -------- next row ----------------------------------------- */
        addq    %r13, %rsi
        decq    %rcx
        jnz     2b

        /* -------- next plane --------------------------------------- */
        addq    %r12, %rdi
        decq    %rax
        jnz     1b

        .endm

/* ------------------------------------------------------------------------ */
        .p2align 5
        .globl  heat3d
        .type   heat3d,@function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* slot for the time-step counter   */

        movq    %rdi, (%rsp)            /* tsteps                          */
        movq    %rsi, %rbx              /* n                               */
        movq    %rdx, %r14              /* A                               */
        movq    %rcx, %r15              /* B                               */

        movq    %rbx, %r13
        shlq    $3, %r13                /* line stride   = n*8             */
        movq    %rbx, %r12
        imulq   %rbx, %r12              /* n*n                           */
        shlq    $3, %r12                /* plane stride  = n*n*8           */
        movq    %r13, %r8
        negq    %r8                     /* -line stride                    */
        movq    %r12, %r9
        negq    %r9                     /* -plane stride                   */

        vbroadcastsd .LC0125(%rip), %ymm8   /* 0.125, four times           */
        vbroadcastsd .LC6(%rip),    %ymm9   /* 6.0,   four times           */

        .p2align 5
.Ltsteps:
        /* ---- B <- f(A) ------------------------------------------------- */
        movq    %r15, %rbp
        subq    %r14, %rbp              /* B - A                           */
        SWEEP   %r14, %rbp

        /* ---- A <- f(B) ------------------------------------------------- */
        movq    %r14, %rbp
        subq    %r15, %rbp              /* A - B                           */
        SWEEP   %r15, %rbp

        decq    (%rsp)
        jnz     .Ltsteps

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

/* ------------------------------------------------------------------------ */
        .section .rodata
        .align 8
.LC0125:
        .double 0.125
.LC6:
        .double 6.0

        .section        .note.GNU-stack,"",@progbits
