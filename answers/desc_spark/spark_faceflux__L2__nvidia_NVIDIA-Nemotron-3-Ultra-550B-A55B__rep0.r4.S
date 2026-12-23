.section .rodata
.align 32
/* Constants */
C_eta:          .double 1e-99
C_eps_beta:     .double 1e-36
C_0_85:         .double 0.85
C_0_75:         .double 0.75
C_0_25:         .double 0.25
C_0_1:          .double 0.1
C_0_6:          .double 0.6
C_0_3:          .double 0.3
C_0_5:          .double 0.5
C_1_0:          .double 1.0
C_0_0:          .double 0.0
C_13_12:        .double 1.0833333333333333
C_1_4:          .double 0.25
C_1_3:          .double 0.3333333333333333
C_1_6:          .double 0.16666666666666666
C_5_6:          .double 0.8333333333333333
C_11_6:         .double 1.8333333333333333
C_7_6:          .double 1.1666666666666667
C_3_0:          .double 3.0
C_4_0:          .double 4.0
C_2_0:          .double 2.0
C_half:         .double 0.5
C_abs_mask:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* q */
    movq    %rdx, %r14        /* shock */
    movq    %rcx, %r15        /* hybrid */
    movsd   %xmm0, -8(%rbp)   /* tiny */
    movsd   %xmm1, -16(%rbp)  /* smalldens */
    movsd   %xmm2, -24(%rbp)  /* smallpres */
    movsd   %xmm3, -32(%rbp)  /* cvisc */
    movq    %r8, %rbx         /* flux */

    /* Calculate stack size for temporary arrays */
    /* f_tilde: (n+4) doubles */
    /* f_C:     (n+2) doubles */
    /* Qplus:   7*(n+2) doubles */
    /* Qminus:  7*(n+2) doubles */
    /* Total doubles = (n+4) + (n+2) + 14*(n+2) = 16n + 36 */
    /* Total bytes = (16n + 36) * 8 = 128n + 288 */
    movq    %r12, %rax
    shlq    $7, %rax              /* 128n */
    addq    $288, %rax            /* 128n + 288 */
    addq    $63, %rax             /* Align 32 + spill space */
    andq    $-32, %rax
    subq    %rax, %rsp            /* Allocate stack */
    movq    %rax, -72(%rbp)       /* Save main stack size */

    /* Setup pointers into stack space */
    movq    %rsp, %rdi            /* f_tilde base */
    movq    %r12, %rax
    addq    $4, %rax
    shlq    $3, %rax              /* (n+4)*8 */
    movq    %rdi, -40(%rbp)       /* save f_tilde_ptr */
    addq    %rax, %rdi
    movq    %rdi, %rsi            /* f_C base */
    movq    %rsi, -48(%rbp)       /* save f_C_ptr */
    /* f_C size = (n+2)*8 */
    movq    %r12, %rax
    addq    $2, %rax
    shlq    $3, %rax
    addq    %rax, %rsi
    movq    %rsi, %rdx            /* Qplus base */
    movq    %rdx, -56(%rbp)       /* save Qplus_ptr */
    /* Qplus size = 7*(n+2)*8 */
    movq    %r12, %rax
    addq    $2, %rax
    imulq   $7, %rax, %rax        /* 7*(n+2) */
    shlq    $3, %rax              /* *8 */
    addq    %rax, %rdx
    movq    %rdx, %rcx            /* Qminus base */
    movq    %rcx, -64(%rbp)       /* save Qminus_ptr */
    addq    %rax, %rcx

    /* ============================================================ */
    /* Pass 1: Compute f_tilde for j = -2 .. n+1 */
    /* f_tilde stored at index j+2 (0 .. n+3) */
    /* ============================================================ */
    movq    $-2, %r9              /* j */
    jmp     .L_ftilde_cond
.L_ftilde_loop:
    /* q base for cell j: q[7*(j+4) + v] */
    /* 7*(j+4) = 7j + 28 */
    leaq    (%r9,%r9,4), %rax     /* 5j */
    leaq    (%rax,%r9,2), %rax    /* 7j */
    addq    $28, %rax             /* 7j+28 */
    leaq    (%r13,%rax,8), %r10   /* pointer to cell j, var 0 (rho) */

    /* Load p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2} (var 4, offset 4*8=32) */
    /* Cell stride = 7*8 = 56 */
    movsd   -80(%r10), %xmm0      /* p_{j-2} */
    movsd   -24(%r10), %xmm1      /* p_{j-1} */
    movsd   32(%r10), %xmm2       /* p_j */
    movsd   88(%r10), %xmm3       /* p_{j+1} */
    movsd   144(%r10), %xmm4      /* p_{j+2} */

    /* Load gamma_j (var 5, offset 40) */
    movsd   40(%r10), %xmm5       /* gamma_j */

    /* Load u_{j-1}, u_{j+1} (var 1, offset 8) */
    movsd   -48(%r10), %xmm6      /* u_{j-1} */
    movsd   64(%r10), %xmm7       /* u_{j+1} */

    /* Delta_p_j = |p_{j+1} - p_{j-1}| */
    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    andpd   C_abs_mask(%rip), %xmm8   /* |Delta_p| in xmm8 */

    /* Denom = max(eta, |p_{j+2} - p_{j-2}|) */
    movsd   %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    andpd   C_abs_mask(%rip), %xmm9
    movsd   C_eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9

    /* b_j = Delta_p_j / Denom */
    divsd   %xmm9, %xmm8          /* b_j in xmm8 */

    /* Z_j = Delta_p_j / (gamma_j * p_j) */
    mulsd   %xmm2, %xmm5          /* gamma_j * p_j */
    movsd   %xmm8, %xmm11         /* Save b_j */
    movsd   %xmm8, %xmm12         /* |Delta_p| for Z_j */
    divsd   %xmm5, %xmm12         /* Z_j in xmm12 */

    /* a_j = max(0, min(1, (0.85 - b_j) / 0.1)) */
    movsd   C_0_85(%rip), %xmm13
    subsd   %xmm11, %xmm13
    movsd   C_0_1(%rip), %xmm14
    divsd   %xmm14, %xmm13
    maxsd   C_0_0(%rip), %xmm13
    minsd   C_1_0(%rip), %xmm13   /* a_j in xmm13 */

    /* f~_j = a_j initially */
    movsd   %xmm13, %xmm14        /* f~_j in xmm14 */

    /* if u_{j+1} < u_{j-1}: f~_j = max(a_j, min(1, (0.75 - Z_j)/0.5)) */
    ucomisd %xmm6, %xmm7          /* u_{j+1} < u_{j-1} ? */
    jae     .L_ftilde_store       /* if not (u_{j+1} >= u_{j-1}), skip */
    movsd   C_0_75(%rip), %xmm13
    subsd   %xmm12, %xmm13        /* 0.75 - Z_j */
    movsd   C_0_5(%rip), %xmm14
    divsd   %xmm14, %xmm13
    maxsd   %xmm11, %xmm13        /* max(a_j, ...) */
    minsd   C_1_0(%rip), %xmm13
    movsd   %xmm13, %xmm14        /* f~_j */

