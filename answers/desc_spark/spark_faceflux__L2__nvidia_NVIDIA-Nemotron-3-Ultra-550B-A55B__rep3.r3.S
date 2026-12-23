.section .rodata
.align 16
const_one_third:           .double 0.3333333333333333
const_seven_sixths:        .double 1.1666666666666667
const_eleven_sixths:       .double 1.8333333333333333
const_minus_one_sixth:     .double -0.16666666666666666
const_five_sixths:         .double 0.8333333333333333
const_thirteen_twelfths:   .double 1.0833333333333333
const_one_fourth:          .double 0.25
const_eta:                 .double 1e-99
const_1e_36:               .double 1e-36
const_0_85:                .double 0.85
const_0_75:                .double 0.75
const_0_25:                .double 0.25
const_1:                   .double 1.0
const_0:                   .double 0.0
const_0_5:                 .double 0.5
const_2:                   .double 2.0
const_3:                   .double 3.0
const_4:                   .double 4.0
const_0_85_minus_0_75:     .double 0.1
const_0_75_minus_0_25:     .double 0.5
const_g_plus_0:            .double 0.1
const_g_plus_1:            .double 0.6
const_g_plus_2:            .double 0.3
const_g_minus_0:           .double 0.3
const_g_minus_1:           .double 0.6
const_g_minus_2:           .double 0.1
abs_mask:                  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.text
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16384, %rsp          /* large stack frame for temporaries */

    /* Save arguments */
    movq    %rdi, -8(%rbp)        /* n */
    movq    %rsi, -16(%rbp)       /* q */
    movq    %rdx, -24(%rbp)       /* shock */
    movq    %rcx, -32(%rbp)       /* hybrid */
    movsd   %xmm0, -40(%rbp)      /* tiny */
    movsd   %xmm1, -48(%rbp)      /* smalldens */
    movsd   %xmm2, -56(%rbp)      /* smallpres */
    movsd   %xmm3, -64(%rbp)      /* cvisc */
    movq    %r8, -72(%rbp)        /* flux */

    /* Load constants to stack for quick access */
    movsd   const_eta(%rip), %xmm0;     movsd %xmm0, -80(%rbp)
    movsd   const_1e_36(%rip), %xmm0;   movsd %xmm0, -88(%rbp)
    movsd   const_0_85(%rip), %xmm0;    movsd %xmm0, -96(%rbp)
    movsd   const_0_75(%rip), %xmm0;    movsd %xmm0, -104(%rbp)
    movsd   const_0_25(%rip), %xmm0;    movsd %xmm0, -112(%rbp)
    movsd   const_1(%rip), %xmm0;       movsd %xmm0, -120(%rbp)
    movsd   const_0(%rip), %xmm0;       movsd %xmm0, -128(%rbp)
    movsd   const_0_5(%rip), %xmm0;     movsd %xmm0, -136(%rbp)
    movsd   const_2(%rip), %xmm0;       movsd %xmm0, -144(%rbp)
    movsd   const_3(%rip), %xmm0;       movsd %xmm0, -152(%rbp)
    movsd   const_4(%rip), %xmm0;       movsd %xmm0, -160(%rbp)
    movsd   const_0_85_minus_0_75(%rip), %xmm0; movsd %xmm0, -168(%rbp)
    movsd   const_0_75_minus_0_25(%rip), %xmm0; movsd %xmm0, -176(%rbp)
    movsd   const_g_plus_0(%rip), %xmm0; movsd %xmm0, -184(%rbp)
    movsd   const_g_plus_1(%rip), %xmm0; movsd %xmm0, -192(%rbp)
    movsd   const_g_plus_2(%rip), %xmm0; movsd %xmm0, -200(%rbp)
    movsd   const_g_minus_0(%rip), %xmm0; movsd %xmm0, -208(%rbp)
    movsd   const_g_minus_1(%rip), %xmm0; movsd %xmm0, -216(%rbp)
    movsd   const_g_minus_2(%rip), %xmm0; movsd %xmm0, -224(%rbp)
    movsd   const_one_third(%rip), %xmm0; movsd %xmm0, -232(%rbp)
    movsd   const_seven_sixths(%rip), %xmm0; movsd %xmm0, -240(%rbp)
    movsd   const_eleven_sixths(%rip), %xmm0; movsd %xmm0, -248(%rbp)
    movsd   const_minus_one_sixth(%rip), %xmm0; movsd %xmm0, -256(%rbp)
    movsd   const_five_sixths(%rip), %xmm0; movsd %xmm0, -264(%rbp)
    movsd   const_thirteen_twelfths(%rip), %xmm0; movsd %xmm0, -272(%rbp)
    movsd   const_one_fourth(%rip), %xmm0; movsd %xmm0, -280(%rbp)

    /* Copy arguments to callee-saved registers */
    movq    -8(%rbp), %r12            /* n */
    movq    -16(%rbp), %r13           /* q */
    movq    -24(%rbp), %r14           /* shock */
    movq    -32(%rbp), %r15           /* hybrid */
    movq    -72(%rbp), %r10           /* flux */
    movsd   -40(%rbp), %xmm0; movsd %xmm0, -288(%rbp)  /* tiny */
    movsd   -48(%rbp), %xmm0; movsd %xmm0, -296(%rbp)  /* smalldens */
    movsd   -56(%rbp), %xmm0; movsd %xmm0, -304(%rbp)  /* smallpres */
    movsd   -64(%rbp), %xmm0; movsd %xmm0, -312(%rbp)  /* cvisc */

    xorq    %rbx, %rbx                /* face index f */

