.section .rodata
.align 32
/* Constants for WENO reconstruction */
const_1_3:         .double 0.33333333333333333333
const_7_6:         .double 1.16666666666666666667
const_11_6:        .double 1.83333333333333333333
const_m1_6:        .double -0.16666666666666666667
const_5_6:         .double 0.83333333333333333333
const_13_12:       .double 1.08333333333333333333
const_1_4:         .double 0.25
const_eta:         .double 1e-99
const_1e_36:       .double 1e-36
const_0_85:        .double 0.85
const_0_75:        .double 0.75
const_0_25:        .double 0.25
const_1:           .double 1.0
const_0:           .double 0.0
const_0_5:         .double 0.5
const_2:           .double 2.0
const_3:           .double 3.0
const_4:           .double 4.0
const_0_1:         .double 0.1          /* 0.85 - 0.75 */
const_0_5_:        .double 0.5          /* 0.75 - 0.25 */
const_g_p0:        .double 0.1
const_g_p1:        .double 0.6
const_g_p2:        .double 0.3
const_g_m0:        .double 0.3
const_g_m1:        .double 0.6
const_g_m2:        .double 0.1
abs_mask:          .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.text
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack layout (negative offsets from %rbp):
       -8: n, -16: q, -24: shock, -32: hybrid
       -40: tiny, -48: smalldens, -56: smallpres, -64: cvisc
       -72: flux
       -80..-320: constants (copied from .rodata)
       -328..-360: f_tilde[4]
       -368: f_A, -376: f_B
       -384: H flag
       -392: face index f
       -400..-799: loaded cells (8 cells * 7 doubles * 8 = 448 bytes, aligned)
       -800..-1119: qplus_A (7), qminus_A (7), qplus_B (7), qminus_B (7) = 224 bytes
       -1120..-1279: U_L, F_L, U_R, F_R, Ustar_L, Ustar_R, flux_temp
    */
    subq    $1280, %rsp           /* Allocate stack space */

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

    /* Copy constants to stack for faster access */
    movsd   const_1_3(%rip), %xmm0;     movsd %xmm0, -80(%rbp)
    movsd   const_7_6(%rip), %xmm0;     movsd %xmm0, -88(%rbp)
    movsd   const_11_6(%rip), %xmm0;    movsd %xmm0, -96(%rbp)
    movsd   const_m1_6(%rip), %xmm0;    movsd %xmm0, -104(%rbp)
    movsd   const_5_6(%rip), %xmm0;     movsd %xmm0, -112(%rbp)
    movsd   const_13_12(%rip), %xmm0;   movsd %xmm0, -120(%rbp)
    movsd   const_1_4(%rip), %xmm0;     movsd %xmm0, -128(%rbp)
    movsd   const_eta(%rip), %xmm0;     movsd %xmm0, -136(%rbp)
    movsd   const_1e_36(%rip), %xmm0;   movsd %xmm0, -144(%rbp)
    movsd   const_0_85(%rip), %xmm0;    movsd %xmm0, -152(%rbp)
    movsd   const_0_75(%rip), %xmm0;    movsd %xmm0, -160(%rbp)
    movsd   const_0_25(%rip), %xmm0;    movsd %xmm0, -168(%rbp)
    movsd   const_1(%rip), %xmm0;       movsd %xmm0, -176(%rbp)
    movsd   const_0(%rip), %xmm0;       movsd %xmm0, -184(%rbp)
    movsd   const_0_5(%rip), %xmm0;     movsd %xmm0, -192(%rbp)
    movsd   const_2(%rip), %xmm0;       movsd %xmm0, -200(%rbp)
    movsd   const_3(%rip), %xmm0;       movsd %xmm0, -208(%rbp)
    movsd   const_4(%rip), %xmm0;       movsd %xmm0, -216(%rbp)
    movsd   const_0_1(%rip), %xmm0;     movsd %xmm0, -224(%rbp)
    movsd   const_0_5_(%rip), %xmm0;    movsd %xmm0, -232(%rbp)
    movsd   const_g_p0(%rip), %xmm0;    movsd %xmm0, -240(%rbp)
    movsd   const_g_p1(%rip), %xmm0;    movsd %xmm0, -248(%rbp)
    movsd   const_g_p2(%rip), %xmm0;    movsd %xmm0, -256(%rbp)
    movsd   const_g_m0(%rip), %xmm0;    movsd %xmm0, -264(%rbp)
    movsd   const_g_m1(%rip), %xmm0;    movsd %xmm0, -272(%rbp)
    movsd   const_g_m2(%rip), %xmm0;    movsd %xmm0, -280(%rbp)
    movsd   abs_mask(%rip), %xmm0;      movsd %xmm0, -288(%rbp)  /* low 64 bits */
    movsd   8+abs_mask(%rip), %xmm0;    movsd %xmm0, -296(%rbp)  /* high 64 bits */

    /* Load arguments into registers */
    movq    -8(%rbp), %r12            /* n */
    movq    -16(%rbp), %r13           /* q */
    movq    -24(%rbp), %r14           /* shock */
    movq    -32(%rbp), %r15           /* hybrid */
    movq    -72(%rbp), %r10           /* flux */
    movsd   -40(%rbp), %xmm0; movsd %xmm0, -304(%rbp)  /* tiny */
    movsd   -48(%rbp), %xmm0; movsd %xmm0, -312(%rbp)  /* smalldens */
    movsd   -56(%rbp), %xmm0; movsd %xmm0, -320(%rbp)  /* smallpres */
    movsd   -64(%rbp), %xmm0; movsd %xmm0, -328(%rbp)  /* cvisc */

    /* Face loop */
    xorq    %rbx, %rbx                /* face index f = 0 */
    movq    %rbx, -392(%rbp)

