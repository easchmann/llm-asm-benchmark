.section .rodata
.align 32
const_1_3:        .double 0.33333333333333333333
const_7_6:        .double 1.16666666666666666667
const_11_6:       .double 1.83333333333333333333
const_1_6:        .double 0.16666666666666666667
const_5_6:        .double 0.83333333333333333333
const_13_12:      .double 1.08333333333333333333
const_1_4:        .double 0.25
const_0_85:       .double 0.85
const_0_75:       .double 0.75
const_0_1:        .double 0.1
const_0_6:        .double 0.6
const_0_3:        .double 0.3
const_0_5:        .double 0.5
const_1e_99:      .double 1e-99
const_1e_36:      .double 1e-36
const_0_1_denom:  .double 0.1
const_0_5_denom:  .double 0.5
const_half:       .double 0.5
const_one:        .double 1.0
const_zero:       .double 0.0
abs_mask:         .quad 0x7fffffffffffffff
g_plus:           .double 0.1, 0.6, 0.3
g_minus:          .double 0.3, 0.6, 0.1

.section .text
.align 16
.globl ni_faceflux
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1536, %rsp                 # aligned stack frame

    # Save arguments
    movq    %rdi, %r12                  # n
    movq    %rsi, %r13                  # q
    movq    %rdx, %r14                  # shock
    movq    %rcx, %r15                  # hybrid
    movq    %r8,  %rbx                  # flux
    movsd   %xmm0, -56(%rbp)            # tiny
    movsd   %xmm1, -64(%rbp)            # smalldens
    movsd   %xmm2, -72(%rbp)            # smallpres
    movsd   %xmm3, -80(%rbp)            # cvisc

    # Stack offsets
    .equ CELL_A_PRIM,    -256           # 176 bytes: prim(56) qplus(56) qminus(56) f(8)
    .equ CELL_A_QPLUS,   -200
    .equ CELL_A_QMINUS,  -144
    .equ CELL_A_F,       -88
    .equ CELL_B_PRIM,    -432
    .equ CELL_B_QPLUS,   -376
    .equ CELL_B_QMINUS,  -320
    .equ CELL_B_F,       -264
    .equ V_L,            -560           # 7 doubles
    .equ V_R,            -616           # 7 doubles
    .equ F_R,            -680           # 5 doubles
    .equ W_A,            -720           # 3 doubles
    .equ W_B,            -744           # 3 doubles
    .equ TMP_BASE,       -1536          # temporaries for Riemann solver

    xorq    %r10, %r10                  # face index f = 0

    # ============================================================
    # compute_cell: input %rax = cell index C, %rdi = output base (prim)
    # Clobbers: rcx, rdx, rsi, r8, r9, r11, xmm0-xmm15
    # ============================================================
compute_cell:
    movq    %rax, %rcx                  # C
    # base for C-2: q + 56*(C+1) = q + 56*C + 56
    movq    %r13, %r8                   # q
    imulq   $56, %rcx, %r11             # 56*C
    addq    %r11, %r8                   # q + 56*C
    addq    $56, %r8                    # q + 56*C + 56 -> base for C-2
    leaq    56(%r8), %r9                # base for C-1
    leaq    112(%r8), %rsi              # base for C
    leaq    168(%r8), %rdx              # base for C+1
    leaq    224(%r8), %r11              # base for C+2

    # --- Flattening f_C ---
    movsd   32(%r8), %xmm0              # p_{C-2}
    movsd   32(%r9), %xmm1              # p_{C-1}
    movsd   32(%rsi), %xmm2             # p_C
    movsd   32(%rdx), %xmm3             # p_{C+1}
    movsd   32(%r11), %xmm4             # p_{C+2}

    movsd   %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    andpd   abs_mask(%rip), %xmm5       # |Delta_p|

    movsd   %xmm4, %xmm6
    subsd   %xmm0, %xmm6
    andpd   abs_mask(%rip), %xmm6
    movsd   const_1e_99(%rip), %xmm7
    maxsd   %xmm7, %xmm6                # denom = max(eta, |p_{C+2}-p_{C-2}|)

    divsd   %xmm6, %xmm5                # b = Delta_p / denom

    movsd   40(%rsi), %xmm6             # gamma_C
    mulsd   %xmm2, %xmm6                # gamma_C * p_C
    movsd   %xmm5, %xmm7                # Delta_p
    divsd   %xmm6, %xmm7                # Z = Delta_p / (gamma_C * p_C)

    movsd   const_0_85(%rip), %xmm6
    subsd   %xmm5, %xmm6                # 0.85 - b
    movsd   const_0_1_denom(%rip), %xmm8
    divsd   %xmm8, %xmm6                # (0.85 - b) / 0.1
    movsd   const_zero(%rip), %xmm8
    maxsd   %xmm8, %xmm6                # max(0, ...)
    movsd   const_one(%rip), %xmm8
    minsd   %xmm8, %xmm6                # min(1, ...) -> a in xmm6

    movsd   8(%rsi), %xmm8              # u_C
    movsd   8(%rdx), %xmm9              # u_{C+1}
    ucomisd %xmm8, %xmm9                # u_{C+1} < u_C ?
    jb      .L_fl_then
    movsd   const_one(%rip), %xmm5      # f = 1
    jmp     .L_fl_done
.L_fl_then:
    movsd   const_0_75(%rip), %xmm5
    subsd   %xmm7, %xmm5                # 0.75 - Z
    movsd   const_0_5_denom(%rip), %xmm7
    divsd   %xmm7, %xmm5                # (0.75 - Z) / 0.5
    movsd   const_zero(%rip), %xmm7
    maxsd   %xmm7, %xmm5
    movsd   const_one(%rip), %xmm7
    minsd   %xmm7, %xmm5
    maxsd   %xmm6, %xmm5                # f = max(a, ...)