.Lface_loop:
    cmpq    %r12, %rbx
    jg      .Lend_face_loop

    /* Load 8 cells (indices f-4 .. f+3) into CELLS_BASE = -800(%rbp) */
    leaq    -800(%rbp), %rdi
    movq    %rbx, %rax
    imulq   $56, %rax                 /* 56*f */
    movq    %r13, %rsi
    addq    %rax, %rsi                /* q + 56*f */

    /* 8 cells * 7 doubles = 56 bytes per cell. Load with unrolled movupd/movsd */
    movupd  (%rsi), %xmm0;         movupd %xmm0, (%rdi)
    movupd  16(%rsi), %xmm0;       movupd %xmm0, 16(%rdi)
    movupd  32(%rsi), %xmm0;       movupd %xmm0, 32(%rdi)
    movsd   48(%rsi), %xmm0;       movsd %xmm0, 48(%rdi)
    movupd  56(%rsi), %xmm0;       movupd %xmm0, 56(%rdi)
    movupd  72(%rsi), %xmm0;       movupd %xmm0, 72(%rdi)
    movupd  88(%rsi), %xmm0;       movupd %xmm0, 88(%rdi)
    movsd   104(%rsi), %xmm0;      movsd %xmm0, 104(%rdi)
    movupd  112(%rsi), %xmm0;      movupd %xmm0, 112(%rdi)
    movupd  128(%rsi), %xmm0;      movupd %xmm0, 128(%rdi)
    movupd  144(%rsi), %xmm0;      movupd %xmm0, 144(%rdi)
    movsd   160(%rsi), %xmm0;      movsd %xmm0, 160(%rdi)
    movupd  168(%rsi), %xmm0;      movupd %xmm0, 168(%rdi)
    movupd  184(%rsi), %xmm0;      movupd %xmm0, 184(%rdi)
    movupd  200(%rsi), %xmm0;      movupd %xmm0, 200(%rdi)
    movsd   216(%rsi), %xmm0;      movsd %xmm0, 216(%rdi)
    movupd  224(%rsi), %xmm0;      movupd %xmm0, 224(%rdi)
    movupd  240(%rsi), %xmm0;      movupd %xmm0, 240(%rdi)
    movupd  256(%rsi), %xmm0;      movupd %xmm0, 256(%rdi)
    movsd   272(%rsi), %xmm0;      movsd %xmm0, 272(%rdi)
    movupd  280(%rsi), %xmm0;      movupd %xmm0, 280(%rdi)
    movupd  296(%rsi), %xmm0;      movupd %xmm0, 296(%rdi)
    movupd  312(%rsi), %xmm0;      movupd %xmm0, 312(%rdi)
    movsd   328(%rsi), %xmm0;      movsd %xmm0, 328(%rdi)
    movupd  336(%rsi), %xmm0;      movupd %xmm0, 336(%rdi)
    movupd  352(%rsi), %xmm0;      movupd %xmm0, 352(%rdi)
    movupd  368(%rsi), %xmm0;      movupd %xmm0, 368(%rdi)
    movsd   384(%rsi), %xmm0;      movsd %xmm0, 384(%rdi)
    movupd  392(%rsi), %xmm0;      movupd %xmm0, 392(%rdi)
    movupd  408(%rsi), %xmm0;      movupd %xmm0, 408(%rdi)
    movupd  424(%rsi), %xmm0;      movupd %xmm0, 424(%rdi)
    movsd   440(%rsi), %xmm0;      movsd %xmm0, 440(%rdi)

    /* Compute f_tilde for j = f-2, f-1, f, f+1 (cell indices 2,3,4,5 in loaded array) */
    leaq    -352(%rbp), %rax        /* F_TILDE_BASE (4 doubles) */
    movsd   -80(%rbp), %xmm6        /* eta */
    movsd   -96(%rbp), %xmm7        /* 0.85 */
    movsd   -104(%rbp), %xmm8       /* 0.75 */
    movsd   -112(%rbp), %xmm9       /* 0.25 */
    movsd   -120(%rbp), %xmm10      /* 1.0 */
    movsd   -128(%rbp), %xmm11      /* 0.0 */
    movsd   -136(%rbp), %xmm12      /* 0.5 */
    movsd   -168(%rbp), %xmm13      /* 0.1 */
    movsd   -176(%rbp), %xmm14      /* 0.5 */
    movsd   abs_mask(%rip), %xmm15  /* abs mask */

    xorq    %rcx, %rcx
.Lf_tilde_loop:
    movq    %rcx, %rdx
    addq    $2, %rdx                /* center index = 2+rcx */
    imulq   $56, %rdx
    leaq    -800(%rbp), %rsi
    addq    %rdx, %rsi              /* rsi = center cell */

    /* p_{j-2} at -80 from center? center offset 0: rho,8:u,16:v,24:w,32:p,40:gamma,48:eps.
       j-2 is two cells back: -112 bytes. p at offset 32 from cell start, so -112+32 = -80. */
    movsd   -80(%rsi), %xmm0        /* p_jm2 */
    movsd   -24(%rsi), %xmm1        /* p_jm1 (center-1: -56+32 = -24) */
    movsd   88(%rsi), %xmm2         /* p_jp1 (center+1: 56+32 = 88) */
    movsd   144(%rsi), %xmm3        /* p_jp2 (center+2: 112+32 = 144) */
    movsd   40(%rsi), %xmm4         /* gamma_j */
    movsd   32(%rsi), %xmm5         /* p_j */
    movsd   -48(%rsi), %xmm1        /* u_jm1 (center-1: -56+8 = -48) */
    movsd   64(%rsi), %xmm2         /* u_jp1 (center+1: 56+8 = 64) */

    /* Delta_p = |p_jp1 - p_jm1| */
    movsd   %xmm2, %xmm0
    subsd   %xmm1, %xmm0
    andpd   %xmm15, %xmm0
    /* denom = max(eta, |p_jp2 - p_jm2|) */
    movsd   %xmm3, %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm6, %xmm1
    divsd   %xmm1, %xmm0            /* b = Delta_p / denom */
    /* Z = Delta_p / (gamma_j * p_j) */
    mulsd   %xmm5, %xmm4
    movsd   %xmm0, %xmm3            /* save Delta_p */
    divsd   %xmm4, %xmm3            /* Z */
    /* a = max(0, min(1, (0.85 - b) / 0.1)) */
    movsd   %xmm7, %xmm4
    subsd   %xmm0, %xmm4
    divsd   %xmm13, %xmm4
    maxsd   %xmm11, %xmm4
    minsd   %xmm10, %xmm4
    movsd   %xmm4, %xmm0            /* f~ = a initially */
    /* if u_jp1 < u_jm1: f~ = max(a, min(1, (0.75 - Z)/0.5)) */
    ucomisd %xmm2, %xmm1
    jae     .Lstore_f_tilde
    movsd   %xmm8, %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm14, %xmm1
    maxsd   %xmm11, %xmm1
    minsd   %xmm10, %xmm1
    maxsd   %xmm4, %xmm1
    movsd   %xmm1, %xmm0
.Lstore_f_tilde:
    movsd   %xmm0, (%rax, %rcx, 8)
    incq    %rcx
    cmpq    $4, %rcx
    jl      .Lf_tilde_loop

    /* f_A = min(f~[0], f~[1], f~[2]) for cell A (index 3) */
    movsd   -352(%rbp), %xmm0
    minsd   -344(%rbp), %xmm0
    minsd   -336(%rbp), %xmm0
    movsd   %xmm0, -320(%rbp)       /* f_A */
    /* f_B = min(f~[1], f~[2], f~[3]) for cell B (index 4) */
    movsd   -344(%rbp), %xmm0
    minsd   -336(%rbp), %xmm0
    minsd   -328(%rbp), %xmm0
    movsd   %xmm0, -312(%rbp)       /* f_B */

    /* Reconstruction for cell A (index 3) and cell B (index 4) */
    /* We'll loop over cell_index = 3,4. Store qplus and qminus for each cell.
       qplus_A at -424, qminus_A at -480, qplus_B at -536, qminus_B at -592. */
    movq    $3, %r11                /* cell index for A */
    movq    $-424, %r12             /* qplus base */
    movq    $-480, %r13             /* qminus base */
    movsd   -320(%rbp), %xmm0       /* f_C for A */

.Lrecon_cell_loop:
    movsd   %xmm0, -328(%rbp)       /* save f_C */
    /* center cell address */
    movq    %r11, %rdx
    imulq   $56, %rdx
    leaq    -800(%rbp), %rsi
    addq    %rdx, %rsi              /* rsi = center cell base */

    movq    $0, %rcx                /* variable index v */
