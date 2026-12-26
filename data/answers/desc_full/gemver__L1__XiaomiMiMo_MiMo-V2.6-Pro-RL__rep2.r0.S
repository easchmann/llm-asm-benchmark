/*
 * void gemver(long n, double alpha, double beta,
 *             double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x,
 *             const double *y, const double *z)
 *
 * System V AMD64 ABI:
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi  = A
 *   rdx  = u1
 *   rcx  = v1
 *   r8   = u2
 *   r9   = v2
 *   8(%rsp)  = w
 *   16(%rsp) = x
 *   24(%rsp) = y
 *   32(%rsp) = z
 *
 * Uses AVX (256-bit) 2-operand/3-operand VEX forms only; no AVX-512.
 */

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp                     /* 0:alpha  8:beta */

        movsd   %xmm0, 0(%rsp)                /* alpha  */
        movsd   %xmm1, 8(%rsp)                /* beta   */
        movq    %rdi, %r14                    /* n      */
        movq    %rsi, %r15                    /* A      */
        /* stack args moved down by 48 (pushes) + 32 = 80 bytes */
        movq    88(%rsp),  %rbx               /* w      */
        movq    96(%rsp),  %rbp               /* x      */
        movq    104(%rsp), %r12               /* y      */
        movq    112(%rsp), %r13               /* z      */

/* ------------------------------------------------------------------ */
/*  A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]                    */
/* ------------------------------------------------------------------ */
        movq    %r14, %r11
        imulq   %r14, %r11                    /* n*n            */
        leaq    (%r15,%r11,8), %r11           /* end of A       */
        movq    %r15, %rsi                    /* row pointer    */
.L1_row:
        cmpq    %r11, %rsi
        jae     .L1_done
        vbroadcastsd (%rdx), %ymm14           /* u1[i]          */
        vbroadcastsd (%r8),  %ymm15           /* u2[i]          */
        movq    %rcx, %rdi                    /* &v1[0]         */
        movq    %r9,  %rax                    /* &v2[0]         */
        movq    %r14, %r10                    /* j counter      */
.L1_j4:
        cmpq    $4, %r10
        jb      .L1_j1chk
        vmovupd (%rdi), %ymm2                 /* v1[j..j+3]     */
        vmulpd  %ymm14, %ymm2, %ymm2          /* u1[i]*v1       */
        vmovupd (%rsi), %ymm3                 /* A[i][j..j+3]   */
        vaddpd  %ymm2, %ymm3, %ymm3           /* A + u1*v1      */
        vmovupd (%rax), %ymm2                 /* v2[j..j+3]     */
        vmulpd  %ymm15, %ymm2, %ymm2          /* u2[i]*v2       */
        vaddpd  %ymm2, %ymm3, %ymm3           /* + u2*v2        */
        vmovupd %ymm3, (%rsi)
        addq    $32, %rdi
        addq    $32, %rax
        addq    $32, %rsi
        subq    $4, %r10
        jmp     .L1_j4
.L1_j1chk:
        testq   %r10, %r10
        jz      .L1_nexti
.L1_j1:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vaddsd  (%rsi), %xmm2, %xmm2
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rdi
        addq    $8, %rax
        addq    $8, %rsi
        decq    %r10
        jnz     .L1_j1
.L1_nexti:
        addq    $8, %rdx                      /* u1++           */
        addq    $8, %r8                       /* u2++           */
        jmp     .L1_row
.L1_done:

/* ------------------------------------------------------------------ */
/*  x[i] = (x[i] + beta * sum_j A[j][i]*y[j]) + z[i]                   */
/*                                                                     */
/*  Columns are processed 8 at a time; each SIMD lane owns one column  */
/*  and accumulates in increasing j order (exactly the scalar order).  */
/* ------------------------------------------------------------------ */
        vbroadcastsd 8(%rsp), %ymm13          /* beta broadcast  */
        xorl    %eax, %eax                    /* i0 = 0          */
