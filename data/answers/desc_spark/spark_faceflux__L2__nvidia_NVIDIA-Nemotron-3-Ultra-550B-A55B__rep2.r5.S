/*
 * spark_faceflux implementation in x86-64 assembly
 * GNU assembler, AT&T syntax, System V ABI
 * Uses SSE2, AVX, AVX2 instructions (scalar double)
 */

.section .rodata
.align 32
constants:
    .double 1e-99                       /* eta */
    .double 1e-36                       /* eps_beta */
    .double 0.85                        /* b_threshold_high */
    .double 0.75                        /* b_threshold_low */
    .double 0.75                        /* Z_threshold_high */
    .double 0.25                        /* Z_threshold_low */
    .double 0.3333333333333333          /* 1/3 */
    .double -1.1666666666666667         /* -7/6 */
    .double 1.8333333333333333          /* 11/6 */
    .double -0.16666666666666666        /* -1/6 */
    .double 0.8333333333333333          /* 5/6 */
    .double 1.0833333333333333          /* 13/12 */
    .double 0.25                        /* 1/4 */
    .double 0.1                         /* g^+_0 */
    .double 0.6                         /* g^+_1 */
    .double 0.3                         /* g^+_2 */
    .double 0.3                         /* g^-_0 */
    .double 0.6                         /* g^-_1 */
    .double 0.1                         /* g^-_2 */
    .double 0.5                         /* 0.5 */
    .double 2.0                         /* 2.0 */
    .double 3.0                         /* 3.0 */
    .double 4.0                         /* 4.0 */
    .double 1.0                         /* 1.0 */
    .double 0.0                         /* 0.0 */
    .double -1.0                        /* -1.0 */
    .double 0.1                         /* denom1 = 0.85-0.75 */
    .double 0.5                         /* denom2 = 0.75-0.25 */
    .quad   0x7fffffffffffffff          /* abs_mask (clear sign bit) */

.section .text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    /* Prologue: save non-volatile registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument registers (System V ABI):
     * rdi = n (long)
     * rsi = q (const double*)
     * rdx = shock (const long*)
     * rcx = hybrid (long)
     * r8  = flux (double*)
     * xmm0 = tiny (double)
     * xmm1 = smalldens (double)
     * xmm2 = smallpres (double)
     * xmm3 = cvisc (double)
     */

    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = q */
    movq    %rdx, %r14        /* r14 = shock */
    movq    %rcx, %rbp        /* rbp = hybrid */
    movq    %r8,  %r15        /* r15 = flux */

    /* Store scalar double args to stack for easy access */
    subq    $80, %rsp         /* 10 doubles */
    vmovsd  %xmm0, (%rsp)             /* tiny */
    vmovsd  %xmm1, 8(%rsp)            /* smalldens */
    vmovsd  %xmm2, 16(%rsp)           /* smallpres */
    vmovsd  %xmm3, 24(%rsp)           /* cvisc */
    vmovsd  constants+168(%rip), %xmm0  /* 0.0 */
    vmovsd  %xmm0, 32(%rsp)           /* zero */
    vmovsd  constants+176(%rip), %xmm0  /* 1.0 */
    vmovsd  %xmm0, 40(%rsp)           /* one */
    vmovsd  constants+184(%rip), %xmm0  /* -1.0 */
    vmovsd  %xmm0, 48(%rsp)           /* minus_one */
    vmovsd  constants(%rip), %xmm0      /* eta */
    vmovsd  %xmm0, 56(%rsp)           /* eta */
    vmovsd  constants+192(%rip), %xmm0  /* denom1 = 0.1 */
    vmovsd  %xmm0, 64(%rsp)           /* denom1 */
    vmovsd  constants+200(%rip), %xmm0  /* denom2 = 0.5 */
    vmovsd  %xmm0, 72(%rsp)           /* denom2 */

    /* Compute temporary stack allocation size:
     * f_tilde: (n+4) doubles
     * f_cell: (n+2) doubles
     * Qplus: (n+2)*7 doubles
     * Qminus: (n+2)*7 doubles
     * Total doubles = (n+4) + (n+2) + 14*(n+2) = 16n + 34
     * Total bytes = (16n + 34)*8 = 128n + 272
     * Align to 32 bytes.
     */
    movq    %r12, %rax
    imulq   $128, %rax, %rax  /* 128*n */
    addq    $272, %rax
    addq    $31, %rax
    andq    $-32, %rax        /* align down */
    subq    %rax, %rsp        /* allocate */
    movq    %rsp, %r10        /* r10 = base of temp arrays */
    movq    %rax, %r11        /* save allocation size for cleanup */

    /* Set up pointers within temp area */
    /* f_tilde at r10 (size n+4) */
    movq    %r10, %rdi        /* f_tilde_ptr */
    /* f_cell at r10 + (n+4)*8 */
    leaq    (%r10,%r12,8), %rax
    addq    $32, %rax         /* (n+4)*8 */
    movq    %rax, %rsi        /* f_cell_ptr */
    /* Qplus at f_cell + (n+2)*8 */
    leaq    (%rax,%r12,8), %rax
    addq    $16, %rax         /* (n+2)*8 */
    movq    %rax, %rdx        /* Qplus_ptr */
    /* Qminus at Qplus + (n+2)*7*8 */
    movq    %rdx, %rax
    movq    %r12, %rcx
    addq    $2, %rcx          /* n+2 */
    imulq   $56, %rcx, %rcx   /* (n+2)*56 */
    addq    %rcx, %rax
    movq    %rax, %rcx        /* Qminus_ptr */

    /* ================================================================
     * Step 1: Compute f_tilde for j = -2 .. n+1 (total n+4 values)
     * ================================================================ */
    /* Load constants into XMM registers */
    vmovsd  constants+24(%rip), %xmm4      /* b_threshold_high = 0.85 */
    vmovsd  constants+32(%rip), %xmm5      /* b_threshold_low = 0.75 */
    vmovsd  constants+40(%rip), %xmm6      /* Z_threshold_high = 0.75 */
    vmovsd  constants+48(%rip), %xmm7      /* Z_threshold_low = 0.25 */
    vmovsd  56(%rsp), %xmm8                /* eta */
    vmovsd  32(%rsp), %xmm9                /* zero */
    vmovsd  40(%rsp), %xmm10               /* one */
    vmovsd  64(%rsp), %xmm11               /* denom1 = 0.1 */
    vmovsd  72(%rsp), %xmm12               /* denom2 = 0.5 */
    vmovdqa constants+208(%rip), %xmm13    /* abs_mask */

    /* Loop index j in rbx, from -2 to n+1 */
    movq    $-2, %rbx
    movq    %r12, %rax
    addq    $1, %rax
    movq    %rax, %r8        /* r8 = n+1 (upper bound) */
    movq    %rdi, %r9        /* r9 = f_tilde_ptr */