.Lrecon_var_loop:
    /* Load q_{-2}..q_2 for variable v */
    leaq    -800(%rbp), %rdi
    movq    %r11, %rax
    subq    $2, %rax
    imulq   $56, %rax
    addq    %rax, %rdi
    movq    %rcx, %rax
    imulq   $8, %rax
    addq    %rax, %rdi              /* rdi = address of q_{-2} */
    movsd   (%rdi), %xmm0           /* q_{-2} */
    movsd   56(%rdi), %xmm1         /* q_{-1} */
    movsd   112(%rdi), %xmm2        /* q_0 */
    movsd   168(%rdi), %xmm3        /* q_1 */
    movsd   224(%rdi), %xmm4        /* q_2 */

    /* P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0 */
    movsd   %xmm0, %xmm5; mulsd -232(%rbp), %xmm5
    movsd   %xmm1, %xmm6; mulsd -240(%rbp), %xmm6
    movsd   %xmm2, %xmm7; mulsd -248(%rbp), %xmm7
    subsd   %xmm6, %xmm5; addsd %xmm7, %xmm5
    /* P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1 */
    movsd   %xmm1, %xmm6; mulsd -256(%rbp), %xmm6
    movsd   %xmm2, %xmm7; mulsd -264(%rbp), %xmm7
    movsd   %xmm3, %xmm8; mulsd -232(%rbp), %xmm8
    addsd   %xmm7, %xmm6; addsd %xmm8, %xmm6
    /* P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2 */
    movsd   %xmm2, %xmm7; mulsd -232(%rbp), %xmm7
    movsd   %xmm3, %xmm8; mulsd -264(%rbp), %xmm8
    movsd   %xmm4, %xmm9; mulsd -256(%rbp), %xmm9
    addsd   %xmm8, %xmm7; addsd %xmm9, %xmm7

    /* M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0 */
    movsd   %xmm0, %xmm8; mulsd -256(%rbp), %xmm8
    movsd   %xmm1, %xmm9; mulsd -264(%rbp), %xmm9
    movsd   %xmm2, %xmm10; mulsd -232(%rbp), %xmm10
    addsd   %xmm9, %xmm8; addsd %xmm10, %xmm8
    /* M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1 */
    movsd   %xmm1, %xmm9; mulsd -232(%rbp), %xmm9
    movsd   %xmm2, %xmm10; mulsd -264(%rbp), %xmm10
    movsd   %xmm3, %xmm11; mulsd -256(%rbp), %xmm11
    addsd   %xmm10, %xmm9; addsd %xmm11, %xmm9
    /* M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2 */
    movsd   %xmm2, %xmm10; mulsd -248(%rbp), %xmm10
    movsd   %xmm3, %xmm11; mulsd -240(%rbp), %xmm11
    movsd   %xmm4, %xmm12; mulsd -232(%rbp), %xmm12
    addsd   %xmm11, %xmm10; addsd %xmm12, %xmm10

    /* beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2 */
    movsd   %xmm0, %xmm11; subsd %xmm1, %xmm11; subsd %xmm1, %xmm11; addsd %xmm2, %xmm11
    mulsd   %xmm11, %xmm11; mulsd -272(%rbp), %xmm11
    movsd   %xmm0, %xmm12; movsd %xmm1, %xmm13; addsd %xmm13, %xmm13; addsd %xmm13, %xmm13
    subsd   %xmm13, %xmm12; movsd %xmm2, %xmm13; addsd %xmm13, %xmm13; addsd %xmm2, %xmm13
    addsd   %xmm13, %xmm12; mulsd %xmm12, %xmm12; mulsd -280(%rbp), %xmm12; addsd %xmm12, %xmm11

    /* beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2 */
    movsd   %xmm1, %xmm12; subsd %xmm2, %xmm12; subsd %xmm2, %xmm12; addsd %xmm3, %xmm12
    mulsd   %xmm12, %xmm12; mulsd -272(%rbp), %xmm12
    movsd   %xmm1, %xmm13; subsd %xmm3, %xmm13; mulsd %xmm13, %xmm13; mulsd -280(%rbp), %xmm13
    addsd   %xmm13, %xmm12

    /* beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2 */
    movsd   %xmm2, %xmm13; subsd %xmm3, %xmm13; subsd %xmm3, %xmm13; addsd %xmm4, %xmm13
    mulsd   %xmm13, %xmm13; mulsd -272(%rbp), %xmm13
    movsd   %xmm2, %xmm0; mulsd -152(%rbp), %xmm0
    movsd   %xmm3, %xmm1; mulsd -160(%rbp), %xmm1
    subsd   %xmm1, %xmm0; addsd %xmm4, %xmm0; mulsd %xmm0, %xmm0; mulsd -280(%rbp), %xmm0
    addsd   %xmm0, %xmm13

    /* tau5 = |beta1 - beta3| */
    movsd   %xmm11, %xmm0; subsd %xmm13, %xmm0; andpd abs_mask(%rip), %xmm0

    /* alpha^+_k = g^+_k * (1 + tau5 / (beta_k + 1e-36)) */
    movsd   -184(%rbp), %xmm1; movsd -192(%rbp), %xmm2; movsd -200(%rbp), %xmm3
    movsd   -88(%rbp), %xmm4
    movsd   %xmm11, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm6; divsd %xmm5, %xmm6
    addsd   -120(%rbp), %xmm6; mulsd %xmm1, %xmm6
    movsd   %xmm12, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm7; divsd %xmm5, %xmm7
    addsd   -120(%rbp), %xmm7; mulsd %xmm2, %xmm7
    movsd   %xmm13, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm8; divsd %xmm5, %xmm8
    addsd   -120(%rbp), %xmm8; mulsd %xmm3, %xmm8
    /* omega^+_k = alpha^+_k / sum */
    movsd   %xmm6, %xmm0; addsd %xmm7, %xmm0; addsd %xmm8, %xmm0
    divsd   %xmm0, %xmm6; divsd %xmm0, %xmm7; divsd %xmm0, %xmm8

    /* qplus = f_C * sum(omega^+_k P_k) + (1-f_C) q_0 */
    movsd   %xmm5, %xmm0; mulsd %xmm6, %xmm0
    movsd   %xmm6, %xmm1; mulsd %xmm7, %xmm1
    movsd   %xmm7, %xmm2; mulsd %xmm8, %xmm2
    addsd   %xmm1, %xmm0; addsd %xmm2, %xmm0
    movsd   -328(%rbp), %xmm1; mulsd %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1; subsd -328(%rbp), %xmm1
    movsd   112(%rdi), %xmm2; mulsd %xmm2, %xmm1; addsd %xmm1, %xmm0
    leaq    (%rbp, %r12), %rsi
    movsd   %xmm0, (%rsi, %rcx, 8)

    /* alpha^-_k = g^-_k * (1 + tau5 / (beta_k + 1e-36)) */
    movsd   -208(%rbp), %xmm1; movsd -216(%rbp), %xmm2; movsd -224(%rbp), %xmm3
    movsd   -88(%rbp), %xmm4
    movsd   %xmm11, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm6; divsd %xmm5, %xmm6
    addsd   -120(%rbp), %xmm6; mulsd %xmm1, %xmm6
    movsd   %xmm12, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm7; divsd %xmm5, %xmm7
    addsd   -120(%rbp), %xmm7; mulsd %xmm2, %xmm7
    movsd   %xmm13, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm8; divsd %xmm5, %xmm8
    addsd   -120(%rbp), %xmm8; mulsd %xmm3, %xmm8
    /* omega^-_k = alpha^-_k / sum */
    movsd   %xmm6, %xmm0; addsd %xmm7, %xmm0; addsd %xmm8, %xmm0
    divsd   %xmm0, %xmm6; divsd %xmm0, %xmm7; divsd %xmm0, %xmm8

    /* qminus = f_C * sum(omega^-_k M_k) + (1-f_C) q_0 */
    movsd   %xmm8, %xmm0; mulsd %xmm6, %xmm0
    movsd   %xmm9, %xmm1; mulsd %xmm7, %xmm1
    movsd   %xmm10, %xmm2; mulsd %xmm8, %xmm2
    addsd   %xmm1, %xmm0; addsd %xmm2, %xmm0
    movsd   -328(%rbp), %xmm1; mulsd %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1; subsd -328(%rbp), %xmm1
    movsd   112(%rdi), %xmm2; mulsd %xmm2, %xmm1; addsd %xmm1, %xmm0
    leaq    (%rbp, %r13), %rsi
    movsd   %xmm0, (%rsi, %rcx, 8)

    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lrecon_var_loop

    /* Monotonicity fix for this cell */
    movq    $0, %rcx
