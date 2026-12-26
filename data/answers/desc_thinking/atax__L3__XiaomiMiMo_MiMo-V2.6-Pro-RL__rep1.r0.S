/*
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp);
 *
 *   tmp[i] = sum_j A[i*n + j] * x[j]          (i = 0..m-1)
 *   y[j]   = sum_i A[i*n + j] * tmp[i]        (j = 0..n-1)
 *
 * x86-64, System V ABI, GNU as (AT&T syntax).  Uses AVX/AVX2 (no FMA, no AVX-512).
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* arguments: rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp */
        movq    %rdx, %r12              /* r12 = A   */
        movq    %rcx, %r13              /* r13 = x   */
        movq    %r8,  %r14              /* r14 = y   */
        movq    %r9,  %r15              /* r15 = tmp */
        movq    %rdi, %rbx              /* rbx = m   */
        movq    %rsi, %r10
        salq    $3,   %r10              /* r10 = n*8 = row stride in bytes */

        /* ============ pass 1:  tmp[i] = A[i,:] . x ============ */
        movq    %rbx, %r8               /* r8  = i counter      */
        movq    %r12, %rdi              /* rdi = &A[i,0]        */
        movq    %r15, %rax              /* rax = &tmp[i]        */

        .p2align 4
.Lrow1:
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0, acc1           */
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rsi, %rcx              /* rcx = elements left  */
        movq    %rdi, %rdx              /* rdx = &A[i,j]        */
        movq    %r13, %r9               /* r9  = &x[j]          */
        cmpq    $8, %rcx
        jb      .Lp1_4

        .p2align 4
.Lp1_vec8:                              /* 8 elements per pass  */
        vmovupd (%rdx),      %ymm2
        vmovupd 32(%rdx),    %ymm3
        vmovupd (%r9),       %ymm4
        vmovupd 32(%r9),     %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rdx
        addq    $64, %r9
        subq    $8,  %rcx
        cmpq    $8,  %rcx
        jae     .Lp1_vec8

.Lp1_4:                                 /* 4 elements           */
        cmpq    $4, %rcx
        jb      .Lp1_scalar
        vmovupd (%rdx),   %ymm2
        vmovupd (%r9),    %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rdx
        addq    $32, %r9
        subq    $4,  %rcx

.Lp1_scalar:                            /* 0..3 leftover elements */
        vxorpd  %xmm3, %xmm3, %xmm3
        testq   %rcx, %rcx
        jz      .Lp1_reduce
.Lp1_scalar_loop:
        vmovsd  (%rdx), %xmm2
        vmulsd  (%r9),  %xmm2, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        addq    $8, %rdx
        addq    $8, %r9
        decq    %rcx
        jnz     .Lp1_scalar_loop

.Lp1_reduce:                            /* horizontal sum -> tmp[i] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1,  %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8,  %rax
        addq    %r10, %rdi              /* next row             */
        decq    %r8
        jnz     .Lrow1

        /* ============ pass 2:  y[j] = A[:,j] . tmp ============ */
        xorq    %r11, %r11              /* r11 = j (column)     */

        .p2align 4
.Lblk:                                  /* blocks of 16 columns */
        movq    %rsi, %rax
        subq    %r11, %rax              /* remaining columns    */
        cmpq    $16, %rax
        jb      .Ltail4

        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 accumulators       */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        leaq    (%r12,%r11,8), %rdx     /* rdx = &A[i,j]        */
        leaq    (%r14,%r11,8), %rdi     /* rdi = &y[j]          */
        movq    %r15, %rcx              /* rcx = &tmp[i]        */
        movq    %rbx, %r8               /* r8  = rows left      */

        .p2align 4
.Lblk_inner:
        vbroadcastsd (%rcx), %ymm4
        vmovupd (%rdx),    %ymm5
        vmovupd 32(%rdx),  %ymm6
        vmovupd 64(%rdx),  %ymm7
        vmovupd 96(%rdx),  %ymm8
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm4, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    %r10, %rdx              /* next row             */
        addq    $8,   %rcx
        decq    %r8
        jnz     .Lblk_inner

        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        addq    $16, %r11
        jmp     .Lblk

        .p2align 4
.Ltail4:                                /* groups of 4 columns  */
        cmpq    $4, %rax
        jb      .Ltail1
.Ltail4_loop:
        vxorpd  %ymm0, %ymm0, %ymm0
        leaq    (%r12,%r11,8), %rdx
        leaq    (%r14,%r11,8), %rdi
        movq    %r15, %rcx
        movq    %rbx, %r8
.Ltail4_inner:
        vbroadcastsd (%rcx), %ymm5
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    %r10, %rdx
        addq    $8,   %rcx
        decq    %r8
        jnz     .Ltail4_inner
        vmovupd %ymm0, (%rdi)
        addq    $4, %r11
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Ltail4_loop

.Ltail1:                                /* final 1..3 columns   */
        testq   %rax, %rax
        jz      .Ldone
.Ltail1_loop:
        vxorpd  %xmm0, %xmm0, %xmm0
        leaq    (%r12,%r11,8), %rdx
        leaq    (%r14,%r11,8), %rdi
        movq    %r15, %rcx
        movq    %rbx, %r8
.Ltail1_inner:
        vmovsd  (%rdx), %xmm4
        vmulsd  (%rcx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    %r10, %rdx
        addq    $8,   %rcx
        decq    %r8
        jnz     .Ltail1_inner
        vmovsd  %xmm0, (%rdi)
        incq    %r11
        decq    %rax
        jnz     .Ltail1_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