.Lface_loop:
    movq    -392(%rbp), %rbx
    cmpq    %r12, %rbx
    jg      .Lend_face_loop

    /* Load 8 cells (indices f-4 .. f+3) into stack at -800(%rbp) */
    /* Each cell: 7 doubles = 56 bytes. 8 cells = 448 bytes. */
    leaq    -800(%rbp), %rdi          /* destination */
    movq    %rbx, %rax
    imulq   $56, %rax                 /* 56 * f */
    leaq    (%r13,%rax), %rsi         /* source: q + 56*f */

    /* Unrolled load of 8 cells (56 bytes each) */
    movupd  (%rsi), %xmm0;        movupd %xmm0, (%rdi)
    movupd  16(%rsi), %xmm0;      movupd %xmm0, 16(%rdi)
    movupd  32(%rsi), %xmm0;      movupd %xmm0, 32(%rdi)
    movsd   48(%rsi), %xmm0;      movsd %xmm0, 48(%rdi)
    movupd  56(%rsi), %xmm0;      movupd %xmm0, 56(%rdi)
    movupd  72(%rsi), %xmm0;      movupd %xmm0, 72(%rdi)
    movupd  88(%rsi), %xmm0;      movupd %xmm0, 88(%rdi)
    movsd   104(%rsi), %xmm0;     movsd %xmm0, 104(%rdi)
    movupd  112(%rsi), %xmm0;     movupd %xmm0, 112(%rdi)
    movupd  128(%rsi), %xmm0;     movupd %xmm0, 128(%rdi)
    movupd  144(%rsi), %xmm0;     movupd %xmm0, 144(%rdi)
    movsd   160(%rsi), %xmm0;     movsd %xmm0, 160(%rdi)
    movupd  168(%rsi), %xmm0;     movupd %xmm0, 168(%rdi)
    movupd  184(%rsi), %xmm0;     movupd %xmm0, 184(%rdi)
    movupd  200(%rsi), %xmm0;     movupd %xmm0, 200(%rdi)
    movsd   216(%rsi), %xmm0;     movsd %xmm0, 216(%rdi)
    movupd  224(%rsi), %xmm0;     movupd %xmm0, 224(%rdi)
    movupd  240(%rsi), %xmm0;     movupd %xmm0, 240(%rdi)
    movupd  256(%rsi), %xmm0;     movupd %xmm0, 256(%rdi)
    movsd   272(%rsi), %xmm0;     movsd %xmm0, 272(%rdi)
    movupd  280(%rsi), %xmm0;     movupd %xmm0, 280(%rdi)
    movupd  296(%rsi), %xmm0;     movupd %xmm0, 296(%rdi)
    movupd  312(%rsi), %xmm0;     movupd %xmm0, 312(%rdi)
    movsd   328(%rsi), %xmm0;     movsd %xmm0, 328(%rdi)
    movupd  336(%rsi), %xmm0;     movupd %xmm0, 336(%rdi)
    movupd  352(%rsi), %xmm0;     movupd %xmm0, 352(%rdi)
    movupd  368(%rsi), %xmm0;     movupd %xmm0, 368(%rdi)
    movsd   384(%rsi), %xmm0;     movsd %xmm0, 384(%rdi)
    movupd  392(%rsi), %xmm0;     movupd %xmm0, 392(%rdi)
    movupd  408(%rsi), %xmm0;     movupd %xmm0, 408(%rdi)
    movupd  424(%rsi), %xmm0;     movupd %xmm0, 424(%rdi)
    movsd   440(%rsi), %xmm0;     movsd %xmm0, 440(%rdi)

    /* Compute f_tilde for j = f-2, f-1, f, f+1 (cells 2,3,4,5 in loaded array) */
    /* f_tilde stored at -328(%rbp) to -360(%rbp) */
    leaq    -328(%rbp), %rax        /* f_tilde base */
    movsd   -136(%rbp), %xmm6       /* eta */
    movsd   -152(%rbp), %xmm7       /* 0.85 */
    movsd   -160(%rbp), %xmm8       /* 0.75 */
    movsd   -168(%rbp), %xmm9       /* 0.25 */
    movsd   -176(%rbp), %xmm10      /* 1.0 */
    movsd   -184(%rbp), %xmm11      /* 0.0 */
    movsd   -224(%rbp), %xmm12      /* 0.1 = 0.85-0.75 */
    movsd   -232(%rbp), %xmm13      /* 0.5 = 0.75-0.25 */
    movsd   -288(%rbp), %xmm14      /* abs mask low */
    movsd   -296(%rbp), %xmm15      /* abs mask high */

    xorq    %rcx, %rcx              /* loop 0..3 */
