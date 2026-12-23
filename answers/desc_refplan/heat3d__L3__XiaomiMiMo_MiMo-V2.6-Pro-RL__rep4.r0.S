/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n x n arrays, element (i,j,k) lies at (i*n + j)*n + k.
 * tsteps times:  B = A + 0.125 * (D_i + D_j + D_k) on the interior,
 * and then the same from B back into A.  Realised as 2*tsteps "half steps"
 * that alternate the roles of A and B (rdx = source, rcx = destination).
 *
 * Interior update of (i,j,k):
 *   d_i = a[i+1][j][k] - 2*a[i][j][k] + a[i-1][j][k]
 *   d_j = a[i][j+1][k] - 2*a[i][j][k] + a[i][j-1][k]
 *   d_k = a[i][j][k+1] - 2*a[i][j][k] + a[i][j][k-1]
 *   dst = c + 0.125*d_i + 0.125*d_j + 0.125*d_k     with c = a[i][j][k]
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B (leaf function).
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

        leaq    (%rdi,%rdi), %rdi               /* full steps -> half steps  */
        testq   %rdi, %rdi
        jz      .Ldone

        vbroadcastsd    .LC0(%rip), %ymm15      /* 0.125 everywhere          */

        movq    %rsi, %r15
        imulq   %rsi, %r15                      /* n * n                     */
        salq    $3, %r15                        /* 8*n*n : bytes per i-plane */

.Lhalf:
        movl    $1, %r8d                        /* i = 1                     */
.Li:
        movl    $1, %r9d                        /* j = 1                     */
.Lj:
        /* r11 = end of the vector part over k = 1 + ((n-2) & -4) */
        leaq    -2(%rsi), %r11
        andq    $-4, %r11
        incq    %r11

        /* byte offset of the line (i,j,0): ((i*n + j)*n)*8 */
        movq    %rsi, %rax
        imulq   %r8, %rax                       /* i * n                     */
        addq    %r9, %rax                       /* i * n + j                 */
        imulq   %rsi, %rax                      /* (i*n + j) * n             */
        salq    $3, %rax
        movq    %rax, %r14
        addq    %rcx, %r14                      /* dst line  (i,j,·)         */
        addq    %rdx, %rax                      /* src line  (i,j,·)         */

        movq    %rax, %rbx
        subq    %r15, %rbx                      /* src line  (i-1,j,·)       */
        leaq    (%rax,%r15), %rbp               /* src line  (i+1,j,·)       */
        leaq    0(,%rsi,8), %r10                /* 8 * n                     */
        leaq    (%rax,%r10), %r13               /* src line  (i,j+1,·)       */
        movq    %rax, %r12
        subq    %r10, %r12                      /* src line  (i,j-1,·)       */

        /* ---------------- vector part: 4 k's at a time ---------------- */
        movl    $1, %r10d                       /* k = 1                     */
        cmpq    %r11, %r10
        jge     .Lscalar
.Lvec:
        vmovupd (%rax,%r10,8), %ymm0            /* c                         */
        vaddpd  %ymm0, %ymm0, %ymm1             /* 2 * c                     */

        vmovupd (%rbp,%r10,8), %ymm5            /* (i+1)                     */
        vsubpd  %ymm1, %ymm5, %ymm5             /* (i+1) - 2c                */
        vmovupd (%rbx,%r10,8), %ymm2            /* (i-1)                     */
        vaddpd  %ymm2, %ymm5, %ymm2             /* d_i                       */

        vmovupd (%r13,%r10,8), %ymm5            /* (j+1)                     */
        vsubpd  %ymm1, %ymm5, %ymm5             /* (j+1) - 2c                */
        vmovupd (%r12,%r10,8), %ymm3            /* (j-1)                     */
        vaddpd  %ymm3, %ymm5, %ymm3             /* d_j                       */

        vmovupd 8(%rax,%r10,8), %ymm5           /* (k+1)                     */
        vsubpd  %ymm1, %ymm5, %ymm5             /* (k+1) - 2c                */
        vmovupd -8(%rax,%r10,8), %ymm4          /* (k-1)                     */
        vaddpd  %ymm4, %ymm5, %ymm4             /* d_k                       */

        vmulpd  %ymm15, %ymm2, %ymm5            /* 0.125 * d_i               */
        vaddpd  %ymm5, %ymm0, %ymm5             /* c + 0.125*d_i             */
        vmulpd  %ymm15, %ymm3, %ymm6            /* 0.125 * d_j               */
        vaddpd  %ymm6, %ymm5, %ymm5             /* + 0.125*d_j               */
        vmulpd  %ymm15, %ymm4, %ymm6            /* 0.125 * d_k               */
        vaddpd  %ymm6, %ymm5, %ymm5             /* + 0.125*d_k               */
        vmovupd %ymm5, (%r14,%r10,8)

        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .Lvec

        /* ---------------- scalar tail over k (0..3 left) -------------- */
.Lscalar:
        leaq    -1(%rsi), %r11                  /* k < n-1                   */
        cmpq    %r11, %r10
        jge     .Ljdone
.Lsc:
        vmovsd  (%rax,%r10,8), %xmm0            /* c                         */
        vaddsd  %xmm0, %xmm0, %xmm1             /* 2 * c                     */

        vmovsd  (%rbp,%r10,8), %xmm5            /* (i+1)                     */
        vsubsd  %xmm1, %xmm5, %xmm5             /* (i+1) - 2c                */
        vmovsd  (%rbx,%r10,8), %xmm2            /* (i-1)                     */
        vaddsd  %xmm2, %xmm5, %xmm2             /* d_i                       */

        vmovsd  (%r13,%r10,8), %xmm5            /* (j+1)                     */
        vsubsd  %xmm1, %xmm5, %xmm5             /* (j+1) - 2c                */
        vmovsd  (%r12,%r10,8), %xmm3            /* (j-1)                     */
        vaddsd  %xmm3, %xmm5, %xmm3             /* d_j                       */

        vmovsd  8(%rax,%r10,8), %xmm5           /* (k+1)                     */
        vsubsd  %xmm1, %xmm5, %xmm5             /* (k+1) - 2c                */
        vmovsd  -8(%rax,%r10,8), %xmm4          /* (k-1)                     */
        vaddsd  %xmm4, %xmm5, %xmm4             /* d_k                       */

        vmulsd  %xmm15, %xmm2, %xmm5            /* 0.125 * d_i               */
        vaddsd  %xmm5, %xmm0, %xmm5             /* c + 0.125*d_i             */
        vmulsd  %xmm15, %xmm3, %xmm6            /* 0.125 * d_j               */
        vaddsd  %xmm6, %xmm5, %xmm5             /* + 0.125*d_j               */
        vmulsd  %xmm15, %xmm4, %xmm6            /* 0.125 * d_k               */
        vaddsd  %xmm6, %xmm5, %xmm5             /* + 0.125*d_k               */
        vmovsd  %xmm5, (%r14,%r10,8)

        incq    %r10
        cmpq    %r11, %r10
        jl      .Lsc

        /* ---------------- next j, next i ------------------------------- */
.Ljdone:
        incq    %r9
        leaq    -1(%rsi), %rax                  /* n - 1                     */
        cmpq    %rax, %r9
        jl      .Lj

        incq    %r8
        leaq    -1(%rsi), %rax
        cmpq    %rax, %r8
        jl      .Li

        /* half step done: swap source and destination, count down */
        movq    %rdx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rcx
        decq    %rdi
        jnz     .Lhalf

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

        .section .rodata
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
