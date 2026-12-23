/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Layout: (i,j,k) -> (i*n + j)*n + k   (k is the fastest running index)
 *   row   stride  = n*8
 *   plane stride  = n*n*8
 *
 * One sweep writes only the interior of the destination array from the
 * source array, using exactly the expression
 *     d + 0.125*(dp - 2*d + dm)      for each of the three axes
 * evaluated left to right without fused multiply-adds.  Running 2*tsteps
 * sweeps with A/B alternating as source/destination reproduces the
 * required two-sub-steps-per-timestep behaviour.
 *
 * k (last index) is vectorised:  4 doubles/iter with AVX,
 * 2 doubles/iter with 128-bit ops, and one scalar element at the end.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4

heat3d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              /* rbx  = n                      */
        leaq    (,%rbx,8), %r12         /* r12  = offRow   = 8n          */
        movq    %r12, %r13
        imulq   %rbx, %r13              /* r13  = offPlane = 8n*n        */
        movq    %r12, %r10
        negq    %r10                    /* r10  = -offRow                */
        movq    %r13, %r11
        negq    %r11                    /* r11  = -offPlane              */

        movq    %rdx, %r14              /* r14  = src base               */
        movq    %rcx, %r15              /* r15  = dst base               */

        addq    %rdi, %rdi              /* two sweeps per time step      */

        .p2align 4
.Lsweep:
        /* start of interior row (i = 1, j = 1, k = 1) */
        leaq    (%r14,%r13), %rax
        leaq    (%rax,%r12), %rax
        addq    $8, %rax
        leaq    (%r15,%r13), %r9
        leaq    (%r9,%r12), %r9
        addq    $8, %r9

        leaq    -2(%rbx), %rsi          /* i counter = n-2               */
.Li:
        leaq    -2(%rbx), %rcx          /* j counter = n-2               */
.Lj:
        leaq    -2(%rbx), %r8           /* k counter = n-2               */

        cmpq    $4, %r8
        jb      .Ltail

        .p2align 4
.Lvec:
        /* d = center, 2*d, acc = d */
        vmovupd (%rax), %ymm1
        vaddpd  %ymm1, %ymm1, %ymm2

        /* i direction */
        vmovupd (%rax,%r13), %ymm3      /* A[i+1] */
        vsubpd  %ymm2, %ymm3, %ymm3     /* - 2*d  */
        vmovupd (%rax,%r11), %ymm4      /* A[i-1] */
        vaddpd  %ymm4, %ymm3, %ymm3
        vmulpd  .LC_eighth(%rip), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        /* j direction */
        vmovupd (%rax,%r12), %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmovupd (%rax,%r10), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmulpd  .LC_eighth(%rip), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        /* k direction */
        vmovupd 8(%rax), %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmovupd -8(%rax), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmulpd  .LC_eighth(%rip), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        vmovupd %ymm1, (%r9)

        addq    $32, %rax
        addq    $32, %r9
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lvec

.Ltail:
        testq   %r8, %r8
        jz      .Lrow
        cmpq    $2, %r8
        jb      .Ltail1

        /* ---- tail of 2 elements (128-bit) ---- */
        vmovupd (%rax), %xmm1
        vaddpd  %xmm1, %xmm1, %xmm2

        vmovupd (%rax,%r13), %xmm3
        vsubpd  %xmm2, %xmm3, %xmm3
        vmovupd (%rax,%r11), %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vmulpd  .LC_eighth(%rip), %xmm3, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1

        vmovupd (%rax,%r12), %xmm3
        vsubpd  %xmm2, %xmm3, %xmm3
        vmovupd (%rax,%r10), %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vmulpd  .LC_eighth(%rip), %xmm3, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1

        vmovupd 8(%rax), %xmm3
        vsubpd  %xmm2, %xmm3, %xmm3
        vmovupd -8(%rax), %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vmulpd  .LC_eighth(%rip), %xmm3, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1

        vmovupd %xmm1, (%r9)
        addq    $16, %rax
        addq    $16, %r9
        subq    $2, %r8

.Ltail1:
        testq   %r8, %r8
        jz      .Lrow

        /* ---- tail of 1 element (scalar) ---- */
        vmovsd  (%rax), %xmm1
        vaddsd  %xmm1, %xmm1, %xmm2

        vmovsd  (%rax,%r13), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%rax,%r11), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  .LC_eighth(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1

        vmovsd  (%rax,%r12), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%rax,%r10), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  .LC_eighth(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1

        vmovsd  8(%rax), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  -8(%rax), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  .LC_eighth(%rip), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1

        vmovsd  %xmm1, (%r9)

.Lrow:
        addq    %r12, %rax              /* next (i, j+1) row             */
        addq    %r12, %r9
        decq    %rcx
        jnz     .Lj

        /* after the last row of this i: move to (i+1, j=1) */
        leaq    (%rax,%r12,2), %rax
        leaq    (%r9,%r12,2), %r9
        decq    %rsi
        jnz     .Li

        xchg    %r14, %r15              /* swap source and destination   */
        decq    %rdi
        jnz     .Lsweep

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align  32
.LC_eighth:
        .double 0.125, 0.125, 0.125, 0.125