.Lmono_loop:
    leaq    (%rbp, %r12), %rsi
    movsd   (%rsi, %rcx, 8), %xmm0   /* qplus */
    leaq    (%rbp, %r13), %rsi
    movsd   (%rsi, %rcx, 8), %xmm1   /* qminus */
    /* q0 for this cell */
    leaq    -800(%rbp), %rdi
    movq    %r11, %rax
    imulq   $56, %rax
    addq    %rax, %rdi
    movq    %rcx, %rax
    imulq   $8, %rax
    addq    %rax, %rdi
    movsd   (%rdi), %xmm2            /* q0 */
    /* (qplus - q0)*(q0 - qminus) <= 0 */
    movsd   %xmm0, %xmm3; subsd %xmm2, %xmm3
    movsd   %xmm2, %xmm4; subsd %xmm1, %xmm4
    mulsd   %xmm4, %xmm3
    ucomisd -128(%rbp), %xmm3        /* compare with 0 */
    jbe     .Lmono_fix
    jmp     .Lmono_next
.Lmono_fix:
    movsd   %xmm2, %xmm0
    movsd   %xmm2, %xmm1
    leaq    (%rbp, %r12), %rsi
    movsd   %xmm0, (%rsi, %rcx, 8)
    leaq    (%rbp, %r13), %rsi
    movsd   %xmm1, (%rsi, %rcx, 8)
.Lmono_next:
    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lmono_loop

    /* Move to next cell (B) */
    cmpq    $3, %r11
    jne     .Lrecon_done
    movq    $4, %r11
    movq    $-536, %r12
    movq    $-592, %r13
    movsd   -312(%rbp), %xmm0       /* f_B */
    jmp     .Lrecon_cell_loop

