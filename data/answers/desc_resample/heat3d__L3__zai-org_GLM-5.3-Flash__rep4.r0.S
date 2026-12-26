/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3D heat equation stencil, GNU assembler (AT&T syntax), x86-64 System V.
 * Uses AVX (256-bit), no AVX-512, no FMA, no external calls.
 *
 * For t steps:
 *   B[i][j][k] = A[i][j][k] + 0.125 * ( lap3(A)[i][j][k] ),  then
 *   A[i][j][k] = B[i][j][k] + 0.125 * ( lap3(B)[i][j][k] ),
 * where lap3 = second difference along i, plus second difference along j,
 * plus second difference along k, each of the form (n_low - 2*p + n_high).
 * Only interior points 1 <= i,j,k <= n-2 are written; boundaries are fixed.
 *
 * Register map (inside sweep macro):
 *   %r12 = n, %rbx = 8n (y stride), %rbp = 8n^2 (x stride),
 *   %r13 = -8n, %r14 = -8n^2, %ymm12 = {0.125 x4}
 *   %r9 plane base, %r11 row base, %r8 center row pointer (advances),
 *   %r10 = dst - src, %r15 plane counter, %rsi row counter, %rax lane counters
 *   %rdi (tsteps), %rdx, %rcx (A, B) are preserved by each sweep.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function

/* HALFS src, dst : one full interior sweep reading "src", writing "dst". */
.macro HALFS src, dst
        movq    \dst, %r10
        subq    \src, %r10          /* r10 = dst - src (store offset)      */
        movq    \src, %r9
        addq    %rbp, %r9           /* r9 = base of plane i = 1            */
        leaq    -2(%r12), %r15      /* number of planes        = n - 2     */
1:
        leaq    (%r9,%rbx), %r11    /* r11 = base of row j = 1 within plane*/
        leaq    -2(%r12), %rsi      /* number of rows          = n - 2     */
2:
        leaq    8(%r11), %r8        /* r8 = &src(plane,row, k=1)           */
        movq    %r12, %rax
        subq    $2, %rax
        shrq    $2, %rax            /* number of full 4-lane vectors       */
        jz      4f
3:      .p2align 4
        vmovupd (%r8), %ymm0        /* center                              */
        vmovupd -8(%r8), %ymm2      /* k-1                                 */
        vmovupd 8(%r8), %ymm1       /* k+1                                 */
        vmovupd (%r8,%r14), %ymm5   /* i-1                                 */
        vmovupd (%r8,%rbp), %ymm6   /* i+1                                 */
        vmovupd (%r8,%r13), %ymm3   /* j-1                                 */
        vmovupd (%r8,%rbx), %ymm4   /* j+1                                 */
        vaddpd  %ymm0, %ymm0, %ymm8 /* 2*center                            */
        vsubpd  %ymm8, %ymm5, %ymm5 /* (i-1) - 2*c                         */
        vaddpd  %ymm6, %ymm5, %ymm5 /* + (i+1)      -> di                  */
        vsubpd  %ymm8, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3 /* dj                                  */
        vsubpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2 /* dk                                  */
        vaddpd  %ymm3, %ymm5, %ymm7 /* di + dj                             */
        vaddpd  %ymm2, %ymm7, %ymm7 /* + dk                                */
        vmulpd  %ymm12, %ymm7, %ymm7/* * 0.125                             */
        vaddpd  %ymm7, %ymm0, %ymm0 /* center + 0.125*lap                  */
        vmovupd %ymm0, (%r8,%r10)   /* store into dst                      */
        addq    $32, %r8
        decq    %rax
        jne     3b
4:
        movq    %r12, %rax
        subq    $2, %rax
        andq    $3, %rax            /* leftover lanes (0..3)               */
        cmpq    $2, %rax
        jb      7f
        /* two leftover lanes (SSE width, VEX-encoded)                  */
        vmovupd (%r8), %xmm0
        vmovupd -8(%r8), %xmm2
        vmovupd 8(%r8), %xmm1
        vmovupd (%r8,%r14), %xmm5
        vmovupd (%r8,%rbp), %xmm6
        vmovupd (%r8,%r13), %xmm3
        vmovupd (%r8,%rbx), %xmm4
        vaddpd  %xmm0, %xmm0, %xmm7
        vsubpd  %xmm7, %xmm5, %xmm5
        vaddpd  %xmm6, %xmm5, %xmm5
        vsubpd  %xmm7, %xmm3, %xmm3
        vaddpd  %xmm4, %xmm3, %xmm3
        vsubpd  %xmm7, %xmm2, %xmm2
        vaddpd  %xmm1, %xmm2, %xmm2
        vaddpd  %xmm3, %xmm5, %xmm7
        vaddpd  %xmm2, %xmm7, %xmm7
        vmulpd  %xmm12, %xmm7, %xmm7
        vaddpd  %xmm7, %xmm0, %xmm0
        vmovupd %xmm0, (%r8,%r10)
        addq    $16, %r8
7:
        testq   $1, %rax
        jz      6f
        /* one leftover lane                                            */
        vmovsd  (%r8), %xmm0
        vmovsd  -8(%r8), %xmm2
        vmovsd  8(%r8), %xmm1
        vmovsd  (%r8,%r14), %xmm5
        vmovsd  (%r8,%rbp), %xmm6
        vmovsd  (%r8,%r13), %xmm3
        vmovsd  (%r8,%rbx), %xmm4
        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm3, %xmm5, %xmm7
        vaddsd  %xmm2, %xmm7, %xmm7
        vmulsd  %xmm12, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%r10)
6:
        addq    %rbx, %r11          /* advance to next row (j+1)           */
        decq    %rsi
        jne     2b
        addq    %rbp, %r9           /* advance to next plane (i+1)         */
        decq    %r15
        jne     1b
.endm

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r12          /* r12 = n                             */
        movq    %rsi, %rbx
        shlq    $3, %rbx            /* rbx = 8*n   (stride along j)        */
        movq    %rsi, %rax
        imulq   %rsi, %rax
        movq    %rax, %rbp
        shlq    $3, %rbp            /* rbp = 8*n^2 (stride along i)        */
        movq    %rbx, %r13
        negq    %r13                /* r13 = -8*n                          */
        movq    %rbp, %r14
        negq    %r14                /* r14 = -8*n^2                        */

        vmovupd .Lc125(%rip), %ymm12

        testq   %rdi, %rdi
        jz      .Ldone
.Ltstep:
        HALFS   %rdx, %rcx          /* A -> B                              */
        HALFS   %rcx, %rdx          /* B -> A                              */
        decq    %rdi
        jne     .Ltstep
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .section .rodata
        .p2align 5
.Lc125:
        .double 0.125, 0.125, 0.125, 0.125

        .size   heat3d, .-heat3d
