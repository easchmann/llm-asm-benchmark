/* heat3d - 3D 7-point stencil heat equation solver.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A and B are n x n x n arrays, element (i,j,k) at index (i*n + j)*n + k.
 * Repeats tsteps times:  B <- stencil(A);  A <- stencil(B)
 * where stencil(S)[i][j][k] =
 *     S[i][j][k] * 0.25 + 0.125 * (sum of the 6 face neighbors)
 * Only interior points (1 <= i,j,k <= n-2) are written.
 *
 * GNU assembler, AT&T syntax, System V x86-64 Linux.
 * Uses AVX/AVX2 (256-bit double vectorization with scalar tail).
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .p2align 5
.Lc125:
    .double 0.125
.Lc25:
    .double 0.25

    .text

/*
 * STENCIL src, dst
 *
 * dst[i][j][k] = 0.25*src[i][j][k]
 *              + 0.125*(src[i-1][j][k] + src[i+1][j][k]
 *                     + src[i][j-1][k] + src[i][j+1][k]
 *                     + src[i][j][k-1] + src[i][j][k+1])
 * for all interior i,j,k.
 *
 * Register usage at call time:
 *   %rbx = n
 *   %r8  = 8*n   (row stride in bytes)
 *   %r9  = -8*n
 *   %rsi = 8*n*n (plane stride in bytes)
 *   %rdi = -8*n*n
 *   \src, \dst = source / destination base pointers
 * Clobbers: %rax, %rcx, %rdx, %rsi(unused here), %r10, %r11, %r15, %ymm0-%ymm6.
 * Vector constants in %ymm7 (0.125) and %ymm8 (0.25) are preserved.
 */
    .macro  STENCIL src, dst

    lea     -2(%rbx), %rdx          /* i = n-2, counting down            */
1:  mov     %rbx, %r15
    sub     $2, %r15                /* j = n-2, counting down            */
2:  mov     %rdx, %r11              /* r11 = (i*n + j) * n               */
    imul    %rbx, %r11
    add     %r15, %r11
    imul    %rbx, %r11
    lea     8(\src,%r11,8), %rcx    /* rcx = &src[i][j][1]               */
    lea     8(\dst,%r11,8), %r10    /* r10 = &dst[i][j][1]               */

    /* -------- vectorized k: blocks of 4 -------- */
    mov     %rbx, %rax
    sub     $2, %rax
    shr     $2, %rax                /* number of full 4-lane groups      */
    jz      4f
3:  vmovupd (%rcx), %ymm0           /* center                            */
    vmovupd -8(%rcx), %ymm1         /* k-1                               */
    vmovupd 8(%rcx), %ymm2          /* k+1                               */
    vmovupd (%rcx,%r8), %ymm3       /* j+1 plane                         */
    vmovupd (%rcx,%r9), %ymm4       /* j-1 plane                         */
    vmovupd (%rcx,%rsi), %ymm5      /* i+1 plane                         */
    vmovupd (%rcx,%rdi), %ymm6      /* i-1 plane                         */
    vaddpd  %ymm2, %ymm1, %ymm1     /* (k-1)+(k+1)                       */
    vaddpd  %ymm4, %ymm3, %ymm3     /* (j-1)+(j+1)                       */
    vaddpd  %ymm6, %ymm5, %ymm5     /* (i-1)+(i+1)                       */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1     /* sum of six neighbors              */
    vmulpd  %ymm7, %ymm1, %ymm1     /* * 0.125                           */
    vmulpd  %ymm8, %ymm0, %ymm0     /* center * 0.25                     */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    add     $32, %rcx
    add     $32, %r10
    dec     %rax
    jnz     3b

    /* -------- scalar tail k: remaining 0..3 points -------- */
4:  mov     %rbx, %rax
    sub     $2, %rax
    and     $3, %rax
    jz      6f
5:  vmovsd  (%rcx), %xmm0
    vmovsd  -8(%rcx), %xmm1
    vmovsd  8(%rcx), %xmm2
    vmovsd  (%rcx,%r8), %xmm3
    vmovsd  (%rcx,%r9), %xmm4
    vmovsd  (%rcx,%rsi), %xmm5
    vmovsd  (%rcx,%rdi), %xmm6
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmulsd  %xmm8, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    add     $8, %rcx
    add     $8, %r10
    dec     %rax
    jnz     5b

6:  dec     %r15
    jnz     2b
    dec     %rdx
    jnz     1b

    .endm

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 */
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %rbx              /* rbx = n                           */
    mov     %rdi, %r12              /* r12 = tsteps                      */
    mov     %rdx, %r13              /* r13 = A                           */
    mov     %rcx, %r14              /* r14 = B                           */

    mov     %rbx, %r8
    shl     $3, %r8                 /* r8  = 8*n   (row stride)          */
    mov     %r8, %r9
    neg     %r9                     /* r9  = -8*n                        */
    mov     %rbx, %rsi
    imul    %rbx, %rsi
    shl     $3, %rsi                /* rsi = 8*n*n (plane stride)        */
    mov     %rsi, %rdi
    neg     %rdi                    /* rdi = -8*n*n                      */

    vbroadcastsd .Lc125(%rip), %ymm7
    vbroadcastsd .Lc25(%rip), %ymm8

.Ltimestep:
    STENCIL %r13, %r14              /* B <- stencil(A)                   */
    STENCIL %r14, %r13              /* A <- stencil(B)                   */
    dec     %r12
    jnz     .Ltimestep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