.Lf_tilde_loop:
    movq    %rcx, %rdx
    addq    $2, %rdx                /* center cell index = 2+rcx */
    imulq   $56, %rdx
    leaq    -800(%rbp), %rsi
    addq    %rdx, %rsi              /* rsi = center cell base */

    /* p at offset 32, u at offset 8, gamma at offset 40 */
    movsd   -80(%rsi), %xmm0        /* p_{j-2} (center - 112 + 32 = -80) */
    movsd   -24(%rsi), %xmm1        /* p_{j-1} (center - 56 + 32 = -24) */
    movsd   88(%rsi), %xmm2         /* p_{j+1} (center + 56 + 32 = 88) */
    movsd   144(%rsi), %xmm3        /* p_{j+2} (center + 112 + 32 = 144) */
    movsd   40(%rsi), %xmm4         /* gamma_j */
    movsd   32(%rsi), %xmm5         /* p_j */
    movsd   -48(%rsi), %xmm1        /* u_{j-1} (center - 56 + 8 = -48) */
    movsd   64(%rsi), %xmm2         /* u_{j+1} (center + 56 + 8 = 64) */

    /* Delta_p = |p_{j+1} - p_{j-1}| */
    movsd   %xmm2, %xmm0
    subsd   %xmm1, %xmm0
    andpd   -288(%rbp), %xmm0       /* abs */
    /* denom = max(eta, |p_{j+2} - p_{j-2}|) */
    movsd   %xmm3, %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   -288(%rbp), %xmm1
    maxsd   %xmm6, %xmm1
    divsd   %xmm1, %xmm0            /* b = Delta_p / denom */
    /* Z = Delta_p / (gamma_j * p_j) */
    mulsd   %xmm5, %xmm4
    movsd   %xmm0, %xmm3            /* save Delta_p */
    divsd   %xmm4, %xmm3            /* Z */
    /* a = max(0, min(1, (0.85 - b) / 0.1)) */
    movsd   %xmm7, %xmm4
    subsd   %xmm0, %xmm4
    divsd   %xmm12, %xmm4
    maxsd   %xmm11, %xmm4
    minsd   %xmm10, %xmm4
    movsd   %xmm4, %xmm0            /* f~ = a initially */
    /* if u_{j+1} < u_{j-1}: f~ = max(a, min(1, (0.75 - Z)/0.5)) */
    ucomisd %xmm2, %xmm1
    jae     .Lstore_f_tilde
    movsd   %xmm8, %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm13, %xmm1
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
    movsd   -328(%rbp), %xmm0
    minsd   -336(%rbp), %xmm0
    minsd   -344(%rbp), %xmm0
    movsd   %xmm0, -368(%rbp)       /* f_A */
    /* f_B = min(f~[1], f~[2], f~[3]) for cell B (index 4) */
    movsd   -336(%rbp), %xmm0
    minsd   -344(%rbp), %xmm0
    minsd   -352(%rbp), %xmm0
    movsd   %xmm0, -376(%rbp)       /* f_B */

    /* Reconstruction for cell A (index 3) and cell B (index 4) */
    /* qplus_A at -800, qminus_A at -856, qplus_B at -912, qminus_B at -968 */
    movq    $3, %r11                /* cell index for A */
    movq    $-800, %r12             /* qplus base */
    movq    $-856, %r13             /* qminus base */

.Lrecon_cell_loop:
    /* Center cell address */
    movq    %r11, %rdx
    imulq   $56, %rdx
    leaq    -800(%rbp), %rsi
    addq    %rdx, %rsi              /* rsi = center cell base */

    /* Get f_C for this cell */
    cmpq    $3, %r11
    je      .Luse_f_A
    movsd   -376(%rbp), %xmm0       /* f_B */
    jmp     .Lgot_f_C
.Luse_f_A:
    movsd   -368(%rbp), %xmm0       /* f_A */