.L_f_tilde_loop:
    /* We need p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2}, u_{j-1}, u_{j+1}, gamma_j */
    /* q index for cell i: 7*(i+4) = 7*i + 28. Byte offset = (7*i+28)*8 = 56*i + 224 */

    /* Cell j-2: p */
    movq    %rbx, %rax
    subq    $2, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm0   /* p_{j-2} (v=4, offset 32) */

    /* Cell j-1: p, u */
    movq    %rbx, %rax
    subq    $1, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm1   /* p_{j-1} */
    vmovsd  8(%rax), %xmm14   /* u_{j-1} (v=1, offset 8) */

    /* Cell j: p, gamma */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm2   /* p_j */
    vmovsd  40(%rax), %xmm3   /* gamma_j (v=5, offset 40) */

    /* Cell j+1: p, u */
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm15  /* p_{j+1} */
    vmovsd  8(%rax), %xmm1    /* u_{j+1} (reuse xmm1) */

    /* Cell j+2: p */
    movq    %rbx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm2   /* p_{j+2} (reuse xmm2) */

    /* Compute Delta_p_j = |p_{j+1} - p_{j-1}| */
    vsubsd  %xmm1, %xmm15, %xmm14  /* p_{j+1} - p_{j-1} -> xmm14 (overwrite u_{j-1}) */
    vandpd  %xmm13, %xmm14, %xmm14  /* abs */

    /* Compute denominator for b_j: max(eta, |p_{j+2} - p_{j-2}|) */
    vsubsd  %xmm0, %xmm2, %xmm0       /* p_{j+2} - p_{j-2} */
    vandpd  %xmm13, %xmm0, %xmm0      /* abs */
    vmaxsd  %xmm8, %xmm0, %xmm0       /* max(eta, ...) */

    /* b_j = Delta_p_j / denom */
    vdivsd  %xmm0, %xmm14, %xmm14     /* b_j */

    /* a_j = max(0, min(1, (0.85 - b_j) / 0.1)) */
    vsubsd  %xmm14, %xmm4, %xmm0      /* 0.85 - b_j */
    vdivsd  %xmm11, %xmm0, %xmm0      /* / 0.1 */
    vmaxsd  %xmm9, %xmm0, %xmm0       /* max(0, ...) */
    vminsd  %xmm10, %xmm0, %xmm0      /* min(1, ...) -> a_j */
    /* Save a_j to stack slot 80(%rsp) temporarily */
    vmovsd  %xmm0, 80(%rsp)

    /* Z_j = Delta_p_j / (gamma_j * p_j) */
    /* Reload p_j (was in xmm2 but overwritten) */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax
    vmovsd  32(%rax), %xmm2   /* reload p_j */
    vmulsd  %xmm3, %xmm2, %xmm3       /* gamma_j * p_j */
    vdivsd  %xmm3, %xmm14, %xmm3      /* Z_j */

    /* f_tilde_j = 1 if u_{j+1} >= u_{j-1} else clamp((0.75 - Z_j)/0.5, a_j, 1) */
    /* u_{j+1} in xmm1, u_{j-1} was in xmm14 but overwritten. Need u_{j-1} again. */
    /* Reload u_{j-1} */
    movq    %rbx, %rax
    subq    $1, %rax
    imulq   $56, %rax, %rax
    addq    $224, %rax
    addq    %r13, %rax
    vmovsd  8(%rax), %xmm14   /* u_{j-1} */

    vucomisd %xmm14, %xmm1   /* compare u_{j-1} and u_{j+1} */
    jae     .L_f_tilde_one   /* if u_{j+1} >= u_{j-1} (CF=0, ZF=0 -> above or equal) */

    /* u_{j+1} < u_{j-1} */
    vsubsd  %xmm3, %xmm6, %xmm0      /* 0.75 - Z_j */
    vdivsd  %xmm12, %xmm0, %xmm0     /* / 0.5 */
    vmovsd  80(%rsp), %xmm1          /* a_j */
    vmaxsd  %xmm1, %xmm0, %xmm0      /* max(a_j, ...) */
    vminsd  %xmm10, %xmm0, %xmm0     /* min(1, ...) -> f_tilde_j */
    jmp     .L_f_tilde_store

.L_f_tilde_one:
    vmovsd  %xmm10, %xmm0   /* f_tilde = 1.0 */

.L_f_tilde_store:
    /* Store f_tilde[j] at index (j+2) from f_tilde_ptr (%r9) */
    leaq    2(%rbx), %rax
    vmovsd  %xmm0, (%r9,%rax,8)

    /* Increment loop */
    addq    $1, %rbx
    cmpq    %r8, %rbx
    jle     .L_f_tilde_loop

    /* ================================================================
     * Step 2: Compute f_cell for C = -1 .. n (min of three f_tilde)
     * ================================================================ */
    movq    $-1, %rbx
    movq    %r12, %r8        /* n */
    movq    %rsi, %r9        /* f_cell_ptr */
.L_f_cell_loop:
    /* f_cell[C] = min(f_tilde[C-1], f_tilde[C], f_tilde[C+1]) */
    /* f_tilde index for j: offset (j+2)*8 from f_tilde_ptr (%rdi) */
    /* C-1 -> j=C-1 -> index (C+1) */
    movq    %rbx, %rax
    addq    $1, %rax          /* C+1 */
    vmovsd  (%rdi,%rax,8), %xmm0
    /* C -> j=C -> index (C+2) */
    movq    %rbx, %rax
    addq    $2, %rax
    vmovsd  (%rdi,%rax,8), %xmm1
    vminsd  %xmm1, %xmm0, %xmm0
    /* C+1 -> j=C+1 -> index (C+3) */
    movq    %rbx, %rax
    addq    $3, %rax
    vmovsd  (%rdi,%rax,8), %xmm1
    vminsd  %xmm1, %xmm0, %xmm0
    /* Store f_cell[C] at index (C+1)*8 from f_cell_ptr (%r9) */
    movq    %rbx, %rax
    addq    $1, %rax
    vmovsd  %xmm0, (%r9,%rax,8)

    addq    $1, %rbx
    cmpq    %r8, %rbx
    jle     .L_f_cell_loop

    /* ================================================================
     * Step 3: Reconstruction for each cell C = -1 .. n and 7 variables
     * ================================================================ */
    /* Constants for reconstruction */
    vmovsd  constants+56(%rip), %xmm4      /* 1/3 */
    vmovsd  constants+64(%rip), %xmm5      /* -7/6 */
    vmovsd  constants+72(%rip), %xmm6      /* 11/6 */
    vmovsd  constants+80(%rip), %xmm7      /* -1/6 */
    vmovsd  constants+88(%rip), %xmm8      /* 5/6 */
    vmovsd  constants+96(%rip), %xmm9      /* 13/12 */
    vmovsd  constants+104(%rip), %xmm10    /* 1/4 */
    vmovsd  constants+112(%rip), %xmm11    /* g^+_0 = 0.1 */
    vmovsd  constants+120(%rip), %xmm12    /* g^+_1 = 0.6 */
    vmovsd  constants+128(%rip), %xmm13    /* g^+_2 = 0.3 */
    vmovsd  constants+136(%rip), %xmm14    /* g^-_0 = 0.3 */
    vmovsd  constants+144(%rip), %xmm15    /* g^-_1 = 0.6 */
    /* g^-_2 = 0.1 in constant pool at constants+152 */

    movq    $-1, %rbx        /* C = -1 */
    movq    %r12, %r8        /* n */
    movq    %rdx, %r9        /* Qplus_ptr */
    movq    %rcx, %r10       /* Qminus_ptr */
    movq    %rdi, %r11       /* f_tilde_ptr */
    movq    %rsi, %r12       /* f_cell_ptr */

.L_recon_C_loop:
    /* Load f_C */
    movq    %rbx, %rax
    addq    $1, %rax          /* index C+1 */
    vmovsd  (%r12,%rax,8), %xmm0   /* f_C */
    /* Keep f_C in xmm0 */

    /* Loop over v = 0..6 */
    movq    $0, %rcx         /* v = 0 */
