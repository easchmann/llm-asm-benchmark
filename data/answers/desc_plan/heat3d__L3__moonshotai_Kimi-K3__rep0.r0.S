/* heat3d: 7-point 3D heat stencil, tsteps timesteps, two sweeps per step.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each sweep computes, for interior points (1 <= i,j,k <= n-2):
 *   dst = src + 0.125*( (k-1) - 2c + (k+1) + (j-1) - 2c + (j+1)
 *                        + (i-1) - 2c + (i+1) )
 * regrouped as dst = 0.125 * (sum of 6 neighbors + 2*center).
 *
 * Register allocation:
 *   rbx = i            rbp = j
 *   r12 = n            r13 = plane stride (8*n*n bytes)
 *   r14 = src base     r15 = dst base (swapped after every sweep)
 *   rdi = sweeps left (2*tsteps)   rsi = row stride (8*n bytes)
 *   rdx = w = n-2 (interior width / i,j loop bound)
 *   r8  = src plane base for current i   r9 = dst plane base for current i
 *   r10 = src row cursor (walks k)       r11 = dst row cursor (walks k)
 *   rax = row end pointer / scratch      rcx = scratch (negative-stride loads)
 *   ymm15 = 0.125 broadcast (xmm15 low lane used by scalar tail)
 */

        .section .rodata
        .align 8
.LC125:
        .double 0.125

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r14              /* src = A */
        movq    %rcx, %r15              /* dst = B */
        movq    %rsi, %r12              /* r12 = n */
        leaq    -2(%rsi), %rdx          /* rdx = w = n - 2 */
        shlq    $3, %rsi                /* rsi = row stride = 8*n */
        movq    %rsi, %r13
        imulq   %r12, %r13              /* r13 = plane stride = 8*n*n */
        addq    %rdi, %rdi              /* rdi = 2*tsteps sweeps */
        vbroadcastsd .LC125(%rip), %ymm15

.Lsweep:                                /* one full pass over the interior */
        leaq    (%r14, %r13), %r8       /* src plane base for i = 1 */
        leaq    (%r15, %r13), %r9       /* dst plane base for i = 1 */
        movl    $1, %ebx                /* i = 1 */

.Li:
        movl    $1, %ebp                /* j = 1 */

.Lj:
        movq    %rbp, %rax
        imulq   %rsi, %rax              /* rax = j * row stride */
        leaq    8(%r8, %rax), %r10      /* r10 = &src(i,j,1) */
        leaq    8(%r9, %rax), %r11      /* r11 = &dst(i,j,1) */
        leaq    (%r10, %rdx, 8), %rax   /* rax = one past last interior elt */

.Lkvec:                                 /* 4 doubles per iteration */
        leaq    32(%r10), %rcx
        cmpq    %rax, %rcx              /* while r10 + 32 <= end */
        ja      .Lkscal
        vmovupd (%r10), %ymm0           /* center */
        vmovupd -8(%r10), %ymm1         /* k-1 */
        vmovupd 8(%r10), %ymm2          /* k+1 */
        movq    %r10, %rcx
        subq    %rsi, %rcx
        vmovupd (%rcx), %ymm3           /* j-1 */
        vmovupd (%r10, %rsi), %ymm4     /* j+1 */
        movq    %r10, %rcx
        subq    %r13, %rcx
        vmovupd (%rcx), %ymm5           /* i-1 */
        vmovupd (%r10, %r13), %ymm6     /* i+1 */
        vaddpd  %ymm1, %ymm2, %ymm1     /* k-1 + k+1 */
        vaddpd  %ymm3, %ymm4, %ymm3     /* j-1 + j+1 */
        vaddpd  %ymm5, %ymm6, %ymm5     /* i-1 + i+1 */
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1     /* sum of 6 neighbors */
        vaddpd  %ymm0, %ymm0, %ymm0     /* 2*center */
        vaddpd  %ymm0, %ymm1, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0    /* * 0.125 (exact) */
        vmovupd %ymm0, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        jmp     .Lkvec

.Lkscal:                                /* w mod 4 tail (whole row if w < 4) */
        cmpq    %rax, %r10              /* while r10 < end */
        jae     .Ljnext
        vmovsd  (%r10), %xmm0
        vmovsd  -8(%r10), %xmm1
        vmovsd  8(%r10), %xmm2
        movq    %r10, %rcx
        subq    %rsi, %rcx
        vmovsd  (%rcx), %xmm3
        vmovsd  (%r10, %rsi), %xmm4
        movq    %r10, %rcx
        subq    %r13, %rcx
        vmovsd  (%rcx), %xmm5
        vmovsd  (%r10, %r13), %xmm6
        vaddsd  %xmm1, %xmm2, %xmm1
        vaddsd  %xmm3, %xmm4, %xmm3
        vaddsd  %xmm5, %xmm6, %xmm5
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Lkscal

.Ljnext:
        incq    %rbp
        cmpq    %rdx, %rbp              /* j <= n-2 ? */
        jle     .Lj

        incq    %rbx
        addq    %r13, %r8               /* next src plane */
        addq    %r13, %r9               /* next dst plane */
        cmpq    %rdx, %rbx              /* i <= n-2 ? */
        jle     .Li

        movq    %r14, %rax              /* swap src/dst for next sweep */
        movq    %r15, %r14
        movq    %rax, %r15

        decq    %rdi
        jnz     .Lsweep

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
