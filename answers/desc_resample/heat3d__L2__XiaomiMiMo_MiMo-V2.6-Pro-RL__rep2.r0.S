/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  3-D explicit heat equation stencil on an n x n x n grid, row-major with
 *  the last index fastest: element (i,j,k) is at ((i*n + j)*n + k).
 *
 *  One "step" consists of two half steps
 *
 *        B <- f(A)          and then          A <- f(B)
 *
 *  with
 *
 *        f(X)[i,j,k] = X[i,j,k] + 0.125 * ( D_i X + D_j X + D_k X )
 *
 *        D_i X = X[i+1,j,k] - 2*X[i,j,k] + X[i-1,j,k]   (likewise j, k)
 *
 *  evaluated with the natural left-to-right order
 *      D = ((X[nb+] - 2*X) + X[nb-]),   sum = ((D_i + D_j) + D_k),
 *      result = X + 0.125*sum
 *  so the results are bit-for-bit the ones of the plain scalar formulation.
 *
 *  Only interior points (1 <= i,j,k <= n-2) are written; the boundary of
 *  both arrays is read as an input boundary condition and is never touched.
 *
 *  SysV AMD64 ABI:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 *  Register map
 *  ------------------------------------------------------------------------------
 *   %rsi  n                       %r9  8*n     (bytes per row)
 *   %r8   8*n*n (bytes per plane) %r15 scratch / loop limits
 *   %r10  source array base       %r11 destination array base
 *        (the two swap roles after every half step)
 *   %rdi  i counter               %r14 j counter      (%rsp) half-step counter
 *   %rdx  source row (i,j)        %rbx  dest row (i,j)
 *   %rbp  source row (i+1)        %rax  source row (i-1)
 *   %r12  source row (j+1)        %r13  source row (j-1)
 *   %rcx  k (element index inside the row)
 *  ------------------------------------------------------------------------------
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp

        /* ---- constant strides ---------------------------------------- */
        movq    %rsi, %r9
        shlq    $3, %r9                 /* r9 = 8*n      = bytes per row  */
        movq    %rsi, %r8
        imulq   %rsi, %r8
        shlq    $3, %r8                 /* r8 = 8*n*n    = bytes per plane*/

        /* ---- number of half steps = 2*tsteps ------------------------- */
        leaq    (%rdi,%rdi,1), %rax
        movq    %rax, (%rsp)

        /* ---- current array roles ------------------------------------ */
        movq    %rdx, %r10              /* source base                    */
        movq    %rcx, %r11              /* destination base               */

        vbroadcastsd    .LC0(%rip), %ymm8       /* ymm8 <- 0.125         */

/* ====================================================================== */
        .p2align 4
.Lhalf:                                 /* one half step: dst <- f(src)   */
        movq    %rsi, %rdi
        subq    $2, %rdi                /* i iterations: n-2              */
        leaq    (%r10,%r8,1), %rdx
        addq    %r9, %rdx               /* src  at (1,1,0)                */
        leaq    (%r11,%r8,1), %rbx
        addq    %r9, %rbx               /* dst  at (1,1,0)                */

        .p2align 4
.Li:
        movq    %rsi, %r14
        subq    $2, %r14                /* j iterations: n-2              */

        .p2align 4
.Lj:
        /* neighbouring (i,j) rows of the source array */
        leaq    (%rdx,%r8,1), %rbp      /* (i+1, j  )                     */
        movq    %rdx, %rax
        subq    %r8, %rax               /* (i-1, j  )                     */
        leaq    (%rdx,%r9,1), %r12      /* (i  , j+1)                     */
        movq    %rdx, %r13
        subq    %r9, %r13               /* (i  , j-1)                     */

        movl    $1, %ecx                /* k = 1 (first interior element) */
        leaq    -5(%rsi), %r15          /* largest k of a full vector     */

        .p2align 4
.Lvec:                                  /* 4 interior elements at a time  */
        cmpq    %r15, %rcx
        jg      .Lvecend

        vmovupd (%rbp,%rcx,8), %ymm1    /* A[i+1][j][k .. k+3]            */
        vmovupd (%r12,%rcx,8), %ymm3    /* A[i][j+1][k .. k+3]            */
        vmovupd 8(%rdx,%rcx,8), %ymm5   /* A[i][j][k+1 .. k+4]            */
        vmovupd (%rdx,%rcx,8), %ymm0    /* A[i][j][k .. k+3]              */
        vmovupd (%rax,%rcx,8), %ymm2    /* A[i-1][j][k .. k+3]            */
        vmovupd (%r13,%rcx,8), %ymm4    /* A[i][j-1][k .. k+3]            */
        vmovupd -8(%rdx,%rcx,8), %ymm6  /* A[i][j][k-1 .. k+2]            */

        vaddpd  %ymm0, %ymm0, %ymm7     /* 2*A[i][j][k]                   */
        vsubpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1     /* D_i                            */
        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3     /* D_j                            */
        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5     /* D_k                            */
        vaddpd  %ymm3, %ymm1, %ymm1     /* D_i + D_j                      */
        vaddpd  %ymm5, %ymm1, %ymm1     /*       + D_k                    */
        vmulpd  %ymm8, %ymm1, %ymm1     /* * 0.125                        */
        vaddpd  %ymm1, %ymm0, %ymm0     /* + A[i][j][k]                   */
        vmovupd %ymm0, (%rbx,%rcx,8)    /* -> dst row                     */

        addq    $4, %rcx
        jmp     .Lvec

        .p2align 4
.Lvecend:
        addq    $3, %r15                /* r15 = n-2 (last interior k)    */

        .p2align 4
.Lsca:                                  /* remaining 0..3 elements        */
        cmpq    %r15, %rcx
        jg      .Lrowend

        vmovsd  (%rbp,%rcx,8), %xmm1
        vmovsd  (%r12,%rcx,8), %xmm3
        vmovsd  8(%rdx,%rcx,8), %xmm5
        vmovsd  (%rdx,%rcx,8), %xmm0
        vmovsd  (%rax,%rcx,8), %xmm2
        vmovsd  (%r13,%rcx,8), %xmm4
        vmovsd  -8(%rdx,%rcx,8), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7     /* 2*A[i][j][k]                   */
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1     /* D_i                            */
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3     /* D_j                            */
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5     /* D_k                            */
        vaddsd  %xmm3, %xmm1, %xmm1     /* D_i + D_j                      */
        vaddsd  %xmm5, %xmm1, %xmm1     /*       + D_k                    */
        vmulsd  %xmm8, %xmm1, %xmm1     /* * 0.125                        */
        vaddsd  %xmm1, %xmm0, %xmm0     /* + A[i][j][k]                   */
        vmovsd  %xmm0, (%rbx,%rcx,8)    /* -> dst row                     */

        incq    %rcx
        jmp     .Lsca

        .p2align 4
.Lrowend:
        addq    %r9, %rdx               /* next j row                     */
        addq    %r9, %rbx
        decq    %r14
        jnz     .Lj

        /* from (i, n-1, 0) to (i+1, 1, 0) is exactly 2 rows              */
        leaq    (%rdx,%r9,2), %rdx
        leaq    (%rbx,%r9,2), %rbx
        decq    %rdi
        jnz     .Li

        xchgq   %r10, %r11              /* src <-> dst for next half step */
        decq    (%rsp)
        jnz     .Lhalf

/* ====================================================================== */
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

        .section .rodata
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