.Lgot_f_C:
    movsd   %xmm0, -384(%rbp)       /* save f_C */

    movq    $0, %rcx                /* variable index v = 0..6 */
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
    movsd   %xmm0, %xmm5; mulsd -80(%rbp), %xmm5
    movsd   %xmm1, %xmm6; mulsd -88(%rbp), %xmm6
    movsd   %xmm2, %xmm7; mulsd -96(%rbp), %xmm7
    subsd   %xmm6, %xmm5; addsd %xmm7, %xmm5
    /* P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1 */
    movsd   %xmm1, %xmm6; mulsd -104(%rbp), %xmm6
    movsd   %xmm2, %xmm7; mulsd -112(%rbp), %xmm7
    movsd   %xmm3, %xmm8; mulsd -80(%rbp), %xmm8
    addsd   %xmm7, %xmm6; addsd %xmm8, %xmm6
    /* P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2 */
    movsd   %xmm2, %xmm7; mulsd -80(%rbp), %xmm7
    movsd   %xmm3, %xmm8; mulsd -112(%rbp), %xmm8
    movsd   %xmm4, %xmm9; mulsd -104(%rbp), %xmm9
    addsd   %xmm8, %xmm7; addsd %xmm9, %xmm7

    /* M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0 */
    movsd   %xmm0, %xmm8; mulsd -104(%rbp), %xmm8
    movsd   %xmm1, %xmm9; mulsd -112(%rbp), %xmm9
    movsd   %xmm2, %xmm10; mulsd -80(%rbp), %xmm10
    addsd   %xmm9, %xmm8; addsd %xmm10, %xmm8
    /* M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1 */
    movsd   %xmm1, %xmm9; mulsd -80(%rbp), %xmm9
    movsd   %xmm2, %xmm10; mulsd -112(%rbp), %xmm10
    movsd   %xmm3, %xmm11; mulsd -104(%rbp), %xmm11
    addsd   %xmm10, %xmm9; addsd %xmm11, %xmm9
    /* M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2 */
    movsd   %xmm2, %xmm10; mulsd -96(%rbp), %xmm10
    movsd   %xmm3, %xmm11; mulsd -88(%rbp), %xmm11
    movsd   %xmm4, %xmm12; mulsd -80(%rbp), %xmm12
    addsd   %xmm11, %xmm10; addsd %xmm12, %xmm10

    /* beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2 */
    movsd   %xmm0, %xmm11; subsd %xmm1, %xmm11; subsd %xmm1, %xmm11; addsd %xmm2, %xmm11
    mulsd   %xmm11, %xmm11; mulsd -120(%rbp), %xmm11
    movsd   %xmm0, %xmm12; movsd %xmm1, %xmm13; addsd %xmm13, %xmm13; addsd %xmm13, %xmm13
    subsd   %xmm13, %xmm12; movsd %xmm2, %xmm13; addsd %xmm13, %xmm13; addsd %xmm2, %xmm13
    addsd   %xmm13, %xmm12; mulsd %xmm12, %xmm12; mulsd -128(%rbp), %xmm12; addsd %xmm12, %xmm11

    /* beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2 */
    movsd   %xmm1, %xmm12; subsd %xmm2, %xmm12; subsd %xmm2, %xmm12; addsd %xmm3, %xmm12
    mulsd   %xmm12, %xmm12; mulsd -120(%rbp), %xmm12
    movsd   %xmm1, %xmm13; subsd %xmm3, %xmm13; mulsd %xmm13, %xmm13; mulsd -128(%rbp), %xmm13
    addsd   %xmm13, %xmm12

    /* beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2 */
    movsd   %xmm2, %xmm13; subsd %xmm3, %xmm13; subsd %xmm3, %xmm13; addsd %xmm4, %xmm13
    mulsd   %xmm13, %xmm13; mulsd -120(%rbp), %xmm13
    movsd   %xmm2, %xmm0; mulsd -200(%rbp), %xmm0
    movsd   %xmm3, %xmm1; mulsd -208(%rbp), %xmm1
    subsd   %xmm1, %xmm0; addsd %xmm4, %xmm0; mulsd %xmm0, %xmm0; mulsd -128(%rbp), %xmm0
    addsd   %xmm0, %xmm13

    /* tau5 = |beta1 - beta3| */
    movsd   %xmm11, %xmm0; subsd %xmm13, %xmm0
    andpd   -288(%rbp), %xmm0

    /* alpha^+_k = g^+_k * (1 + tau5 / (beta_k + 1e-36)) */
    movsd   -240(%rbp), %xmm1; movsd -248(%rbp), %xmm2; movsd -256(%rbp), %xmm3
    movsd   -144(%rbp), %xmm4
    movsd   %xmm11, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm6; divsd %xmm5, %xmm6
    addsd   -176(%rbp), %xmm6; mulsd %xmm1, %xmm6
    movsd   %xmm12, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm7; divsd %xmm5, %xmm7
    addsd   -176(%rbp), %xmm7; mulsd %xmm2, %xmm7
    movsd   %xmm13, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm8; divsd %xmm5, %xmm8
    addsd   -176(%rbp), %xmm8; mulsd %xmm3, %xmm8
    /* omega^+_k = alpha^+_k / sum */
    movsd   %xmm6, %xmm0; addsd %xmm7, %xmm0; addsd %xmm8, %xmm0
    divsd   %xmm0, %xmm6; divsd %xmm0, %xmm7; divsd %xmm0, %xmm8

    /* qplus = f_C * sum(omega^+_k P_k) + (1-f_C) q_0 */
    movsd   %xmm5, %xmm0; mulsd %xmm6, %xmm0
    movsd   %xmm6, %xmm1; mulsd %xmm7, %xmm1
    movsd   %xmm7, %xmm2; mulsd %xmm8, %xmm2
    addsd   %xmm1, %xmm0; addsd %xmm2, %xmm0
    movsd   -384(%rbp), %xmm1; mulsd %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1; subsd -384(%rbp), %xmm1
    movsd   112(%rdi), %xmm2; mulsd %xmm2, %xmm1; addsd %xmm1, %xmm0
    leaq    (%rbp, %r12), %rsi
    movsd   %xmm0, (%rsi, %rcx, 8)

    /* alpha^-_k = g^-_k * (1 + tau5 / (beta_k + 1e-36)) */
    movsd   -264(%rbp), %xmm1; movsd -272(%rbp), %xmm2; movsd -280(%rbp), %xmm3
    movsd   -144(%rbp), %xmm4
    movsd   %xmm11, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm6; divsd %xmm5, %xmm6
    addsd   -176(%rbp), %xmm6; mulsd %xmm1, %xmm6
    movsd   %xmm12, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm7; divsd %xmm5, %xmm7
    addsd   -176(%rbp), %xmm7; mulsd %xmm2, %xmm7
    movsd   %xmm13, %xmm5; addsd %xmm4, %xmm5; movsd %xmm0, %xmm8; divsd %xmm5, %xmm8
    addsd   -176(%rbp), %xmm8; mulsd %xmm3, %xmm8
    /* omega^-_k = alpha^-_k / sum */
    movsd   %xmm6, %xmm0; addsd %xmm7, %xmm0; addsd %xmm8, %xmm0
    divsd   %xmm0, %xmm6; divsd %xmm0, %xmm7; divsd %xmm0, %xmm8

    /* qminus = f_C * sum(omega^-_k M_k) + (1-f_C) q_0 */
    movsd   %xmm8, %xmm0; mulsd %xmm6, %xmm0
    movsd   %xmm9, %xmm1; mulsd %xmm7, %xmm1
    movsd   %xmm10, %xmm2; mulsd %xmm8, %xmm2
    addsd   %xmm1, %xmm0; addsd %xmm2, %xmm0
    movsd   -384(%rbp), %xmm1; mulsd %xmm1, %xmm0
    movsd   -176(%rbp), %xmm1; subsd -384(%rbp), %xmm1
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
    ucomisd -184(%rbp), %xmm3        /* compare with 0 */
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
    movq    $-912, %r12
    movq    $-968, %r13
    jmp     .Lrecon_cell_loop

.Lrecon_done:
    /* Apply density and pressure floors to qplus_A (-800) and qminus_B (-968) */
    movsd   -312(%rbp), %xmm0       /* smalldens */
    movsd   -800(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -800(%rbp)
    movsd   -968(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -968(%rbp)
    movsd   -320(%rbp), %xmm0       /* smallpres */
    movsd   -800+32(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -800+32(%rbp)
    movsd   -968+32(%rbp), %xmm1; maxsd %xmm0, %xmm1; movsd %xmm1, -968+32(%rbp)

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
    movl    %eax, -388(%rbp)        /* H */

    /* Riemann solve */
    /* Load left state V_L = qplus_A */
    leaq    -800(%rbp), %rsi
    movsd   (%rsi), %xmm0           /* rho_L */
    movsd   8(%rsi), %xmm1          /* u_L */
    movsd   16(%rsi), %xmm2         /* v_L */
    movsd   24(%rsi), %xmm3         /* w_L */
    movsd   32(%rsi), %xmm4         /* p_L */
    movsd   40(%rsi), %xmm5         /* gamma_L */
    movsd   48(%rsi), %xmm6         /* eps_L */
    /* Load right state V_R = qminus_B */
    leaq    -968(%rbp), %rsi
    movsd   (%rsi), %xmm7           /* rho_R */
    movsd   8(%rsi), %xmm8          /* u_R */
    movsd   16(%rsi), %xmm9         /* v_R */
    movsd   24(%rsi), %xmm10        /* w_R */
    movsd   32(%rsi), %xmm11        /* p_R */
    movsd   40(%rsi), %xmm12        /* gamma_R */
    movsd   48(%rsi), %xmm13        /* eps_R */

    /* Check tiny condition */
    movsd   -304(%rbp), %xmm14      /* tiny */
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
    mulsd   -192(%rbp), %xmm5       /* *0.5 */
    mulsd   %xmm0, %xmm5
    addsd   %xmm6, %xmm5            /* eps_L was in %xmm6 but overwritten. Reload. */
    leaq    -800(%rbp), %rsi
    movsd   48(%rsi), %xmm6
    addsd   %xmm6, %xmm5            /* E_L in xmm5 */

    /* E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + eps_R */
    movsd   %xmm8, %xmm6; mulsd %xmm8, %xmm6
    movsd   %xmm9, %xmm7; mulsd %xmm9, %xmm7
    movsd   %xmm10, %xmm8; mulsd %xmm10, %xmm8
    addsd   %xmm7, %xmm6; addsd %xmm8, %xmm6
    mulsd   -192(%rbp), %xmm6
    mulsd   %xmm7, %xmm6            /* rho_R in %xmm7 */
    leaq    -968(%rbp), %rsi
    movsd   48(%rsi), %xmm8
    addsd   %xmm8, %xmm6            /* E_R in xmm6 */

    /* Store U_L, F_L, U_R, F_R to stack */
    /* U_L at -1120, F_L at -1080, U_R at -1040, F_R at -1000 */
    leaq    -1120(%rbp), %rdi
    /* U_L: rho, rho*u, rho*v, rho*w, E */
    movsd   %xmm0, (%rdi)
    movsd   %xmm0, %xmm1; mulsd 8(%rsi), %xmm1; movsd %xmm1, 8(%rdi)   /* rho*u (need u_L) */
    leaq    -800(%rbp), %rsi
    movsd   %xmm0, %xmm1; mulsd 16(%rsi), %xmm1; movsd %xmm1, 16(%rdi) /* rho*v */
    movsd   %xmm0, %xmm1; mulsd 24(%rsi), %xmm1; movsd %xmm1, 24(%rdi) /* rho*w */
    movsd   %xmm5, 32(%rdi)                                        /* E_L */

    /* F_L: rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u */
    movsd   %xmm0, %xmm1; mulsd 8(%rsi), %xmm1; movsd %xmm1, 40(%rdi)    /* rho*u */
    movsd   8(%rsi), %xmm1; mulsd %xmm1, %xmm1; mulsd %xmm0, %xmm1; addsd 32(%rsi), %xmm1; movsd %xmm1, 48(%rdi)
    movsd   %xmm0, %xmm1; mulsd 8(%rsi), %xmm1; mulsd 16(%rsi), %xmm1; movsd %xmm1, 56(%rdi)
    movsd   %xmm0, %xmm1; mulsd 8(%rsi), %xmm1; mulsd 24(%rsi), %xmm1; movsd %xmm1, 64(%rdi)
    movsd   32(%rdi), %xmm1; addsd 32(%rsi), %xmm1; mulsd 8(%rsi), %xmm1; movsd %xmm1, 72(%rdi)

    /* U_R at -1040, F_R at -1000 */
    leaq    -1040(%rbp), %rdi
    leaq    -968(%rbp), %rsi
    movsd   (%rsi), %xmm0           /* rho_R */
    movsd   8(%rsi), %xmm1          /* u_R */
    movsd   16(%rsi), %xmm2         /* v_R */
    movsd   24(%rsi), %xmm3         /* w_R */
    movsd   32(%rsi), %xmm4         /* p_R */
    movsd   40(%rsi), %xmm5         /* gamma_R */
    movsd   48(%rsi), %xmm6         /* eps_R */
    /* E_R already in xmm6 from earlier */
    movsd   %xmm0, (%rdi)
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; movsd %xmm7, 8(%rdi)   /* rho*u */
    movsd   %xmm0, %xmm7; mulsd %xmm2, %xmm7; movsd %xmm7, 16(%rdi)  /* rho*v */
    movsd   %xmm0, %xmm7; mulsd %xmm3, %xmm7; movsd %xmm7, 24(%rdi)  /* rho*w */
    movsd   %xmm6, 32(%rdi)                                        /* E_R */

    /* F_R */
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; movsd %xmm7, 40(%rdi)  /* rho*u */
    movsd   %xmm1, %xmm7; mulsd %xmm1, %xmm7; mulsd %xmm0, %xmm7; addsd %xmm4, %xmm7; movsd %xmm7, 48(%rdi)
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; mulsd %xmm2, %xmm7; movsd %xmm7, 56(%rdi)
    movsd   %xmm0, %xmm7; mulsd %xmm1, %xmm7; mulsd %xmm3, %xmm7; movsd %xmm7, 64(%rdi)
    movsd   32(%rdi), %xmm7; addsd %xmm4, %xmm7; mulsd %xmm1, %xmm7; movsd %xmm7, 72(%rdi)

    /* Compute q* */
    /* Reload left state */
    leaq    -800(%rbp), %rsi
    movsd   (%rsi), %xmm0           /* rho_L */
    movsd   8(%rsi), %xmm1          /* u_L */
    movsd   32(%rsi), %xmm2         /* p_L */
    /* Right state */
    leaq    -968(%rbp), %rsi
    movsd   (%rsi), %xmm7           /* rho_R */
    movsd   8(%rsi), %xmm8          /* u_R */
    movsd   32(%rsi), %xmm9         /* p_R */

    movsd   %xmm15, %xmm5; subsd %xmm8, %xmm5        /* S_R - u_R */
    movsd   %xmm14, %xmm6; subsd %xmm1, %xmm6        /* S_L - u_L */
    movsd   %xmm7, %xmm10; mulsd %xmm8, %xmm10; mulsd %xmm5, %xmm10  /* rho_R*u_R*(S_R-u_R) */
    movsd   %xmm0, %xmm11; mulsd %xmm1, %xmm11; mulsd %xmm6, %xmm11  /* rho_L*u_L*(S_L-u_L) */
    movsd   %xmm10, %xmm5; subsd %xmm11, %xmm5; addsd %xmm2, %xmm5; subsd %xmm9, %xmm5  /* numerator */
    movsd   %xmm7, %xmm10; mulsd %xmm5, %xmm10      /* rho_R*(S_R-u_R) */
    movsd   %xmm0, %xmm11; mulsd %xmm6, %xmm11      /* rho_L*(S_L-u_L) */
    subsd   %xmm11, %xmm10                          /* denominator */
    divsd   %xmm10, %xmm5                           /* q* in xmm5 */

    /* p* = rho_L*(S_L-u_L)*(q*-u_L) + p_L */
    movsd   %xmm11, %xmm6
    movsd   %xmm5, %xmm7; subsd %xmm1, %xmm7        /* q* - u_L */
    mulsd   %xmm7, %xmm6
    addsd   %xmm2, %xmm6                            /* p* in xmm6 */

    /* Compute U*_L and U*_R */
    /* D_L = S_L - q* */
    movsd   %xmm14, %xmm7; subsd %xmm5, %xmm7        /* D_L */
    /* D_R = S_R - q* */
    movsd   %xmm15, %xmm8; subsd %xmm5, %xmm8        /* D_R */

    /* U*_L at -960, U*_R at -920 */
    leaq    -960(%rbp), %rsi        /* Ustar_L */
    leaq    -920(%rbp), %rdi        /* Ustar_R */

    /* Reload v_L, w_L, E_L */
    leaq    -800(%rbp), %rax
    movsd   16(%rax), %xmm2         /* v_L */
    movsd   24(%rax), %xmm3         /* w_L */
    movsd   -1120+32(%rbp), %xmm9   /* E_L from U_L stack */
    /* rho_L in xmm0, u_L in xmm1, p_L in xmm2, N_L = S_L-u_L in xmm6, D_L in xmm7 */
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
    movsd   32(%rax), %xmm12
    mulsd   %xmm1, %xmm12
    subsd   %xmm12, %xmm11
    divsd   %xmm7, %xmm11
    movsd   %xmm11, 32(%rsi)

    /* U*_R */
    leaq    -968(%rbp), %rax
    movsd   (%rax), %xmm0           /* rho_R */
    movsd   8(%rax), %xmm1          /* u_R */
    movsd   16(%rax), %xmm2         /* v_R */
    movsd   24(%rax), %xmm3         /* w_R */
    movsd   32(%rax), %xmm9         /* p_R */
    movsd   -1040+32(%rbp), %xmm10  /* E_R from U_R stack */
    /* N_R = S_R - u_R = xmm5 */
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

    /* Compute Riemann flux F^R */
    /* F^R at -880 */
    leaq    -880(%rbp), %rdx
    /* Check conditions */
    ucomisd -184(%rbp), %xmm14       /* S_L >= 0? */
    jae     .Lflux_FL
    /* S_L < 0 */
    ucomisd -184(%rbp), %xmm5        /* q* >= 0? */
    jae     .Lflux_FL_SL
    /* q* < 0 */
    ucomisd -184(%rbp), %xmm15       /* S_R >= 0? */
    jae     .Lflux_FR_SR
    /* else F_R */
    leaq    -1000(%rbp), %rsi        /* F_R */
    movq    $5, %rcx
.Lcopy_FR:
    movsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lcopy_FR
    jmp     .Lflux_done

.Lflux_FL:
    leaq    -1080(%rbp), %rsi        /* F_L */
    movq    $5, %rcx
.Lcopy_FL:
    movsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lcopy_FL
    jmp     .Lflux_done

.Lflux_FL_SL:
    /* F_Riemann = F_L + S_L*(U*_L - U_L) */
    leaq    -1080(%rbp), %rsi        /* F_L */
    leaq    -1120(%rbp), %rdi        /* U_L */
    leaq    -960(%rbp), %rax         /* Ustar_L */
    movq    $5, %rcx
.Lflux_loop1:
    movsd   (%rax, %rcx, 8), %xmm0
    subsd   (%rdi, %rcx, 8), %xmm0
    mulsd   %xmm14, %xmm0            /* S_L */
    addsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lflux_loop1
    jmp     .Lflux_done

.Lflux_FR_SR:
    /* F_Riemann = F_R + S_R*(U*_R - U_R) */
    leaq    -1000(%rbp), %rsi        /* F_R */
    leaq    -1040(%rbp), %rdi        /* U_R */
    leaq    -920(%rbp), %rax         /* Ustar_R */
    movq    $5, %rcx
.Lflux_loop2:
    movsd   (%rax, %rcx, 8), %xmm0
    subsd   (%rdi, %rcx, 8), %xmm0
    mulsd   %xmm15, %xmm0            /* S_R */
    addsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lflux_loop2
    jmp     .Lflux_done

.Lflux_done:
    /* F^R is in -880(%rbp) */

    /* Hybrid flux if needed */
    movq    %r15, %rax
    testq   %rax, %rax
    jz      .Lno_hybrid
    movl    -388(%rbp), %eax
    testl   %eax, %eax
    jz      .Lno_hybrid
    /* Hybrid flux */
    ucomisd -184(%rbp), %xmm14       /* S_L > 0 */
    ja      .Lhybrid_FL
    ucomisd -184(%rbp), %xmm15       /* S_R < 0 */
    jb      .Lhybrid_FR
    /* Compute (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    leaq    -1080(%rbp), %rsi        /* F_L */
    leaq    -1000(%rbp), %rdi        /* F_R */
    leaq    -1120(%rbp), %rax        /* U_L */
    leaq    -1040(%rbp), %r8         /* U_R */
    leaq    -880(%rbp), %r9          /* output */
    movq    $5, %rcx
.Lhybrid_loop:
    movsd   (%rsi, %rcx, 8), %xmm0  /* F_L */
    mulsd   %xmm15, %xmm0            /* S_R * F_L */
    movsd   (%rdi, %rcx, 8), %xmm1  /* F_R */
    mulsd   %xmm14, %xmm1            /* S_L * F_R */
    subsd   %xmm1, %xmm0
    /* S_R*S_L*(U_R - U_L) */
    movsd   (%r8, %rcx, 8), %xmm1
    subsd   (%rax, %rcx, 8), %xmm1
    mulsd   %xmm15, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    /* divide by (S_R - S_L) */
    movsd   %xmm15, %xmm1; subsd %xmm14, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9, %rcx, 8)
    decq    %rcx
    jns     .Lhybrid_loop
    jmp     .Lno_hybrid

.Lhybrid_FL:
    leaq    -1080(%rbp), %rsi
    leaq    -880(%rbp), %rdi
    movq    $5, %rcx
.Lcopy_hyb_FL:
    movsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdi, %rcx, 8)
    decq    %rcx
    jns     .Lcopy_hyb_FL
    jmp     .Lno_hybrid

.Lhybrid_FR:
    leaq    -1000(%rbp), %rsi
    leaq    -880(%rbp), %rdi
    movq    $5, %rcx
.Lcopy_hyb_FR:
    movsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdi, %rcx, 8)
    decq    %rcx
    jns     .Lcopy_hyb_FR