.L_recon_v_loop:
    /* Compute base address for variable v: q + 224 + 8*v */
    leaq    224(%r13,%rcx,8), %rax   /* base = q + 224 + 8*v */

    /* Load q_{C-2} .. q_{C+2} */
    /* q_k = base + 56*(C+k) */
    movq    %rbx, %rdx
    imulq   $56, %rdx, %rdx         /* 56*C */
    /* q_{-2} */
    leaq    -112(%rax,%rdx), %rsi
    vmovsd  (%rsi), %xmm1           /* q_{-2} */
    /* q_{-1} */
    leaq    -56(%rax,%rdx), %rsi
    vmovsd  (%rsi), %xmm2           /* q_{-1} */
    /* q_0 */
    vmovsd  (%rax,%rdx), %xmm3      /* q_0 */
    /* q_1 */
    leaq    56(%rax,%rdx), %rsi
    vmovsd  (%rsi), %xmm4           /* q_1 */
    /* q_2 */
    leaq    112(%rax,%rdx), %rsi
    vmovsd  (%rsi), %xmm5           /* q_2 */

    /* Compute P1, P2, P3, M1, M2, M3 */
    /* P1 = 1/3 q_{-2} -7/6 q_{-1} + 11/6 q_0 */
    vmulsd  %xmm4, %xmm1, %xmm6   /* 1/3 * q_{-2} */
    vmulsd  %xmm5, %xmm2, %xmm7   /* -7/6 * q_{-1} */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm3, %xmm7   /* 11/6 * q_0 */
    vaddsd  %xmm7, %xmm6, %xmm6   /* P1 in xmm6 */

    /* P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1 */
    vmulsd  %xmm7, %xmm2, %xmm7   /* -1/6 * q_{-1} */
    vmulsd  %xmm8, %xmm3, %xmm8   /* 5/6 * q_0 */
    vaddsd  %xmm8, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm4, %xmm8   /* 1/3 * q_1 */
    vaddsd  %xmm8, %xmm7, %xmm7   /* P2 in xmm7 */

    /* P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2 */
    vmulsd  %xmm4, %xmm3, %xmm8   /* 1/3 * q_0 */
    vmulsd  %xmm8, %xmm4, %xmm9   /* 5/6 * q_1 */
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm7, %xmm5, %xmm9   /* -1/6 * q_2 */
    vaddsd  %xmm9, %xmm8, %xmm8   /* P3 in xmm8 */

    /* M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0 */
    vmulsd  %xmm7, %xmm1, %xmm9   /* -1/6 * q_{-2} */
    vmulsd  %xmm8, %xmm2, %xmm10  /* 5/6 * q_{-1} */
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm4, %xmm3, %xmm10  /* 1/3 * q_0 */
    vaddsd  %xmm10, %xmm9, %xmm9   /* M1 in xmm9 */

    /* M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1 */
    vmulsd  %xmm4, %xmm2, %xmm10  /* 1/3 * q_{-1} */
    vmulsd  %xmm8, %xmm3, %xmm11  /* 5/6 * q_0 */
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm4, %xmm11  /* -1/6 * q_1 */
    vaddsd  %xmm11, %xmm10, %xmm10  /* M2 in xmm10 */

    /* M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2 */
    vmulsd  %xmm6, %xmm3, %xmm11  /* 11/6 * q_0 */
    vmulsd  %xmm5, %xmm4, %xmm12  /* -7/6 * q_1 */
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  %xmm4, %xmm5, %xmm12  /* 1/3 * q_2 */
    vaddsd  %xmm12, %xmm11, %xmm11  /* M3 in xmm11 */

    /* Compute beta1, beta2, beta3 */
    /* beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2 */
    vmovsd  %xmm1, %xmm12   /* q_{-2} */
    vaddsd  %xmm2, %xmm2, %xmm13  /* 2q_{-1} */
    vsubsd  %xmm13, %xmm12, %xmm12  /* q_{-2} - 2q_{-1} */
    vaddsd  %xmm3, %xmm12, %xmm12   /* q_{-2} - 2q_{-1} + q_0 */
    vmulsd  %xmm12, %xmm12, %xmm12  /* square */
    vmulsd  %xmm9, %xmm12, %xmm12  /* 13/12 * ... */

    vmovsd  %xmm1, %xmm13   /* q_{-2} */
    vmulsd  constants+160(%rip), %xmm2, %xmm14  /* 4*q_{-1} */
    vsubsd  %xmm14, %xmm13, %xmm13  /* q_{-2} - 4q_{-1} */
    vmulsd  constants+168(%rip), %xmm3, %xmm14  /* 3*q_0 */
    vaddsd  %xmm14, %xmm13, %xmm13  /* q_{-2} - 4q_{-1} + 3q_0 */
    vmulsd  %xmm13, %xmm13, %xmm13  /* square */
    vmulsd  %xmm10, %xmm13, %xmm13  /* 1/4 * ... */
    vaddsd  %xmm13, %xmm12, %xmm12  /* beta1 in xmm12 */

    /* beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2 */
    vmovsd  %xmm2, %xmm13   /* q_{-1} */
    vaddsd  %xmm3, %xmm3, %xmm14  /* 2q_0 */
    vsubsd  %xmm14, %xmm13, %xmm13  /* q_{-1} - 2q_0 */
    vaddsd  %xmm4, %xmm13, %xmm13   /* q_{-1} - 2q_0 + q_1 */
    vmulsd  %xmm13, %xmm13, %xmm13  /* square */
    vmulsd  %xmm9, %xmm13, %xmm13  /* 13/12 * ... */

    vmovsd  %xmm2, %xmm14   /* q_{-1} */
    vsubsd  %xmm4, %xmm14, %xmm14   /* q_{-1} - q_1 */
    vmulsd  %xmm14, %xmm14, %xmm14  /* square */
    vmulsd  %xmm10, %xmm14, %xmm14  /* 1/4 * ... */
    vaddsd  %xmm14, %xmm13, %xmm13  /* beta2 in xmm13 */

    /* beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2 */
    vmovsd  %xmm3, %xmm14   /* q_0 */
    vaddsd  %xmm4, %xmm4, %xmm15  /* 2q_1 */
    vsubsd  %xmm15, %xmm14, %xmm14  /* q_0 - 2q_1 */
    vaddsd  %xmm5, %xmm14, %xmm14   /* q_0 - 2q_1 + q_2 */
    vmulsd  %xmm14, %xmm14, %xmm14  /* square */
    vmulsd  %xmm9, %xmm14, %xmm14  /* 13/12 * ... */

    vmulsd  constants+168(%rip), %xmm3, %xmm15  /* 3q_0 */
    vmulsd  constants+160(%rip), %xmm4, %xmm1   /* 4q_1 (reuse xmm1) */
    vsubsd  %xmm1, %xmm15, %xmm15   /* 3q_0 - 4q_1 */
    vaddsd  %xmm5, %xmm15, %xmm15   /* 3q_0 - 4q_1 + q_2 */
    vmulsd  %xmm15, %xmm15, %xmm15  /* square */
    vmulsd  %xmm10, %xmm15, %xmm15  /* 1/4 * ... */
    vaddsd  %xmm15, %xmm14, %xmm14  /* beta3 in xmm14 */

    /* tau5 = |beta1 - beta3| */
    vsubsd  %xmm14, %xmm12, %xmm15
    vandpd  constants+208(%rip), %xmm15, %xmm15  /* abs */

    /* alpha^+_k = g^+_k * (1 + tau5/(beta_k + eps)) */
    /* eps_beta = 1e-36 at constants+8 */
    vaddsd  constants+8(%rip), %xmm12, %xmm1    /* beta1 + eps */
    vdivsd  %xmm1, %xmm15, %xmm1                /* tau5 / (beta1+eps) */
    vaddsd  40(%rsp), %xmm1, %xmm1              /* 1 + ... */
    vmulsd  %xmm11, %xmm1, %xmm1   /* g^+_0 * ... -> alpha^+_0 */

    vaddsd  constants+8(%rip), %xmm13, %xmm2    /* beta2 + eps */
    vdivsd  %xmm2, %xmm15, %xmm2                /* tau5 / (beta2+eps) */
    vaddsd  40(%rsp), %xmm2, %xmm2              /* 1 + ... */
    vmulsd  %xmm12, %xmm2, %xmm2   /* g^+_1 * ... -> alpha^+_1 */

    vaddsd  constants+8(%rip), %xmm14, %xmm3    /* beta3 + eps */
    vdivsd  %xmm3, %xmm15, %xmm3                /* tau5 / (beta3+eps) */
    vaddsd  40(%rsp), %xmm3, %xmm3              /* 1 + ... */
    vmulsd  %xmm13, %xmm3, %xmm3   /* g^+_2 * ... -> alpha^+_2 */

    /* Sum alpha^+ */
    vaddsd  %xmm2, %xmm1, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4                 /* sum_alpha_plus in xmm4 */

    /* omega^+_k = alpha^+_k / sum */
    vdivsd  %xmm4, %xmm1, %xmm1   /* omega^+_0 */
    vdivsd  %xmm4, %xmm2, %xmm2   /* omega^+_1 */
    vdivsd  %xmm4, %xmm3, %xmm3   /* omega^+_2 */

    /* q+_C = f_C * (omega^+_0*P1 + omega^+_1*P2 + omega^+_2*P3) + (1-f_C)*q_0 */
    vmulsd  %xmm1, %xmm6, %xmm5   /* omega^+_0 * P1 */
    vmulsd  %xmm2, %xmm7, %xmm6   /* omega^+_1 * P2 */
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm8, %xmm6   /* omega^+_2 * P3 */
    vaddsd  %xmm6, %xmm5, %xmm5   /* sum omega P in xmm5 */
    vmulsd  %xmm0, %xmm5, %xmm5   /* f_C * sum */
    vsubsd  %xmm0, 40(%rsp), %xmm6   /* 1 - f_C */
    vmulsd  %xmm6, %xmm3, %xmm6   /* (1-f_C)*q_0 */
    vaddsd  %xmm6, %xmm5, %xmm5   /* q+_C in xmm5 */

    /* alpha^-_k = g^-_k * (1 + tau5/(beta_k + eps)) */
    vaddsd  constants+8(%rip), %xmm12, %xmm1    /* beta1 + eps */
    vdivsd  %xmm1, %xmm15, %xmm1
    vaddsd  40(%rsp), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1   /* g^-_0 * ... -> alpha^-_0 */

    vaddsd  constants+8(%rip), %xmm13, %xmm2
    vdivsd  %xmm2, %xmm15, %xmm2
    vaddsd  40(%rsp), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2   /* g^-_1 * ... -> alpha^-_1 */

    vaddsd  constants+8(%rip), %xmm14, %xmm3
    vdivsd  %xmm3, %xmm15, %xmm3
    vaddsd  40(%rsp), %xmm3, %xmm3
    vmovsd  constants+152(%rip), %xmm6   /* g^-_2 = 0.1 */
    vmulsd  %xmm6, %xmm3, %xmm3   /* g^-_2 * ... -> alpha^-_2 */

    /* Sum alpha^- */
    vaddsd  %xmm2, %xmm1, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4                 /* sum_alpha_minus in xmm4 */

    /* omega^-_k */
    vdivsd  %xmm4, %xmm1, %xmm1   /* omega^-_0 */
    vdivsd  %xmm4, %xmm2, %xmm2   /* omega^-_1 */
    vdivsd  %xmm4, %xmm3, %xmm3   /* omega^-_2 */

    /* q-_C = f_C * (omega^-_0*M1 + omega^-_1*M2 + omega^-_2*M3) + (1-f_C)*q_0 */
    vmulsd  %xmm1, %xmm9, %xmm6   /* omega^-_0 * M1 */
    vmulsd  %xmm2, %xmm10, %xmm7  /* omega^-_1 * M2 */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm11, %xmm7  /* omega^-_2 * M3 */
    vaddsd  %xmm7, %xmm6, %xmm6   /* sum omega M in xmm6 */
    vmulsd  %xmm0, %xmm6, %xmm6   /* f_C * sum */
    vsubsd  %xmm0, 40(%rsp), %xmm7   /* 1 - f_C */
    vmulsd  %xmm7, %xmm3, %xmm7   /* (1-f_C)*q_0 */
    vaddsd  %xmm7, %xmm6, %xmm6   /* q-_C in xmm6 */

    /* Monotonicity fix: if (q+_C - q_0)(q_0 - q-_C) <= 0, both become q_0 */
    vsubsd  %xmm3, %xmm5, %xmm7   /* q+_C - q_0 */
    vsubsd  %xmm6, %xmm3, %xmm8   /* q_0 - q-_C */
    vmulsd  %xmm8, %xmm7, %xmm7
    vucomisd 32(%rsp), %xmm7      /* compare with 0 */
    jbe     .L_recon_mono_fix     /* if <= 0 */
    jmp     .L_recon_store