.L_ftilde_store:
    /* Store f~_j at f_tilde[j+2] */
    leaq    (%r9,%r9,4), %rax     /* 5j */
    leaq    (%rax,%r9,2), %rax    /* 7j */
    addq    $14, %rax             /* 7j+14 = 7*(j+2) */
    movsd   %xmm14, (%rdi,%rax,8) /* f_tilde base %rdi */

.L_ftilde_cond:
    incq    %r9
    /* j <= n+1 */
    movq    %r12, %rax
    addq    $1, %rax
    cmpq    %rax, %r9
    jle     .L_ftilde_loop

    /* ============================================================ */
    /* Pass 2: Compute f_C for C = -1 .. n */
    /* f_C[C] = min(f_tilde[C+1], f_tilde[C+2], f_tilde[C+3]) */
    /* f_tilde index: j -> j+2. So indices: (C+1)+2, (C+2)+2, (C+3)+2 = C+3, C+4, C+5 */
    /* f_C stored at index C+1 (0 .. n+1) */
    /* ============================================================ */
    movq    $-1, %r9              /* C */
    jmp     .L_fC_cond
.L_fC_loop:
    /* Load f_tilde[C+3], f_tilde[C+4], f_tilde[C+5] */
    leaq    (%r9,%r9,4), %rax     /* 5C */
    leaq    (%rax,%r9,2), %rax    /* 7C */
    addq    $21, %rax             /* 7C+21 = 7*(C+3) */
    movsd   (%rdi,%rax,8), %xmm0  /* f_tilde[C+3] */
    addq    $7, %rax              /* 7*(C+4) */
    movsd   (%rdi,%rax,8), %xmm1  /* f_tilde[C+4] */
    minsd   %xmm1, %xmm0
    addq    $7, %rax              /* 7*(C+5) */
    movsd   (%rdi,%rax,8), %xmm1  /* f_tilde[C+5] */
    minsd   %xmm1, %xmm0

    /* Store f_C at index C+1 -> 7*(C+1) */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax
    addq    $7, %rax              /* 7*(C+1) */
    movsd   %xmm0, (%rsi,%rax,8)  /* f_C base %rsi */

.L_fC_cond:
    incq    %r9
    cmpq    %r12, %r9             /* C <= n */
    jle     .L_fC_loop

    /* ============================================================ */
    /* Pass 3: Reconstruction for C = -1 .. n, v = 0 .. 6 */
    /* ============================================================ */
    movq    $-1, %r9              /* C */
    jmp     .L_recon_C_cond
.L_recon_C_loop:
    movq    $0, %r10              /* v */
    jmp     .L_recon_v_cond
.L_recon_v_loop:
    /* Base pointer for cell C-2, variable v */
    /* q[7*(C-2+4)+v] = q[7*(C+2)+v] */
    /* 7*(C+2) = 7C+14 */
    leaq    (%r9,%r9,4), %rax     /* 5C */
    leaq    (%rax,%r9,2), %rax    /* 7C */
    addq    $14, %rax             /* 7C+14 */
    addq    %r10, %rax            /* +v */
    leaq    (%r13,%rax,8), %r11   /* base pointer (cell C-2, var v) */

    /* Load q_{-2}..q_2 (stride 56 bytes) */
    movsd   (%r11), %xmm0         /* q_{-2} */
    movsd   56(%r11), %xmm1       /* q_{-1} */
    movsd   112(%r11), %xmm2      /* q_0 */
    movsd   168(%r11), %xmm3      /* q_1 */
    movsd   224(%r11), %xmm4      /* q_2 */

    /* P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0 */
    movsd   C_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   C_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   C_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5          /* P1 in xmm5 */

    /* P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1 */
    movsd   C_1_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   C_5_6(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   C_1_3(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6          /* P2 in xmm6 */

    /* P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2 */
    movsd   C_1_3(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    movsd   C_5_6(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movsd   C_1_6(%rip), %xmm8
    mulsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm7          /* P3 in xmm7 */

    /* M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0 */
    movsd   C_1_6(%rip), %xmm8
    mulsd   %xmm0, %xmm8
    movsd   C_5_6(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm8
    movsd   C_1_3(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8          /* M1 in xmm8 */

    /* M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1 */
    movsd   C_1_3(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   C_5_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movsd   C_1_6(%rip), %xmm10
    mulsd   %xmm3, %xmm10
    subsd   %xmm10, %xmm9         /* M2 in xmm9 */

    /* M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2 */
    movsd   C_11_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   C_7_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    subsd   %xmm11, %xmm10
    movsd   C_1_3(%rip), %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10        /* M3 in xmm10 */

    /* Beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2 */
    movsd   %xmm0, %xmm11
    addsd   %xmm2, %xmm11
    movsd   %xmm1, %xmm12
    addsd   %xmm1, %xmm12
    subsd   %xmm12, %xmm11        /* q_{-2} - 2q_{-1} + q_0 */
    mulsd   %xmm11, %xmm11
    movsd   C_13_12(%rip), %xmm12
    mulsd   %xmm12, %xmm11
    movsd   %xmm0, %xmm12
    addsd   %xmm2, %xmm12
    addsd   %xmm2, %xmm12         /* 3q_0 */
    movsd   %xmm1, %xmm13
    addsd   %xmm1, %xmm13
    addsd   %xmm1, %xmm13
    addsd   %xmm1, %xmm13         /* 4q_{-1} */
    subsd   %xmm13, %xmm12        /* q_{-2} - 4q_{-1} + 3q_0 */
    mulsd   %xmm12, %xmm12
    movsd   C_1_4(%rip), %xmm13
    mulsd   %xmm13, %xmm12
    addsd   %xmm12, %xmm11        /* Beta1 in xmm11 */

    /* Beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2 */
    movsd   %xmm1, %xmm12
    addsd   %xmm3, %xmm12
    movsd   %xmm2, %xmm13
    addsd   %xmm2, %xmm13
    subsd   %xmm13, %xmm12        /* q_{-1} - 2q_0 + q_1 */
    mulsd   %xmm12, %xmm12
    movsd   C_13_12(%rip), %xmm13
    mulsd   %xmm13, %xmm12
    movsd   %xmm1, %xmm13
    subsd   %xmm3, %xmm13         /* q_{-1} - q_1 */
    mulsd   %xmm13, %xmm13
    movsd   C_1_4(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12        /* Beta2 in xmm12 */

    /* Beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2 */
    movsd   %xmm2, %xmm13
    addsd   %xmm4, %xmm13
    movsd   %xmm3, %xmm14
    addsd   %xmm3, %xmm14
    subsd   %xmm14, %xmm13        /* q_0 - 2q_1 + q_2 */
    mulsd   %xmm13, %xmm13
    movsd   C_13_12(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14         /* 3q_0 */
    movsd   %xmm3, %xmm15
    addsd   %xmm3, %xmm15
    addsd   %xmm3, %xmm15
    addsd   %xmm3, %xmm15         /* 4q_1 */
    subsd   %xmm15, %xmm14
    addsd   %xmm4, %xmm14         /* 3q_0 - 4q_1 + q_2 */
    mulsd   %xmm14, %xmm14
    movsd   C_1_4(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm13        /* Beta3 in xmm13 */

    /* tau5 = |Beta1 - Beta3| */
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   C_abs_mask(%rip), %xmm14   /* tau5 in xmm14 */

    /* Spill Betas to stack (24 bytes) */
    subq    $24, %rsp
    movsd   %xmm11, (%rsp)        /* Beta1 */
    movsd   %xmm12, 8(%rsp)       /* Beta2 */
    movsd   %xmm13, 16(%rsp)      /* Beta3 */

    /* --- Alpha Plus (g+ = 0.1, 0.6, 0.3) --- */
    /* alpha1 = 0.1 * (1 + tau5/(Beta1+eps)) */
    movsd   C_eps_beta(%rip), %xmm15
    addsd   (%rsp), %xmm15        /* Beta1 + eps */
    divsd   %xmm15, %xmm14        /* tau5 / (Beta1+eps) */
    addsd   C_1_0(%rip), %xmm14
    mulsd   C_0_1(%rip), %xmm14   /* alpha1_plus in xmm14 */

    /* alpha2 = 0.6 * (1 + tau5/(Beta2+eps)) */
    movsd   C_eps_beta(%rip), %xmm15
    addsd   8(%rsp), %xmm15
    movsd   %xmm14, %xmm11        /* save alpha1 */
    divsd   %xmm15, %xmm14        /* tau5 / (Beta2+eps) */
    addsd   C_1_0(%rip), %xmm14
    mulsd   C_0_6(%rip), %xmm14   /* alpha2_plus in xmm14 */
    movsd   %xmm14, %xmm12        /* alpha2_plus in xmm12 */
    movsd   %xmm11, %xmm14        /* restore alpha1 to xmm14 */

    /* alpha3 = 0.3 * (1 + tau5/(Beta3+eps)) */
    movsd   C_eps_beta(%rip), %xmm15
    addsd   16(%rsp), %xmm15
    movsd   %xmm14, %xmm11        /* save alpha1 */
    divsd   %xmm15, %xmm14        /* tau5 / (Beta3+eps) */
    addsd   C_1_0(%rip), %xmm14
    mulsd   C_0_3(%rip), %xmm14   /* alpha3_plus in xmm14 */
    movsd   %xmm14, %xmm13        /* alpha3_plus in xmm13 */
    movsd   %xmm11, %xmm14        /* alpha1 in xmm14 */
    movsd   %xmm12, %xmm11        /* alpha2 in xmm11 */

    /* Sum alpha_plus */
    addsd   %xmm11, %xmm14
    addsd   %xmm13, %xmm14        /* Sum in xmm14 */
    movsd   %xmm14, %xmm15        /* Save sum */
    divsd   %xmm15, %xmm14        /* omega1_plus */
    divsd   %xmm15, %xmm11        /* omega2_plus */
    divsd   %xmm15, %xmm13        /* omega3_plus */

    /* q+_C = f_C * (o1*P1 + o2*P2 + o3*P3) + (1-f_C)*q_0 */
    movsd   %xmm5, %xmm12         /* P1 */
    mulsd   %xmm14, %xmm12
    movsd   %xmm6, %xmm14         /* P2 */
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm12
    movsd   %xmm7, %xmm14         /* P3 */
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm12        /* Sum omega*P in xmm12 */

    /* Load f_C (C index -> C+1 in f_C array, 7*(C+1) offset) */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax
    addq    $7, %rax              /* 7*(C+1) */
    movsd   (%rsi,%rax,8), %xmm13 /* f_C in xmm13 */
    mulsd   %xmm13, %xmm12        /* f_C * sum */
    movsd   C_1_0(%rip), %xmm14
    subsd   %xmm13, %xmm14        /* 1 - f_C */
    mulsd   %xmm2, %xmm14         /* (1-f_C)*q_0 */
    addsd   %xmm14, %xmm12        /* q+_C in xmm12 */

    /* Store q+_C to Qplus[C+1][v] (Qplus base %rdx) */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax
    addq    $7, %rax              /* 7*(C+1) */
    addq    %r10, %rax            /* +v */
    movsd   %xmm12, (%rdx,%rax,8)

    /* --- Alpha Minus (g- = 0.3, 0.6, 0.1) --- */
    /* Reload Betas */
    movsd   (%rsp), %xmm11        /* Beta1 */
    movsd   8(%rsp), %xmm12       /* Beta2 */
    movsd   16(%rsp), %xmm13      /* Beta3 */
    addq    $24, %rsp

    /* tau5 = |Beta1 - Beta3| */
    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   C_abs_mask(%rip), %xmm14

    /* alpha1 = 0.3 * (1 + tau5/(Beta1+eps)) */
    movsd   C_eps_beta(%rip), %xmm15
    addsd   %xmm11, %xmm15
    divsd   %xmm15, %xmm14
    addsd   C_1_0(%rip), %xmm14
    mulsd   C_0_3(%rip), %xmm14   /* alpha1_minus in xmm14 */

    /* alpha2 = 0.6 * (1 + tau5/(Beta2+eps)) */
    movsd   C_eps_beta(%rip), %xmm15
    addsd   %xmm12, %xmm15
    movsd   %xmm14, %xmm11
    divsd   %xmm15, %xmm14
    addsd   C_1_0(%rip), %xmm14
    mulsd   C_0_6(%rip), %xmm14   /* alpha2_minus in xmm14 */
    movsd   %xmm14, %xmm12
    movsd   %xmm11, %xmm14

    /* alpha3 = 0.1 * (1 + tau5/(Beta3+eps)) */
    movsd   C_eps_beta(%rip), %xmm15
    addsd   %xmm13, %xmm15
    movsd   %xmm14, %xmm11
    divsd   %xmm15, %xmm14
    addsd   C_1_0(%rip), %xmm14
    mulsd   C_0_1(%rip), %xmm14   /* alpha3_minus in xmm14 */
    movsd   %xmm14, %xmm13
    movsd   %xmm11, %xmm14        /* alpha1 in xmm14 */
    movsd   %xmm12, %xmm11        /* alpha2 in xmm11 */

    /* Sum alpha_minus */
    addsd   %xmm11, %xmm14
    addsd   %xmm13, %xmm14        /* Sum in xmm14 */
    movsd   %xmm14, %xmm15        /* Save sum */
    divsd   %xmm15, %xmm14        /* omega1_minus */
    divsd   %xmm15, %xmm11        /* omega2_minus */
    divsd   %xmm15, %xmm13        /* omega3_minus */

    /* q-_C = f_C * (o1*M1 + o2*M2 + o3*M3) + (1-f_C)*q_0 */
    movsd   %xmm8, %xmm12         /* M1 */
    mulsd   %xmm14, %xmm12
    movsd   %xmm9, %xmm14         /* M2 */
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm12
    movsd   %xmm10, %xmm14        /* M3 */
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm12        /* Sum omega*M in xmm12 */

    /* Reload f_C */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax
    addq    $7, %rax
    movsd   (%rsi,%rax,8), %xmm13 /* f_C */
    mulsd   %xmm13, %xmm12
    movsd   C_1_0(%rip), %xmm14
    subsd   %xmm13, %xmm14        /* 1 - f_C */
    mulsd   %xmm2, %xmm14         /* (1-f_C)*q_0 */
    addsd   %xmm14, %xmm12        /* q-_C in xmm12 */

    /* Monotonicity check: if (q+ - q0)*(q0 - q-) <= 0 -> both = q0 */
    movsd   %xmm12, %xmm13        /* q-_C */
    subsd   %xmm2, %xmm13         /* q-_C - q0 */
    /* Need q+_C. Reload from Qplus. */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax
    addq    $7, %rax
    addq    %r10, %rax
    movsd   (%rdx,%rax,8), %xmm14 /* q+_C */
    subsd   %xmm2, %xmm14         /* q+_C - q0 */
    movsd   %xmm2, %xmm15
    subsd   %xmm13, %xmm15        /* q0 - q-_C */
    mulsd   %xmm15, %xmm14        /* (q+ - q0)*(q0 - q-) */
    ucomisd C_0_0(%rip), %xmm14
    jg      .L_mono_ok            /* If > 0, monotone, keep values */
    /* Not monotone: set both to q0 */
    movsd   %xmm2, %xmm12         /* q-_C = q0 */
    movsd   %xmm2, (%rdx,%rax,8)  /* q+_C = q0 */
.L_mono_ok:
    /* Store q-_C to Qminus[C+1][v] (Qminus base %rcx) */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax
    addq    $7, %rax
    addq    %r10, %rax
    movsd   %xmm12, (%rcx,%rax,8)

.L_recon_v_cond:
    incq    %r10
    cmpq    $7, %r10
    jl      .L_recon_v_loop
    incq    %r9
.L_recon_C_cond:
    cmpq    %r12, %r9
    jle     .L_recon_C_loop

    /* ============================================================ */
    /* Pass 4: Face fluxes f = 0 .. n */
    /* ============================================================ */
    xorq    %r9, %r9              /* f = 0 */
    jmp     .L_face_cond
.L_face_loop:
    /* Face f between A = f-1 and B = f */
    /* V_L = Qplus[A+1] = Qplus[f] */
    /* V_R = Qminus[B+1] = Qminus[f+1] */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax    /* 7*f */
    leaq    (%rdx,%rax,8), %r10   /* Qplus[f] */
    addq    $56, %rax             /* 7*(f+1) */
    leaq    (%rcx,%rax,8), %r11   /* Qminus[f+1] */

    /* Load V_L (7 doubles) */
    movsd   (%r10), %xmm0         /* rho_L */
    movsd   8(%r10), %xmm1        /* u_L */
    movsd   16(%r10), %xmm2       /* v_L */
    movsd   24(%r10), %xmm3       /* w_L */
    movsd   32(%r10), %xmm4       /* p_L */
    movsd   40(%r10), %xmm5       /* gamma_L */
    movsd   48(%r10), %xmm6       /* eps_L */

    /* Load V_R (7 doubles) */
    movsd   (%r11), %xmm7         /* rho_R */
    movsd   8(%r11), %xmm8        /* u_R */
    movsd   16(%r11), %xmm9       /* v_R */
    movsd   24(%r11), %xmm10      /* w_R */
    movsd   32(%r11), %xmm11      /* p_R */
    movsd   40(%r11), %xmm12      /* gamma_R */
    movsd   48(%r11), %xmm13      /* eps_R */

    /* Apply floors */
    movsd   -16(%rbp), %xmm14     /* smalldens */
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7
    movsd   -24(%rbp), %xmm14     /* smallpres */
    maxsd   %xmm14, %xmm4
    maxsd   %xmm14, %xmm11

    /* Check tiny */
    movsd   -8(%rbp), %xmm14      /* tiny */
    ucomisd %xmm14, %xmm0
    jbe     .L_zero_flux
    ucomisd %xmm14, %xmm7
    jbe     .L_zero_flux
    ucomisd %xmm14, %xmm4
    jbe     .L_zero_flux
    ucomisd %xmm14, %xmm11
    jbe     .L_zero_flux

    /* --- HLLC Riemann Solve --- */
    /* Allocate face stack frame: need ~448 bytes */
    subq    $448, %rsp

    /* Save V_L at 0..55 */
    movsd   %xmm0, (%rsp)         /* rho_L */
    movsd   %xmm1, 8(%rsp)        /* u_L */
    movsd   %xmm2, 16(%rsp)       /* v_L */
    movsd   %xmm3, 24(%rsp)       /* w_L */
    movsd   %xmm4, 32(%rsp)       /* p_L */
    movsd   %xmm5, 40(%rsp)       /* gamma_L */
    movsd   %xmm6, 48(%rsp)       /* eps_L */
    /* Save V_R at 56..111 */
    movsd   %xmm7, 56(%rsp)       /* rho_R */
    movsd   %xmm8, 64(%rsp)       /* u_R */
    movsd   %xmm9, 72(%rsp)       /* v_R */
    movsd   %xmm10, 80(%rsp)      /* w_R */
    movsd   %xmm11, 88(%rsp)      /* p_R */
    movsd   %xmm12, 96(%rsp)      /* gamma_R */
    movsd   %xmm13, 104(%rsp)     /* eps_R */

    /* Compute c_L, c_R */
    movsd   40(%rsp), %xmm0       /* gamma_L */
    mulsd   32(%rsp), %xmm0       /* * p_L */
    divsd   (%rsp), %xmm0         /* / rho_L */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 112(%rsp)      /* c_L */
    movsd   96(%rsp), %xmm0       /* gamma_R */
    mulsd   88(%rsp), %xmm0       /* * p_R */
    divsd   56(%rsp), %xmm0       /* / rho_R */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)      /* c_R */

    /* S_L, S_R */
    movsd   8(%rsp), %xmm0        /* u_L */
    subsd   112(%rsp), %xmm0      /* u_L - c_L */
    movsd   64(%rsp), %xmm1       /* u_R */
    subsd   120(%rsp), %xmm1      /* u_R - c_R */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)      /* S_L */
    movsd   8(%rsp), %xmm0
    addsd   112(%rsp), %xmm0      /* u_L + c_L */
    movsd   64(%rsp), %xmm1
    addsd   120(%rsp), %xmm1      /* u_R + c_R */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)      /* S_R */

    /* q*, p* */
    /* Denom = rho_R*(S_R-u_R) - rho_L*(S_L-u_L) */
    movsd   136(%rsp), %xmm0      /* S_R */
    subsd   64(%rsp), %xmm0       /* S_R - u_R */
    movsd   56(%rsp), %xmm1       /* rho_R */
    mulsd   %xmm0, %xmm1          /* rho_R * N_R */
    movsd   128(%rsp), %xmm0      /* S_L */
    subsd   8(%rsp), %xmm0        /* S_L - u_L */
    movsd   (%rsp), %xmm2         /* rho_L */
    mulsd   %xmm0, %xmm2          /* rho_L * N_L */
    subsd   %xmm2, %xmm1          /* Denom in xmm1 */
    /* Num = rho_R*u_R*N_R - rho_L*u_L*N_L + p_L - p_R */
    movsd   136(%rsp), %xmm0      /* S_R */
    subsd   64(%rsp), %xmm0       /* N_R */
    movsd   128(%rsp), %xmm2      /* S_L */
    subsd   8(%rsp), %xmm2        /* N_L */
    movsd   56(%rsp), %xmm3
    mulsd   64(%rsp), %xmm3       /* rho_R*u_R */
    mulsd   %xmm0, %xmm3
    movsd   (%rsp), %xmm4
    mulsd   8(%rsp), %xmm4        /* rho_L*u_L */
    mulsd   %xmm2, %xmm4
    subsd   %xmm4, %xmm3
    addsd   32(%rsp), %xmm3       /* + p_L */
    subsd   88(%rsp), %xmm3       /* - p_R */
    divsd   %xmm1, %xmm3          /* q* in xmm3 */
    movsd   %xmm3, 144(%rsp)      /* q* */

    /* p* = rho_L * N_L * (q* - u_L) + p_L */
    movsd   %xmm3, %xmm0
    subsd   8(%rsp), %xmm0        /* q* - u_L */
    movsd   (%rsp), %xmm1
    mulsd   %xmm2, %xmm1          /* rho_L * N_L */
    mulsd   %xmm0, %xmm1
    addsd   32(%rsp), %xmm1       /* p* in xmm1 */
    movsd   %xmm1, 152(%rsp)      /* p* */

    /* U_L, F_L, U_R, F_R */
    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) at 156..195 */
    movsd   (%rsp), %xmm0         /* rho_L */
    movsd   8(%rsp), %xmm1        /* u_L */
    movsd   16(%rsp), %xmm2       /* v_L */
    movsd   24(%rsp), %xmm3       /* w_L */
    movsd   48(%rsp), %xmm4       /* eps_L */
    mulsd   %xmm1, %xmm0          /* rho_u_L */
    movsd   %xmm0, 160(%rsp)      /* U_L[1] */
    movsd   (%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 168(%rsp)      /* U_L[2] */
    movsd   (%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 176(%rsp)      /* U_L[3] */
    /* E_L */
    mulsd   %xmm1, %xmm1          /* u^2 */
    mulsd   %xmm2, %xmm2          /* v^2 */
    addsd   %xmm2, %xmm1
    mulsd   %xmm3, %xmm3          /* w^2 */
    addsd   %xmm3, %xmm1
    movsd   (%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   C_half(%rip), %xmm0
    addsd   %xmm4, %xmm0          /* E_L */
    movsd   %xmm0, 184(%rsp)      /* U_L[4] */
    movsd   (%rsp), %xmm0
    movsd   %xmm0, 156(%rsp)      /* U_L[0] (rho_L) */

    /* F_L at 192..231 */
    movsd   160(%rsp), %xmm0      /* F_L[0] */
    movsd   %xmm0, 192(%rsp)
    movsd   8(%rsp), %xmm1
    mulsd   160(%rsp), %xmm1
    addsd   32(%rsp), %xmm1       /* F_L[1] */
    movsd   %xmm1, 200(%rsp)
    movsd   160(%rsp), %xmm1
    mulsd   16(%rsp), %xmm1       /* F_L[2] */
    movsd   %xmm1, 208(%rsp)
    movsd   160(%rsp), %xmm1
    mulsd   24(%rsp), %xmm1       /* F_L[3] */
    movsd   %xmm1, 216(%rsp)
    movsd   184(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1        /* F_L[4] */
    movsd   %xmm1, 224(%rsp)

    /* U_R, F_R at 228..267 and 264..303 */
    movsd   56(%rsp), %xmm0       /* rho_R */
    movsd   64(%rsp), %xmm1       /* u_R */
    movsd   72(%rsp), %xmm2       /* v_R */
    movsd   80(%rsp), %xmm3       /* w_R */
    movsd   104(%rsp), %xmm4      /* eps_R */
    mulsd   %xmm1, %xmm0          /* rho_u_R */
    movsd   %xmm0, 232(%rsp)      /* U_R[1] */
    movsd   56(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 240(%rsp)      /* U_R[2] */
    movsd   56(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 248(%rsp)      /* U_R[3] */
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm1
    movsd   56(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   C_half(%rip), %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm0, 256(%rsp)      /* U_R[4] */
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 228(%rsp)      /* U_R[0] */

    /* F_R */
    movsd   232(%rsp), %xmm0      /* F_R[0] */
    movsd   %xmm0, 264(%rsp)
    movsd   64(%rsp), %xmm1
    mulsd   232(%rsp), %xmm1
    addsd   88(%rsp), %xmm1       /* F_R[1] */
    movsd   %xmm1, 272(%rsp)
    movsd   232(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1       /* F_R[2] */
    movsd   %xmm1, 280(%rsp)
    movsd   232(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1       /* F_R[3] */
    movsd   %xmm1, 288(%rsp)
    movsd   256(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1       /* F_R[4] */
    movsd   %xmm1, 296(%rsp)

    /* U*_L, U*_R at 304..343 and 344..383 */
    /* D_L = S_L - q* */
    movsd   128(%rsp), %xmm0      /* S_L */
    subsd   144(%rsp), %xmm0      /* D_L */
    movsd   136(%rsp), %xmm1      /* S_R */
    subsd   144(%rsp), %xmm1      /* D_R */
    /* rho*_L = rho_L * N_L / D_L */
    movsd   (%rsp), %xmm2         /* rho_L */
    movsd   128(%rsp), %xmm3
    subsd   8(%rsp), %xmm3        /* N_L */
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2          /* rho*_L */
    movsd   %xmm2, 304(%rsp)      /* U*_L[0] */
    mulsd   144(%rsp), %xmm2      /* * q* */
    movsd   %xmm2, 312(%rsp)      /* U*_L[1] */
    movsd   304(%rsp), %xmm2
    mulsd   16(%rsp), %xmm2
    movsd   %xmm2, 320(%rsp)      /* U*_L[2] */
    movsd   304(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    movsd   %xmm2, 328(%rsp)      /* U*_L[3] */
    /* U*_L[4] = (E_L * N_L + p* * q* - p_L * u_L) / D_L */
    movsd   184(%rsp), %xmm2      /* E_L */
    mulsd   %xmm3, %xmm2          /* E_L * N_L */
    movsd   152(%rsp), %xmm3      /* p* */
    mulsd   144(%rsp), %xmm3      /* p* * q* */
    addsd   %xmm3, %xmm2
    movsd   32(%rsp), %xmm3       /* p_L */
    mulsd   8(%rsp), %xmm3        /* p_L * u_L */
    subsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2          /* D_L */
    movsd   %xmm2, 336(%rsp)      /* U*_L[4] */

    /* U*_R */
    movsd   56(%rsp), %xmm0       /* rho_R */
    movsd   136(%rsp), %xmm3      /* S_R */
    subsd   64(%rsp), %xmm3       /* N_R */
    mulsd   %xmm3, %xmm0
    divsd   %xmm1, %xmm0          /* D_R */
    movsd   %xmm0, 344(%rsp)      /* U*_R[0] */
    mulsd   144(%rsp), %xmm0      /* * q* */
    movsd   %xmm0, 352(%rsp)      /* U*_R[1] */
    movsd   344(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)      /* U*_R[2] */
    movsd   344(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 368(%rsp)      /* U*_R[3] */
    movsd   256(%rsp), %xmm0      /* E_R */
    mulsd   %xmm3, %xmm0
    movsd   152(%rsp), %xmm3
    mulsd   144(%rsp), %xmm3
    addsd   %xmm3, %xmm0
    movsd   88(%rsp), %xmm3
    mulsd   64(%rsp), %xmm3
    subsd   %xmm3, %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)      /* U*_R[4] */

    /* Riemann Flux F^R */
    /* if S_L >= 0 -> F_L */
    /* elif S_L < 0 and q* >= 0 -> F_L + S_L (U*_L - U_L) */
    /* elif S_L < 0 and q* < 0 and S_R >= 0 -> F_R + S_R (U*_R - U_R) */
    /* else -> F_R */
    movsd   128(%rsp), %xmm0      /* S_L */
    ucomisd C_0_0(%rip), %xmm0
    jae     .L_flux_FL            /* S_L >= 0 */
    movsd   144(%rsp), %xmm0      /* q* */
    ucomisd C_0_0(%rip), %xmm0
    jae     .L_flux_FL_SL         /* q* >= 0 */
    movsd   136(%rsp), %xmm0      /* S_R */
    ucomisd C_0_0(%rip), %xmm0
    jae     .L_flux_FR_SR         /* S_R >= 0 */
    /* Else F_R */
    movsd   264(%rsp), %xmm0      /* F_R[0] */
    movsd   272(%rsp), %xmm1
    movsd   280(%rsp), %xmm2
    movsd   288(%rsp), %xmm3
    movsd   296(%rsp), %xmm4
    jmp     .L_flux_done
.L_flux_FL:
    movsd   192(%rsp), %xmm0      /* F_L[0] */
    movsd   200(%rsp), %xmm1
    movsd   208(%rsp), %xmm2
    movsd   216(%rsp), %xmm3
    movsd   224(%rsp), %xmm4
    jmp     .L_flux_done
.L_flux_FL_SL:
    /* F_L + S_L (U*_L - U_L) */
    movsd   128(%rsp), %xmm5      /* S_L */
    movsd   304(%rsp), %xmm0
    subsd   156(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   192(%rsp), %xmm0
    movsd   312(%rsp), %xmm1
    subsd   160(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   200(%rsp), %xmm1
    movsd   320(%rsp), %xmm2
    subsd   168(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   208(%rsp), %xmm2
    movsd   328(%rsp), %xmm3
    subsd   176(%rsp), %xmm3
    mulsd   %xmm5, %xmm3
    addsd   216(%rsp), %xmm3
    movsd   336(%rsp), %xmm4
    subsd   184(%rsp), %xmm4
    mulsd   %xmm5, %xmm4
    addsd   224(%rsp), %xmm4
    jmp     .L_flux_done
.L_flux_FR_SR:
    /* F_R + S_R (U*_R - U_R) */
    movsd   136(%rsp), %xmm5      /* S_R */
    movsd   344(%rsp), %xmm0
    subsd   228(%rsp), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   264(%rsp), %xmm0
    movsd   352(%rsp), %xmm1
    subsd   232(%rsp), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   272(%rsp), %xmm1
    movsd   360(%rsp), %xmm2
    subsd   240(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    addsd   280(%rsp), %xmm2
    movsd   368(%rsp), %xmm3
    subsd   248(%rsp), %xmm3
    mulsd   %xmm5, %xmm3
    addsd   288(%rsp), %xmm3
    movsd   376(%rsp), %xmm4
    subsd   256(%rsp), %xmm4
    mulsd   %xmm5, %xmm4
    addsd   296(%rsp), %xmm4
.L_flux_done:
    /* F^R in xmm0..xmm4 */
    /* Hybrid? */
    testq   %r15, %r15            /* hybrid */
    jz      .L_visc
    /* Check shock */
    /* shock[A] = shock[f] (A=f-1 -> index f), shock[B] = shock[f+1] */
    movq    %r14, %rax            /* shock base */
    movl    (%rax,%r9,8), %eax    /* shock[f] */
    testl   %eax, %eax
    jnz     .L_hybrid
    movl    8(%rax,%r9,8), %eax   /* shock[f+1] */
    testl   %eax, %eax
    jz      .L_visc
.L_hybrid:
    /* Hybrid flux: if S_L > 0 -> F_L; elif S_L <= 0 and S_R < 0 -> F_R; else (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd   128(%rsp), %xmm5      /* S_L */
    ucomisd C_0_0(%rip), %xmm5
    ja      .L_hyb_FL             /* S_L > 0 */
    movsd   136(%rsp), %xmm6      /* S_R */
    ucomisd C_0_0(%rip), %xmm6
    jb      .L_hyb_FR             /* S_R < 0 */
    /* Else mixed */
    movsd   %xmm6, %xmm7
    subsd   %xmm5, %xmm7          /* Denom = S_R - S_L */
    /* comp 0 */
    movsd   192(%rsp), %xmm0      /* F_L[0] */
    mulsd   %xmm6, %xmm0          /* S_R * F_L */
    movsd   264(%rsp), %xmm1      /* F_R[0] */
    mulsd   %xmm5, %xmm1          /* S_L * F_R */
    subsd   %xmm1, %xmm0
    movsd   228(%rsp), %xmm1      /* U_R[0] */
    subsd   156(%rsp), %xmm1      /* U_R - U_L */
    mulsd   %xmm6, %xmm1
    mulsd   %xmm5, %xmm1          /* S_R * S_L * (U_R - U_L) */
    addsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0
    /* comp 1 */
    movsd   200(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   272(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   232(%rsp), %xmm2
    subsd   160(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm7, %xmm1
    /* comp 2 */
    movsd   208(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    movsd   280(%rsp), %xmm3
    mulsd   %xmm5, %xmm3
    subsd   %xmm3, %xmm2
    movsd   240(%rsp), %xmm3
    subsd   168(%rsp), %xmm3
    mulsd   %xmm6, %xmm3
    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm2
    divsd   %xmm7, %xmm2
    /* comp 3 */
    movsd   216(%rsp), %xmm3
    mulsd   %xmm6, %xmm3
    movsd   288(%rsp), %xmm4
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    movsd   248(%rsp), %xmm4
    subsd   176(%rsp), %xmm4
    mulsd   %xmm6, %xmm4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    divsd   %xmm7, %xmm3
    /* comp 4 */
    movsd   224(%rsp), %xmm4
    mulsd   %xmm6, %xmm4
    movsd   296(%rsp), %xmm7      /* F_R[4] */
    mulsd   %xmm5, %xmm7          /* S_L * F_R[4] */
    subsd   %xmm7, %xmm4
    movsd   256(%rsp), %xmm7      /* U_R[4] */
    subsd   184(%rsp), %xmm7      /* U_R - U_L */
    mulsd   136(%rsp), %xmm7      /* S_R */
    mulsd   128(%rsp), %xmm7      /* S_L */
    addsd   %xmm7, %xmm4
    movsd   136(%rsp), %xmm7
    subsd   128(%rsp), %xmm7
    divsd   %xmm7, %xmm4
    jmp     .L_visc
.L_hyb_FL:
    movsd   192(%rsp), %xmm0
    movsd   200(%rsp), %xmm1
    movsd   208(%rsp), %xmm2
    movsd   216(%rsp), %xmm3
    movsd   224(%rsp), %xmm4
    jmp     .L_visc
.L_hyb_FR:
    movsd   264(%rsp), %xmm0
    movsd   272(%rsp), %xmm1
    movsd   280(%rsp), %xmm2
    movsd   288(%rsp), %xmm3
    movsd   296(%rsp), %xmm4
    jmp     .L_visc

.L_visc:
    /* Artificial Viscosity */
    /* nu = cvisc * max(u_A - u_B, 0) */
    /* A = f-1, B = f (unreconstructed cells) */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax    /* 7*f */
    addq    $21, %rax             /* 7*(f+3) */
    addq    $1, %rax              /* +1 for u */
    leaq    (%r13,%rax,8), %r10
    movsd   (%r10), %xmm5         /* u_A */
    /* Cell B: f -> 7*(f+4)+1 = 7*f+28+1 */
    addq    $7, %rax              /* 7*(f+4) */
    addq    $1, %rax              /* +1 */
    leaq    (%r13,%rax,8), %r10
    movsd   (%r10), %xmm6         /* u_B */
    subsd   %xmm6, %xmm5          /* u_A - u_B */
    maxsd   C_0_0(%rip), %xmm5
    movsd   -32(%rbp), %xmm6      /* cvisc */
    mulsd   %xmm6, %xmm5          /* nu in xmm5 */

    /* W_A = (rho_A, rho_A*u_A, E_A), W_B = (rho_B, rho_B*u_B, E_B) */
    /* Cell A = f-1 */
    leaq    (%r9,%r9,4), %rax
    leaq    (%rax,%r9,2), %rax    /* 7*f */
    addq    $21, %rax             /* 7*(f+3) */
    leaq    (%r13,%rax,8), %r10   /* Cell A base */
    movsd   (%r10), %xmm6         /* rho_A */
    movsd   8(%r10), %xmm7        /* u_A */
    movsd   16(%r10), %xmm8       /* v_A */
    movsd   24(%r10), %xmm9       /* w_A */
    movsd   48(%r10), %xmm10      /* eps_A */

    /* Cell B = f */
    addq    $7, %rax              /* 7*(f+4) */
    leaq    (%r13,%rax,8), %r11   /* Cell B base */
    movsd   (%r11), %xmm11        /* rho_B */
    movsd   8(%r11), %xmm12       /* u_B */
    movsd   16(%r11), %xmm13      /* v_B */
    movsd   24(%r11), %xmm14      /* w_B */
    movsd   48(%r11), %xmm15      /* eps_B */

    /* E_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + eps_A */
    mulsd   %xmm7, %xmm7
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm9, %xmm9
    addsd   %xmm9, %xmm7
    mulsd   %xmm6, %xmm7
    mulsd   C_half(%rip), %xmm7
    addsd   %xmm10, %xmm7         /* E_A in xmm7 */

    /* E_B */
    mulsd   %xmm12, %xmm12
    mulsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm12
    mulsd   %xmm11, %xmm12
    mulsd   C_half(%rip), %xmm12
    addsd   %xmm15, %xmm12        /* E_B in xmm12 */

    /* W_A - W_B */
    /* rho_A - rho_B */
    movsd   %xmm6, %xmm8
    subsd   %xmm11, %xmm8
    /* rho_A*u_A - rho_B*u_B */
    movsd   %xmm6, %xmm9
    mulsd   8(%r10), %xmm9        /* rho_A*u_A */
    movsd   %xmm11, %xmm10
    mulsd   8(%r11), %xmm10       /* rho_B*u_B */
    subsd   %xmm10, %xmm9
    /* E_A - E_B */
    subsd   %xmm12, %xmm7         /* E_A - E_B */

    /* Multiply by nu (xmm5) */
    mulsd   %xmm5, %xmm8
    mulsd   %xmm5, %xmm9
    mulsd   %xmm5, %xmm7

    /* Add to Flux (xmm0=mass, xmm1=x-mom, xmm4=energy) */
    addsd   %xmm8, %xmm0
    addsd   %xmm9, %xmm1
    addsd   %xmm7, %xmm4

    /* Store Flux */
    leaq    (%rbx,%r9,8), %rax
    leaq    (%rax,%r9,4), %rax    /* 5*f*8 */
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)

    /* Cleanup face stack */
    addq    $448, %rsp
    jmp     .L_face_next

.L_zero_flux:
    /* Store zero flux */
    leaq    (%rbx,%r9,8), %rax
    leaq    (%rax,%r9,4), %rax    /* 5*f*8 */
    movsd   C_0_0(%rip), (%rax)
    movsd   C_0_0(%rip), 8(%rax)
    movsd   C_0_0(%rip), 16(%rax)
    movsd   C_0_0(%rip), 24(%rax)
    movsd   C_0_0(%rip), 32(%rax)

.L_face_next:
    incq    %r9
.L_face_cond:
    cmpq    %r12, %r9
    jle     .L_face_loop

    /* Epilogue */
    /* Deallocate main stack */
    movq    -72(%rbp), %rax       /* main stack size */
    addq    %rax, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
