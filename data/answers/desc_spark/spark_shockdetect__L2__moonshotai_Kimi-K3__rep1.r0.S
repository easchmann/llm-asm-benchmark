/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock   (System V AMD64 ABI)
 *
 * Cell j uses storage q + 56*(j+1):
 *   +0 density, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 internal energy.
 * For output i (0 <= i < n) the three cells i-1, i, i+1 sit at storage
 * offsets 56*i, 56*i+56, 56*i+112 from q.
 */
    .text
    .p2align 4
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    vmovsd  .LC_half(%rip), %xmm10        /* 0.5                */
    vmovsd  .LC_negten(%rip), %xmm11      /* -0.1               */
    vmovsd  .LC_absmask(%rip), %xmm12     /* clear-sign-bit mask */
    movq    %rsi, %r8                     /* -> storage cell of cell i-1 */
    xorl    %r9d, %r9d                    /* i = 0 */
    .p2align 4
.Lloop:
    /* ---- left neighbor (cell i-1), storage base %r8 ---- */
    vmovsd  32(%r8), %xmm1                /* p_{i-1} */
    vmovsd  8(%r8), %xmm7                 /* u_{i-1} */
    vmovsd  (%r8), %xmm9                  /* rho_{i-1} */
    vmaxsd  %xmm0, %xmm9, %xmm9           /* max(rho, tiny) */
    vmulsd  40(%r8), %xmm1, %xmm2         /* gamma * p */
    vdivsd  %xmm9, %xmm2, %xmm2
    vsqrtsd %xmm2, %xmm2, %xmm2           /* c_{i-1} */
    /* ---- center cell (cell i), storage base %r8+56 ---- */
    vmovsd  88(%r8), %xmm3                /* p_i */
    vmovsd  56(%r8), %xmm9                /* rho_i */
    vmaxsd  %xmm0, %xmm9, %xmm9
    vmulsd  96(%r8), %xmm3, %xmm4         /* gamma * p */
    vdivsd  %xmm9, %xmm4, %xmm4
    vsqrtsd %xmm4, %xmm4, %xmm4           /* c_i */
    /* ---- right neighbor (cell i+1), storage base %r8+112 ---- */
    vmovsd  144(%r8), %xmm5               /* p_{i+1} */
    vmovsd  120(%r8), %xmm8               /* u_{i+1} */
    vmovsd  112(%r8), %xmm9               /* rho_{i+1} */
    vmaxsd  %xmm0, %xmm9, %xmm9
    vmulsd  152(%r8), %xmm5, %xmm6        /* gamma * p */
    vdivsd  %xmm9, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6           /* c_{i+1} */
    /* p_min and c_min over the three cells */
    vminsd  %xmm3, %xmm1, %xmm13
    vminsd  %xmm5, %xmm13, %xmm13         /* p_min */
    vminsd  %xmm4, %xmm2, %xmm14
    vminsd  %xmm6, %xmm14, %xmm14         /* c_min */
    /* G = |0.5*(p_{i+1} - p_{i-1})| */
    vsubsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm10, %xmm5, %xmm5
    vandpd  %xmm12, %xmm5, %xmm5          /* G */
    /* D = 0.5*(u_{i+1} - u_{i-1}) */
    vsubsd  %xmm7, %xmm8, %xmm8
    vmulsd  %xmm10, %xmm8, %xmm8          /* D */
    /* thresholds */
    vmulsd  %xmm10, %xmm13, %xmm13        /* 0.5 * p_min */
    vmulsd  %xmm11, %xmm14, %xmm14        /* -0.1 * c_min */
    /* condition 1: G >= 0.5*p_min */
    vcomisd %xmm13, %xmm5
    setae   %al
    /* condition 2: D <= -0.1*c_min */
    vcomisd %xmm14, %xmm8
    setbe   %cl
    andb    %cl, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx)                  /* shock[i] = 0/1 */
    addq    $56, %r8
    addq    $8, %rdx
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lloop
.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5
.LC_negten:
    .double -0.1
.LC_absmask:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
