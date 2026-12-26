.section .rodata
.p2align 4
abs_mask:        .quad 0x7fffffffffffffff
neg_mask:        .quad 0x8000000000000000
const_eta:       .double 1e-99
const_zero:      .double 0.0
const_one:       .double 1.0
const_half:      .double 0.5
const_third:     .double 0.33333333333333331
const_seven_sixths: .double 1.1666666666666667
const_eleven_sixths: .double 1.8333333333333333
const_one_sixth: .double 0.16666666666666666
const_five_sixths: .double 0.83333333333333337
const_thirteen_twelfths: .double 1.0833333333333333
const_one_fourth: .double 0.25
const_one_e36:   .double 1e-36
const_g_plus1:   .double 0.1
const_g_plus2:   .double 0.6
const_g_plus3:   .double 0.3
const_g_minus1:  .double 0.3
const_g_minus2:  .double 0.6
const_g_minus3:  .double 0.1
const_0_85:      .double 0.85
const_0_75:      .double 0.75
const_0_25:      .double 0.25
const_10:        .double 10.0
const_2:         .double 2.0
const_3:         .double 3.0
const_4:         .double 4.0
const_13_12:     .double 1.0833333333333333
const_1_4:       .double 0.25
const_11_6:      .double 1.8333333333333333
const_7_6:       .double 1.1666666666666667
const_5_6:       .double 0.83333333333333337
const_1_6:       .double 0.16666666666666666
const_1_3:       .double 0.33333333333333331

.section .text
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $4096, %rsp            # large stack frame for temporaries

    # Save arguments
    movq    %rdi, %r13             # n
    movq    %rsi, %r14             # q
    movq    %rdx, %r15             # shock
    movq    %rcx, %r9              # hybrid
    movq    %r8, %r10              # flux
    movsd   %xmm0, 0(%rsp)         # tiny
    movsd   %xmm1, 8(%rsp)         # smalldens
    movsd   %xmm2, 16(%rsp)        # smallpres
    movsd   %xmm3, 24(%rsp)        # cvisc

    # Stack offsets (relative to %rsp)
    .equ SAVED_ARGS, 0
    .equ CELLS, 32                 # 6 cells * 7 vars * 8 = 336 bytes
    .equ F_A, 368                  # 8 bytes
    .equ F_B, 376                  # 8 bytes
    .equ QPLUS_A, 384              # 7 doubles = 56 bytes
    .equ QMINUS_A, 440             # 7 doubles = 56 bytes
    .equ QPLUS_B, 496              # 7 doubles = 56 bytes
    .equ QMINUS_B, 552             # 7 doubles = 56 bytes
    .equ V_L, 608                  # 7 doubles = 56 bytes
    .equ V_R, 664                  # 7 doubles = 56 bytes
    .equ RIEMANN_TEMP, 720         # remaining space

    xorq    %r12, %r12             # f = 0
face_loop:
    cmpq    %r13, %r12
    jg      face_loop_end

    # A = f-1
    movq    %r12, %rax
    subq    $1, %rax               # rax = A
    # Load 6 cells (A-2 .. A+3) into CELLS
    # Address of cell A-2: q + 7*(A-2+3)*8 = q + 56*(A+1)
    leaq    1(%rax), %rbx
    imulq   $56, %rbx, %rbx
    addq    %r14, %rbx             # rbx = &q[7*(A+1)]
    movq    %rsp, %rdi
    addq    $CELLS, %rdi           # rdi = CELLS base
    movq    $6, %rcx