.L2_v_i:
        movq    %r14, %r10
        subq    %rax, %r10
        cmpq    $8, %r10
        jb      .L2_tail_i
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        leaq    (%r15,%rax,8), %rsi           /* &A[0][i0]       */
        movq    %r12, %rdi                    /* &y[0]           */
        movq    %r14, %r10                    /* j counter       */
.L2_v_j:
        vbroadcastsd (%rdi), %ymm12           /* y[j]            */
        vmovupd (%rsi), %ymm2                 /* A[j][i0..i0+3]  */
        vmulpd  %ymm12, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%rsi), %ymm3               /* A[j][i0+4..+7]  */
        vmulpd  %ymm12, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        leaq    (%rsi,%r14,8), %rsi           /* next row        */
        addq    $8, %rdi                      /* y++             */
        decq    %r10
        jnz     .L2_v_j
        leaq    (%rbp,%rax,8), %rdx           /* &x[i0]          */
        leaq    (%r13,%rax,8), %rdi           /* &z[i0]          */
        vmulpd  %ymm13, %ymm4, %ymm4          /* beta*sum        */
        vaddpd  (%rdx), %ymm4, %ymm4          /* x + beta*sum    */
        vaddpd  (%rdi), %ymm4, %ymm4          /* (… ) + z        */
        vmovupd %ymm4, (%rdx)
        vmulpd  %ymm13, %ymm5, %ymm5
        vaddpd  32(%rdx), %ymm5, %ymm5
        vaddpd  32(%rdi), %ymm5, %ymm5
        vmovupd %ymm5, 32(%rdx)
        addq    $8, %rax
        jmp     .L2_v_i

.L2_tail_i:
.L2_s_i:
        cmpq    %r14, %rax
        jge     .L2_done
        vxorpd  %xmm2, %xmm2, %xmm2
        leaq    (%r15,%rax,8), %rsi           /* &A[0][i]        */
        movq    %r12, %rdi                    /* &y[0]           */
        movq    %r14, %r10
.L2_s_j:
        vmovsd  (%rsi), %xmm3
        vmulsd  (%rdi), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        leaq    (%rsi,%r14,8), %rsi
        addq    $8, %rdi
        decq    %r10
        jnz     .L2_s_j
        vmulsd  %xmm13, %xmm2, %xmm2
        vaddsd  (%rbp,%rax,8), %xmm2, %xmm2
        vaddsd  (%r13,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rbp,%rax,8)
        incq    %rax
        jmp     .L2_s_i
.L2_done:

/* ------------------------------------------------------------------ */
/*  w[i] = w[i] + alpha * sum_j A[i][j]*x[j]                           */
/* ------------------------------------------------------------------ */
        vbroadcastsd 0(%rsp), %ymm12          /* alpha broadcast */
        movq    %r15, %rdi                    /* row pointer     */
        movq    %rbx, %rax                    /* w pointer       */
        movq    %r14, %r10                    /* rows remaining  */
.L4_i:
        testq   %r10, %r10
        jz      .L4_done
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        movq    %rdi, %rsi                    /* row cursor      */
        movq    %rbp, %rdx                    /* x cursor        */
        movq    %r14, %r11                    /* j counter       */
.L4_j8:
        cmpq    $8, %r11
        jb      .L4_j1chk
        vmovupd (%rsi), %ymm2                 /* A[i][j..j+3]    */
        vmulpd  (%rdx), %ymm2, %ymm2          /* * x[j..j+3]     */
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%rsi), %ymm3
        vmulpd  32(%rdx), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %r11
        jmp     .L4_j8
.L4_j1chk:
        testq   %r11, %r11
        jz      .L4_reduce
.L4_j1:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r11
        jnz     .L4_j1
.L4_reduce:
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4          /* sum in low lane */
        vmulsd  %xmm12, %xmm4, %xmm4          /* alpha * sum     */
        vaddsd  (%rax), %xmm4, %xmm4          /* w[i] + …        */
        vmovsd  %xmm4, (%rax)
        addq    $8, %rax                      /* w++             */
        leaq    (%rdi,%r14,8), %rdi           /* next row        */
        decq    %r10
        jmp     .L4_i
.L4_done:

        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