.L_fl_done:
    movsd   %xmm5, 168(%rdi)            # store f_C at prim+168

    # --- Load primitive variables (7 doubles) ---
    movdqu  (%rsi), %xmm0
    movdqu  16(%rsi), %xmm1
    movdqu  32(%rsi), %xmm2
    movdqu  48(%rsi), %xmm3
    movdqa  %xmm0, (%rdi)
    movdqa  %xmm1, 16(%rdi)
    movdqa  %xmm2, 32(%rdi)
    movdqa  %xmm3, 48(%rdi)

    # --- Reconstruction for v = 0..6 ---
    movq    $0, %rcx                    # variable index v
    # Save cell bases and f_C to stack for loop
    movq    %r8, TMP_BASE(%rbp)
    movq    %r9, TMP_BASE+8(%rbp)
    movq    %rsi, TMP_BASE+16(%rbp)
    movq    %rdx, TMP_BASE+24(%rbp)
    movq    %r11, TMP_BASE+32(%rbp)
    movsd   168(%rdi), %xmm0
    movsd   %xmm0, TMP_BASE+40(%rbp)    # f_C

.L_recon_loop:
    # Reload cell bases
    movq    TMP_BASE(%rbp), %r8
    movq    TMP_BASE+8(%rbp), %r9
    movq    TMP_BASE+16(%rbp), %rsi
    movq    TMP_BASE+24(%rbp), %rdx
    movq    TMP_BASE+32(%rbp), %r11

    # Load q_{-2}..q_2 for variable v
    movsd   (%r8,%rcx,8), %xmm0         # q_{-2}
    movsd   (%r9,%rcx,8), %xmm1         # q_{-1}
    movsd   (%rsi,%rcx,8), %xmm2        # q_0
    movsd   (%rdx,%rcx,8), %xmm3        # q_1
    movsd   (%r11,%rcx,8), %xmm4        # q_2

    movsd   %xmm2, TMP_BASE+48(%rbp)    # save q_0

    # P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, TMP_BASE+56(%rbp)    # P1

    # P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1
    movsd   const_1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    xorpd   abs_mask(%rip), %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, TMP_BASE+64(%rbp)    # P2

    # P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    xorpd   abs_mask(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, TMP_BASE+72(%rbp)    # P3

    # M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0
    movsd   const_1_6(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    xorpd   abs_mask(%rip), %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, TMP_BASE+80(%rbp)    # M1

    # M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    xorpd   abs_mask(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, TMP_BASE+88(%rbp)    # M2

    # M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2
    movsd   const_11_6(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_7_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, TMP_BASE+96(%rbp)    # M3

    # beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6                # 2q_{-1}
    subsd   %xmm6, %xmm5                # q_{-2} - 2q_{-1}
    addsd   %xmm2, %xmm5                # + q_0 -> t1
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7                # 2q_{-1}
    addsd   %xmm7, %xmm7                # 4q_{-1}
    subsd   %xmm7, %xmm6                # q_{-2} - 4q_{-1}
    movsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7                # 2q_0
    addsd   %xmm2, %xmm7                # 3q_0
    addsd   %xmm7, %xmm6                # + 3q_0 -> t2
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    movsd   const_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   const_1_4(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, TMP_BASE+104(%rbp)   # beta1

    # beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6                # 2q_0
    subsd   %xmm6, %xmm5                # q_{-1} - 2q_0
    addsd   %xmm3, %xmm5                # + q_1 -> t1
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6                # q_{-1} - q_1 -> t2
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    movsd   const_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   const_1_4(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, TMP_BASE+112(%rbp)   # beta2

    # beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6                # 2q_1
    subsd   %xmm6, %xmm5                # q_0 - 2q_1
    addsd   %xmm4, %xmm5                # + q_2 -> t1
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6                # 2q_0
    addsd   %xmm2, %xmm6                # 3q_0
    movsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm7                # 2q_1
    addsd   %xmm7, %xmm7                # 4q_1
    subsd   %xmm7, %xmm6                # 3q_0 - 4q_1
    addsd   %xmm4, %xmm6                # + q_2 -> t2
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    movsd   const_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    movsd   const_1_4(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, TMP_BASE+120(%rbp)   # beta3

    # tau5 = |beta1 - beta3|
    movsd   TMP_BASE+104(%rbp), %xmm5
    subsd   %xmm7, %xmm5
    andpd   abs_mask(%rip), %xmm5
    movsd   %xmm5, TMP_BASE+128(%rbp)   # tau5

    # --- Compute omega+ and omega- ---
    # omega+_k = g+_k * (1 + tau5/(beta_k+eps)) / sum
    movsd   TMP_BASE+104(%rbp), %xmm5   # beta1
    movsd   TMP_BASE+112(%rbp), %xmm6   # beta2
    movsd   TMP_BASE+120(%rbp), %xmm7   # beta3
    movsd   const_1e_36(%rip), %xmm8
    addsd   %xmm8, %xmm5
    addsd   %xmm8, %xmm6
    addsd   %xmm8, %xmm7
    movsd   TMP_BASE+128(%rbp), %xmm8   # tau5
    movsd   %xmm8, %xmm9
    divsd   %xmm5, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10
    movsd   %xmm8, %xmm11
    divsd   %xmm7, %xmm11
    movsd   const_one(%rip), %xmm8
    addsd   %xmm8, %xmm9
    addsd   %xmm8, %xmm10
    addsd   %xmm8, %xmm11
    movsd   g_plus(%rip), %xmm5
    mulsd   %xmm9, %xmm5
    movsd   g_plus+8(%rip), %xmm6
    mulsd   %xmm10, %xmm6
    movsd   g_plus+16(%rip), %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm5, %xmm12
    addsd   %xmm6, %xmm12
    addsd   %xmm7, %xmm12               # sum_alpha+
    divsd   %xmm12, %xmm5               # omega+_0
    divsd   %xmm12, %xmm6               # omega+_1
    divsd   %xmm12, %xmm7               # omega+_2

    # omega- similarly
    movsd   TMP_BASE+104(%rbp), %xmm8   # beta1
    movsd   TMP_BASE+112(%rbp), %xmm9   # beta2
    movsd   TMP_BASE+120(%rbp), %xmm10  # beta3
    movsd   const_1e_36(%rip), %xmm11
    addsd   %xmm11, %xmm8
    addsd   %xmm11, %xmm9
    addsd   %xmm11, %xmm10
    movsd   TMP_BASE+128(%rbp), %xmm11  # tau5
    movsd   %xmm11, %xmm12
    divsd   %xmm8, %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm9, %xmm13
    movsd   %xmm11, %xmm14
    divsd   %xmm10, %xmm14
    movsd   const_one(%rip), %xmm11
    addsd   %xmm11, %xmm12
    addsd   %xmm11, %xmm13
    addsd   %xmm11, %xmm14
    movsd   g_minus(%rip), %xmm8
    mulsd   %xmm12, %xmm8
    movsd   g_minus+8(%rip), %xmm9
    mulsd   %xmm13, %xmm9
    movsd   g_minus+16(%rip), %xmm10
    mulsd   %xmm14, %xmm10
    movsd   %xmm8, %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11              # sum_alpha-
    divsd   %xmm11, %xmm8               # omega-_0
    divsd   %xmm11, %xmm9               # omega-_1
    divsd   %xmm11, %xmm10              # omega-_2

    # q+ = f_C * (omega+_0*P1 + omega+_1*P2 + omega+_2*P3) + (1-f_C)*q_0
    movsd   TMP_BASE+40(%rbp), %xmm11   # f_C
    movsd   TMP_BASE+48(%rbp), %xmm12   # q_0
    movsd   const_one(%rip), %xmm13
    subsd   %xmm11, %xmm13              # 1-f_C
    movsd   TMP_BASE+56(%rbp), %xmm14   # P1
    movsd   TMP_BASE+64(%rbp), %xmm15   # P2
    movsd   TMP_BASE+72(%rbp), %xmm0    # P3
    mulsd   %xmm5, %xmm14               # omega+_0 * P1
    mulsd   %xmm6, %xmm15               # omega+_1 * P2
    mulsd   %xmm7, %xmm0                # omega+_2 * P3
    addsd   %xmm15, %xmm14
    addsd   %xmm0, %xmm14
    mulsd   %xmm11, %xmm14              # f_C * sum
    mulsd   %xmm13, %xmm12              # (1-f_C)*q_0
    addsd   %xmm12, %xmm14              # q+
    movsd   %xmm14, 56(%rdi,%rcx,8)     # store q+_C[v]

    # q- = f_C * (omega-_0*M1 + omega-_1*M2 + omega-_2*M3) + (1-f_C)*q_0
    movsd   TMP_BASE+80(%rbp), %xmm14   # M1
    movsd   TMP_BASE+88(%rbp), %xmm15   # M2
    movsd   TMP_BASE+96(%rbp), %xmm0    # M3
    mulsd   %xmm8, %xmm14               # omega-_0 * M1
    mulsd   %xmm9, %xmm15               # omega-_1 * M2
    mulsd   %xmm10, %xmm0               # omega-_2 * M3
    addsd   %xmm15, %xmm14
    addsd   %xmm0, %xmm14
    mulsd   %xmm11, %xmm14              # f_C * sum
    movsd   TMP_BASE+48(%rbp), %xmm12   # q_0
    mulsd   %xmm13, %xmm12              # (1-f_C)*q_0
    addsd   %xmm12, %xmm14              # q-
    movsd   %xmm14, 112(%rdi,%rcx,8)    # store q-_C[v]

    # Check (q+ - q_0)*(q_0 - q-) <= 0
    movsd   56(%rdi,%rcx,8), %xmm5      # q+
    movsd   112(%rdi,%rcx,8), %xmm6     # q-
    movsd   TMP_BASE+48(%rbp), %xmm7    # q_0
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8                # q+ - q_0
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9                # q_0 - q-
    mulsd   %xmm9, %xmm8
    ucomisd const_zero(%rip), %xmm8
    jg      .L_no_flat_v
    movsd   %xmm7, 56(%rdi,%rcx,8)      # set both to q_0
    movsd   %xmm7, 112(%rdi,%rcx,8)
.L_no_flat_v:

    incq    %rcx
    cmpq    $7, %rcx
    jne     .L_recon_loop

    ret

# ================================================================
# Main face loop
# ================================================================
    # Compute initial cells A=-1, B=0
    movq    $-1, %rax
    leaq    CELL_A_PRIM(%rbp), %rdi
    call    compute_cell
    movq    $0, %rax
    leaq    CELL_B_PRIM(%rbp), %rdi
    call    compute_cell

.L_face_loop:
    cmpq    %r12, %r10
    jg      .L_face_done

    testq   %r10, %r10
    jz      .L_first_face_done

    # Shift B -> A (176 bytes = 11 xmm registers)
    movdqu  CELL_B_PRIM(%rbp), %xmm0
    movdqu  CELL_B_PRIM+16(%rbp), %xmm1
    movdqu  CELL_B_PRIM+32(%rbp), %xmm2
    movdqu  CELL_B_PRIM+48(%rbp), %xmm3
    movdqu  CELL_B_PRIM+64(%rbp), %xmm4
    movdqu  CELL_B_PRIM+80(%rbp), %xmm5
    movdqu  CELL_B_PRIM+96(%rbp), %xmm6
    movdqu  CELL_B_PRIM+112(%rbp), %xmm7
    movdqu  CELL_B_PRIM+128(%rbp), %xmm8
    movdqu  CELL_B_PRIM+144(%rbp), %xmm9
    movdqu  CELL_B_PRIM+160(%rbp), %xmm10
    movdqa  %xmm0, CELL_A_PRIM(%rbp)
    movdqa  %xmm1, CELL_A_PRIM+16(%rbp)
    movdqa  %xmm2, CELL_A_PRIM+32(%rbp)
    movdqa  %xmm3, CELL_A_PRIM+48(%rbp)
    movdqa  %xmm4, CELL_A_PRIM+64(%rbp)
    movdqa  %xmm5, CELL_A_PRIM+80(%rbp)
    movdqa  %xmm6, CELL_A_PRIM+96(%rbp)
    movdqa  %xmm7, CELL_A_PRIM+112(%rbp)
    movdqa  %xmm8, CELL_A_PRIM+128(%rbp)
    movdqa  %xmm9, CELL_A_PRIM+144(%rbp)
    movdqa  %xmm10, CELL_A_PRIM+160(%rbp)

    # Compute new B = f
    movq    %r10, %rax
    leaq    CELL_B_PRIM(%rbp), %rdi
    call    compute_cell

.L_first_face_done:
    # V_L = qplus_A, V_R = qminus_B
    movdqu  CELL_A_QPLUS(%rbp), %xmm0
    movdqu  CELL_A_QPLUS+16(%rbp), %xmm1
    movdqu  CELL_A_QPLUS+32(%rbp), %xmm2
    movdqu  CELL_A_QPLUS+48(%rbp), %xmm3
    movdqa  %xmm0, V_L(%rbp)
    movdqa  %xmm1, V_L+16(%rbp)
    movdqa  %xmm2, V_L+32(%rbp)
    movdqa  %xmm3, V_L+48(%rbp)

    movdqu  CELL_B_QMINUS(%rbp), %xmm0
    movdqu  CELL_B_QMINUS+16(%rbp), %xmm1
    movdqu  CELL_B_QMINUS+32(%rbp), %xmm2
    movdqu  CELL_B_QMINUS+48(%rbp), %xmm3
    movdqa  %xmm0, V_R(%rbp)
    movdqa  %xmm1, V_R+16(%rbp)
    movdqa  %xmm2, V_R+32(%rbp)
    movdqa  %xmm3, V_R+48(%rbp)

    # Floors for density and pressure
    movsd   -64(%rbp), %xmm0            # smalldens
    movsd   -72(%rbp), %xmm1            # smallpres
    movsd   V_L(%rbp), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, V_L(%rbp)
    movsd   V_L+32(%rbp), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, V_L+32(%rbp)
    movsd   V_R(%rbp), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, V_R(%rbp)
    movsd   V_R+32(%rbp), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, V_R+32(%rbp)

    # Shock flag H = shock[f] || shock[f+1] (shock indexed by cell+1)
    movq    %r10, %rax
    movq    (%r14,%rax,8), %rcx         # shock[f] for cell f-1
    movq    8(%r14,%rax,8), %rdx        # shock[f+1] for cell f
    testq   %rcx, %rcx
    jne     .L_H_true
    testq   %rdx, %rdx
    jne     .L_H_true
    movq    $0, TMP_BASE(%rbp)          # H = 0
    jmp     .L_H_done
.L_H_true:
    movq    $1, TMP_BASE(%rbp)          # H = 1
.L_H_done:

    # ================================================================
    # Riemann solver (HLLC)
    # ================================================================
    # Load V_L, V_R
    movsd   V_L(%rbp), %xmm0            # rho_L
    movsd   V_L+8(%rbp), %xmm1          # u_L
    movsd   V_L+16(%rbp), %xmm2         # v_L
    movsd   V_L+24(%rbp), %xmm3         # w_L
    movsd   V_L+32(%rbp), %xmm4         # p_L
    movsd   V_L+40(%rbp), %xmm5         # gamma_L
    movsd   V_L+48(%rbp), %xmm6         # eps_L

    movsd   V_R(%rbp), %xmm7            # rho_R
    movsd   V_R+8(%rbp), %xmm8          # u_R
    movsd   V_R+16(%rbp), %xmm9         # v_R
    movsd   V_R+24(%rbp), %xmm10        # w_R
    movsd   V_R+32(%rbp), %xmm11        # p_R
    movsd   V_R+40(%rbp), %xmm12        # gamma_R
    movsd   V_R+48(%rbp), %xmm13        # eps_R

    # Tiny check
    movsd   -56(%rbp), %xmm14           # tiny
    movsd   const_zero(%rip), %xmm15
    ucomisd %xmm15, %xmm0
    jbe     .L_tiny_flux
    ucomisd %xmm14, %xmm0
    jb      .L_tiny_flux
    ucomisd %xmm15, %xmm4
    jbe     .L_tiny_flux
    ucomisd %xmm14, %xmm4
    jb      .L_tiny_flux
    ucomisd %xmm15, %xmm7
    jbe     .L_tiny_flux
    ucomisd %xmm14, %xmm7
    jb      .L_tiny_flux
    ucomisd %xmm15, %xmm11
    jbe     .L_tiny_flux
    ucomisd %xmm14, %xmm11
    jb      .L_tiny_flux

    # Sound speeds
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14              # c_L
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15              # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm5
    subsd   %xmm14, %xmm5               # u_L - c_L
    movsd   %xmm8, %xmm6
    subsd   %xmm15, %xmm6               # u_R - c_R
    minsd   %xmm6, %xmm5                # S_L
    movsd   %xmm1, %xmm6
    addsd   %xmm14, %xmm6               # u_L + c_L
    movsd   %xmm8, %xmm7
    addsd   %xmm15, %xmm7               # u_R + c_R
    maxsd   %xmm7, %xmm6                # S_R

    # Consumed: xmm5=S_L, xmm6=S_R. Need to preserve.
    movsd   %xmm5, TMP_BASE+16(%rbp)    # S_L
    movsd   %xmm6, TMP_BASE+24(%rbp)    # S_R

    # E_s = 0.5*rho*(u^2+v^2+w^2) + eps
    # Left
    movsd   %xmm1, %xmm7
    mulsd   %xmm7, %xmm7                # u_L^2
    movsd   %xmm2, %xmm8
    mulsd   %xmm8, %xmm8                # v_L^2
    movsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9                # w_L^2
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7                # |u|^2
    mulsd   %xmm0, %xmm7                # rho*|u|^2
    mulsd   const_half(%rip), %xmm7
    addsd   %xmm6, %xmm7                # E_L
    # U_L = (rho, rho*u, rho*v, rho*w, E)
    movsd   %xmm0, TMP_BASE+32(%rbp)    # rho_L
    movsd   %xmm1, %xmm8
    mulsd   %xmm0, %xmm8
    movsd   %xmm8, TMP_BASE+40(%rbp)    # rho_L*u_L
    movsd   %xmm2, %xmm8
    mulsd   %xmm0, %xmm8
    movsd   %xmm8, TMP_BASE+48(%rbp)    # rho_L*v_L
    movsd   %xmm3, %xmm8
    mulsd   %xmm0, %xmm8
    movsd   %xmm8, TMP_BASE+56(%rbp)    # rho_L*w_L
    movsd   %xmm7, TMP_BASE+64(%rbp)    # E_L
    # F_L = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd   %xmm8, %xmm9                # rho_L*u_L
    movsd   %xmm9, TMP_BASE+72(%rbp)    # F_L[0]
    movsd   %xmm1, %xmm10
    mulsd   %xmm9, %xmm10
    addsd   %xmm4, %xmm10
    movsd   %xmm10, TMP_BASE+80(%rbp)   # F_L[1]
    movsd   %xmm2, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, TMP_BASE+88(%rbp)   # F_L[2]
    movsd   %xmm3, %xmm10
    mulsd   %xmm9, %xmm10
    movsd   %xmm10, TMP_BASE+96(%rbp)   # F_L[3]
    movsd   %xmm7, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm1, %xmm10
    movsd   %xmm10, TMP_BASE+104(%rbp)  # F_L[4]

    # Right - reload V_R components
    movsd   V_R(%rbp), %xmm0            # rho_R
    movsd   V_R+8(%rbp), %xmm1          # u_R
    movsd   V_R+16(%rbp), %xmm2         # v_R
    movsd   V_R+24(%rbp), %xmm3         # w_R
    movsd   V_R+32(%rbp), %xmm4         # p_R
    movsd   V_R+48(%rbp), %xmm5         # eps_R

    movsd   %xmm1, %xmm6
    mulsd   %xmm6, %xmm6                # u_R^2
    movsd   %xmm2, %xmm7
    mulsd   %xmm7, %xmm7                # v_R^2
    movsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8                # w_R^2
    addsd   %xmm7, %xmm6
    addsd   %xmm8, %xmm6                # |u|^2
    mulsd   %xmm0, %xmm6                # rho_R*|u|^2
    mulsd   const_half(%rip), %xmm6
    addsd   %xmm5, %xmm6                # E_R
    # U_R
    movsd   %xmm0, TMP_BASE+112(%rbp)   # rho_R
    movsd   %xmm1, %xmm7
    mulsd   %xmm0, %xmm7
    movsd   %xmm7, TMP_BASE+120(%rbp)   # rho_R*u_R
    movsd   %xmm2, %xmm7
    mulsd   %xmm0, %xmm7
    movsd   %xmm7, TMP_BASE+128(%rbp)   # rho_R*v_R
    movsd   %xmm3, %xmm7
    mulsd   %xmm0, %xmm7
    movsd   %xmm7, TMP_BASE+136(%rbp)   # rho_R*w_R
    movsd   %xmm6, TMP_BASE+144(%rbp)   # E_R
    # F_R
    movsd   %xmm7, %xmm8                # rho_R*u_R
    movsd   %xmm8, TMP_BASE+152(%rbp)   # F_R[0]
    movsd   %xmm1, %xmm7
    mulsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, TMP_BASE+160(%rbp)   # F_R[1]
    movsd   %xmm2, %xmm7
    mulsd   %xmm8, %xmm7
    movsd   %xmm7, TMP_BASE+168(%rbp)   # F_R[2]
    movsd   %xmm3, %xmm7
    mulsd   %xmm8, %xmm7
    movsd   %xmm7, TMP_BASE+176(%rbp)   # F_R[3]
    movsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, TMP_BASE+184(%rbp)   # F_R[4]

    # q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / (rho_R*(S_R - u_R) - rho_L*(S_L - u_L))
    movsd   TMP_BASE+40(%rbp), %xmm0    # rho_L*u_L
    movsd   TMP_BASE+120(%rbp), %xmm1   # rho_R*u_R
    movsd   TMP_BASE+16(%rbp), %xmm2    # S_L
    movsd   TMP_BASE+24(%rbp), %xmm3    # S_R
    movsd   V_L+8(%rbp), %xmm4          # u_L
    movsd   V_R+8(%rbp), %xmm5          # u_R
    movsd   V_L+32(%rbp), %xmm6         # p_L
    movsd   V_R+32(%rbp), %xmm7         # p_R
    movsd   TMP_BASE+32(%rbp), %xmm8    # rho_L
    movsd   TMP_BASE+112(%rbp), %xmm9   # rho_R

    movsd   %xmm3, %xmm10               # S_R
    subsd   %xmm5, %xmm10               # S_R - u_R
    movsd   %xmm2, %xmm11               # S_L
    subsd   %xmm4, %xmm11               # S_L - u_L

    movsd   %xmm1, %xmm12               # rho_R*u_R
    mulsd   %xmm10, %xmm12              # rho_R*u_R*(S_R - u_R)
    movsd   %xmm0, %xmm13               # rho_L*u_L
    mulsd   %xmm11, %xmm13              # rho_L*u_L*(S_L - u_L)
    subsd   %xmm13, %xmm12
    addsd   %xmm6, %xmm12
    subsd   %xmm7, %xmm12               # numerator

    movsd   %xmm9, %xmm13               # rho_R
    mulsd   %xmm10, %xmm13              # rho_R*(S_R - u_R)
    movsd   %xmm8, %xmm14               # rho_L
    mulsd   %xmm11, %xmm14              # rho_L*(S_L - u_L)
    subsd   %xmm14, %xmm13              # denominator

    divsd   %xmm13, %xmm12              # q* in xmm12

    # p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L
    movsd   %xmm11, %xmm13              # S_L - u_L
    movsd   %xmm12, %xmm14              # q*
    subsd   %xmm4, %xmm14               # q* - u_L
    mulsd   %xmm8, %xmm13               # rho_L * (S_L - u_L)
    mulsd   %xmm14, %xmm13              # * (q* - u_L)
    addsd   %xmm6, %xmm13               # + p_L -> p* in xmm13

    # U*_L
    movsd   %xmm2, %xmm14               # S_L
    subsd   %xmm12, %xmm14              # D_L = S_L - q*
    movsd   %xmm11, %xmm15              # N_L = S_L - u_L
    movsd   %xmm8, %xmm0                # rho_L
    mulsd   %xmm15, %xmm0
    divsd   %xmm14, %xmm0               # rho*_L
    movsd   %xmm0, TMP_BASE+192(%rbp)   # U*_L[0]
    movsd   %xmm0, %xmm1
    mulsd   %xmm12, %xmm1               # rho*_L * q*
    movsd   %xmm1, TMP_BASE+200(%rbp)   # U*_L[1]
    movsd   TMP_BASE+48(%rbp), %xmm1    # rho_L*v_L
    mulsd   %xmm15, %xmm1
    divsd   %xmm14, %xmm1
    movsd   %xmm1, TMP_BASE+208(%rbp)   # U*_L[2]
    movsd   TMP_BASE+56(%rbp), %xmm1    # rho_L*w_L
    mulsd   %xmm15, %xmm1
    divsd   %xmm14, %xmm1
    movsd   %xmm1, TMP_BASE+216(%rbp)   # U*_L[3]
    # Energy: (E_L*N_L + p* q* - p_L*u_L)/D_L
    movsd   TMP_BASE+64(%rbp), %xmm1    # E_L
    mulsd   %xmm15, %xmm1
    movsd   %xmm13, %xmm2               # p*
    mulsd   %xmm12, %xmm2               # p* * q*
    addsd   %xmm2, %xmm1
    movsd   %xmm6, %xmm2                # p_L
    mulsd   %xmm4, %xmm2                # p_L * u_L
    subsd   %xmm2, %xmm1
    divsd   %xmm14, %xmm1
    movsd   %xmm1, TMP_BASE+224(%rbp)   # U*_L[4]

    # U*_R
    movsd   %xmm3, %xmm14               # S_R
    subsd   %xmm12, %xmm14              # D_R = S_R - q*
    movsd   %xmm10, %xmm15              # N_R = S_R - u_R
    movsd   %xmm9, %xmm0                # rho_R
    mulsd   %xmm15, %xmm0
    divsd   %xmm14, %xmm0               # rho*_R
    movsd   %xmm0, TMP_BASE+232(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   %xmm12, %xmm1
    movsd   %xmm1, TMP_BASE+240(%rbp)
    movsd   TMP_BASE+128(%rbp), %xmm1   # rho_R*v_R
    mulsd   %xmm15, %xmm1
    divsd   %xmm14, %xmm1
    movsd   %xmm1, TMP_BASE+248(%rbp)
    movsd   TMP_BASE+136(%rbp), %xmm1   # rho_R*w_R
    mulsd   %xmm15, %xmm1
    divsd   %xmm14, %xmm1
    movsd   %xmm1, TMP_BASE+256(%rbp)
    movsd   TMP_BASE+144(%rbp), %xmm1   # E_R
    mulsd   %xmm15, %xmm1
    movsd   %xmm13, %xmm2               # p*
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm7, %xmm2                # p_R
    mulsd   %xmm5, %xmm2                # p_R * u_R
    subsd   %xmm2, %xmm1
    divsd   %xmm14, %xmm1
    movsd   %xmm1, TMP_BASE+264(%rbp)

    # Compute F^R
    movsd   TMP_BASE+16(%rbp), %xmm5    # S_L
    movsd   TMP_BASE+24(%rbp), %xmm6    # S_R
    movsd   %xmm12, %xmm7               # q*
    ucomisd   const_zero(%rip), %xmm5   # S_L >= 0 ?
    jnb       .L_use_FL
    ucomisd   const_zero(%rip), %xmm7   # q* >= 0 ?
    jnb       .L_use_FL_SL
    ucomisd   const_zero(%rip), %xmm6   # S_R >= 0 ?
    jnb       .L_use_FR_SR
    # F_R
    movdqu  TMP_BASE+152(%rbp), %xmm0
    movdqu  TMP_BASE+168(%rbp), %xmm1
    movdqu  TMP_BASE+184(%rbp), %xmm2
    movdqa  %xmm0, F_R(%rbp)
    movdqa  %xmm1, F_R+16(%rbp)
    movdqa  %xmm2, F_R+32(%rbp)
    jmp       .L_F_done
.L_use_FL_SL:
    # F_L + S_L (U*_L - U_L)
    movsd   TMP_BASE+72(%rbp), %xmm0
    movsd   TMP_BASE+192(%rbp), %xmm1
    movsd   TMP_BASE+32(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R(%rbp)
    movsd   TMP_BASE+80(%rbp), %xmm0
    movsd   TMP_BASE+200(%rbp), %xmm1
    movsd   TMP_BASE+40(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+8(%rbp)
    movsd   TMP_BASE+88(%rbp), %xmm0
    movsd   TMP_BASE+208(%rbp), %xmm1
    movsd   TMP_BASE+48(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+16(%rbp)
    movsd   TMP_BASE+96(%rbp), %xmm0
    movsd   TMP_BASE+216(%rbp), %xmm1
    movsd   TMP_BASE+56(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+24(%rbp)
    movsd   TMP_BASE+104(%rbp), %xmm0
    movsd   TMP_BASE+224(%rbp), %xmm1
    movsd   TMP_BASE+64(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+32(%rbp)
    jmp       .L_F_done
.L_use_FR_SR:
    # F_R + S_R (U*_R - U_R)
    movsd   TMP_BASE+152(%rbp), %xmm0
    movsd   TMP_BASE+232(%rbp), %xmm1
    movsd   TMP_BASE+112(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R(%rbp)
    movsd   TMP_BASE+160(%rbp), %xmm0
    movsd   TMP_BASE+240(%rbp), %xmm1
    movsd   TMP_BASE+120(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+8(%rbp)
    movsd   TMP_BASE+168(%rbp), %xmm0
    movsd   TMP_BASE+248(%rbp), %xmm1
    movsd   TMP_BASE+128(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+16(%rbp)
    movsd   TMP_BASE+176(%rbp), %xmm0
    movsd   TMP_BASE+256(%rbp), %xmm1
    movsd   TMP_BASE+136(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+24(%rbp)
    movsd   TMP_BASE+184(%rbp), %xmm0
    movsd   TMP_BASE+264(%rbp), %xmm1
    movsd   TMP_BASE+144(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, F_R+32(%rbp)
    jmp       .L_F_done
.L_use_FL:
    # F_L
    movdqu  TMP_BASE+72(%rbp), %xmm0
    movdqu  TMP_BASE+88(%rbp), %xmm1
    movdqu  TMP_BASE+104(%rbp), %xmm2
    movdqa  %xmm0, F_R(%rbp)
    movdqa  %xmm1, F_R+16(%rbp)
    movdqa  %xmm2, F_R+32(%rbp)
.L_F_done:

    # Hybrid flux
    testq   %r15, %r15                  # hybrid != 0 ?
    jz        .L_no_hybrid
    movq    TMP_BASE(%rbp), %rax        # H
    testq   %rax, %rax
    jz        .L_no_hybrid

    movsd   TMP_BASE+16(%rbp), %xmm5    # S_L
    movsd   TMP_BASE+24(%rbp), %xmm6    # S_R
    ucomisd   const_zero(%rip), %xmm5   # S_L > 0 ?
    ja        .L_hyb_FL
    ucomisd   const_zero(%rip), %xmm6   # S_R < 0 ?
    jb        .L_hyb_FR
    # (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd   %xmm5, %xmm7
    movsd   %xmm6, %xmm8
    movsd   %xmm8, %xmm9
    subsd   %xmm7, %xmm9                # S_R - S_L
    movsd   %xmm7, %xmm10
    mulsd   %xmm8, %xmm10               # S_R * S_L
    # mass
    movsd   TMP_BASE+72(%rbp), %xmm0    # F_L[0]
    movsd   TMP_BASE+152(%rbp), %xmm1   # F_R[0]
    movsd   TMP_BASE+32(%rbp), %xmm2    # U_L[0]
    movsd   TMP_BASE+112(%rbp), %xmm3   # U_R[0]
    mulsd   %xmm8, %xmm0
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm3                # U_R - U_L
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, F_R(%rbp)
    # x-momentum
    movsd   TMP_BASE+80(%rbp), %xmm0
    movsd   TMP_BASE+160(%rbp), %xmm1
    movsd   TMP_BASE+40(%rbp), %xmm2
    movsd   TMP_BASE+120(%rbp), %xmm3
    mulsd   %xmm8, %xmm0
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, F_R+8(%rbp)
    # y-momentum
    movsd   TMP_BASE+88(%rbp), %xmm0
    movsd   TMP_BASE+168(%rbp), %xmm1
    movsd   TMP_BASE+48(%rbp), %xmm2
    movsd   TMP_BASE+128(%rbp), %xmm3
    mulsd   %xmm8, %xmm0
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, F_R+16(%rbp)
    # z-momentum
    movsd   TMP_BASE+96(%rbp), %xmm0
    movsd   TMP_BASE+176(%rbp), %xmm1
    movsd   TMP_BASE+56(%rbp), %xmm2
    movsd   TMP_BASE+136(%rbp), %xmm3
    mulsd   %xmm8, %xmm0
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, F_R+24(%rbp)
    # energy
    movsd   TMP_BASE+104(%rbp), %xmm0
    movsd   TMP_BASE+184(%rbp), %xmm1
    movsd   TMP_BASE+64(%rbp), %xmm2
    movsd   TMP_BASE+144(%rbp), %xmm3
    mulsd   %xmm8, %xmm0
    mulsd   %xmm7, %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, F_R+32(%rbp)
    jmp       .L_no_hybrid
.L_hyb_FL:
    movdqu  TMP_BASE+72(%rbp), %xmm0
    movdqu  TMP_BASE+88(%rbp), %xmm1
    movdqu  TMP_BASE+104(%rbp), %xmm2
    movdqa  %xmm0, F_R(%rbp)
    movdqa  %xmm1, F_R+16(%rbp)
    movdqa  %xmm2, F_R+32(%rbp)
    jmp       .L_no_hybrid
.L_hyb_FR:
    movdqu  TMP_BASE+152(%rbp), %xmm0
    movdqu  TMP_BASE+168(%rbp), %xmm1
    movdqu  TMP_BASE+184(%rbp), %xmm2
    movdqa  %xmm0, F_R(%rbp)
    movdqa  %xmm1, F_R+16(%rbp)
    movdqa  %xmm2, F_R+32(%rbp)
.L_no_hybrid:

    # ================================================================
    # Artificial viscosity
    # ================================================================
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   CELL_A_PRIM+8(%rbp), %xmm0  # u_A
    movsd   CELL_B_PRIM+8(%rbp), %xmm1  # u_B
    subsd   %xmm1, %xmm0
    movsd   const_zero(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   -80(%rbp), %xmm1            # cvisc
    mulsd   %xmm1, %xmm0                # nu

    # W_A = (rho_A, rho_A*u_A, E^v_A)
    movsd   CELL_A_PRIM(%rbp), %xmm1    # rho_A
    movsd   CELL_A_PRIM+8(%rbp), %xmm2  # u_A
    movsd   CELL_A_PRIM+16(%rbp), %xmm3 # v_A
    movsd   CELL_A_PRIM+24(%rbp), %xmm4 # w_A
    movsd   CELL_A_PRIM+48(%rbp), %xmm5 # eps_A
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   %xmm1, %xmm2
    mulsd   const_half(%rip), %xmm2
    addsd   %xmm5, %xmm2                # E^v_A
    movsd   %xmm1, %xmm3
    mulsd   CELL_A_PRIM+8(%rbp), %xmm3  # rho_A*u_A
    movsd   %xmm1, W_A(%rbp)
    movsd   %xmm3, W_A+8(%rbp)
    movsd   %xmm2, W_A+16(%rbp)

    # W_B
    movsd   CELL_B_PRIM(%rbp), %xmm1    # rho_B
    movsd   CELL_B_PRIM+8(%rbp), %xmm4  # u_B
    movsd   CELL_B_PRIM+16(%rbp), %xmm5 # v_B
    movsd   CELL_B_PRIM+24(%rbp), %xmm6 # w_B
    movsd   CELL_B_PRIM+48(%rbp), %xmm7 # eps_B
    mulsd   %xmm4, %xmm4
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    mulsd   %xmm1, %xmm4
    mulsd   const_half(%rip), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm7, %xmm4                # E^v_B
    movsd   %xmm1, %xmm5
    mulsd   CELL_B_PRIM+8(%rbp), %xmm5  # rho_B*u_B
    movsd   %xmm1, W_B(%rbp)
    movsd   %xmm5, W_B+8(%rbp)
    movsd   %xmm4, W_B+16(%rbp)

    # F^v = F^R + nu * (W_A - W_B)  (only mass, x-momentum, energy)
    movsd   F_R(%rbp), %xmm1
    movsd   F_R+8(%rbp), %xmm2
    movsd   F_R+16(%rbp), %xmm3
    movsd   F_R+24(%rbp), %xmm4
    movsd   F_R+32(%rbp), %xmm5

    # mass
    movsd   W_A(%rbp), %xmm6
    subsd   W_B(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm1
    # x-momentum
    movsd   W_A+8(%rbp), %xmm6
    subsd   W_B+8(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm2
    # y-momentum: unchanged
    # z-momentum: unchanged
    # energy
    movsd   W_A+16(%rbp), %xmm6
    subsd   W_B+16(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm5

    movsd   %xmm1, F_R(%rbp)
    movsd   %xmm2, F_R+8(%rbp)
    movsd   %xmm3, F_R+16(%rbp)
    movsd   %xmm4, F_R+24(%rbp)
    movsd   %xmm5, F_R+32(%rbp)

    # Store flux to flux[5*f + v]
    movq    %r10, %rax
    imulq   $40, %rax                   # 5*8 bytes per face
    addq    %rbx, %rax
    movdqu  F_R(%rbp), %xmm0
    movdqu  F_R+16(%rbp), %xmm1
    movdqu  F_R+32(%rbp), %xmm2
    movdqa  %xmm0, (%rax)
    movdqa  %xmm1, 16(%rax)
    movdqa  %xmm2, 32(%rax)

    incq    %r10
    jmp     .L_face_loop

.L_tiny_flux:
    # F^R = 0
    movdqa  const_zero(%rip), %xmm0
    movdqa  %xmm0, F_R(%rbp)
    movdqa  %xmm0, F_R+16(%rbp)
    movdqa  %xmm0, F_R+32(%rbp)
    jmp     .L_no_hybrid

.L_face_done:
    addq    $1536, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