load_cells_loop:
    movupd  (%rbx), %xmm0
    movupd  16(%rbx), %xmm1
    movupd  32(%rbx), %xmm2
    movsd   48(%rbx), %xmm3
    movupd  %xmm0, (%rdi)
    movupd  %xmm1, 16(%rdi)
    movupd  %xmm2, 32(%rdi)
    movsd   %xmm3, 48(%rdi)
    addq    $56, %rbx
    addq    $56, %rdi
    decq    %rcx
    jnz     load_cells_loop

    # ========== Flattening for A ==========
    # Offsets within CELLS for A: A-2=0, A-1=56, A=112, A+1=168, A+2=224
    # p at offset 4*8=32 within cell
    # u at offset 1*8=8 within cell
    # gamma at offset 5*8=40 within cell
    movsd   CELLS+112+32(%rsp), %xmm0   # p_C (A)
    movsd   CELLS+168+32(%rsp), %xmm1   # p_Cplus1 (A+1)
    movsd   CELLS+56+32(%rsp),  %xmm2   # p_Cminus1 (A-1)
    movsd   CELLS+224+32(%rsp), %xmm3   # p_Cplus2 (A+2)
    movsd   CELLS+0+32(%rsp),   %xmm4   # p_Cminus2 (A-2)
    movsd   CELLS+112+40(%rsp), %xmm5   # gamma_C (A)
    movsd   CELLS+112+8(%rsp),  %xmm6   # u_C (A)
    movsd   CELLS+168+8(%rsp),  %xmm7   # u_Cplus1 (A+1)

    movsd   %xmm1, %xmm8
    subsd   %xmm2, %xmm8
    andpd   abs_mask(%rip), %xmm8       # xmm8 = Delta_p
    movsd   %xmm3, %xmm9
    subsd   %xmm4, %xmm9
    andpd   abs_mask(%rip), %xmm9       # xmm9 = |p_Cplus2 - p_Cminus2|
    maxsd   const_eta(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10               # xmm10 = b
    mulsd   %xmm5, %xmm0                # xmm0 = gamma_C * p_C
    movsd   %xmm8, %xmm11
    divsd   %xmm0, %xmm11               # xmm11 = Z

    # a = 10*(0.85 - b)
    movsd   const_0_85(%rip), %xmm0
    subsd   %xmm10, %xmm0
    mulsd   const_10(%rip), %xmm0       # xmm0 = a
    maxsd   const_zero(%rip), %xmm0
    minsd   const_one(%rip), %xmm0      # xmm0 = a clamped

    # f = 1 default
    movsd   const_one(%rip), %xmm12
    ucomisd %xmm7, %xmm6                # compare u_Cplus1 < u_C?
    jbe     skip_f_A
    movsd   const_0_75(%rip), %xmm12
    subsd   %xmm11, %xmm12
    mulsd   const_2(%rip), %xmm12       # xmm12 = 2*(0.75 - Z)
    maxsd   %xmm0, %xmm12
    minsd   const_one(%rip), %xmm12
skip_f_A:
    movsd   %xmm12, F_A(%rsp)           # store f_A

    # ========== Flattening for B ==========
    # B = A+1, cells: B-2=A-1(56), B-1=A(112), B=A+1(168), B+1=A+2(224), B+2=A+3(280)
    movsd   CELLS+168+32(%rsp), %xmm0   # p_C (B)
    movsd   CELLS+224+32(%rsp), %xmm1   # p_Cplus1 (B+1)
    movsd   CELLS+112+32(%rsp), %xmm2   # p_Cminus1 (B-1)
    movsd   CELLS+280+32(%rsp), %xmm3   # p_Cplus2 (B+2)
    movsd   CELLS+56+32(%rsp),  %xmm4   # p_Cminus2 (B-2)
    movsd   CELLS+168+40(%rsp), %xmm5   # gamma_C (B)
    movsd   CELLS+168+8(%rsp),  %xmm6   # u_C (B)
    movsd   CELLS+224+8(%rsp),  %xmm7   # u_Cplus1 (B+1)

    movsd   %xmm1, %xmm8
    subsd   %xmm2, %xmm8
    andpd   abs_mask(%rip), %xmm8
    movsd   %xmm3, %xmm9
    subsd   %xmm4, %xmm9
    andpd   abs_mask(%rip), %xmm9
    maxsd   const_eta(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    mulsd   %xmm5, %xmm0
    movsd   %xmm8, %xmm11
    divsd   %xmm0, %xmm11

    movsd   const_0_85(%rip), %xmm0
    subsd   %xmm10, %xmm0
    mulsd   const_10(%rip), %xmm0
    maxsd   const_zero(%rip), %xmm0
    minsd   const_one(%rip), %xmm0

    movsd   const_one(%rip), %xmm12
    ucomisd %xmm7, %xmm6
    jbe     skip_f_B
    movsd   const_0_75(%rip), %xmm12
    subsd   %xmm11, %xmm12
    mulsd   const_2(%rip), %xmm12
    maxsd   %xmm0, %xmm12
    minsd   const_one(%rip), %xmm12
skip_f_B:
    movsd   %xmm12, F_B(%rsp)           # store f_B

    # ========== Reconstruction for each variable v=0..6 ==========
    xorq    %rax, %rax                  # v = 0
var_loop:
    cmpq    $7, %rax
    jge     var_loop_end

    # Variable offset
    movq    %rax, %rbx
    shlq    $3, %rbx                    # rbx = v*8

    # ---- Cell A (base = CELLS) ----
    # q_m2 = CELLS+0+rbx, q_m1 = CELLS+56+rbx, q_0 = CELLS+112+rbx
    # q_p1 = CELLS+168+rbx, q_p2 = CELLS+224+rbx
    movsd   CELLS+0(%rsp,%rbx), %xmm0
    movsd   CELLS+56(%rsp,%rbx), %xmm1
    movsd   CELLS+112(%rsp,%rbx), %xmm2
    movsd   CELLS+168(%rsp,%rbx), %xmm3
    movsd   CELLS+224(%rsp,%rbx), %xmm4
    movsd   F_A(%rsp), %xmm5            # f_A

    # P1 = 1/3 q_m2 - 7/6 q_m1 + 11/6 q_0
    movsd   %xmm0, %xmm6
    mulsd   const_1_3(%rip), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   const_7_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   const_11_6(%rip), %xmm7
    addsd   %xmm7, %xmm6                # xmm6 = P1

    # P2 = -1/6 q_m1 + 5/6 q_0 + 1/3 q_p1
    movsd   %xmm1, %xmm7
    mulsd   const_1_6(%rip), %xmm7
    xorpd   neg_mask(%rip), %xmm7
    movsd   %xmm2, %xmm8
    mulsd   const_5_6(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   const_1_3(%rip), %xmm8
    addsd   %xmm8, %xmm7                # xmm7 = P2

    # P3 = 1/3 q_0 + 5/6 q_p1 - 1/6 q_p2
    movsd   %xmm2, %xmm8
    mulsd   const_1_3(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   const_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    mulsd   const_1_6(%rip), %xmm9
    subsd   %xmm9, %xmm8                # xmm8 = P3

    # M1 = -1/6 q_m2 + 5/6 q_m1 + 1/3 q_0
    movsd   %xmm0, %xmm9
    mulsd   const_1_6(%rip), %xmm9
    xorpd   neg_mask(%rip), %xmm9
    movsd   %xmm1, %xmm10
    mulsd   const_5_6(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   const_1_3(%rip), %xmm10
    addsd   %xmm10, %xmm9               # xmm9 = M1

    # M2 = 1/3 q_m1 + 5/6 q_0 - 1/6 q_p1
    movsd   %xmm1, %xmm10
    mulsd   const_1_3(%rip), %xmm10
    movsd   %xmm2, %xmm11
    mulsd   const_5_6(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm3, %xmm11
    mulsd   const_1_6(%rip), %xmm11
    subsd   %xmm11, %xmm10              # xmm10 = M2

    # M3 = 11/6 q_0 - 7/6 q_p1 + 1/3 q_p2
    movsd   %xmm2, %xmm11
    mulsd   const_11_6(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   const_7_6(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    mulsd   const_1_3(%rip), %xmm12
    addsd   %xmm12, %xmm11              # xmm11 = M3

    # beta1 = 13/12 (q_m2 - 2q_m1 + q_0)^2 + 1/4 (q_m2 - 4q_m1 + 3q_0)^2
    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    addsd   %xmm13, %xmm13              # 2q_m1
    subsd   %xmm13, %xmm12
    addsd   %xmm2, %xmm12               # term1
    mulsd   %xmm12, %xmm12
    mulsd   const_13_12(%rip), %xmm12
    movsd   %xmm0, %xmm13
    movsd   %xmm1, %xmm14
    mulsd   const_4(%rip), %xmm14       # 4q_m1
    subsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   const_3(%rip), %xmm14       # 3q_0
    addsd   %xmm14, %xmm13              # term2
    mulsd   %xmm13, %xmm13
    mulsd   const_1_4(%rip), %xmm13
    addsd   %xmm13, %xmm12              # xmm12 = beta1

    # beta2 = 13/12 (q_m1 - 2q_0 + q_p1)^2 + 1/4 (q_m1 - q_p1)^2
    movsd   %xmm1, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm14              # 2q_0
    subsd   %xmm14, %xmm13
    addsd   %xmm3, %xmm13               # term1
    mulsd   %xmm13, %xmm13
    mulsd   const_13_12(%rip), %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm3, %xmm14               # term2
    mulsd   %xmm14, %xmm14
    mulsd   const_1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13              # xmm13 = beta2

    # beta3 = 13/12 (q_0 - 2q_p1 + q_p2)^2 + 1/4 (3q_0 - 4q_p1 + q_p2)^2
    movsd   %xmm2, %xmm14
    movsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm15              # 2q_p1
    subsd   %xmm15, %xmm14
    addsd   %xmm4, %xmm14               # term1
    mulsd   %xmm14, %xmm14
    mulsd   const_13_12(%rip), %xmm14
    movsd   %xmm2, %xmm15
    mulsd   const_3(%rip), %xmm15       # 3q_0
    movsd   %xmm3, %xmm0
    mulsd   const_4(%rip), %xmm0        # 4q_p1
    subsd   %xmm0, %xmm15
    addsd   %xmm4, %xmm15               # term2
    mulsd   %xmm15, %xmm15
    mulsd   const_1_4(%rip), %xmm15
    addsd   %xmm15, %xmm14              # xmm14 = beta3

    # tau5 = |beta1 - beta3|
    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    andpd   abs_mask(%rip), %xmm15      # xmm15 = tau5

    # Store betas and tau5 to stack for alpha computation
    movsd   %xmm12, RIEMANN_TEMP+0(%rsp)   # beta1
    movsd   %xmm13, RIEMANN_TEMP+8(%rsp)   # beta2
    movsd   %xmm14, RIEMANN_TEMP+16(%rsp)  # beta3
    movsd   %xmm15, RIEMANN_TEMP+24(%rsp)  # tau5

    # Compute alphas for plus (g+ = 0.1, 0.6, 0.3)
    # alpha^+_k = g^+_k * (1 + tau5/(beta_k + 1e-36))
    # k=1
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # beta1
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_plus1(%rip), %xmm1     # alpha1_plus
    movsd   %xmm1, RIEMANN_TEMP+32(%rsp)
    # k=2
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # beta2
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_plus2(%rip), %xmm1     # alpha2_plus
    movsd   %xmm1, RIEMANN_TEMP+40(%rsp)
    # k=3
    movsd   RIEMANN_TEMP+16(%rsp), %xmm0   # beta3
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_plus3(%rip), %xmm1     # alpha3_plus
    movsd   %xmm1, RIEMANN_TEMP+48(%rsp)

    # Sum alphas plus
    movsd   RIEMANN_TEMP+32(%rsp), %xmm0
    addsd   RIEMANN_TEMP+40(%rsp), %xmm0
    addsd   RIEMANN_TEMP+48(%rsp), %xmm0   # sum_alpha_plus
    movsd   %xmm0, RIEMANN_TEMP+56(%rsp)

    # omega^+_k = alpha^+_k / sum_alpha_plus
    movsd   RIEMANN_TEMP+32(%rsp), %xmm1
    divsd   RIEMANN_TEMP+56(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+64(%rsp)   # omega1_plus
    movsd   RIEMANN_TEMP+40(%rsp), %xmm1
    divsd   RIEMANN_TEMP+56(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+72(%rsp)   # omega2_plus
    movsd   RIEMANN_TEMP+48(%rsp), %xmm1
    divsd   RIEMANN_TEMP+56(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+80(%rsp)   # omega3_plus

    # Compute alphas for minus (g- = 0.3, 0.6, 0.1)
    # k=1
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # beta1
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_minus1(%rip), %xmm1    # alpha1_minus
    movsd   %xmm1, RIEMANN_TEMP+88(%rsp)
    # k=2
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # beta2
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_minus2(%rip), %xmm1    # alpha2_minus
    movsd   %xmm1, RIEMANN_TEMP+96(%rsp)
    # k=3
    movsd   RIEMANN_TEMP+16(%rsp), %xmm0   # beta3
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_minus3(%rip), %xmm1    # alpha3_minus
    movsd   %xmm1, RIEMANN_TEMP+104(%rsp)

    # Sum alphas minus
    movsd   RIEMANN_TEMP+88(%rsp), %xmm0
    addsd   RIEMANN_TEMP+96(%rsp), %xmm0
    addsd   RIEMANN_TEMP+104(%rsp), %xmm0  # sum_alpha_minus
    movsd   %xmm0, RIEMANN_TEMP+112(%rsp)

    # omega^-_k = alpha^-_k / sum_alpha_minus
    movsd   RIEMANN_TEMP+88(%rsp), %xmm1
    divsd   RIEMANN_TEMP+112(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+120(%rsp)  # omega1_minus
    movsd   RIEMANN_TEMP+96(%rsp), %xmm1
    divsd   RIEMANN_TEMP+112(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+128(%rsp)  # omega2_minus
    movsd   RIEMANN_TEMP+104(%rsp), %xmm1
    divsd   RIEMANN_TEMP+112(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+136(%rsp)  # omega3_minus

    # q+_A = f_A * sum_k omega^+_k P_k + (1 - f_A) * q_0
    movsd   RIEMANN_TEMP+64(%rsp), %xmm0   # omega1_plus
    mulsd   %xmm6, %xmm0                   # * P1 (in xmm6)
    movsd   RIEMANN_TEMP+72(%rsp), %xmm1   # omega2_plus
    mulsd   %xmm7, %xmm1                   # * P2 (in xmm7)
    addsd   %xmm1, %xmm0
    movsd   RIEMANN_TEMP+80(%rsp), %xmm1   # omega3_plus
    mulsd   %xmm8, %xmm1                   # * P3 (in xmm8)
    addsd   %xmm1, %xmm0                   # sum omega P
    mulsd   %xmm5, %xmm0                   # * f_A
    movsd   %xmm2, %xmm1                   # q_0
    movsd   const_one(%rip), %xmm9
    subsd   %xmm5, %xmm9                   # 1 - f_A
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0                   # q+_A
    movsd   %xmm0, QPLUS_A(%rsp,%rbx)

    # q-_A = f_A * sum_k omega^-_k M_k + (1 - f_A) * q_0
    movsd   RIEMANN_TEMP+120(%rsp), %xmm0  # omega1_minus
    mulsd   %xmm9, %xmm0                   # * M1 (in xmm9)
    movsd   RIEMANN_TEMP+128(%rsp), %xmm1  # omega2_minus
    mulsd   %xmm10, %xmm1                  # * M2 (in xmm10)
    addsd   %xmm1, %xmm0
    movsd   RIEMANN_TEMP+136(%rsp), %xmm1  # omega3_minus
    mulsd   %xmm11, %xmm1                  # * M3 (in xmm11)
    addsd   %xmm1, %xmm0                   # sum omega M
    mulsd   %xmm5, %xmm0                   # * f_A
    movsd   %xmm2, %xmm1                   # q_0
    mulsd   %xmm9, %xmm1                   # * (1 - f_A) -- xmm9 still holds 1-f_A
    addsd   %xmm1, %xmm0                   # q-_A
    movsd   %xmm0, QMINUS_A(%rsp,%rbx)

    # Monotonicity fix for A: if (q+_A - q_0)(q_0 - q-_A) <= 0, both become q_0
    movsd   QPLUS_A(%rsp,%rbx), %xmm0
    subsd   %xmm2, %xmm0                   # q+_A - q_0
    movsd   %xmm2, %xmm1
    subsd   QMINUS_A(%rsp,%rbx), %xmm1     # q_0 - q-_A
    mulsd   %xmm1, %xmm0
    ucomisd   const_zero(%rip), %xmm0
    jg      monotonic_ok_A
    movsd   %xmm2, QPLUS_A(%rsp,%rbx)
    movsd   %xmm2, QMINUS_A(%rsp,%rbx)
monotonic_ok_A:

    # ---- Cell B (base = CELLS, B = A+1) ----
    # q_m2 = CELLS+56+rbx (A-1), q_m1 = CELLS+112+rbx (A), q_0 = CELLS+168+rbx (A+1)
    # q_p1 = CELLS+224+rbx (A+2), q_p2 = CELLS+280+rbx (A+3)
    movsd   CELLS+56(%rsp,%rbx), %xmm0
    movsd   CELLS+112(%rsp,%rbx), %xmm1
    movsd   CELLS+168(%rsp,%rbx), %xmm2
    movsd   CELLS+224(%rsp,%rbx), %xmm3
    movsd   CELLS+280(%rsp,%rbx), %xmm4
    movsd   F_B(%rsp), %xmm5               # f_B

    # P1 = 1/3 q_m2 - 7/6 q_m1 + 11/6 q_0
    movsd   %xmm0, %xmm6
    mulsd   const_1_3(%rip), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   const_7_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   const_11_6(%rip), %xmm7
    addsd   %xmm7, %xmm6                # xmm6 = P1

    # P2 = -1/6 q_m1 + 5/6 q_0 + 1/3 q_p1
    movsd   %xmm1, %xmm7
    mulsd   const_1_6(%rip), %xmm7
    xorpd   neg_mask(%rip), %xmm7
    movsd   %xmm2, %xmm8
    mulsd   const_5_6(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   const_1_3(%rip), %xmm8
    addsd   %xmm8, %xmm7                # xmm7 = P2

    # P3 = 1/3 q_0 + 5/6 q_p1 - 1/6 q_p2
    movsd   %xmm2, %xmm8
    mulsd   const_1_3(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   const_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    mulsd   const_1_6(%rip), %xmm9
    subsd   %xmm9, %xmm8                # xmm8 = P3

    # M1 = -1/6 q_m2 + 5/6 q_m1 + 1/3 q_0
    movsd   %xmm0, %xmm9
    mulsd   const_1_6(%rip), %xmm9
    xorpd   neg_mask(%rip), %xmm9
    movsd   %xmm1, %xmm10
    mulsd   const_5_6(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   const_1_3(%rip), %xmm10
    addsd   %xmm10, %xmm9               # xmm9 = M1

    # M2 = 1/3 q_m1 + 5/6 q_0 - 1/6 q_p1
    movsd   %xmm1, %xmm10
    mulsd   const_1_3(%rip), %xmm10
    movsd   %xmm2, %xmm11
    mulsd   const_5_6(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm3, %xmm11
    mulsd   const_1_6(%rip), %xmm11
    subsd   %xmm11, %xmm10              # xmm10 = M2

    # M3 = 11/6 q_0 - 7/6 q_p1 + 1/3 q_p2
    movsd   %xmm2, %xmm11
    mulsd   const_11_6(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   const_7_6(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    mulsd   const_1_3(%rip), %xmm12
    addsd   %xmm12, %xmm11              # xmm11 = M3

    # beta1 = 13/12 (q_m2 - 2q_m1 + q_0)^2 + 1/4 (q_m2 - 4q_m1 + 3q_0)^2
    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    addsd   %xmm13, %xmm13              # 2q_m1
    subsd   %xmm13, %xmm12
    addsd   %xmm2, %xmm12               # term1
    mulsd   %xmm12, %xmm12
    mulsd   const_13_12(%rip), %xmm12
    movsd   %xmm0, %xmm13
    movsd   %xmm1, %xmm14
    mulsd   const_4(%rip), %xmm14       # 4q_m1
    subsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   const_3(%rip), %xmm14       # 3q_0
    addsd   %xmm14, %xmm13              # term2
    mulsd   %xmm13, %xmm13
    mulsd   const_1_4(%rip), %xmm13
    addsd   %xmm13, %xmm12              # xmm12 = beta1

    # beta2 = 13/12 (q_m1 - 2q_0 + q_p1)^2 + 1/4 (q_m1 - q_p1)^2
    movsd   %xmm1, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm14              # 2q_0
    subsd   %xmm14, %xmm13
    addsd   %xmm3, %xmm13               # term1
    mulsd   %xmm13, %xmm13
    mulsd   const_13_12(%rip), %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm3, %xmm14               # term2
    mulsd   %xmm14, %xmm14
    mulsd   const_1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13              # xmm13 = beta2

    # beta3 = 13/12 (q_0 - 2q_p1 + q_p2)^2 + 1/4 (3q_0 - 4q_p1 + q_p2)^2
    movsd   %xmm2, %xmm14
    movsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm15              # 2q_p1
    subsd   %xmm15, %xmm14
    addsd   %xmm4, %xmm14               # term1
    mulsd   %xmm14, %xmm14
    mulsd   const_13_12(%rip), %xmm14
    movsd   %xmm2, %xmm15
    mulsd   const_3(%rip), %xmm15       # 3q_0
    movsd   %xmm3, %xmm0
    mulsd   const_4(%rip), %xmm0        # 4q_p1
    subsd   %xmm0, %xmm15
    addsd   %xmm4, %xmm15               # term2
    mulsd   %xmm15, %xmm15
    mulsd   const_1_4(%rip), %xmm15
    addsd   %xmm15, %xmm14              # xmm14 = beta3

    # tau5 = |beta1 - beta3|
    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    andpd   abs_mask(%rip), %xmm15      # xmm15 = tau5

    # Store betas and tau5 to stack for alpha computation
    movsd   %xmm12, RIEMANN_TEMP+0(%rsp)   # beta1
    movsd   %xmm13, RIEMANN_TEMP+8(%rsp)   # beta2
    movsd   %xmm14, RIEMANN_TEMP+16(%rsp)  # beta3
    movsd   %xmm15, RIEMANN_TEMP+24(%rsp)  # tau5

    # Compute alphas for plus (g+ = 0.1, 0.6, 0.3)
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # beta1
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_plus1(%rip), %xmm1     # alpha1_plus
    movsd   %xmm1, RIEMANN_TEMP+32(%rsp)
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # beta2
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_plus2(%rip), %xmm1     # alpha2_plus
    movsd   %xmm1, RIEMANN_TEMP+40(%rsp)
    movsd   RIEMANN_TEMP+16(%rsp), %xmm0   # beta3
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_plus3(%rip), %xmm1     # alpha3_plus
    movsd   %xmm1, RIEMANN_TEMP+48(%rsp)

    # Sum alphas plus
    movsd   RIEMANN_TEMP+32(%rsp), %xmm0
    addsd   RIEMANN_TEMP+40(%rsp), %xmm0
    addsd   RIEMANN_TEMP+48(%rsp), %xmm0   # sum_alpha_plus
    movsd   %xmm0, RIEMANN_TEMP+56(%rsp)

    # omega^+_k = alpha^+_k / sum_alpha_plus
    movsd   RIEMANN_TEMP+32(%rsp), %xmm1
    divsd   RIEMANN_TEMP+56(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+64(%rsp)   # omega1_plus
    movsd   RIEMANN_TEMP+40(%rsp), %xmm1
    divsd   RIEMANN_TEMP+56(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+72(%rsp)   # omega2_plus
    movsd   RIEMANN_TEMP+48(%rsp), %xmm1
    divsd   RIEMANN_TEMP+56(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+80(%rsp)   # omega3_plus

    # Compute alphas for minus (g- = 0.3, 0.6, 0.1)
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # beta1
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_minus1(%rip), %xmm1    # alpha1_minus
    movsd   %xmm1, RIEMANN_TEMP+88(%rsp)
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # beta2
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_minus2(%rip), %xmm1    # alpha2_minus
    movsd   %xmm1, RIEMANN_TEMP+96(%rsp)
    movsd   RIEMANN_TEMP+16(%rsp), %xmm0   # beta3
    addsd   const_one_e36(%rip), %xmm0
    movsd   RIEMANN_TEMP+24(%rsp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   const_one(%rip), %xmm1
    mulsd   const_g_minus3(%rip), %xmm1    # alpha3_minus
    movsd   %xmm1, RIEMANN_TEMP+104(%rsp)

    # Sum alphas minus
    movsd   RIEMANN_TEMP+88(%rsp), %xmm0
    addsd   RIEMANN_TEMP+96(%rsp), %xmm0
    addsd   RIEMANN_TEMP+104(%rsp), %xmm0  # sum_alpha_minus
    movsd   %xmm0, RIEMANN_TEMP+112(%rsp)

    # omega^-_k = alpha^-_k / sum_alpha_minus
    movsd   RIEMANN_TEMP+88(%rsp), %xmm1
    divsd   RIEMANN_TEMP+112(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+120(%rsp)  # omega1_minus
    movsd   RIEMANN_TEMP+96(%rsp), %xmm1
    divsd   RIEMANN_TEMP+112(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+128(%rsp)  # omega2_minus
    movsd   RIEMANN_TEMP+104(%rsp), %xmm1
    divsd   RIEMANN_TEMP+112(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+136(%rsp)  # omega3_minus

    # q+_B = f_B * sum_k omega^+_k P_k + (1 - f_B) * q_0
    movsd   RIEMANN_TEMP+64(%rsp), %xmm0   # omega1_plus
    mulsd   %xmm6, %xmm0                   # * P1
    movsd   RIEMANN_TEMP+72(%rsp), %xmm1   # omega2_plus
    mulsd   %xmm7, %xmm1                   # * P2
    addsd   %xmm1, %xmm0
    movsd   RIEMANN_TEMP+80(%rsp), %xmm1   # omega3_plus
    mulsd   %xmm8, %xmm1                   # * P3
    addsd   %xmm1, %xmm0                   # sum omega P
    mulsd   %xmm5, %xmm0                   # * f_B
    movsd   %xmm2, %xmm1                   # q_0
    movsd   const_one(%rip), %xmm9
    subsd   %xmm5, %xmm9                   # 1 - f_B
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0                   # q+_B
    movsd   %xmm0, QPLUS_B(%rsp,%rbx)

    # q-_B = f_B * sum_k omega^-_k M_k + (1 - f_B) * q_0
    movsd   RIEMANN_TEMP+120(%rsp), %xmm0  # omega1_minus
    mulsd   %xmm9, %xmm0                   # * M1 (in xmm9)
    movsd   RIEMANN_TEMP+128(%rsp), %xmm1  # omega2_minus
    mulsd   %xmm10, %xmm1                  # * M2 (in xmm10)
    addsd   %xmm1, %xmm0
    movsd   RIEMANN_TEMP+136(%rsp), %xmm1  # omega3_minus
    mulsd   %xmm11, %xmm1                  # * M3 (in xmm11)
    addsd   %xmm1, %xmm0                   # sum omega M
    mulsd   %xmm5, %xmm0                   # * f_B
    movsd   %xmm2, %xmm1                   # q_0
    mulsd   %xmm9, %xmm1                   # * (1 - f_B)
    addsd   %xmm1, %xmm0                   # q-_B
    movsd   %xmm0, QMINUS_B(%rsp,%rbx)

    # Monotonicity fix for B
    movsd   QPLUS_B(%rsp,%rbx), %xmm0
    subsd   %xmm2, %xmm0                   # q+_B - q_0
    movsd   %xmm2, %xmm1
    subsd   QMINUS_B(%rsp,%rbx), %xmm1     # q_0 - q-_B
    mulsd   %xmm1, %xmm0
    ucomisd   const_zero(%rip), %xmm0
    jg      monotonic_ok_B
    movsd   %xmm2, QPLUS_B(%rsp,%rbx)
    movsd   %xmm2, QMINUS_B(%rsp,%rbx)
monotonic_ok_B:

    # Next variable
    incq    %rax
    jmp     var_loop
var_loop_end:

    # ========== Face states ==========
    # V_L = Q+_A, V_R = Q-_B
    # Apply floors to density (var 0) and pressure (var 4)
    movq    $7, %rcx
copy_face_loop:
    decq    %rcx
    movsd   QPLUS_A(%rsp,%rcx,8), %xmm0
    movsd   QMINUS_B(%rsp,%rcx,8), %xmm1
    # Apply floor for density (index 0) and pressure (index 4)
    cmpq    $0, %rcx
    je      apply_rho_floor
    cmpq    $4, %rcx
    je      apply_p_floor
    jmp     store_face
apply_rho_floor:
    movsd   8(%rsp), %xmm2                 # smalldens
    maxsd   %xmm2, %xmm0
    maxsd   %xmm2, %xmm1
    jmp     store_face
apply_p_floor:
    movsd   16(%rsp), %xmm2                # smallpres
    maxsd   %xmm2, %xmm0
    maxsd   %xmm2, %xmm1
store_face:
    movsd   %xmm0, V_L(%rsp,%rcx,8)
    movsd   %xmm1, V_R(%rsp,%rcx,8)
    testq   %rcx, %rcx
    jnz     copy_face_loop

    # ========== Riemann solve ==========
    # Load V_L and V_R components
    # V_L: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    # V_R: rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
    movsd   V_L+0(%rsp), %xmm0     # rho_L
    movsd   V_L+8(%rsp), %xmm1     # u_L
    movsd   V_L+16(%rsp), %xmm2    # v_L
    movsd   V_L+24(%rsp), %xmm3    # w_L
    movsd   V_L+32(%rsp), %xmm4    # p_L
    movsd   V_L+40(%rsp), %xmm5    # gamma_L
    movsd   V_L+48(%rsp), %xmm6    # eps_L

    movsd   V_R+0(%rsp), %xmm7     # rho_R
    movsd   V_R+8(%rsp), %xmm8     # u_R
    movsd   V_R+16(%rsp), %xmm9    # v_R
    movsd   V_R+24(%rsp), %xmm10   # w_R
    movsd   V_R+32(%rsp), %xmm11   # p_R
    movsd   V_R+40(%rsp), %xmm12   # gamma_R
    movsd   V_R+48(%rsp), %xmm13   # eps_R

    # Check tiny condition: if (0 < rho_s < tau) or (0 < p_s < tau) for either side, F^R = 0
    movsd   0(%rsp), %xmm14        # tiny
    # Check L
    ucomisd   %xmm14, %xmm0        # rho_L < tiny?
    jb      riemann_zero
    ucomisd   %xmm14, %xmm4        # p_L < tiny?
    jb      riemann_zero
    # Check R
    ucomisd   %xmm14, %xmm7        # rho_R < tiny?
    jb      riemann_zero
    ucomisd   %xmm14, %xmm11       # p_R < tiny?
    jb      riemann_zero

    # Compute sound speeds
    # a_L^2 = gamma_L * p_L / rho_L
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14          # a_L^2
    sqrtsd  %xmm14, %xmm14         # c_L
    # a_R^2 = gamma_R * p_R / rho_R
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15          # a_R^2
    sqrtsd  %xmm15, %xmm15         # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm0           # u_L
    subsd   %xmm14, %xmm0          # u_L - c_L
    movsd   %xmm8, %xmm1           # u_R
    subsd   %xmm15, %xmm1          # u_R - c_R
    minsd   %xmm1, %xmm0           # S_L
    movsd   %xmm0, RIEMANN_TEMP+0(%rsp)

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm0           # u_L (wait, %xmm1 was u_R - c_R, need original u_L)
    # Reload u_L, u_R
    movsd   V_L+8(%rsp), %xmm0
    addsd   %xmm14, %xmm0          # u_L + c_L
    movsd   V_R+8(%rsp), %xmm1
    addsd   %xmm15, %xmm1          # u_R + c_R
    maxsd   %xmm1, %xmm0           # S_R
    movsd   %xmm0, RIEMANN_TEMP+8(%rsp)

    # Compute U_L, F_L, U_R, F_R
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    movsd   V_L+8(%rsp), %xmm0     # u_L
    mulsd   %xmm0, %xmm0
    movsd   V_L+16(%rsp), %xmm1    # v_L
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   V_L+24(%rsp), %xmm1    # w_L
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   V_L+0(%rsp), %xmm0     # * rho_L
    mulsd   const_half(%rip), %xmm0
    addsd   V_L+48(%rsp), %xmm0    # + eps_L = E_L
    movsd   %xmm0, RIEMANN_TEMP+16(%rsp)

    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd   V_L+0(%rsp), %xmm1     # rho_L
    movsd   %xmm1, RIEMANN_TEMP+24(%rsp)   # U_L[0]
    mulsd   V_L+8(%rsp), %xmm1     # rho_L * u_L
    movsd   %xmm1, RIEMANN_TEMP+32(%rsp)   # U_L[1]
    movsd   V_L+0(%rsp), %xmm1
    mulsd   V_L+16(%rsp), %xmm1    # rho_L * v_L
    movsd   %xmm1, RIEMANN_TEMP+40(%rsp)   # U_L[2]
    movsd   V_L+0(%rsp), %xmm1
    mulsd   V_L+24(%rsp), %xmm1    # rho_L * w_L
    movsd   %xmm1, RIEMANN_TEMP+48(%rsp)   # U_L[3]
    movsd   RIEMANN_TEMP+16(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+56(%rsp)   # U_L[4]

    # F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    movsd   RIEMANN_TEMP+32(%rsp), %xmm1   # rho_L*u_L
    movsd   %xmm1, RIEMANN_TEMP+64(%rsp)   # F_L[0]
    movsd   V_L+8(%rsp), %xmm0             # u_L
    mulsd   %xmm1, %xmm0                   # rho_L*u_L^2
    addsd   V_L+32(%rsp), %xmm0            # + p_L
    movsd   %xmm0, RIEMANN_TEMP+72(%rsp)   # F_L[1]
    movsd   RIEMANN_TEMP+32(%rsp), %xmm0   # rho_L*u_L
    mulsd   V_L+16(%rsp), %xmm0            # * v_L
    movsd   %xmm0, RIEMANN_TEMP+80(%rsp)   # F_L[2]
    movsd   RIEMANN_TEMP+32(%rsp), %xmm0   # rho_L*u_L
    mulsd   V_L+24(%rsp), %xmm0            # * w_L
    movsd   %xmm0, RIEMANN_TEMP+88(%rsp)   # F_L[3]
    movsd   RIEMANN_TEMP+16(%rsp), %xmm0   # E_L
    addsd   V_L+32(%rsp), %xmm0            # E_L + p_L
    mulsd   V_L+8(%rsp), %xmm0             # * u_L
    movsd   %xmm0, RIEMANN_TEMP+96(%rsp)   # F_L[4]

    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R
    movsd   V_R+8(%rsp), %xmm0     # u_R
    mulsd   %xmm0, %xmm0
    movsd   V_R+16(%rsp), %xmm1    # v_R
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   V_R+24(%rsp), %xmm1    # w_R
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   V_R+0(%rsp), %xmm0     # * rho_R
    mulsd   const_half(%rip), %xmm0
    addsd   V_R+48(%rsp), %xmm0    # + eps_R = E_R
    movsd   %xmm0, RIEMANN_TEMP+104(%rsp)

    # U_R
    movsd   V_R+0(%rsp), %xmm1     # rho_R
    movsd   %xmm1, RIEMANN_TEMP+112(%rsp)  # U_R[0]
    mulsd   V_R+8(%rsp), %xmm1     # rho_R * u_R
    movsd   %xmm1, RIEMANN_TEMP+120(%rsp)  # U_R[1]
    movsd   V_R+0(%rsp), %xmm1
    mulsd   V_R+16(%rsp), %xmm1    # rho_R * v_R
    movsd   %xmm1, RIEMANN_TEMP+128(%rsp)  # U_R[2]
    movsd   V_R+0(%rsp), %xmm1
    mulsd   V_R+24(%rsp), %xmm1    # rho_R * w_R
    movsd   %xmm1, RIEMANN_TEMP+136(%rsp)  # U_R[3]
    movsd   RIEMANN_TEMP+104(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+144(%rsp)  # U_R[4]

    # F_R
    movsd   RIEMANN_TEMP+120(%rsp), %xmm1  # rho_R*u_R
    movsd   %xmm1, RIEMANN_TEMP+152(%rsp)  # F_R[0]
    movsd   V_R+8(%rsp), %xmm0             # u_R
    mulsd   %xmm1, %xmm0                   # rho_R*u_R^2
    addsd   V_R+32(%rsp), %xmm0            # + p_R
    movsd   %xmm0, RIEMANN_TEMP+160(%rsp)  # F_R[1]
    movsd   RIEMANN_TEMP+120(%rsp), %xmm0  # rho_R*u_R
    mulsd   V_R+16(%rsp), %xmm0            # * v_R
    movsd   %xmm0, RIEMANN_TEMP+168(%rsp)  # F_R[2]
    movsd   RIEMANN_TEMP+120(%rsp), %xmm0  # rho_R*u_R
    mulsd   V_R+24(%rsp), %xmm0            # * w_R
    movsd   %xmm0, RIEMANN_TEMP+176(%rsp)  # F_R[3]
    movsd   RIEMANN_TEMP+104(%rsp), %xmm0  # E_R
    addsd   V_R+32(%rsp), %xmm0            # E_R + p_R
    mulsd   V_R+8(%rsp), %xmm0             # * u_R
    movsd   %xmm0, RIEMANN_TEMP+184(%rsp)  # F_R[4]

    # q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / (rho_R*(S_R - u_R) - rho_L*(S_L - u_L))
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # S_R
    subsd   V_R+8(%rsp), %xmm0             # S_R - u_R
    movsd   V_R+0(%rsp), %xmm1             # rho_R
    mulsd   %xmm0, %xmm1                   # rho_R*(S_R - u_R)
    movsd   RIEMANN_TEMP+0(%rsp), %xmm2    # S_L
    subsd   V_L+8(%rsp), %xmm2             # S_L - u_L
    movsd   V_L+0(%rsp), %xmm3             # rho_L
    mulsd   %xmm2, %xmm3                   # rho_L*(S_L - u_L)
    # Numerator: rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R
    movsd   V_R+8(%rsp), %xmm4             # u_R
    mulsd   %xmm1, %xmm4                   # rho_R*u_R*(S_R - u_R)
    movsd   V_L+8(%rsp), %xmm5             # u_L
    mulsd   %xmm3, %xmm5                   # rho_L*u_L*(S_L - u_L)
    subsd   %xmm5, %xmm4
    addsd   V_L+32(%rsp), %xmm4            # + p_L
    subsd   V_R+32(%rsp), %xmm4            # - p_R
    # Denominator: rho_R*(S_R - u_R) - rho_L*(S_L - u_L)
    subsd   %xmm3, %xmm1
    divsd   %xmm1, %xmm4                   # q*
    movsd   %xmm4, RIEMANN_TEMP+192(%rsp)

    # p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L
    movsd   RIEMANN_TEMP+192(%rsp), %xmm0  # q*
    subsd   V_L+8(%rsp), %xmm0             # q* - u_L
    mulsd   %xmm2, %xmm0                   # (S_L - u_L)*(q* - u_L)
    mulsd   V_L+0(%rsp), %xmm0             # rho_L * ...
    addsd   V_L+32(%rsp), %xmm0            # + p_L
    movsd   %xmm0, RIEMANN_TEMP+200(%rsp)  # p*

    # U*_L and U*_R
    # D_L = S_L - q*, D_R = S_R - q*
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # S_L
    subsd   RIEMANN_TEMP+192(%rsp), %xmm0  # D_L
    movsd   %xmm0, RIEMANN_TEMP+208(%rsp)
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # S_R
    subsd   RIEMANN_TEMP+192(%rsp), %xmm0  # D_R
    movsd   %xmm0, RIEMANN_TEMP+216(%rsp)

    # N_L = S_L - u_L (already in %xmm2), N_R = S_R - u_R (already in %xmm0)
    movsd   %xmm2, RIEMANN_TEMP+224(%rsp)  # N_L
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0
    subsd   V_R+8(%rsp), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+232(%rsp)  # N_R

    # U*_L = (rho_L * N_L / D_L, (rho_L * N_L / D_L) * q*, rho_L * v_L * N_L / D_L, rho_L * w_L * N_L / D_L, (E_L * N_L + p* * q* - p_L * u_L) / D_L)
    movsd   V_L+0(%rsp), %xmm0             # rho_L
    mulsd   RIEMANN_TEMP+224(%rsp), %xmm0  # rho_L * N_L
    divsd   RIEMANN_TEMP+208(%rsp), %xmm0  # / D_L
    movsd   %xmm0, RIEMANN_TEMP+240(%rsp)  # U*_L[0]
    movsd   %xmm0, %xmm1
    mulsd   RIEMANN_TEMP+192(%rsp), %xmm1  # * q*
    movsd   %xmm1, RIEMANN_TEMP+248(%rsp)  # U*_L[1]
    movsd   V_L+0(%rsp), %xmm0             # rho_L
    mulsd   V_L+16(%rsp), %xmm0            # * v_L
    mulsd   RIEMANN_TEMP+224(%rsp), %xmm0  # * N_L
    divsd   RIEMANN_TEMP+208(%rsp), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+256(%rsp)  # U*_L[2]
    movsd   V_L+0(%rsp), %xmm0             # rho_L
    mulsd   V_L+24(%rsp), %xmm0            # * w_L
    mulsd   RIEMANN_TEMP+224(%rsp), %xmm0  # * N_L
    divsd   RIEMANN_TEMP+208(%rsp), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+264(%rsp)  # U*_L[3]
    movsd   RIEMANN_TEMP+16(%rsp), %xmm0   # E_L
    mulsd   RIEMANN_TEMP+224(%rsp), %xmm0  # E_L * N_L
    movsd   RIEMANN_TEMP+200(%rsp), %xmm1  # p*
    mulsd   RIEMANN_TEMP+192(%rsp), %xmm1  # p* * q*
    addsd   %xmm1, %xmm0
    movsd   V_L+32(%rsp), %xmm1            # p_L
    mulsd   V_L+8(%rsp), %xmm1             # p_L * u_L
    subsd   %xmm1, %xmm0
    divsd   RIEMANN_TEMP+208(%rsp), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+272(%rsp)  # U*_L[4]

    # U*_R similarly
    movsd   V_R+0(%rsp), %xmm0             # rho_R
    mulsd   RIEMANN_TEMP+232(%rsp), %xmm0  # rho_R * N_R
    divsd   RIEMANN_TEMP+216(%rsp), %xmm0  # / D_R
    movsd   %xmm0, RIEMANN_TEMP+280(%rsp)  # U*_R[0]
    movsd   %xmm0, %xmm1
    mulsd   RIEMANN_TEMP+192(%rsp), %xmm1  # * q*
    movsd   %xmm1, RIEMANN_TEMP+288(%rsp)  # U*_R[1]
    movsd   V_R+0(%rsp), %xmm0             # rho_R
    mulsd   V_R+16(%rsp), %xmm0            # * v_R
    mulsd   RIEMANN_TEMP+232(%rsp), %xmm0  # * N_R
    divsd   RIEMANN_TEMP+216(%rsp), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+296(%rsp)  # U*_R[2]
    movsd   V_R+0(%rsp), %xmm0             # rho_R
    mulsd   V_R+24(%rsp), %xmm0            # * w_R
    mulsd   RIEMANN_TEMP+232(%rsp), %xmm0  # * N_R
    divsd   RIEMANN_TEMP+216(%rsp), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+304(%rsp)  # U*_R[3]
    movsd   RIEMANN_TEMP+104(%rsp), %xmm0  # E_R
    mulsd   RIEMANN_TEMP+232(%rsp), %xmm0  # E_R * N_R
    movsd   RIEMANN_TEMP+200(%rsp), %xmm1  # p*
    mulsd   RIEMANN_TEMP+192(%rsp), %xmm1  # p* * q*
    addsd   %xmm1, %xmm0
    movsd   V_R+32(%rsp), %xmm1            # p_R
    mulsd   V_R+8(%rsp), %xmm1             # p_R * u_R
    subsd   %xmm1, %xmm0
    divsd   RIEMANN_TEMP+216(%rsp), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+312(%rsp)  # U*_R[4]

    # Compute F^R based on S_L, q*, S_R
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # S_L
    ucomisd   const_zero(%rip), %xmm0
    jge     FL_ge_0                        # S_L >= 0 -> F^R = F_L

    movsd   RIEMANN_TEMP+192(%rsp), %xmm0  # q*
    ucomisd   const_zero(%rip), %xmm0
    jge     qstar_ge_0                     # S_L < 0 and q* >= 0 -> F^R = F_L + S_L*(U*_L - U_L)

    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # S_R
    ucomisd   const_zero(%rip), %xmm0
    jge     SR_ge_0                        # S_L < 0, q* < 0, S_R >= 0 -> F^R = F_R + S_R*(U*_R - U_R)

    # Otherwise F^R = F_R
    movq    $5, %rcx
copy_FR_loop:
    decq    %rcx
    movsd   RIEMANN_TEMP+152(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+320(%rsp,%rcx,8)  # store F^R
    testq   %rcx, %rcx
    jnz     copy_FR_loop
    jmp     riemann_done

FL_ge_0:
    movq    $5, %rcx
copy_FL_loop:
    decq    %rcx
    movsd   RIEMANN_TEMP+64(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+320(%rsp,%rcx,8)
    testq   %rcx, %rcx
    jnz     copy_FL_loop
    jmp     riemann_done

qstar_ge_0:
    # F^R = F_L + S_L * (U*_L - U_L)
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # S_L
    movq    $5, %rcx
qstar_ge_0_loop:
    decq    %rcx
    movsd   RIEMANN_TEMP+240(%rsp,%rcx,8), %xmm1  # U*_L
    movsd   RIEMANN_TEMP+24(%rsp,%rcx,8), %xmm2   # U_L
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   RIEMANN_TEMP+64(%rsp,%rcx,8), %xmm1   # + F_L
    movsd   %xmm1, RIEMANN_TEMP+320(%rsp,%rcx,8)
    testq   %rcx, %rcx
    jnz     qstar_ge_0_loop
    jmp     riemann_done

SR_ge_0:
    # F^R = F_R + S_R * (U*_R - U_R)
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # S_R
    movq    $5, %rcx
SR_ge_0_loop:
    decq    %rcx
    movsd   RIEMANN_TEMP+280(%rsp,%rcx,8), %xmm1  # U*_R
    movsd   RIEMANN_TEMP+112(%rsp,%rcx,8), %xmm2  # U_R
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   RIEMANN_TEMP+152(%rsp,%rcx,8), %xmm1  # + F_R
    movsd   %xmm1, RIEMANN_TEMP+320(%rsp,%rcx,8)
    testq   %rcx, %rcx
    jnz     SR_ge_0_loop
    jmp     riemann_done

riemann_zero:
    movq    $5, %rcx
zero_flux_loop:
    decq    %rcx
    movsd   const_zero(%rip), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+320(%rsp,%rcx,8)
    testq   %rcx, %rcx
    jnz     zero_flux_loop

riemann_done:
    # ========== Hybrid Riemann if needed ==========
    testq   %r9, %r9                  # hybrid != 0?
    jz      skip_hybrid
    # Check shock_A or shock_B
    movq    %r12, %rax                # f
    movq    %r15, %rbx                # shock array
    movslq  (%rbx,%rax,8), %rcx       # shock[f] (shock_A? Wait: shock[i+1] for cell i)
    # shock indexing: shock[i+1] for cell i. A = f-1, so shock_A = shock[(f-1)+1] = shock[f]
    # B = f, shock_B = shock[f+1]
    movslq  8(%rbx,%rax,8), %rdx      # shock[f+1]
    testq   %rcx, %rcx
    jnz     do_hybrid
    testq   %rdx, %rdx
    jz      skip_hybrid
do_hybrid:
    # Hybrid: F^R = F_L if S_L > 0; F_R if S_L <= 0 and S_R < 0; (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L) otherwise
    movsd   RIEMANN_TEMP+0(%rsp), %xmm0    # S_L
    ucomisd   const_zero(%rip), %xmm0
    jg      hybrid_FL
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # S_R
    ucomisd   const_zero(%rip), %xmm0
    jl      hybrid_FR
    # Otherwise: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # S_R
    movsd   RIEMANN_TEMP+0(%rsp), %xmm1    # S_L
    subsd   %xmm1, %xmm0                   # S_R - S_L
    movsd   %xmm0, RIEMANN_TEMP+360(%rsp)  # denom
    movsd   RIEMANN_TEMP+8(%rsp), %xmm0    # S_R
    mulsd   RIEMANN_TEMP+0(%rsp), %xmm0    # S_R * S_L
    movsd   %xmm0, RIEMANN_TEMP+368(%rsp)  # S_R*S_L
    movq    $5, %rcx
hybrid_loop:
    decq    %rcx
    movsd   RIEMANN_TEMP+64(%rsp,%rcx,8), %xmm1   # F_L
    mulsd   RIEMANN_TEMP+8(%rsp), %xmm1           # S_R * F_L
    movsd   RIEMANN_TEMP+152(%rsp,%rcx,8), %xmm2  # F_R
    mulsd   RIEMANN_TEMP+0(%rsp), %xmm2           # S_L * F_R
    subsd   %xmm2, %xmm1                          # S_R*F_L - S_L*F_R
    movsd   RIEMANN_TEMP+112(%rsp,%rcx,8), %xmm2  # U_R
    movsd   RIEMANN_TEMP+24(%rsp,%rcx,8), %xmm3   # U_L
    subsd   %xmm3, %xmm2                          # U_R - U_L
    mulsd   RIEMANN_TEMP+368(%rsp), %xmm2         # * S_R*S_L
    addsd   %xmm2, %xmm1
    divsd   RIEMANN_TEMP+360(%rsp), %xmm1
    movsd   %xmm1, RIEMANN_TEMP+320(%rsp,%rcx,8)  # F^R
    testq   %rcx, %rcx
    jnz     hybrid_loop
    jmp     skip_hybrid
hybrid_FL:
    movq    $5, %rcx
hybrid_FL_loop:
    decq    %rcx
    movsd   RIEMANN_TEMP+64(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+320(%rsp,%rcx,8)
    testq   %rcx, %rcx
    jnz     hybrid_FL_loop
    jmp     skip_hybrid
hybrid_FR:
    movq    $5, %rcx
hybrid_FR_loop:
    decq    %rcx
    movsd   RIEMANN_TEMP+152(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, RIEMANN_TEMP+320(%rsp,%rcx,8)
    testq   %rcx, %rcx
    jnz     hybrid_FR_loop
skip_hybrid:

    # ========== Artificial viscosity ==========
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   24(%rsp), %xmm0            # cvisc
    movsd   CELLS+112+8(%rsp), %xmm1   # u_A (cell A, offset 112, var 1)
    movsd   CELLS+168+8(%rsp), %xmm2   # u_B (cell B, offset 168, var 1)
    subsd   %xmm2, %xmm1               # u_A - u_B
    maxsd   const_zero(%rip), %xmm1
    mulsd   %xmm1, %xmm0               # nu
    movsd   %xmm0, RIEMANN_TEMP+376(%rsp)

    # W_A = (rho_A, rho_A*u_A, E^v_A), W_B = (rho_B, rho_B*u_B, E^v_B)
    # E^v_C = 0.5 * rho_C * (u_C^2 + v_C^2 + w_C^2) + eps_C
    # Cell A: offsets 112
    movsd   CELLS+112+0(%rsp), %xmm1   # rho_A
    movsd   CELLS+112+8(%rsp), %xmm2   # u_A
    movsd   CELLS+112+16(%rsp), %xmm3  # v_A
    movsd   CELLS+112+24(%rsp), %xmm4  # w_A
    movsd   CELLS+112+48(%rsp), %xmm5  # eps_A
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   const_half(%rip), %xmm2
    addsd   %xmm5, %xmm2               # E^v_A
    movsd   %xmm1, RIEMANN_TEMP+384(%rsp)     # W_A[0] = rho_A
    mulsd   CELLS+112+8(%rsp), %xmm1           # rho_A * u_A
    movsd   %xmm1, RIEMANN_TEMP+392(%rsp)     # W_A[1]
    movsd   %xmm2, RIEMANN_TEMP+400(%rsp)     # W_A[2]

    # Cell B: offsets 168
    movsd   CELLS+168+0(%rsp), %xmm1   # rho_B
    movsd   CELLS+168+8(%rsp), %xmm2   # u_B
    movsd   CELLS+168+16(%rsp), %xmm3  # v_B
    movsd   CELLS+168+24(%rsp), %xmm4  # w_B
    movsd   CELLS+168+48(%rsp), %xmm5  # eps_B
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   const_half(%rip), %xmm2
    addsd   %xmm5, %xmm2               # E^v_B
    movsd   %xmm1, RIEMANN_TEMP+408(%rsp)     # W_B[0] = rho_B
    mulsd   CELLS+168+8(%rsp), %xmm1           # rho_B * u_B
    movsd   %xmm1, RIEMANN_TEMP+416(%rsp)     # W_B[1]
    movsd   %xmm2, RIEMANN_TEMP+424(%rsp)     # W_B[2]

    # F^v = F^R + nu * (W_A - W_B) for components 0,1,4 (mass, x-momentum, energy)
    # Components 2,3 (y-momentum, z-momentum) unchanged from F^R
    movsd   RIEMANN_TEMP+376(%rsp), %xmm0    # nu
    # Component 0: mass
    movsd   RIEMANN_TEMP+384(%rsp), %xmm1    # W_A[0]
    subsd   RIEMANN_TEMP+408(%rsp), %xmm1    # - W_B[0]
    mulsd   %xmm0, %xmm1
    addsd   RIEMANN_TEMP+320(%rsp), %xmm1    # + F^R[0]
    movsd   %xmm1, RIEMANN_TEMP+432(%rsp)    # F^v[0]
    # Component 1: x-momentum
    movsd   RIEMANN_TEMP+392(%rsp), %xmm1    # W_A[1]
    subsd   RIEMANN_TEMP+416(%rsp), %xmm1    # - W_B[1]
    mulsd   %xmm0, %xmm1
    addsd   RIEMANN_TEMP+328(%rsp), %xmm1    # + F^R[1]
    movsd   %xmm1, RIEMANN_TEMP+440(%rsp)    # F^v[1]
    # Component 2: y-momentum (no viscosity)
    movsd   RIEMANN_TEMP+336(%rsp), %xmm1    # F^R[2]
    movsd   %xmm1, RIEMANN_TEMP+448(%rsp)    # F^v[2]
    # Component 3: z-momentum (no viscosity)
    movsd   RIEMANN_TEMP+344(%rsp), %xmm1    # F^R[3]
    movsd   %xmm1, RIEMANN_TEMP+456(%rsp)    # F^v[3]
    # Component 4: energy
    movsd   RIEMANN_TEMP+400(%rsp), %xmm1    # W_A[2]
    subsd   RIEMANN_TEMP+424(%rsp), %xmm1    # - W_B[2]
    mulsd   %xmm0, %xmm1
    addsd   RIEMANN_TEMP+352(%rsp), %xmm1    # + F^R[4]
    movsd   %xmm1, RIEMANN_TEMP+464(%rsp)    # F^v[4]

    # ========== Store flux ==========
    # flux[5*f + v] = F^v[v]
    movq    %r12, %rax                # f
    imulq   $5, %rax, %rax
    leaq    (%r10,%rax,8), %rbx       # flux + 5*f*8
    movsd   RIEMANN_TEMP+432(%rsp), %xmm0
    movsd   %xmm0, (%rbx)
    movsd   RIEMANN_TEMP+440(%rsp), %xmm0
    movsd   %xmm0, 8(%rbx)
    movsd   RIEMANN_TEMP+448(%rsp), %xmm0
    movsd   %xmm0, 16(%rbx)
    movsd   RIEMANN_TEMP+456(%rsp), %xmm0
    movsd   %xmm0, 24(%rbx)
    movsd   RIEMANN_TEMP+464(%rsp), %xmm0
    movsd   %xmm0, 32(%rbx)

    # Next face
    incq    %r12
    jmp     face_loop

face_loop_end:
    addq    $4096, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux
