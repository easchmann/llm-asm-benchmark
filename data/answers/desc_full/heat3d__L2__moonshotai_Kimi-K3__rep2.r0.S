/*
 * heat3d: explicit 3-D heat equation stencil
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Layout: element (i,j,k) of an n x n x n array is at
 * index (i*n + j)*n + k (last index fastest).
 *
 * One step: B <- stencil(A), then A <- stencil(B), for the
 * interior 1 <= i,j,k <= n-2.  Boundaries are never written.
 * Implemented as 2*tsteps alternating sub-iterations.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* 0.125 broadcast to all four lanes of ymm6 */
    vbroadcastsd .LC0(%rip), %ymm6

    /* strides, in bytes */
    movq    %rsi, %rax
    imulq   %rsi, %rax                  /* n*n            */
    leaq    (,%rax,8), %rbp             /* rbp = i-stride = n*n*8 */
    leaq    (,%rsi,8), %rbx             /* rbx = j-stride = n*8   */
    movq    %rbp, %r12
    negq    %r12                        /* r12 = -i-stride */
    movq    %rbx, %r9
    negq    %r9                         /* r9  = -j-stride */

    movq    %rsi, %r10                  /* r10 = n          */
    leaq    (%rdi,%rdi), %r13           /* r13 = 2*tsteps   */
    movq    %rdx, %r14                  /* r14 = src = A    */
    movq    %rcx, %r15
    subq    %rdx, %r15                  /* r15 = dst - src (delta) */

.Lsubstep:
    leaq    -2(%r10), %rcx              /* rcx = m = n-2 (interior extent) */
    leaq    (%r14,%rbp), %rsi           /* rsi = &src(1,0,0)  */
    movq    %rcx, %rdi                  /* rdi = i counter    */

.Li_loop:
    leaq    (%rsi,%rbx), %rdx           /* rdx = &src(i,1,0)  */
    movq    %rcx, %r11                  /* r11 = j counter    */

.Lj_loop:
    leaq    8(%rdx), %r8                /* r8 = &src(i,j,1)   */
    movq    %rcx, %rax                  /* rax = k remaining  */
    cmpq    $4, %rax
    jb      .Lk_scalar_test

    /* vectorized k loop, 4 doubles per iteration */
.Lk_vec:
    vmovupd (%r8),      %ymm0           /* c  = A(i, j, k)   */
    vmovupd (%r8,%rbp), %ymm1           /* ip = A(i+1,j,k)   */
    vmovupd (%r8,%rbx), %ymm2           /* jp = A(i,j+1,k)   */
    vmovupd 8(%r8),     %ymm3           /* kp = A(i,j,k+1)   */
    vaddpd  %ymm0, %ymm0, %ymm4         /* 2c                */
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  (%r8,%r12), %ymm1, %ymm1    /* Di = ip - 2c + im */
    vsubpd  %ymm4, %ymm2, %ymm2
    vaddpd  (%r8,%r9),  %ymm2, %ymm2    /* Dj = jp - 2c + jm */
    vsubpd  %ymm4, %ymm3, %ymm3
    vaddpd  -8(%r8),    %ymm3, %ymm3    /* Dk = kp - 2c + km */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1         /* Di + Dj + Dk      */
    vmulpd  %ymm6, %ymm1, %ymm1         /* 0.125 * (...)     */
    vaddpd  %ymm1, %ymm0, %ymm0         /* c + 0.125 * (...) */
    vmovupd %ymm0, (%r8,%r15)           /* dst(i,j,k)        */
    addq    $32, %r8
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lk_vec

.Lk_scalar_test:
    testq   %rax, %rax
    je      .Lk_done

    /* scalar remainder of the k loop */
.Lk_scalar:
    vmovsd  (%r8),      %xmm0
    vmovsd  (%r8,%rbp), %xmm1
    vmovsd  (%r8,%rbx), %xmm2
    vmovsd  8(%r8),     %xmm3
    vaddsd  %xmm0, %xmm0, %xmm4
    vsubsd  %xmm4, %xmm1, %xmm1
    vaddsd  (%r8,%r12), %xmm1, %xmm1    /* Di */
    vsubsd  %xmm4, %xmm2, %xmm2
    vaddsd  (%r8,%r9),  %xmm2, %xmm2    /* Dj */
    vsubsd  %xmm4, %xmm3, %xmm3
    vaddsd  -8(%r8),    %xmm3, %xmm3    /* Dk */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r15)
    addq    $8, %r8
    subq    $1, %rax
    jne     .Lk_scalar

.Lk_done:
    addq    %rbx, %rdx                  /* next j */
    subq    $1, %r11
    jne     .Lj_loop

    addq    %rbp, %rsi                  /* next i */
    subq    $1, %rdi
    jne     .Li_loop

    /* swap src and dst: src += delta; delta = -delta */
    addq    %r15, %r14
    negq    %r15

    subq    $1, %r13
    jne     .Lsubstep

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   heat3d, .-heat3d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