.L_recon_mono_fix:
    vmovsd  %xmm3, %xmm5   /* q+_C = q_0 */
    vmovsd  %xmm3, %xmm6   /* q-_C = q_0 */

.L_recon_store:
    /* Store q+_C to Qplus[C][v] */
    /* Qplus_ptr = %r9, index (C+1)*56 + v*8 */
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   $56, %rax, %rax
    addq    %r9, %rax
    vmovsd  %xmm5, (%rax,%rcx,8)

    /* Store q-_C to Qminus[C][v] */
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   $56, %rax, %rax
    addq    %r10, %rax
    vmovsd  %xmm6, (%rax,%rcx,8)

    /* Next variable */
    addq    $1, %rcx
    cmpq    $7, %rcx
    jne     .L_recon_v_loop

    /* Next cell */
    addq    $1, %rbx
    cmpq    %r8, %rbx
    jle     .L_recon_C_loop

    /* ================================================================
     * Step 4: Face loop f = 0 .. n: Riemann solve + artificial viscosity
     * ================================================================ */
    movq    $0, %rbx         /* f = 0 */
    movq    %r8, %rcx        /* n */
    movq    %r15, %r8        /* flux_ptr */
    movq    %r13, %r9        /* q_ptr */
    movq    %r14, %r10       /* shock_ptr */
    movq    %rbp, %r11       /* hybrid */

    /* Load constants */
    vmovsd  (%rsp), %xmm15   /* tiny (tau) */
    vmovsd  8(%rsp), %xmm14  /* smalldens (rho_min) */
    vmovsd  16(%rsp), %xmm13 /* smallpres (p_min) */
    vmovsd  24(%rsp), %xmm12 /* cvisc (C_v) */
    vmovsd  32(%rsp), %xmm11 /* zero */
    vmovsd  40(%rsp), %xmm10 /* one */
    vmovsd  48(%rsp), %xmm9  /* minus_one */
    vmovsd  constants+160(%rip), %xmm8  /* 2.0 */
    vmovsd  constants+168(%rip), %xmm7  /* 0.5 */

.L_face_loop:
    /* A = f-1, B = f */
    /* Left state from Qplus[A], Right from Qminus[B] */
    /* Qplus index for A: (A+1)*56 = f*56 */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    addq    %rdx, %rax        /* Qplus_ptr */
    /* Load 7 variables: rho, u, v, w, p, gamma, eps */
    vmovsd  (%rax), %xmm0        /* rho_L */
    vmovsd  8(%rax), %xmm1       /* u_L */
    vmovsd  16(%rax), %xmm2      /* v_L */
    vmovsd  24(%rax), %xmm3      /* w_L */
    vmovsd  32(%rax), %xmm4      /* p_L */
    vmovsd  40(%rax), %xmm5      /* gamma_L */
    vmovsd  48(%rax), %xmm6      /* eps_L */

    /* Qminus index for B: (B+1)*56 = (f+1)*56 */
    movq    %rbx, %rax
    addq    $1, %rax
    imulq   $56, %rax, %rax
    addq    %rcx, %rax        /* Qminus_ptr */
    vmovsd  (%rax), %xmm7        /* rho_R */
    vmovsd  8(%rax), %xmm8       /* u_R */
    vmovsd  16(%rax), %xmm9      /* v_R */
    vmovsd  24(%rax), %xmm10     /* w_R */
    vmovsd  32(%rax), %xmm11     /* p_R */
    vmovsd  40(%rax), %xmm12     /* gamma_R */
    vmovsd  48(%rax), %xmm13     /* eps_R */

    /* Apply floors: rho_s <- max(rho_min, rho_s), p_s <- max(p_min, p_s) */
    vmaxsd  %xmm14, %xmm0, %xmm0   /* rho_L = max(smalldens, rho_L) */
    vmaxsd  %xmm13, %xmm4, %xmm4  /* p_L = max(smallpres, p_L) */
    vmaxsd  %xmm14, %xmm7, %xmm7   /* rho_R = max(smalldens, rho_R) */
    vmaxsd  %xmm13, %xmm11, %xmm11 /* p_R = max(smallpres, p_R) */

    /* Check for tiny rho or p: if (0 < rho_s < tau) or (0 < p_s < tau) for either side, F^R = 0 */
    vucomisd %xmm15, %xmm0
    jb      .L_riemann_zero   /* rho_L < tau */
    vucomisd %xmm15, %xmm4
    jb      .L_riemann_zero   /* p_L < tau */
    vucomisd %xmm15, %xmm7
    jb      .L_riemann_zero   /* rho_R < tau */
    vucomisd %xmm15, %xmm11
    jb      .L_riemann_zero   /* p_R < tau */

    /* Riemann solve - save all state to stack scratch area */
    /* Use top of temp allocation for scratch: %r10 + %r11 - 256 */
    movq    %r10, %rax
    addq    %r11, %rax
    subq    $256, %rax
    /* Save left state */
    vmovsd  %xmm0, (%rax)           /* rho_L */
    vmovsd  %xmm1, 8(%rax)          /* u_L */
    vmovsd  %xmm2, 16(%rax)         /* v_L */
    vmovsd  %xmm3, 24(%rax)         /* w_L */
    vmovsd  %xmm4, 32(%rax)         /* p_L */
    vmovsd  %xmm5, 40(%rax)         /* gamma_L */
    vmovsd  %xmm6, 48(%rax)         /* eps_L */
    /* Save right state */
    vmovsd  %xmm7, 56(%rax)         /* rho_R */
    vmovsd  %xmm8, 64(%rax)         /* u_R */
    vmovsd  %xmm9, 72(%rax)         /* v_R */
    vmovsd  %xmm10, 80(%rax)        /* w_R */
    vmovsd  %xmm11, 88(%rax)        /* p_R */
    vmovsd  %xmm12, 96(%rax)        /* gamma_R */
    vmovsd  %xmm13, 104(%rax)       /* eps_R */

    /* Compute c_L, c_R */
    vmovsd  32(%rax), %xmm0   /* p_L */
    vmovsd  40(%rax), %xmm1   /* gamma_L */
    vmovsd  (%rax), %xmm2     /* rho_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0      /* c_L */
    vmovsd  %xmm0, 112(%rax)  /* save c_L */

    vmovsd  88(%rax), %xmm0   /* p_R */
    vmovsd  96(%rax), %xmm1   /* gamma_R */
    vmovsd  56(%rax), %xmm2   /* rho_R */
    vmulsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0      /* c_R */
    vmovsd  %xmm0, 120(%rax)  /* save c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    vmovsd  8(%rax), %xmm0    /* u_L */
    vsubsd  112(%rax), %xmm0, %xmm0  /* u_L - c_L */
    vmovsd  64(%rax), %xmm1   /* u_R */
    vsubsd  120(%rax), %xmm1, %xmm1  /* u_R - c_R */
    vminsd  %xmm1, %xmm0, %xmm0      /* S_L */
    vmovsd  %xmm0, 128(%rax)  /* save S_L */

    /* S_R = max(u_L + c_L, u_R + c_R) */
    vmovsd  8(%rax), %xmm0    /* u_L */
    vaddsd  112(%rax), %xmm0, %xmm0  /* u_L + c_L */
    vmovsd  64(%rax), %xmm1   /* u_R */
    vaddsd  120(%rax), %xmm1, %xmm1  /* u_R + c_R */
    vmaxsd  %xmm1, %xmm0, %xmm0      /* S_R */
    vmovsd  %xmm0, 136(%rax)  /* save S_R */

    /* Compute E_L, E_R */
    /* E = 0.5*rho*(u^2+v^2+w^2) + eps */
    /* Left */
    vmovsd  8(%rax), %xmm0    /* u_L */
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%rax), %xmm1   /* v_L */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rax), %xmm1   /* w_L */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0  /* u^2+v^2+w^2 */
    vmulsd  (%rax), %xmm0, %xmm0   /* rho * ... */
    vmulsd  %xmm7, %xmm0, %xmm0  /* *0.5 */
    vaddsd  48(%rax), %xmm0, %xmm0  /* + eps_L */
    vmovsd  %xmm0, 144(%rax)  /* E_L */

    /* Right */
    vmovsd  64(%rax), %xmm0   /* u_R */
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  72(%rax), %xmm1   /* v_R */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  80(%rax), %xmm1   /* w_R */
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  56(%rax), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  104(%rax), %xmm0, %xmm0
    vmovsd  %xmm0, 152(%rax)  /* E_R */

    /* Compute U_L, F_L, U_R, F_R */
    /* U = (rho, rho*u, rho*v, rho*w, E) */
    /* F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */
    /* Left U */
    vmovsd  (%rax), %xmm0     /* rho_L */
    vmovsd  8(%rax), %xmm1    /* u_L */
    vmulsd  %xmm1, %xmm0, %xmm2   /* rho*u */
    vmovsd  16(%rax), %xmm3   /* v_L */
    vmulsd  %xmm3, %xmm0, %xmm4   /* rho*v */
    vmovsd  24(%rax), %xmm5   /* w_L */
    vmulsd  %xmm5, %xmm0, %xmm6   /* rho*w */
    vmovsd  144(%rax), %xmm7  /* E_L */
    vmovsd  %xmm0, 160(%rax)   /* rho */
    vmovsd  %xmm2, 168(%rax)   /* rho*u */
    vmovsd  %xmm4, 176(%rax)   /* rho*v */
    vmovsd  %xmm6, 184(%rax)   /* rho*w */
    vmovsd  %xmm7, 192(%rax)   /* E */

    /* Left F */
    vmovsd  32(%rax), %xmm1   /* p_L */
    vmovsd  %xmm2, 200(%rax)  /* F0 = rho*u */
    vmulsd  %xmm2, 8(%rax), %xmm0  /* rho*u * u = rho*u^2 */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 208(%rax)  /* F1 = rho*u^2 + p */
    vmulsd  %xmm2, 16(%rax), %xmm0  /* rho*u * v */
    vmovsd  %xmm0, 216(%rax)  /* F2 = rho*u*v */
    vmulsd  %xmm2, 24(%rax), %xmm0  /* rho*u * w */
    vmovsd  %xmm0, 224(%rax)  /* F3 = rho*u*w */
    vaddsd  %xmm7, %xmm1, %xmm0  /* E + p */
    vmulsd  8(%rax), %xmm0, %xmm0  /* (E+p)*u */
    vmovsd  %xmm0, 232(%rax)  /* F4 */

    /* Right U */
    vmovsd  56(%rax), %xmm0   /* rho_R */
    vmovsd  64(%rax), %xmm1   /* u_R */
    vmulsd  %xmm1, %xmm0, %xmm2   /* rho*u */
    vmovsd  72(%rax), %xmm3   /* v_R */
    vmulsd  %xmm3, %xmm0, %xmm4   /* rho*v */
    vmovsd  80(%rax), %xmm5   /* w_R */
    vmulsd  %xmm5, %xmm0, %xmm6   /* rho*w */
    vmovsd  152(%rax), %xmm7  /* E_R */
    vmovsd  %xmm0, 240(%rax)  /* rho */
    vmovsd  %xmm2, 248(%rax)  /* rho*u */
    vmovsd  %xmm4, 256(%rax)  /* rho*v */
    vmovsd  %xmm6, 264(%rax)  /* rho*w */
    vmovsd  %xmm7, 272(%rax)  /* E */

    /* Right F */
    vmovsd  88(%rax), %xmm1   /* p_R */
    vmovsd  %xmm2, 280(%rax)  /* F0 */
    vmulsd  %xmm2, 64(%rax), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 288(%rax)  /* F1 */
    vmulsd  %xmm2, 72(%rax), %xmm0
    vmovsd  %xmm0, 296(%rax)  /* F2 */
    vmulsd  %xmm2, 80(%rax), %xmm0
    vmovsd  %xmm0, 304(%rax)  /* F3 */
    vaddsd  %xmm7, %xmm1, %xmm0
    vmulsd  64(%rax), %xmm0, %xmm0
    vmovsd  %xmm0, 312(%rax)  /* F4 */

    /* Compute q* */
    vmovsd  136(%rax), %xmm0  /* S_R */
    vsubsd  64(%rax), %xmm0, %xmm0  /* S_R - u_R */
    vmovsd  56(%rax), %xmm1   /* rho_R */
    vmulsd  %xmm1, %xmm0, %xmm1   /* rho_R*(S_R - u_R) */
    vmovsd  64(%rax), %xmm2   /* u_R */
    vmulsd  %xmm2, %xmm1, %xmm2   /* rho_R*u_R*(S_R - u_R) */

    vmovsd  128(%rax), %xmm3  /* S_L */
    vsubsd  8(%rax), %xmm3, %xmm3   /* S_L - u_L */
    vmovsd  (%rax), %xmm4     /* rho_L */
    vmulsd  %xmm4, %xmm3, %xmm3     /* rho_L*(S_L - u_L) */
    vmovsd  8(%rax), %xmm5    /* u_L */
    vmulsd  %xmm5, %xmm3, %xmm3     /* rho_L*u_L*(S_L - u_L) */

    vsubsd  %xmm3, %xmm2, %xmm2     /* numerator part1 */
    vmovsd  32(%rax), %xmm0   /* p_L */
    vmovsd  88(%rax), %xmm1   /* p_R */
    vaddsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2     /* numerator */

    vsubsd  %xmm3, %xmm1, %xmm3     /* denominator: rho_R*(S_R-u_R) - rho_L*(S_L-u_L) */
    vdivsd  %xmm3, %xmm2, %xmm2     /* q* in xmm2 */
    vmovsd  %xmm2, 320(%rax)  /* save q* */

    /* p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L */
    vmovsd  128(%rax), %xmm0  /* S_L */
    vsubsd  8(%rax), %xmm0, %xmm0   /* S_L - u_L */
    vmovsd  (%rax), %xmm1     /* rho_L */
    vmulsd  %xmm1, %xmm0, %xmm0     /* rho_L*(S_L - u_L) */
    vsubsd  8(%rax), %xmm2, %xmm1   /* q* - u_L */
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  32(%rax), %xmm0, %xmm0  /* + p_L */
    vmovsd  %xmm0, 328(%rax)  /* p* */

    /* Compute U*_L, U*_R */
    /* Left */
    vmovsd  128(%rax), %xmm0  /* S_L */
    vsubsd  8(%rax), %xmm0, %xmm0   /* N_L = S_L - u_L */
    vmovsd  128(%rax), %xmm1  /* S_L */
    vsubsd  320(%rax), %xmm1, %xmm1 /* D_L = S_L - q* */
    vmovsd  (%rax), %xmm2     /* rho_L */
    vmulsd  %xmm2, %xmm0, %xmm2     /* rho_L * N_L */
    vdivsd  %xmm1, %xmm2, %xmm2     /* rho*_L = rho_L N_L / D_L */
    vmovsd  %xmm2, 336(%rax)  /* rho*_L */
    vmovsd  320(%rax), %xmm3  /* q* */
    vmulsd  %xmm3, %xmm2, %xmm3 /* rho*_L * q* */
    vmovsd  %xmm3, 344(%rax)  /* rho*_L q* */
    vmovsd  16(%rax), %xmm3   /* v_L */
    vmulsd  %xmm3, %xmm0, %xmm3     /* rho_L v_L N_L */
    vdivsd  %xmm1, %xmm3, %xmm3     /* rho*_L v_L */
    vmovsd  %xmm3, 352(%rax)
    vmovsd  24(%rax), %xmm3   /* w_L */
    vmulsd  %xmm3, %xmm0, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, 360(%rax)
    /* Energy: (E_L N_L + p* q* - p_L u_L) / D_L */
    vmovsd  144(%rax), %xmm3  /* E_L */
    vmulsd  %xmm0, %xmm3, %xmm3  /* E_L N_L */
    vmovsd  328(%rax), %xmm4  /* p* */
    vmovsd  320(%rax), %xmm5  /* q* */
    vmulsd  %xmm5, %xmm4, %xmm4  /* p* q* */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  32(%rax), %xmm4   /* p_L */
    vmovsd  8(%rax), %xmm5    /* u_L */
    vmulsd  %xmm5, %xmm4, %xmm4  /* p_L u_L */
    vsubsd  %xmm4, %xmm3, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, 368(%rax)  /* E*_L */

    /* Right */
    vmovsd  136(%rax), %xmm0  /* S_R */
    vsubsd  64(%rax), %xmm0, %xmm0   /* N_R = S_R - u_R */
    vmovsd  136(%rax), %xmm1  /* S_R */
    vsubsd  320(%rax), %xmm1, %xmm1 /* D_R = S_R - q* */
    vmovsd  56(%rax), %xmm2   /* rho_R */
    vmulsd  %xmm2, %xmm0, %xmm2     /* rho_R * N_R */
    vdivsd  %xmm1, %xmm2, %xmm2     /* rho*_R = rho_R N_R / D_R */
    vmovsd  %xmm2, 376(%rax)  /* rho*_R */
    vmovsd  320(%rax), %xmm3  /* q* */
    vmulsd  %xmm3, %xmm2, %xmm3 /* rho*_R * q* */
    vmovsd  %xmm3, 384(%rax)  /* rho*_R q* */
    vmovsd  72(%rax), %xmm3   /* v_R */
    vmulsd  %xmm3, %xmm0, %xmm3     /* rho_R v_R N_R */
    vdivsd  %xmm1, %xmm3, %xmm3     /* rho*_R v_R */
    vmovsd  %xmm3, 392(%rax)
    vmovsd  80(%rax), %xmm3   /* w_R */
    vmulsd  %xmm3, %xmm0, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, 400(%rax)
    /* Energy: (E_R N_R + p* q* - p_R u_R) / D_R */
    vmovsd  152(%rax), %xmm3  /* E_R */
    vmulsd  %xmm0, %xmm3, %xmm3  /* E_R N_R */
    vmovsd  328(%rax), %xmm4  /* p* */
    vmovsd  320(%rax), %xmm5  /* q* */
    vmulsd  %xmm5, %xmm4, %xmm4  /* p* q* */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  88(%rax), %xmm4   /* p_R */
    vmovsd  64(%rax), %xmm5   /* u_R */
    vmulsd  %xmm5, %xmm4, %xmm4  /* p_R u_R */
    vsubsd  %xmm4, %xmm3, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, 408(%rax)  /* E*_R */

    /* Compute Riemann flux F^R */
    /* F^R = F_L if S_L >= 0 */
    /* F_L + S_L (U*_L - U_L) if S_L < 0 and q* >= 0 */
    /* F_R + S_R (U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0 */
    /* F_R otherwise */
    vmovsd  128(%rax), %xmm0  /* S_L */
    vucomisd 32(%rsp), %xmm0  /* compare with 0 */
    jae     .L_flux_FL        /* S_L >= 0 */

    vmovsd  320(%rax), %xmm0  /* q* */
    vucomisd 32(%rsp), %xmm0
    jae     .L_flux_FL_SL     /* q* >= 0 */

    vmovsd  136(%rax), %xmm0  /* S_R */
    vucomisd 32(%rsp), %xmm0
    jae     .L_flux_FR_SR     /* S_R >= 0 */

    /* F_R */
    vmovsd  280(%rax), %xmm0
    vmovsd  288(%rax), %xmm1
    vmovsd  296(%rax), %xmm2
    vmovsd  304(%rax), %xmm3
    vmovsd  312(%rax), %xmm4
    jmp     .L_flux_store

.L_flux_FL:
    /* F_L */
    vmovsd  200(%rax), %xmm0
    vmovsd  208(%rax), %xmm1
    vmovsd  216(%rax), %xmm2
    vmovsd  224(%rax), %xmm3
    vmovsd  232(%rax), %xmm4
    jmp     .L_flux_store

.L_flux_FL_SL:
    /* F_L + S_L (U*_L - U_L) */
    vmovsd  128(%rax), %xmm5  /* S_L */
    /* mass: F_L0 + S_L*(rho*_L - rho_L) */
    vmovsd  336(%rax), %xmm0  /* rho*_L */
    vsubsd  160(%rax), %xmm0, %xmm0  /* rho*_L - rho_L */
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  200(%rax), %xmm0, %xmm0
    /* x-mom: F_L1 + S_L*(rho*_L q* - rho_L u_L) */
    vmovsd  344(%rax), %xmm1  /* rho*_L q* */
    vsubsd  168(%rax), %xmm1, %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  208(%rax), %xmm1, %xmm1
    /* y-mom: F_L2 + S_L*(rho*_L v_L - rho_L v_L) */
    vmovsd  352(%rax), %xmm2  /* rho*_L v_L */
    vsubsd  176(%rax), %xmm2, %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  216(%rax), %xmm2, %xmm2
    /* z-mom: F_L3 + S_L*(rho*_L w_L - rho_L w_L) */
    vmovsd  360(%rax), %xmm3  /* rho*_L w_L */
    vsubsd  184(%rax), %xmm3, %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  224(%rax), %xmm3, %xmm3
    /* energy: F_L4 + S_L*(E*_L - E_L) */
    vmovsd  368(%rax), %xmm4  /* E*_L */
    vsubsd  192(%rax), %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  232(%rax), %xmm4, %xmm4
    jmp     .L_flux_store