.Lno_hybrid:
    /* Artificial viscosity */
    /* nu = C_v * max(u_A - u_B, 0) */
    leaq    -800(%rbp), %rax
    movsd   168+8(%rax), %xmm0      /* u_A (cell 3: offset 168, u at +8) */
    movsd   224+8(%rax), %xmm1      /* u_B (cell 4: offset 224, u at +8) */
    subsd   %xmm1, %xmm0
    maxsd   -184(%rbp), %xmm0       /* max(0, u_A-u_B) */
    mulsd   -328(%rbp), %xmm0       /* cvisc */
    /* W_A = (rho_A, rho_A*u_A, E_A), W_B = (rho_B, rho_B*u_B, E_B) */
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
    mulsd   -192(%rbp), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm5, %xmm6            /* E_A in xmm6 */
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
    mulsd   -192(%rbp), %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm5, %xmm9            /* E_B in xmm9 */
    movsd   %xmm1, %xmm10           /* rho_B */
    movsd   %xmm1, %xmm11; mulsd %xmm2, %xmm11 /* rho_B*u_B */

    /* F^v = F^R + nu * (W_A - W_B) for components 0, 1, 4 */
    leaq    -880(%rbp), %rdx        /* F^R */
    /* Component 0 (mass) */
    movsd   (%rdx), %xmm1
    movsd   %xmm7, %xmm2; subsd %xmm10, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, (%rdx)
    /* Component 1 (x-momentum) */
    movsd   8(%rdx), %xmm1
    movsd   %xmm8, %xmm2; subsd %xmm11, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 8(%rdx)
    /* Component 4 (energy) */
    movsd   32(%rdx), %xmm1
    movsd   %xmm6, %xmm2; subsd %xmm9, %xmm2; mulsd %xmm0, %xmm2; addsd %xmm1, %xmm2; movsd %xmm2, 32(%rdx)
    jmp     .Lstore_flux