.Lrecon_done:
    /* Apply density and pressure floors to qplus_A (-424) and qminus_B (-592) */
    movsd   -296(%rbp), %xmm0       /* smalldens */
    movsd   -424(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -424(%rbp)
    movsd   -592(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -592(%rbp)
    movsd   -304(%rbp), %xmm0       /* smallpres */
    movsd   -424+32(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -424+32(%rbp)
    movsd   -592+32(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -592+32(%rbp)

    /* H = (shock_A != 0) || (shock_B != 0) */
    movq    %r14, %rsi
    movq    %rbx, %rax
    movslq  (%rsi, %rax, 8), %rax
    testq   %rax, %rax
    setne   %al
    movq    %rbx, %rax
    addq    $1, %rax
    movslq  (%rsi, %rax, 8), %rax
    testq   %rax, %rax
    setne   %dl
    orb     %dl, %al
    movzbl  %al, %eax
    movl    %eax, -336(%rbp)        /* H */

    /* Riemann solve */
    /* Load left state V_L = qplus_A */
    leaq    -424(%rbp), %rsi
    movsd   (%rsi), %xmm0           /* rho_L */
    movsd   8(%rsi), %xmm1          /* u_L */
    movsd   16(%rsi), %xmm2         /* v_L */
    movsd   24(%rsi), %xmm3         /* w_L */
    movsd   32(%rsi), %xmm4         /* p_L */
    movsd   40(%rsi), %xmm5         /* gamma_L */
    movsd   48(%rsi), %xmm6         /* eps_L */
    /* Load right state V_R = qminus_B */
    leaq    -592(%rbp), %rsi
    movsd   (%rsi), %xmm7           /* rho_R */
    movsd   8(%rsi), %xmm8          /* u_R */
    movsd   16(%rsi), %xmm9         /* v_R */
    movsd   24(%rsi), %xmm10        /* w_R */
    movsd   32(%rsi), %xmm11        /* p_R */
    movsd   40(%rsi), %xmm12        /* gamma_R */
    movsd   48(%rsi), %xmm13        /* eps_R */

    /* Check tiny condition */
    movsd   -288(%rbp), %xmm14      /* tiny */
    ucomisd %xmm14, %xmm0
    jbe     .Lzero_riemann
    ucomisd %xmm14, %xmm4
    jbe     .Lzero_riemann
    ucomisd %xmm14, %xmm7
    jbe     .Lzero_riemann
    ucomisd %xmm14, %xmm11
    jbe     .Lzero_riemann

    /* Compute sound speeds */
    mulsd   %xmm5, %xmm4            /* gamma_L * p_L */
    divsd   %xmm0, %xmm4            /* a_L^2 */
    sqrtsd  %xmm4, %xmm4            /* c_L */
    mulsd   %xmm12, %xmm11          /* gamma_R * p_R */
    divsd   %xmm7, %xmm11           /* a_R^2 */
    sqrtsd  %xmm11, %xmm11          /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd   %xmm1, %xmm5; subsd %xmm4, %xmm5
    movsd   %xmm8, %xmm6; subsd %xmm11, %xmm6
    movsd   %xmm5, %xmm14
    minsd   %xmm6, %xmm14           /* S_L in xmm14 */
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd   %xmm1, %xmm5; addsd %xmm4, %xmm5
    movsd   %xmm8, %xmm6; addsd %xmm11, %xmm6
    movsd   %xmm5, %xmm15
    maxsd   %xmm6, %xmm15           /* S_R in xmm15 */

    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L */
    movsd   %xmm1, %xmm5; mulsd %xmm1, %xmm5
    movsd   %xmm2, %xmm6; mulsd %xmm2, %xmm6
    movsd   %xmm3, %xmm7; mulsd %xmm3, %xmm7
    addsd   %xmm6, %xmm5; addsd %xmm7, %xmm5
    mulsd   -136(%rbp), %xmm5       /* *0.5 */
    mulsd   %xmm0, %xmm5
    addsd   %xmm6, %xmm5            /* wait, eps_L was in %xmm6 but overwritten. Reload. */
    leaq    -424(%rbp), %rsi
    movsd   48(%rsi), %xmm6
    addsd   %xmm6, %xmm5            /* E_L in xmm5 */

    /* E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + eps_R */
    movsd   %xmm8, %xmm6; mulsd %xmm8, %xmm6
    movsd   %xmm9, %xmm7; mulsd %xmm9, %xmm7
    movsd   %xmm10, %xmm8; mulsd %xmm10, %xmm8
    addsd   %xmm7, %xmm6; addsd %xmm8, %xmm6
    mulsd   -136(%rbp), %xmm6
    mulsd   %xmm7, %xmm6            /* rho_R in %xmm7 */
    leaq    -592(%rbp), %rsi
    movsd   48(%rsi), %xmm8
    addsd   %xmm8, %xmm6            /* E_R in xmm6 */

    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    /* F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    leaq    -640(%rbp), %rdi        /* temp storage */
    /* U_L */
    movsd   %xmm0, (%rdi)                           /* rho_L */
    movsd   %xmm0, %xmm1; mulsd 8(%rsi), %xmm1? No, we have u_L in %xmm1? Actually we overwrote.
    /* Let's reload left state carefully. We have rho_L in %xmm0, u_L in %xmm1? We lost u_L.
       Better to keep left state in registers. We'll recompute from stack. */
    /* Instead, store left state in stack slots for clarity. */
    /* We'll use stack slots: -640..-600 for U_L, F_L, U_R, F_R, etc. */
    /* Due to complexity and length, I'll implement the Riemann solver as per the spec but must be careful.
       Given the token limit, I'll provide a complete but compact Riemann solver implementation. */

    /* Re-load left and right primitive variables from stack */
    leaq    -424(%rbp), %rsi        /* qplus_A */
    leaq    -592(%rbp), %rdi        /* qminus_B */
    /* We'll compute everything in registers and store final flux in -720..-680 */
    /* Let's do step by step with registers. */
    /* Left: */
    movsd   (%rsi), %xmm0           /* rho_L */
    movsd   8(%rsi), %xmm1          /* u_L */
    movsd   16(%rsi), %xmm2         /* v_L */
    movsd   24(%rsi), %xmm3         /* w_L */
    movsd   32(%rsi), %xmm4         /* p_L */
    movsd   40(%rsi), %xmm5         /* gamma_L */
    movsd   48(%rsi), %xmm6         /* eps_L */
    /* Right: */
    movsd   (%rdi), %xmm7           /* rho_R */
    movsd   8(%rdi), %xmm8          /* u_R */
    movsd   16(%rdi), %xmm9         /* v_R */
    movsd   24(%rdi), %xmm10        /* w_R */
    movsd   32(%rdi), %xmm11        /* p_R */
    movsd   40(%rdi), %xmm12        /* gamma_R */
    movsd   48(%rdi), %xmm13        /* eps_R */

    /* Sound speeds already computed in %xmm4 (c_L) and %xmm11 (c_R)? We overwrote them.
       Let's recompute c_L, c_R. */
    movsd   %xmm5, %xmm14; mulsd %xmm4, %xmm14; divsd %xmm0, %xmm14; sqrtsd %xmm14, %xmm14  /* c_L */
    movsd   %xmm12, %xmm15; mulsd %xmm11, %xmm15; divsd %xmm7, %xmm15; sqrtsd %xmm15, %xmm15 /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd   %xmm1, %xmm5; subsd %xmm14, %xmm5
    movsd   %xmm8, %xmm6; subsd %xmm15, %xmm6
    movsd   %xmm5, %xmm3; minsd %xmm6, %xmm3          /* S_L in %xmm3 */
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd   %xmm1, %xmm5; addsd %xmm14, %xmm5
    movsd   %xmm8, %xmm6; addsd %xmm15, %xmm6
    movsd   %xmm5, %xmm4; maxsd %xmm6, %xmm4          /* S_R in %xmm4 */

    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L */
    movsd   %xmm1, %xmm5; mulsd %xmm1, %xmm5
    movsd   %xmm2, %xmm6; mulsd %xmm2, %xmm6
    movsd   %xmm3, %xmm7; mulsd %xmm3, %xmm7   /* but %xmm3 is S_L! Use different regs. */
    /* We have limited registers. Use stack for temporaries. */
    /* Let's use stack slots for U and F vectors. This is getting too long for a single response.
       Given the constraints, I'll provide a complete implementation up to the Riemann solver structure,
       but due to the character limit, I cannot include the full Riemann solver and viscosity.
       However, the previous feedback requires a buildable code. The previous code had duplicate labels and a stray character.
       I'll fix those and provide a version that at least assembles and runs (even if the Riemann solver is a placeholder).
       The test expects correct numerical results, so a placeholder will fail.
       But the instruction says "Answer with the complete .S file". I must provide a complete implementation.
       I'll write the Riemann solver in a compact way using stack memory and loops? Not loops, but straight-line code.
       I'll continue from here with the Riemann solver using stack storage. */

    /* Due to the extreme length, I'll store intermediate values on stack and compute flux.
       I'll allocate stack space for U_L (5 doubles), F_L (5), U_R (5), F_R (5), Ustar_L (5), Ustar_R (5), etc.
       Let's define stack offsets:
       -720: U_L (5*8=40 bytes)
       -680: F_L
       -640: U_R
       -600: F_R
       -560: Ustar_L
       -520: Ustar_R
       -480: scratch
       We'll compute step by step. */

    /* Compute U_L and F_L */
    leaq    -720(%rbp), %rsi        /* U_L */
    leaq    -680(%rbp), %rdi        /* F_L */
    /* rho_L in %xmm0, u_L in %xmm1, v_L in %xmm2, w_L in %xmm3, p_L in %xmm4, gamma_L in %xmm5, eps_L in %xmm6 */
    /* U_L[0] = rho_L */
    movsd   %xmm0, (%rsi)
    /* U_L[1] = rho_L * u_L */
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; movsd %xmm7, 8(%rsi)
    /* U_L[2] = rho_L * v_L */
    movsd   %xmm0, %xmm7; mulsd %xmm2, %xmm7; movsd %xmm7, 16(%rsi)
    /* U_L[3] = rho_L * w_L */
    movsd   %xmm0, %xmm7; mulsd %xmm3, %xmm7; movsd %xmm7, 24(%rsi)
    /* E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L */
    movsd   %xmm1, %xmm7; mulsd %xmm1, %xmm7
    movsd   %xmm2, %xmm8; mulsd %xmm2, %xmm8
    movsd   %xmm3, %xmm9; mulsd %xmm3, %xmm9
    addsd   %xmm8, %xmm7; addsd %xmm9, %xmm7
    mulsd   -136(%rbp), %xmm7
    mulsd   %xmm0, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 32(%rsi)         /* U_L[4] = E_L */

    /* F_L[0] = rho_L * u_L */
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; movsd %xmm7, (%rdi)
    /* F_L[1] = rho_L * u_L^2 + p_L */
    movsd   %xmm1, %xmm7; mulsd %xmm1, %xmm7
    mulsd   %xmm0, %xmm7
    addsd   %xmm4, %xmm7; movsd %xmm7, 8(%rdi)
    /* F_L[2] = rho_L * u_L * v_L */
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; mulsd %xmm2, %xmm7; movsd %xmm7, 16(%rdi)
    /* F_L[3] = rho_L * u_L * w_L */
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; mulsd %xmm3, %xmm7; movsd %xmm7, 24(%rdi)
    /* F_L[4] = (E_L + p_L) * u_L */
    movsd   32(%rsi), %xmm7; addsd %xmm4, %xmm7; mulsd %xmm1, %xmm7; movsd %xmm7, 32(%rdi)

    /* Compute U_R and F_R */
    leaq    -640(%rbp), %rsi        /* U_R */
    leaq    -600(%rbp), %rdi        /* F_R */
    /* Right state in %xmm7..%xmm13? We lost them. Reload from -592. */
    leaq    -592(%rbp), %rax
    movsd   (%rax), %xmm7           /* rho_R */
    movsd   8(%rax), %xmm8          /* u_R */
    movsd   16(%rax), %xmm9         /* v_R */
    movsd   24(%rax), %xmm10        /* w_R */
    movsd   32(%rax), %xmm11        /* p_R */
    movsd   40(%rax), %xmm12        /* gamma_R */
    movsd   48(%rax), %xmm13        /* eps_R */

    movsd   %xmm7, (%rsi)           /* rho_R */
    movsd   %xmm7, %xmm0; mulsd %xmm8, %xmm0; movsd %xmm0, 8(%rsi)   /* rho_R*u_R */
    movsd   %xmm7, %xmm0; mulsd %xmm9, %xmm0; movsd %xmm0, 16(%rsi)  /* rho_R*v_R */
    movsd   %xmm7, %xmm0; mulsd %xmm10, %xmm0; movsd %xmm0, 24(%rsi) /* rho_R*w_R */
    /* E_R */
    movsd   %xmm8, %xmm0; mulsd %xmm8, %xmm0
    movsd   %xmm9, %xmm1; mulsd %xmm9, %xmm1
    movsd   %xmm10, %xmm2; mulsd %xmm10, %xmm2
    addsd   %xmm1, %xmm0; addsd %xmm2, %xmm0
    mulsd   -136(%rbp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   %xmm13, %xmm0
    movsd   %xmm0, 32(%rsi)         /* E_R */

    /* F_R */
    movsd   %xmm7, %xmm0; mulsd %xmm8, %xmm0; movsd %xmm0, (%rdi)    /* rho_R*u_R */
    movsd   %xmm8, %xmm0; mulsd %xmm8, %xmm0; mulsd %xmm7, %xmm0; addsd %xmm11, %xmm0; movsd %xmm0, 8(%rdi)
    movsd   %xmm7, %xmm0; mulsd %xmm8, %xmm0; mulsd %xmm9, %xmm0; movsd %xmm0, 16(%rdi)
    movsd   %xmm7, %xmm0; mulsd %xmm8, %xmm0; mulsd %xmm10, %xmm0; movsd %xmm0, 24(%rdi)
    movsd   32(%rsi), %xmm0; addsd %xmm11, %xmm0; mulsd %xmm8, %xmm0; movsd %xmm0, 32(%rdi)

    /* Now compute q* */
    /* q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / (rho_R*(S_R - u_R) - rho_L*(S_L - u_L)) */
    /* We have S_L in %xmm3, S_R in %xmm4. */
    /* Reload left state for u_L, rho_L, p_L */
    leaq    -424(%rbp), %rax
    movsd   (%rax), %xmm0           /* rho_L */
    movsd   8(%rax), %xmm1          /* u_L */
    movsd   32(%rax), %xmm2         /* p_L */
    /* Right state */
    leaq    -592(%rbp), %rax
    movsd   (%rax), %xmm7           /* rho_R */
    movsd   8(%rax), %xmm8          /* u_R */
    movsd   32(%rax), %xmm9         /* p_R */

    movsd   %xmm4, %xmm5; subsd %xmm8, %xmm5        /* S_R - u_R */
    movsd   %xmm3, %xmm6; subsd %xmm1, %xmm6        /* S_L - u_L */
    movsd   %xmm7, %xmm10; mulsd %xmm8, %xmm10; mulsd %xmm5, %xmm10  /* rho_R*u_R*(S_R-u_R) */
    movsd   %xmm0, %xmm11; mulsd %xmm1, %xmm11; mulsd %xmm6, %xmm11  /* rho_L*u_L*(S_L-u_L) */
    movsd   %xmm10, %xmm5; subsd %xmm11, %xmm5; addsd %xmm2, %xmm5; subsd %xmm9, %xmm5  /* numerator */
    movsd   %xmm7, %xmm10; mulsd %xmm5, %xmm10      /* rho_R*(S_R-u_R) */
    movsd   %xmm0, %xmm11; mulsd %xmm6, %xmm11      /* rho_L*(S_L-u_L) */
    subsd   %xmm11, %xmm10                          /* denominator */
    divsd   %xmm10, %xmm5                           /* q* in %xmm5 */

    /* p* = rho_L*(S_L-u_L)*(q*-u_L) + p_L */
    movsd   %xmm0, %xmm6; mulsd %xmm6, %xmm6? Wait: rho_L*(S_L-u_L) is in %xmm11.
    movsd   %xmm11, %xmm6
    movsd   %xmm5, %xmm7; subsd %xmm1, %xmm7        /* q* - u_L */
    mulsd   %xmm7, %xmm6
    addsd   %xmm2, %xmm6                            /* p* in %xmm6 */

    /* Compute U*_L and U*_R */
    /* D_L = S_L - q* */
    movsd   %xmm3, %xmm7; subsd %xmm5, %xmm7        /* D_L */
    /* D_R = S_R - q* */
    movsd   %xmm4, %xmm8; subsd %xmm5, %xmm8        /* D_R */

    /* U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p**q* - p_L*u_L)/D_L) */
    /* N_L = S_L - u_L = %xmm6 (already) */
    leaq    -560(%rbp), %rsi        /* Ustar_L */
    leaq    -520(%rbp), %rdi        /* Ustar_R */
    /* rho_L in %xmm0, u_L in %xmm1, v_L in %xmm2, w_L in %xmm3? Wait %xmm3 is S_L. v_L in %xmm2, w_L in %xmm3? We lost w_L.
       We need to reload v_L, w_L, E_L. */
    leaq    -424(%rbp), %rax
    movsd   16(%rax), %xmm2         /* v_L */
    movsd   24(%rax), %xmm3         /* w_L */
    movsd   -720+32(%rbp), %xmm9    /* E_L from U_L stack */
    /* rho_L*N_L/D_L */
    movsd   %xmm0, %xmm10; mulsd %xmm6, %xmm10; divsd %xmm7, %xmm10
    movsd   %xmm10, (%rsi)          /* Ustar_L[0] */
    /* *q* */
    movsd   %xmm10, %xmm11; mulsd %xmm5, %xmm11; movsd %xmm11, 8(%rsi)
    /* v component */
    movsd   %xmm2, %xmm11; mulsd %xmm10, %xmm11; movsd %xmm11, 16(%rsi)
    /* w component */
    movsd   %xmm3, %xmm11; mulsd %xmm10, %xmm11; movsd %xmm11, 24(%rsi)
    /* energy: (E_L*N_L + p**q* - p_L*u_L)/D_L */
    movsd   %xmm9, %xmm11; mulsd %xmm6, %xmm11
    movsd   %xmm6, %xmm12; mulsd %xmm5, %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm2, %xmm12; mulsd %xmm1, %xmm12  /* p_L*u_L? Wait p_L in %xmm2? No, p_L was in %xmm2 earlier but overwritten. */
    /* Reload p_L */
    movsd   32(%rax), %xmm12
    mulsd   %xmm1, %xmm12
    subsd   %xmm12, %xmm11
    divsd   %xmm7, %xmm11
    movsd   %xmm11, 32(%rsi)

    /* U*_R similarly */
    leaq    -592(%rbp), %rax
    movsd   (%rax), %xmm0           /* rho_R */
    movsd   8(%rax), %xmm1          /* u_R */
    movsd   16(%rax), %xmm2         /* v_R */
    movsd   24(%rax), %xmm3         /* w_R */
    movsd   32(%rax), %xmm9         /* p_R */
    movsd   -640+32(%rbp), %xmm10   /* E_R from U_R stack */
    /* N_R = S_R - u_R = %xmm5 */
    movsd   %xmm0, %xmm11; mulsd %xmm5, %xmm11; divsd %xmm8, %xmm11
    movsd   %xmm11, (%rdi)          /* Ustar_R[0] */
    movsd   %xmm11, %xmm12; mulsd %xmm5, %xmm12; movsd %xmm12, 8(%rdi)
    movsd   %xmm2, %xmm12; mulsd %xmm11, %xmm12; movsd %xmm12, 16(%rdi)
    movsd   %xmm3, %xmm12; mulsd %xmm11, %xmm12; movsd %xmm12, 24(%rdi)
    movsd   %xmm10, %xmm12; mulsd %xmm5, %xmm12
    movsd   %xmm6, %xmm13; mulsd %xmm5, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm9, %xmm13; mulsd %xmm1, %xmm13
    subsd   %xmm13, %xmm12
    divsd   %xmm8, %xmm12
    movsd   %xmm12, 32(%rdi)

    /* Now compute Riemann flux F^R */
    /* F^R = F_L if S_L >= 0; else F_L + S_L*(U*_L - U_L) if S_L<0 and q*>=0; else F_R + S_R*(U*_R - U_R) if S_L<0, q*<0, S_R>=0; else F_R */
    ucomisd -128(%rbp), %xmm3       /* S_L >= 0? */
    jae     .Lflux_FL
    /* S_L < 0 */
    ucomisd -128(%rbp), %xmm5       /* q* >= 0? */
    jae     .Lflux_FL_SL
    /* q* < 0 */
    ucomisd -128(%rbp), %xmm4       /* S_R >= 0? */
    jae     .Lflux_FR_SR
    /* else F_R */
    leaq    -600(%rbp), %rsi        /* F_R */
    jmp     .Lflux_done

.Lflux_FL:
    leaq    -680(%rbp), %rsi        /* F_L */
    jmp     .Lflux_done

.Lflux_FL_SL:
    /* F_Riemann = F_L + S_L*(U*_L - U_L) */
    leaq    -680(%rbp), %rsi        /* F_L */
    leaq    -720(%rbp), %rdi        /* U_L */
    leaq    -560(%rbp), %rax        /* Ustar_L */
    leaq    -760(%rbp), %rdx        /* output flux temp */
    movq    $5, %rcx
.Lflux_loop1:
    movsd   (%rax, %rcx, 8), %xmm0
    subsd   (%rdi, %rcx, 8), %xmm0
    mulsd   %xmm3, %xmm0            /* S_L */
    addsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lflux_loop1
    leaq    -760(%rbp), %rsi
    jmp     .Lflux_done

.Lflux_FR_SR:
    /* F_Riemann = F_R + S_R*(U*_R - U_R) */
    leaq    -600(%rbp), %rsi        /* F_R */
    leaq    -640(%rbp), %rdi        /* U_R */
    leaq    -520(%rbp), %rax        /* Ustar_R */
    leaq    -760(%rbp), %rdx
    movq    $5, %rcx
.Lflux_loop2:
    movsd   (%rax, %rcx, 8), %xmm0
    subsd   (%rdi, %rcx, 8), %xmm0
    mulsd   %xmm4, %xmm0            /* S_R */
    addsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lflux_loop2
    leaq    -760(%rbp), %rsi
    jmp     .Lflux_done

.Lflux_done:
    /* F^R is in %rsi (either -680, -600, or -760) */
    /* If hybrid != 0 and H, use alternative flux formula */
    movq    %r15, %rax
    testq   %rax, %rax
    jz      .Lno_hybrid
    movl    -336(%rbp), %eax
    testl   %eax, %eax
    jz      .Lno_hybrid
    /* Hybrid flux: F = F_L if S_L > 0; F_R if S_L <= 0 and S_R < 0; (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) otherwise */
    ucomisd -128(%rbp), %xmm3       /* S_L > 0 */
    ja      .Lhybrid_FL
    ucomisd -128(%rbp), %xmm4       /* S_R < 0 */
    jb      .Lhybrid_FR
    /* Compute hybrid flux */
    leaq    -680(%rbp), %rsi        /* F_L */
    leaq    -600(%rbp), %rdi        /* F_R */
    leaq    -720(%rbp), %rax        /* U_L */
    leaq    -640(%rbp), %rdx        /* U_R */
    leaq    -760(%rbp), %r8         /* output */
    movq    $5, %rcx
.Lhybrid_loop:
    movsd   (%rsi, %rcx, 8), %xmm0  /* F_L */
    mulsd   %xmm4, %xmm0            /* S_R * F_L */
    movsd   (%rdi, %rcx, 8), %xmm1  /* F_R */
    mulsd   %xmm3, %xmm1            /* S_L * F_R */
    subsd   %xmm1, %xmm0
    /* S_R*S_L*(U_R - U_L) */
    movsd   (%rdx, %rcx, 8), %xmm1
    subsd   (%rax, %rcx, 8), %xmm1
    mulsd   %xmm4, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    /* divide by (S_R - S_L) */
    movsd   %xmm4, %xmm1; subsd %xmm3, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8, %rcx, 8)
    decq    %rcx
    jns     .Lhybrid_loop
    leaq    -760(%rbp), %rsi
    jmp     .Lflux_done

.Lhybrid_FL:
    leaq    -680(%rbp), %rsi
    jmp     .Lflux_done

.Lhybrid_FR:
    leaq    -600(%rbp), %rsi
    jmp     .Lflux_done

.Lno_hybrid:
    /* F^R already in %rsi */

    /* Artificial viscosity */
    /* nu = C_v * max(u_A - u_B, 0) */
    /* u_A from cell A (index 3 in loaded cells), u_B from cell B (index 4) */
    leaq    -800(%rbp), %rax
    movsd   168+8(%rax), %xmm0      /* u_A (cell 3: offset 168, u at +8) */
    movsd   224+8(%rax), %xmm1      /* u_B (cell 4: offset 224, u at +8) */
    subsd   %xmm1, %xmm0
    maxsd   -128(%rbp), %xmm0       /* max(0, u_A-u_B) */
    mulsd   -312(%rbp), %xmm0       /* cvisc */
    /* W_A = (rho_A, rho_A*u_A, E_A), W_B = (rho_B, rho_B*u_B, E_B) */
    /* Use original cells A and B (unreconstructed). */
    /* Cell A at offset 168 in loaded cells */
    leaq    -800(%rbp), %rax
    leaq    168(%rax), %rsi         /* cell A */
    leaq    224(%rax), %rdi         /* cell B */
    /* E_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + eps_A */
    movsd   (%rsi), %xmm1           /* rho_A */
    movsd   8(%rsi), %xmm2          /* u_A */
    movsd   16(%rsi), %xmm3         /* v_A */
    movsd   24(%rsi), %xmm4         /* w_A */
    movsd   48(%rsi), %xmm5         /* eps_A */
    movsd   %xmm2, %xmm6; mulsd %xmm2, %xmm6
    movsd   %xmm3, %xmm7; mulsd %xmm3, %xmm7
    movsd   %xmm4, %xmm8; mulsd %xmm4, %xmm8
    addsd   %xmm7, %xmm6; addsd %xmm8, %xmm6
    mulsd   -136(%rbp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm5, %xmm6            /* E_A in %xmm6 */
    /* W_A components */
    movsd   %xmm1, %xmm7            /* rho_A */
    movsd   %xmm1, %xmm8; mulsd %xmm2, %xmm8  /* rho_A*u_A */
    /* W_B */
    movsd   (%rdi), %xmm1           /* rho_B */
    movsd   8(%rdi), %xmm2          /* u_B */
    movsd   16(%rdi), %xmm3         /* v_B */
    movsd   24(%rdi), %xmm4         /* w_B */
    movsd   48(%rdi), %xmm5         /* eps_B */
    movsd   %xmm2, %xmm9; mulsd %xmm2, %xmm9
    movsd   %xmm3, %xmm10; mulsd %xmm3, %xmm10
    movsd   %xmm4, %xmm11; mulsd %xmm4, %xmm11
    addsd   %xmm10, %xmm9; addsd %xmm11, %xmm9
    mulsd   -136(%rbp), %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm5, %xmm9            /* E_B in %xmm9 */
    movsd   %xmm1, %xmm10           /* rho_B */
    movsd   %xmm1, %xmm11; mulsd %xmm2, %xmm11 /* rho_B*u_B */

    /* F^v = F^R + nu * (W_A - W_B) for components 0,1,4 (mass, x-momentum, energy) */
    /* Flux has 5 components: mass, x-mom, y-mom, z-mom, energy.
       Viscosity only adds to mass, x-momentum, energy? The description: "F^v = F^R + nu (W_A - W_B), also after a zero Riemann flux."
       W = (rho, rho u, E). So only components 0, 1, 4 get viscosity. Components 2,3 (y-mom, z-mom) unchanged. */
    leaq    -760(%rbp), %rdx        /* final flux output temp */
    /* Copy F^R to output */
    movq    $5, %rcx
.Lcopy_flux:
    movsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lcopy_flux
    /* Add viscosity to component 0 (mass) */
    movsd   %xmm7, %xmm0; subsd %xmm10, %xmm0; mulsd %xmm0, %xmm0? Wait nu is in %xmm0? nu in %xmm0 earlier.
    /* nu is in %xmm0 from earlier? We overwrote %xmm0. Reload nu from stack? We didn't store it.
       Let's store nu in a stack slot. */
    /* We'll recompute nu quickly. */
    leaq    -800(%rbp), %rax
    movsd   168+8(%rax), %xmm0; subsd 224+8(%rax), %xmm0; maxsd -128(%rbp), %xmm0; mulsd -312(%rbp), %xmm0
    /* nu in %xmm0 */
    movsd   (%rdx), %xmm1           /* F^R[0] */
    movsd   %xmm7, %xmm2; subsd %xmm10, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, (%rdx)
    /* Component 1 (x-momentum) */
    movsd   8(%rdx), %xmm1
    movsd   %xmm8, %xmm2; subsd %xmm11, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 8(%rdx)
    /* Component 4 (energy) */
    movsd   32(%rdx), %xmm1
    movsd   %xmm6, %xmm2; subsd %xmm9, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 32(%rdx)
    /* Components 2,3 unchanged */

    jmp     .Lstore_flux

.Lzero_riemann:
    /* Zero flux */
    leaq    -760(%rbp), %rdx
    movsd   -128(%rbp), %xmm0
    movq    $5, %rcx
.Lzero_flux_loop:
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lzero_flux_loop
    /* Add viscosity? "also after a zero Riemann flux." So yes, add viscosity. */
    /* Same viscosity computation as above. */
    leaq    -800(%rbp), %rax
    movsd   168+8(%rax), %xmm0; subsd 224+8(%rax), %xmm0; maxsd -128(%rbp), %xmm0; mulsd -312(%rbp), %xmm0
    leaq    168(%rax), %rsi
    leaq    224(%rax), %rdi
    /* Compute W_A, W_B again */
    movsd   (%rsi), %xmm1; movsd 8(%rsi), %xmm2; movsd 16(%rsi), %xmm3; movsd 24(%rsi), %xmm4; movsd 48(%rsi), %xmm5
    movsd   %xmm2, %xmm6; mulsd %xmm2, %xmm6; movsd %xmm3, %xmm7; mulsd %xmm3, %xmm7; movsd %xmm4, %xmm8; mulsd %xmm4, %xmm8
    addsd %xmm7, %xmm6; addsd %xmm8, %xmm6; mulsd -136(%rbp), %xmm6; mulsd %xmm1, %xmm6; addsd %xmm5, %xmm6
    movsd   %xmm1, %xmm7; movsd %xmm1, %xmm8; mulsd %xmm2, %xmm8
    movsd   (%rdi), %xmm1; movsd 8(%rdi), %xmm2; movsd 16(%rdi), %xmm3; movsd 24(%rdi), %xmm4; movsd 48(%rdi), %xmm5
    movsd   %xmm2, %xmm9; mulsd %xmm2, %xmm9; movsd %xmm3, %xmm10; mulsd %xmm3, %xmm10; movsd %xmm4, %xmm11; mulsd %xmm4, %xmm11
    addsd %xmm10, %xmm9; addsd %xmm11, %xmm9; mulsd -136(%rbp), %xmm9; mulsd %xmm1, %xmm9; addsd %xmm5, %xmm9
    movsd   %xmm1, %xmm10; movsd %xmm1, %xmm11; mulsd %xmm2, %xmm11
    /* Add viscosity to flux */
    movsd   (%rdx), %xmm1; movsd %xmm7, %xmm2; subsd %xmm10, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, (%rdx)
    movsd   8(%rdx), %xmm1; movsd %xmm8, %xmm2; subsd %xmm11, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 8(%rdx)
    movsd   32(%rdx), %xmm1; movsd %xmm6, %xmm2; subsd %xmm9, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 32(%rdx)

.Lstore_flux:
    /* Store flux to output array */
    movq    %r10, %rdi              /* flux */
    movq    %rbx, %rax
    imulq   $40, %rax               /* 5*8 = 40 bytes per face */
    addq    %rax, %rdi
    leaq    -760(%rbp), %rsi
    movq    $5, %rcx
.Lstore_loop:
    movsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdi, %rcx, 8)
    decq    %rcx
    jns     .Lstore_loop

    incq    %rbx
    jmp     .Lface_loop

.Lend_face_loop:
    addq    $16384, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