.L_flux_FR_SR:
    /* F_R + S_R (U*_R - U_R) */
    vmovsd  136(%rax), %xmm5  /* S_R */
    vmovsd  376(%rax), %xmm0  /* rho*_R */
    vsubsd  240(%rax), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  280(%rax), %xmm0, %xmm0
    vmovsd  384(%rax), %xmm1  /* rho*_R q* */
    vsubsd  248(%rax), %xmm1, %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  288(%rax), %xmm1, %xmm1
    vmovsd  392(%rax), %xmm2  /* rho*_R v_R */
    vsubsd  256(%rax), %xmm2, %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  296(%rax), %xmm2, %xmm2
    vmovsd  400(%rax), %xmm3  /* rho*_R w_R */
    vsubsd  264(%rax), %xmm3, %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  304(%rax), %xmm3, %xmm3
    vmovsd  408(%rax), %xmm4  /* E*_R */
    vsubsd  272(%rax), %xmm4, %xmm4
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  312(%rax), %xmm4, %xmm4

    /* Hybrid Riemann solver override */
    jmp     .L_check_hybrid

.L_riemann_zero:
    /* F^R = 0 */
    vmovsd  32(%rsp), %xmm0
    vmovsd  %xmm0, %xmm1
    vmovsd  %xmm0, %xmm2
    vmovsd  %xmm0, %xmm3
    vmovsd  %xmm0, %xmm4

.L_check_hybrid:
    /* If hybrid != 0 and H, use hybrid flux */
    testq   %r11, %r11
    jz      .L_flux_store
    /* H = (shock_A != 0) or (shock_B != 0) */
    /* shock_A = shock[f] (since A=f-1, shock index A+1 = f) */
    /* shock_B = shock[f+1] (since B=f, shock index B+1 = f+1) */
    movq    %rbx, %rax
    addq    $1, %rax
    movslq  (%r10,%rax,8), %rax
    testq   %rax, %rax
    jne     .L_do_hybrid
    addq    $2, %rax
    movslq  (%r10,%rax,8), %rax
    testq   %rax, %rax
    je      .L_flux_store

.L_do_hybrid:
    /* Hybrid flux:
     * F^R = F_L if S_L > 0
     * F_R if S_L <= 0 and S_R < 0
     * (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) otherwise
     */
    vmovsd  128(%rax), %xmm0  /* S_L (reload from stack) */
    vucomisd 32(%rsp), %xmm0
    ja      .L_flux_FL        /* S_L > 0 */

    vmovsd  136(%rax), %xmm0  /* S_R */
    vucomisd 32(%rsp), %xmm0
    jb      .L_flux_FR        /* S_R < 0 */

    /* Hybrid flux formula */
    /* Compute (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    vmovsd  128(%rax), %xmm5  /* S_L */
    vmovsd  136(%rax), %xmm6  /* S_R */
    vsubsd  %xmm5, %xmm6, %xmm7  /* S_R - S_L */
    /* mass */
    vmulsd  %xmm6, 200(%rax), %xmm0  /* S_R * F_L0 */
    vmulsd  %xmm5, 280(%rax), %xmm1  /* S_L * F_R0 */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  240(%rax), %xmm1  /* rho_R */
    vsubsd  160(%rax), %xmm1, %xmm1  /* rho_R - rho_L */
    vmulsd  %xmm5, %xmm6, %xmm2  /* S_R * S_L */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    /* x-mom */
    vmulsd  %xmm6, 208(%rax), %xmm1
    vmulsd  %xmm5, 288(%rax), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  248(%rax), %xmm2  /* rho_R u_R */
    vsubsd  168(%rax), %xmm2, %xmm2
    vmulsd  %xmm5, %xmm6, %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm7, %xmm1, %xmm1
    /* y-mom */
    vmulsd  %xmm6, 216(%rax), %xmm2
    vmulsd  %xmm5, 296(%rax), %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vmovsd  256(%rax), %xmm3  /* rho_R v_R */
    vsubsd  176(%rax), %xmm3, %xmm3
    vmulsd  %xmm5, %xmm6, %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vdivsd  %xmm7, %xmm2, %xmm2
    /* z-mom */
    vmulsd  %xmm6, 224(%rax), %xmm3
    vmulsd  %xmm5, 304(%rax), %xmm4
    vsubsd  %xmm4, %xmm3, %xmm3
    vmovsd  264(%rax), %xmm4  /* rho_R w_R */
    vsubsd  184(%rax), %xmm4, %xmm4
    vmulsd  %xmm5, %xmm6, %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vdivsd  %xmm7, %xmm3, %xmm3
    /* energy */
    vmulsd  %xmm6, 232(%rax), %xmm4
    vmulsd  %xmm5, 312(%rax), %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmovsd  272(%rax), %xmm5  /* E_R */
    vsubsd  192(%rax), %xmm5, %xmm5
    vmovsd  128(%rax), %xmm6  /* S_L */
    vmovsd  136(%rax), %xmm7  /* S_R */
    vmulsd  %xmm6, %xmm7, %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  128(%rax), %xmm5  /* S_L */
    vmovsd  136(%rax), %xmm6  /* S_R */
    vsubsd  %xmm5, %xmm6, %xmm5
    vdivsd  %xmm5, %xmm4, %xmm4
    jmp     .L_flux_store

.L_flux_FR:
    /* F_R */
    vmovsd  280(%rax), %xmm0
    vmovsd  288(%rax), %xmm1
    vmovsd  296(%rax), %xmm2
    vmovsd  304(%rax), %xmm3
    vmovsd  312(%rax), %xmm4

.L_flux_store:
    /* Store flux[5*f + v] for v=0..4 */
    movq    %rbx, %rax
    imulq   $40, %rax, %rax  /* 5*8 = 40 bytes per face */
    addq    %r8, %rax        /* flux_ptr */
    vmovsd  %xmm0, (%rax)        /* mass */
    vmovsd  %xmm1, 8(%rax)       /* x-momentum */
    vmovsd  %xmm2, 16(%rax)      /* y-momentum */
    vmovsd  %xmm3, 24(%rax)      /* z-momentum */
    vmovsd  %xmm4, 32(%rax)      /* energy */

    /* Artificial viscosity */
    /* nu = C_v * max(u_A - u_B, 0) with C_v = cvisc */
    /* u_A = u_L (from unreconstructed cell A = f-1) */
    /* u_B = u_R (from unreconstructed cell B = f) */
    /* Load unreconstructed u from q array */
    /* Cell A = f-1: q index = 7*((f-1)+4)+1 = 7*(f+3)+1 = 7f+22 */
    /* Cell B = f: q index = 7*(f+4)+1 = 7f+29 */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax   /* 7*8*f = 56f */
    addq    $176, %rax        /* 22*8 = 176 */
    addq    %r9, %rax         /* q_ptr */
    vmovsd  (%rax), %xmm5     /* u_A */
    addq    $56, %rax         /* next cell */
    vmovsd  (%rax), %xmm6     /* u_B */
    vsubsd  %xmm6, %xmm5, %xmm5  /* u_A - u_B */
    vmaxsd  32(%rsp), %xmm5, %xmm5  /* max(0, u_A - u_B) */
    vmulsd  24(%rsp), %xmm5, %xmm5  /* * cvisc -> nu */

    /* W_C = (rho_C, rho_C u_C, E^v_C) */
    /* E^v_C = 0.5*rho_C*(u_C^2+v_C^2+w_C^2) + eps_C */
    /* Load unreconstructed states for A and B */
    /* We already have u_A, u_B. Need rho, v, w, eps for both. */
    /* Cell A: f-1 */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax
    addq    $168, %rax        /* 21*8 = 168 (rho at v=0) */
    addq    %r9, %rax
    vmovsd  (%rax), %xmm0     /* rho_A */
    vmovsd  8(%rax), %xmm1    /* u_A (reload) */
    vmovsd  16(%rax), %xmm2   /* v_A */
    vmovsd  24(%rax), %xmm3   /* w_A */
    vmovsd  48(%rax), %xmm4   /* eps_A */
    /* E^v_A */
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmulsd  40(%rsp), %xmm6, %xmm6  /* *0.5 */
    vaddsd  %xmm4, %xmm6, %xmm6  /* E^v_A */
    /* W_A = (rho_A, rho_A*u_A, E^v_A) */
    vmulsd  %xmm1, %xmm0, %xmm7  /* rho_A*u_A */

    /* Cell B: f */
    addq    $56, %rax
    vmovsd  (%rax), %xmm1     /* rho_B */
    vmovsd  8(%rax), %xmm2    /* u_B */
    vmovsd  16(%rax), %xmm3   /* v_B */
    vmovsd  24(%rax), %xmm4   /* w_B */
    vmovsd  48(%rax), %xmm5   /* eps_B */
    /* E^v_B */
    vmulsd  %xmm2, %xmm2, %xmm8
    vmulsd  %xmm3, %xmm3, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm4, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vmulsd  40(%rsp), %xmm8, %xmm8
    vaddsd  %xmm5, %xmm8, %xmm8  /* E^v_B */
    /* W_B = (rho_B, rho_B*u_B, E^v_B) */
    vmulsd  %xmm2, %xmm1, %xmm9  /* rho_B*u_B */

    /* F^v = F^R + nu (W_A - W_B) */
    /* mass: flux0 + nu*(rho_A - rho_B) */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0  /* nu in xmm5 */
    vaddsd  (%r8,%rbx,8), %xmm0, %xmm0  /* wait, flux_ptr is %r8, face f at offset 40*f */
    /* Actually flux for face f is at %r8 + 40*%rbx */
    movq    %rbx, %rax
    imulq   $40, %rax, %rax
    addq    %r8, %rax
    vmovsd  (%rax), %xmm1       /* current flux mass */
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    /* x-momentum: flux1 + nu*(rho_A*u_A - rho_B*u_B) */
    vsubsd  %xmm9, %xmm7, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  8(%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%rax)
    /* energy: flux4 + nu*(E^v_A - E^v_B) */
    vsubsd  %xmm8, %xmm6, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  32(%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rax)
    /* y and z momentum: no artificial viscosity (only x-direction) */

    /* Next face */
    addq    $1, %rbx
    cmpq    %rcx, %rbx
    jle     .L_face_loop

    /* Cleanup */
    addq    %r11, %rsp        /* deallocate temps */
    addq    $80, %rsp         /* deallocate scalar args */

    /* Restore non-volatile registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