.Lzero_riemann:
    /* Zero flux */
    leaq    -880(%rbp), %rdx
    movsd   -184(%rbp), %xmm0
    movq    $5, %rcx
.Lzero_flux_loop:
    movsd   %xmm0, (%rdx, %rcx, 8)
    decq    %rcx
    jns     .Lzero_flux_loop
    /* Add viscosity (same as above) */
    leaq    -800(%rbp), %rax
    movsd   168+8(%rax), %xmm0; subsd 224+8(%rax), %xmm0; maxsd -184(%rbp), %xmm0; mulsd -328(%rbp), %xmm0
    leaq    168(%rax), %rsi
    leaq    224(%rax), %rdi
    /* Compute W_A, W_B */
    movsd   (%rsi), %xmm1; movsd 8(%rsi), %xmm2; movsd 16(%rsi), %xmm3; movsd 24(%rsi), %xmm4; movsd 48(%rsi), %xmm5
    movsd   %xmm2, %xmm6; mulsd %xmm2, %xmm6; movsd %xmm3, %xmm7; mulsd %xmm3, %xmm7; movsd %xmm4, %xmm8; mulsd %xmm4, %xmm8
    addsd %xmm7, %xmm6; addsd %xmm8, %xmm6; mulsd -192(%rbp), %xmm6; mulsd %xmm1, %xmm6; addsd %xmm5, %xmm6
    movsd   %xmm1, %xmm7; movsd %xmm1, %xmm8; mulsd %xmm2, %xmm8
    movsd   (%rdi), %xmm1; movsd 8(%rdi), %xmm2; movsd 16(%rdi), %xmm3; movsd 24(%rdi), %xmm4; movsd 48(%rdi), %xmm5
    movsd   %xmm2, %xmm9; mulsd %xmm2, %xmm9; movsd %xmm3, %xmm10; mulsd %xmm3, %xmm10; movsd %xmm4, %xmm11; mulsd %xmm4, %xmm11
    addsd %xmm10, %xmm9; addsd %xmm11, %xmm9; mulsd -192(%rbp), %xmm9; mulsd %xmm1, %xmm9; addsd %xmm5, %xmm9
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
    leaq    -880(%rbp), %rsi
    movq    $5, %rcx
.Lstore_loop:
    movsd   (%rsi, %rcx, 8), %xmm0
    movsd   %xmm0, (%rdi, %rcx, 8)
    decq    %rcx
    jns     .Lstore_loop

    /* Increment face index */
    incq    %rbx
    movq    %rbx, -392(%rbp)
    jmp     .Lface_loop

.Lend_face_loop:
    /* Epilogue: restore callee-saved registers */
    addq    $1280, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
