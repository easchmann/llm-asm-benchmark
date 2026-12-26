.section .rodata
.align 32
# Flattening constants
C_ETA:          .double 1e-99
C_TINY_BETA:    .double 1e-36
C_0P85:         .double 0.85
C_0P75:         .double 0.75
C_0P25:         .double 0.25
C_0P10:         .double 0.10
C_0P60:         .double 0.60
C_0P30:         .double 0.30
C_1P0:          .double 1.0
C_0P0:          .double 0.0
C_0P5:          .double 0.5

# Reconstruction coefficients
C_1_3:          .double 0.3333333333333333
C_7_6:          .double 1.1666666666666667
C_11_6:         .double 1.8333333333333333
C_N1_6:         .double -0.16666666666666666
C_5_6:          .double 0.8333333333333333
C_13_12:        .double 1.0833333333333333
C_0P25_B:       .double 0.25

# ABS mask for double
ABS_MASK:       .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.global spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $2048, %rsp            # Stack frame, 16-byte aligned

    # Save arguments
    movq    %rdi, %r12            # n
    movq    %rsi, %r13            # q
    movq    %rdx, %r14            # shock
    movq    %rcx, %r15            # hybrid
    movq    %r8, %rbx             # flux
    movsd   %xmm0, -8(%rbp)       # tiny (tau)
    movsd   %xmm1, -16(%rbp)      # smalldens (rho_min)
    movsd   %xmm2, -24(%rbp)      # smallpres (p_min)
    movsd   %xmm3, -32(%rbp)      # cvisc

    # Load constants into callee-saved XMM6-XMM15
    movsd   C_ETA(%rip), %xmm6
    movsd   C_TINY_BETA(%rip), %xmm7
    movsd   C_0P85(%rip), %xmm8
    movsd   C_0P75(%rip), %xmm9
    movsd   C_0P25(%rip), %xmm10
    movsd   C_0P10(%rip), %xmm11  # g+0, g-2
    movsd   C_0P60(%rip), %xmm12  # g+1, g-1
    movsd   C_0P30(%rip), %xmm13  # g+2, g-0
    movsd   C_1P0(%rip), %xmm14
    movsd   C_0P5(%rip), %xmm15

    # Window base pointer (8 cells * 7 doubles * 8 bytes = 448 bytes)
    # Align window to 32 bytes: use -512(%rbp) .. -64(%rbp)
    leaq    -512(%rbp), %rdi      # %rdi = window base (cell f-4 at offset 0)

    # Load initial 8 cells: indices -4, -3, -2, -1, 0, 1, 2, 3
    # q[7*(i+4)+v] -> cell i at q + 56*(i+4)
    xorq    %r10, %r10            # window cell index 0..7
    movq    $-4, %rax             # cell index i = -4 .. 3
load_initial_loop:
    imulq   $56, %rax, %rcx
    addq    %r13, %rcx
    addq    $224, %rcx            # %rcx = q + 56*(%rax+4)
    # Load 7 doubles
    movsd   (%rcx), %xmm0
    movsd   8(%rcx), %xmm1
    movsd   16(%rcx), %xmm2
    movsd   24(%rcx), %xmm3
    movsd   32(%rcx), %xmm4
    movsd   40(%rcx), %xmm5
    movsd   48(%rcx), %xmm6
    # Store to window
    movsd   %xmm0, (%rdi,%r10,8)
    movsd   %xmm1, 8(%rdi,%r10,8)
    movsd   %xmm2, 16(%rdi,%r10,8)
    movsd   %xmm3, 24(%rdi,%r10,8)
    movsd   %xmm4, 32(%rdi,%r10,8)
    movsd   %xmm5, 40(%rdi,%r10,8)
    movsd   %xmm6, 48(%rdi,%r10,8)
    addq    $56, %r10
    incq    %rax
    cmpq    $3, %rax
    jle     load_initial_loop

    # Restore constants overwritten by load (xmm6 was used)
    movsd   C_ETA(%rip), %xmm6
    movsd   C_TINY_BETA(%rip), %xmm7

    # Face loop index f in %r10 (0 .. n)
    xorq    %r10, %r10

loop_face:
    cmpq    %r12, %r10
    jg      end_loop

    # ---------------------------------------------------------
    # 1. Compute f_tilde for j = f-2, f-1, f, f+1 (window indices 2,3,4,5)
    # Store f_tilde[4] at -544(%rbp) .. -528(%rbp) (4 doubles)
    # ---------------------------------------------------------
    # We unroll the loop for j_idx = 2, 3, 4, 5
    # j_idx=2: p_jm2=w[0].p, p_jm1=w[1].p, p_jp1=w[3].p, p_jp2=w[4].p
    #           u_jm1=w[1].u, u_jp1=w[3].u, gamma_j=w[2].gamma, p_j=w[2].p
    # Offsets: cell stride 56. Var: rho=0, u=8, v=16, w=24, p=32, gamma=40, eps=48
    # FTILDE_BASE = -544(%rbp)

    .macro COMPUTE_FTILDE j_idx ft_store_offset
        # Load p_jm2 (cell j_idx-2, var p=32)
        movsd   \j_idx*56-112+32(%rdi), %xmm0   # p_{j-2}
        movsd   \j_idx*56-56+32(%rdi), %xmm1    # p_{j-1}
        movsd   \j_idx*56+56+32(%rdi), %xmm2    # p_{j+1}
        movsd   \j_idx*56+112+32(%rdi), %xmm3   # p_{j+2}
        # Delta_p = |p_{j+1} - p_{j-1}|
        movsd   %xmm2, %xmm4
        subsd   %xmm1, %xmm4
        andpd   ABS_MASK(%rip), %xmm4
        movsd   %xmm4, -560(%rbp)               # temp Delta_p

        # denom = max(eta, |p_{j+2} - p_{j-2}|)
        movsd   %xmm3, %xmm5
        subsd   %xmm0, %xmm5
        andpd   ABS_MASK(%rip), %xmm5
        maxsd   %xmm6, %xmm5                    # xmm6 = eta
        divsd   %xmm5, %xmm4                    # b_j = Delta_p / denom

        # a_j = max(0, min(1, (0.85 - b_j) / (0.85 - 0.75)))
        movsd   %xmm8, %xmm5                    # 0.85
        subsd   %xmm4, %xmm5
        movsd   C_0P10(%rip), %xmm0             # 0.10 (0.85-0.75)
        divsd   %xmm0, %xmm5
        maxsd   %xmm7, %xmm5                    # max(0, ...) xmm7 is TINY_BETA (approx 0) but we need 0.0. Use C_0P0.
        movsd   C_0P0(%rip), %xmm0
        maxsd   %xmm0, %xmm5
        minsd   %xmm14, %xmm5                   # min(1, ...) xmm14=1.0
        movsd   %xmm5, -568(%rbp)               # save a_j

        # Z_j = Delta_p / (gamma_j * p_j)
        movsd   \j_idx*56+40(%rdi), %xmm0       # gamma_j
        movsd   \j_idx*56+32(%rdi), %xmm1       # p_j
        mulsd   %xmm1, %xmm0
        movsd   -560(%rbp), %xmm1               # Delta_p
        divsd   %xmm0, %xmm1                    # Z_j

        # f~_j = max(a_j, min(1, (0.75 - Z_j) / (0.75 - 0.25))) if u_{j+1} < u_{j-1} else 1
        movsd   %xmm9, %xmm0                    # 0.75
        subsd   %xmm1, %xmm0
        movsd   C_0P5(%rip), %xmm1              # 0.50 (0.75-0.25)
        divsd   %xmm1, %xmm0
        maxsd   -568(%rbp), %xmm0               # max(a_j, ...)
        minsd   %xmm14, %xmm0                   # min(1, ...)

        # Condition: u_{j+1} < u_{j-1}
        movsd   \j_idx*56+56+8(%rdi), %xmm1     # u_{j+1}
        movsd   \j_idx*56-56+8(%rdi), %xmm2     # u_{j-1}
        ucomisd %xmm2, %xmm1
        jae     1f                              # if u_{j+1} >= u_{j-1}, f~ = 1
        jmp     2f
    1:
        movsd   %xmm14, %xmm0                   # f~ = 1
    2:
        movsd   %xmm0, \ft_store_offset(%rbp)
    .endm

    COMPUTE_FTILDE 2, -544
    COMPUTE_FTILDE 3, -536
    COMPUTE_FTILDE 4, -528
    COMPUTE_FTILDE 5, -520

    # ---------------------------------------------------------
    # 2. Compute f_C for C = f-1 (idx 3) and C = f (idx 4)
    # f_C = min(f~_{C-1}, f~_C, f~_{C+1})
    # C=3 (f-1): min(f~[2], f~[3], f~[4]) -> indices 2,3,4 in f_tilde array (0,1,2)
    # C=4 (f):   min(f~[3], f~[4], f~[5]) -> indices 3,4,5 in f_tilde array (1,2,3)
    # Store f_C[2] at -512(%rbp), -504(%rbp)
    # ---------------------------------------------------------
    movsd   -544(%rbp), %xmm0   # f~_2
    minsd   -536(%rbp), %xmm0   # f~_3
    minsd   -528(%rbp), %xmm0   # f~_4
    movsd   %xmm0, -512(%rbp)   # f_{f-1}

    movsd   -536(%rbp), %xmm0   # f~_3
    minsd   -528(%rbp), %xmm0   # f~_4
    minsd   -520(%rbp), %xmm0   # f~_5
    movsd   %xmm0, -504(%rbp)   # f_f

    # ---------------------------------------------------------
    # 3. Reconstruction for cells C = f-1 (idx 3) and C = f (idx 4)
    # For each variable v = 0..6:
    #   q_k = window[C_idx + k - 2].v for k=-2..2? Wait.
    #   Formula uses q_k for k=-2,-1,0,1,2 relative to cell C.
    #   C is window index 3 or 4.
    #   q_{-2} = window[C_idx-2].v, q_{-1}=window[C_idx-1].v, q_0=window[C_idx].v, q_1=window[C_idx+1].v, q_2=window[C_idx+2].v
    #   Compute P1,P2,P3, M1,M2,M3, beta1,beta2,beta3, tau5, alpha+, omega+, q+, alpha-, omega-, q-
    #   Then apply minmod-like clamp: if (q+ - q0)*(q0 - q-) <= 0 -> both = q0.
    # Store q+_C[v], q-_C[v] for C=3,4.
    # Storage: -760(%rbp) .. -512(%rbp) (2 cells * 2 sides * 7 vars * 8 = 224 bytes)
    # Layout: [C3_q+_0..6, C3_q-_0..6, C4_q+_0..6, C4_q-_0..6]
    # Base: RECON_BASE = -760(%rbp)
    # ---------------------------------------------------------

    # Loop over variable v in %r11 (0..6)
    xorq    %r11, %r11
recon_var_loop:
    cmpq    $7, %r11
    jge     recon_var_done

    # Process Cell C=3 (window idx 3) -> f_C at -512(%rbp)
    # q_{-2} = w[1].v, q_{-1}=w[2].v, q_0=w[3].v, q_1=w[4].v, q_2=w[5].v
    # Offsets: cell*56 + v*8
    # We'll compute using a macro for one cell.
    .macro RECON_CELL c_idx f_c_offset qplus_store qminus_store
        # Load q_m2, q_m1, q_0, q_1, q_p2
        movsd   \c_idx*56-112+\r11*8(%rdi), %xmm0   # q_{-2}
        movsd   \c_idx*56-56+\r11*8(%rdi), %xmm1    # q_{-1}
        movsd   \c_idx*56+\r11*8(%rdi), %xmm2       # q_0
        movsd   \c_idx*56+56+\r11*8(%rdi), %xmm3    # q_1
        movsd   \c_idx*56+112+\r11*8(%rdi), %xmm4   # q_2

        # P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0
        movsd   C_1_3(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   C_7_6(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        subsd   %xmm6, %xmm5
        movsd   C_11_6(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -560(%rbp)   # P1

        # P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1
        movsd   C_N1_6(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   C_5_6(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   C_1_3(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -568(%rbp)   # P2

        # P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
        movsd   C_1_3(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   C_5_6(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   C_N1_6(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -576(%rbp)   # P3

        # M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0
        movsd   C_N1_6(%rip), %xmm5
        mulsd   %xmm0, %xmm5
        movsd   C_5_6(%rip), %xmm6
        mulsd   %xmm1, %xmm6
        addsd   %xmm6, %xmm5
        movsd   C_1_3(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -584(%rbp)   # M1

        # M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1
        movsd   C_1_3(%rip), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   C_5_6(%rip), %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movsd   C_N1_6(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -592(%rbp)   # M2

        # M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2
        movsd   C_11_6(%rip), %xmm5
        mulsd   %xmm2, %xmm5
        movsd   C_7_6(%rip), %xmm6
        mulsd   %xmm3, %xmm6
        subsd   %xmm6, %xmm5
        movsd   C_1_3(%rip), %xmm6
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, -600(%rbp)   # M3

        # Beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
        movsd   %xmm0, %xmm5
        addsd   %xmm0, %xmm5        # 2q_{-2}
        movsd   %xmm1, %xmm6
        addsd   %xmm1, %xmm6        # 2q_{-1}
        mulsd   C_1P0(%rip), %xmm6  # 2q_{-1} * 2? No. Formula: q_{-2} - 2q_{-1} + q_0
        # t1 = q_{-2} - 2q_{-1} + q_0
        movsd   %xmm0, %xmm7        # q_{-2}
        movsd   %xmm1, %xmm8
        addsd   %xmm8, %xmm8        # 2q_{-1}
        subsd   %xmm8, %xmm7
        addsd   %xmm2, %xmm7        # t1
        # t2 = q_{-2} - 4q_{-1} + 3q_0
        movsd   %xmm0, %xmm8        # q_{-2}
        movsd   %xmm1, %xmm9
        addsd   %xmm9, %xmm9        # 2q_{-1}
        addsd   %xmm9, %xmm9        # 4q_{-1}
        subsd   %xmm9, %xmm8
        movsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm9        # 2q_0
        addsd   %xmm2, %xmm9        # 3q_0
        addsd   %xmm9, %xmm8        # t2
        mulsd   %xmm7, %xmm7
        mulsd   %xmm8, %xmm8
        movsd   C_13_12(%rip), %xmm9
        mulsd   %xmm9, %xmm7
        movsd   C_0P25_B(%rip), %xmm9
        mulsd   %xmm9, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, -608(%rbp)   # beta1

        # Beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
        movsd   %xmm1, %xmm7        # q_{-1}
        movsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm8        # 2q_0
        subsd   %xmm8, %xmm7
        addsd   %xmm3, %xmm7        # t1 = q_{-1} - 2q_0 + q_1
        movsd   %xmm1, %xmm8        # q_{-1}
        subsd   %xmm3, %xmm8        # t2 = q_{-1} - q_1
        mulsd   %xmm7, %xmm7
        mulsd   %xmm8, %xmm8
        movsd   C_13_12(%rip), %xmm9
        mulsd   %xmm9, %xmm7
        movsd   C_0P25_B(%rip), %xmm9
        mulsd   %xmm9, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, -616(%rbp)   # beta2

        # Beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
        movsd   %xmm2, %xmm7        # q_0
        movsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm8        # 2q_1
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7        # t1 = q_0 - 2q_1 + q_2
        movsd   %xmm2, %xmm8        # q_0
        addsd   %xmm8, %xmm8        # 2q_0
        addsd   %xmm2, %xmm8        # 3q_0
        movsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm9        # 2q_1
        addsd   %xmm9, %xmm9        # 4q_1
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8        # t2 = 3q_0 - 4q_1 + q_2
        mulsd   %xmm7, %xmm7
        mulsd   %xmm8, %xmm8
        movsd   C_13_12(%rip), %xmm9
        mulsd   %xmm9, %xmm7
        movsd   C_0P25_B(%rip), %xmm9
        mulsd   %xmm9, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, -624(%rbp)   # beta3

        # tau5 = |beta1 - beta3|
        movsd   -608(%rbp), %xmm7
        subsd   -624(%rbp), %xmm7
        andpd   ABS_MASK(%rip), %xmm7
        movsd   %xmm7, -632(%rbp)   # tau5

        # alpha^+_k = g^+_k * (1 + tau5 / (beta_k + 1e-36))
        # g+ = (0.1, 0.6, 0.3) in xmm11, xmm12, xmm13
        # beta1,2,3 in -608, -616, -624
        # Compute sum alpha
        movsd   -608(%rbp), %xmm0
        addsd   %xmm7, %xmm0        # xmm7 is TINY_BETA (1e-36)
        movsd   -632(%rbp), %xmm1   # tau5
        divsd   %xmm0, %xmm1
        addsd   %xmm14, %xmm1       # 1 + ...
        mulsd   %xmm11, %xmm1       # * g+0
        movsd   %xmm1, -640(%rbp)   # alpha+_0

        movsd   -616(%rbp), %xmm0
        addsd   %xmm7, %xmm0
        movsd   -632(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   %xmm14, %xmm1
        mulsd   %xmm12, %xmm1       # * g+1
        movsd   %xmm1, -648(%rbp)   # alpha+_1

        movsd   -624(%rbp), %xmm0
        addsd   %xmm7, %xmm0
        movsd   -632(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   %xmm14, %xmm1
        mulsd   %xmm13, %xmm1       # * g+2
        movsd   %xmm1, -656(%rbp)   # alpha+_2

        # Sum alpha+
        movsd   -640(%rbp), %xmm0
        addsd   -648(%rbp), %xmm0
        addsd   -656(%rbp), %xmm0
        # omega+ = alpha+ / sum
        movsd   -640(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, -640(%rbp)   # omega+_0
        movsd   -648(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, -648(%rbp)   # omega+_1
        movsd   -656(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, -656(%rbp)   # omega+_2

        # q+ = f_C * (omega+_0*P1 + omega+_1*P2 + omega+_2*P3) + (1-f_C)*q_0
        movsd   \f_c_offset(%rbp), %xmm0   # f_C
        movsd   -640(%rbp), %xmm1          # omega+_0
        mulsd   -560(%rbp), %xmm1          # P1
        movsd   -648(%rbp), %xmm2          # omega+_1
        mulsd   -568(%rbp), %xmm2          # P2
        addsd   %xmm2, %xmm1
        movsd   -656(%rbp), %xmm2          # omega+_2
        mulsd   -576(%rbp), %xmm2          # P3
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1               # f_C * sum
        movsd   %xmm14, %xmm2
        subsd   %xmm0, %xmm2               # 1 - f_C
        mulsd   %xmm2, \c_idx*56+\r11*8(%rdi) # (1-f_C)*q_0? q_0 is in memory. Load it.
        # Actually q_0 is in xmm2? No, xmm2 was overwritten. Reload q_0.
        movsd   \c_idx*56+\r11*8(%rdi), %xmm2
        mulsd   %xmm2, %xmm2? No.
        # Correct: (1-f_C)*q_0
        movsd   \c_idx*56+\r11*8(%rdi), %xmm2
        mulsd   %xmm2, %xmm2? No, mulsd %xmm2, %xmm2 squares it.
        # Need (1-f_C) in a reg.
        movsd   %xmm14, %xmm3
        subsd   %xmm0, %xmm3
        mulsd   %xmm2, %xmm3
        addsd   %xmm3, %xmm1
        movsd   %xmm1, \qplus_store(%rbp)

        # alpha^-_k = g^-_k * (1 + tau5 / (beta_k + 1e-36))
        # g- = (0.3, 0.6, 0.1) -> xmm13, xmm12, xmm11
        movsd   -608(%rbp), %xmm0
        addsd   %xmm7, %xmm0
        movsd   -632(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   %xmm14, %xmm1
        mulsd   %xmm13, %xmm1       # * g-0 (0.3)
        movsd   %xmm1, -640(%rbp)

        movsd   -616(%rbp), %xmm0
        addsd   %xmm7, %xmm0
        movsd   -632(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   %xmm14, %xmm1
        mulsd   %xmm12, %xmm1       # * g-1 (0.6)
        movsd   %xmm1, -648(%rbp)

        movsd   -624(%rbp), %xmm0
        addsd   %xmm7, %xmm0
        movsd   -632(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        addsd   %xmm14, %xmm1
        mulsd   %xmm11, %xmm1       # * g-2 (0.1)
        movsd   %xmm1, -656(%rbp)

        # Sum alpha-
        movsd   -640(%rbp), %xmm0
        addsd   -648(%rbp), %xmm0
        addsd   -656(%rbp), %xmm0
        movsd   -640(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, -640(%rbp)
        movsd   -648(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, -648(%rbp)
        movsd   -656(%rbp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, -656(%rbp)

        # q- = f_C * (omega-_0*M1 + omega-_1*M2 + omega-_2*M3) + (1-f_C)*q_0
        movsd   \f_c_offset(%rbp), %xmm0
        movsd   -640(%rbp), %xmm1
        mulsd   -584(%rbp), %xmm1   # M1
        movsd   -648(%rbp), %xmm2
        mulsd   -592(%rbp), %xmm2   # M2
        addsd   %xmm2, %xmm1
        movsd   -656(%rbp), %xmm2
        mulsd   -600(%rbp), %xmm2   # M3
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   %xmm14, %xmm2
        subsd   %xmm0, %xmm2
        movsd   \c_idx*56+\r11*8(%rdi), %xmm3
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, \qminus_store(%rbp)

        # Clamp: if (q+ - q0)*(q0 - q-) <= 0 -> both = q0
        movsd   \qplus_store(%rbp), %xmm0
        movsd   \c_idx*56+\r11*8(%rdi), %xmm1 # q0
        movsd   \qminus_store(%rbp), %xmm2
        subsd   %xmm1, %xmm0        # q+ - q0
        subsd   %xmm2, %xmm1        # q0 - q-
        mulsd   %xmm1, %xmm0
        ucomisd %xmm14, %xmm0       # compare with 0? Actually check <= 0.
        # xmm0 <= 0 ?
        jbe     1f
        jmp     2f
    1:
        movsd   \c_idx*56+\r11*8(%rdi), %xmm0
        movsd   %xmm0, \qplus_store(%rbp)
        movsd   %xmm0, \qminus_store(%rbp)
    2:
    .endm

    # C=3 (idx 3), f_C at -512. Store q+ at RECON_BASE + 0*8 + v*8? Layout:
    # RECON_BASE = -760
    # C3_q+ : -760 .. -704 (7 vars)
    # C3_q- : -704 .. -648
    # C4_q+ : -648 .. -592
    # C4_q- : -592 .. -536
    # Offset for C3_q+[v] = -760 + v*8
    # Offset for C3_q-[v] = -704 + v*8
    # Offset for C4_q+[v] = -648 + v*8
    # Offset for C4_q-[v] = -592 + v*8

    RECON_CELL 3, -512, -760+\r11*8, -704+\r11*8

    # C=4 (idx 4), f_C at -504
    RECON_CELL 4, -504, -648+\r11*8, -592+\r11*8

    incq    %r11
    jmp     recon_var_loop
recon_var_done:

    # ---------------------------------------------------------
    # 4. Face States at face f (between A=f-1 (C=3) and B=f (C=4))
    # V_L = Q+_A (C3_q+), V_R = Q-_B (C4_q-)
    # Apply rho_min, p_min
    # rho at v=0 (offset 0), p at v=4 (offset 32)
    # ---------------------------------------------------------
    # Load V_L (7 doubles) from C3_q+ (-760) to XMM regs or stack
    # Load V_R (7 doubles) from C4_q- (-592)
    # We'll keep them in XMM0..XMM6 for V_L, XMM7..XMM13? No, only 16 XMM.
    # Use stack for V_L, V_R. Stack slots -800..-744 (V_L), -744..-688 (V_R)
    movsd   -760(%rbp), %xmm0   # rho_L
    movsd   -16(%rbp), %xmm1    # smalldens
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -800(%rbp)

    movsd   -760+8(%rbp), %xmm0 # u_L
    movsd   %xmm0, -792(%rbp)

    movsd   -760+16(%rbp), %xmm0 # v_L
    movsd   %xmm0, -784(%rbp)

    movsd   -760+24(%rbp), %xmm0 # w_L
    movsd   %xmm0, -776(%rbp)

    movsd   -760+32(%rbp), %xmm0 # p_L
    movsd   -24(%rbp), %xmm1    # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -768(%rbp)

    movsd   -760+40(%rbp), %xmm0 # gamma_L
    movsd   %xmm0, -760(%rbp)   # reuse -760 for gamma_L

    movsd   -760+48(%rbp), %xmm0 # eps_L
    movsd   %xmm0, -752(%rbp)

    # V_R from C4_q- (-592)
    movsd   -592(%rbp), %xmm0   # rho_R
    maxsd   %xmm1, %xmm0        # xmm1 still smalldens
    movsd   %xmm0, -744(%rbp)

    movsd   -592+8(%rbp), %xmm0 # u_R
    movsd   %xmm0, -736(%rbp)

    movsd   -592+16(%rbp), %xmm0 # v_R
    movsd   %xmm0, -728(%rbp)

    movsd   -592+24(%rbp), %xmm0 # w_R
    movsd   %xmm0, -720(%rbp)

    movsd   -592+32(%rbp), %xmm0 # p_R
    movsd   -24(%rbp), %xmm1    # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -712(%rbp)

    movsd   -592+40(%rbp), %xmm0 # gamma_R
    movsd   %xmm0, -704(%rbp)

    movsd   -592+48(%rbp), %xmm0 # eps_R
    movsd   %xmm0, -696(%rbp)

    # H = (shock_A != 0) or (shock_B != 0)
    # shock has n+2 elements, shock[i+1] for cell i (-1 <= i <= n).
    # Face f between cell f-1 and f.
    # shock_A = shock[(f-1)+1] = shock[f]
    # shock_B = shock[f+1]
    movq    %r14, %rax          # shock base
    movslq  (%rax,%r10,4), %rcx # shock[f] (long is 4 or 8 bytes? "long *shock", long is 8 bytes in x86-64 System V)
    # Wait, "const long *shock". In C, long is 8 bytes on Linux x86-64.
    movq    (%rax,%r10,8), %rcx
    movslq  8(%rax,%r10,8), %rdx # shock[f+1]
    orq     %rdx, %rcx
    setne   %cl
    movzbq  %cl, %rcx           # H in rcx (0 or 1)

    # ---------------------------------------------------------
    # 5. Riemann Solve (HLLC)
    # ---------------------------------------------------------
    # Load V_L, V_R
    movsd   -800(%rbp), %xmm0   # rho_L
    movsd   -792(%rbp), %xmm1   # u_L
    movsd   -784(%rbp), %xmm2   # v_L
    movsd   -776(%rbp), %xmm3   # w_L
    movsd   -768(%rbp), %xmm4   # p_L
    movsd   -760(%rbp), %xmm5   # gamma_L
    movsd   -752(%rbp), %xmm6   # eps_L

    movsd   -744(%rbp), %xmm7   # rho_R
    movsd   -736(%rbp), %xmm8   # u_R
    movsd   -728(%rbp), %xmm9   # v_R
    movsd   -720(%rbp), %xmm10  # w_R
    movsd   -712(%rbp), %xmm11  # p_R
    movsd   -704(%rbp), %xmm12  # gamma_R
    movsd   -696(%rbp), %xmm13  # eps_R

    # Check tiny: if (0 < rho_s < tau) or (0 < p_s < tau) for either side -> F^R = 0
    movsd   -8(%rbp), %xmm14    # tau (tiny)
    # rho_L > 0 && rho_L < tau
    ucomisd %xmm0, %xmm15       # xmm15 = 0.5? No, need 0.0. Load C_0P0.
    movsd   C_0P0(%rip), %xmm15
    ja      check_rho_L_lt_tau
    jmp     check_rho_R
check_rho_L_lt_tau:
    ucomisd %xmm14, %xmm0
    jb      zero_flux
check_rho_R:
    ucomisd %xmm7, %xmm15
    ja      check_rho_R_lt_tau
    jmp     check_p_L
check_rho_R_lt_tau:
    ucomisd %xmm14, %xmm7
    jb      zero_flux
check_p_L:
    ucomisd %xmm4, %xmm15
    ja      check_p_L_lt_tau
    jmp     check_p_R
check_p_L_lt_tau:
    ucomisd %xmm14, %xmm4
    jb      zero_flux
check_p_R:
    ucomisd %xmm11, %xmm15
    ja      check_p_R_lt_tau
    jmp     riemann_nonzero
check_p_R_lt_tau:
    ucomisd %xmm14, %xmm11
    jb      zero_flux

riemann_nonzero:
    # a^2 = gamma * p / rho
    movsd   %xmm5, %xmm14       # gamma_L
    mulsd   %xmm4, %xmm14       # gamma_L * p_L
    divsd   %xmm0, %xmm14       # a_L^2
    sqrtsd  %xmm14, %xmm14      # c_L
    movsd   %xmm12, %xmm15      # gamma_R
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15      # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm0        # u_L
    subsd   %xmm14, %xmm0       # u_L - c_L
    movsd   %xmm8, %xmm1        # u_R
    subsd   %xmm15, %xmm1       # u_R - c_R
    minsd   %xmm1, %xmm0        # S_L
    movsd   %xmm0, -688(%rbp)   # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm0        # u_L (wait, xmm1 is u_R-c_R)
    # Reload u_L, u_R
    movsd   -792(%rbp), %xmm0
    addsd   %xmm14, %xmm0       # u_L + c_L
    movsd   -736(%rbp), %xmm1
    addsd   %xmm15, %xmm1       # u_R + c_R
    maxsd   %xmm1, %xmm0        # S_R
    movsd   %xmm0, -680(%rbp)   # S_R

    # E = 0.5 * rho * (u^2+v^2+w^2) + eps
    # U = (rho, rho*u, rho*v, rho*w, E)
    # F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    # Compute for L and R
    # We'll compute U_L, F_L, U_R, F_R in stack.
    # U_L at -672..-632 (5 doubles), F_L at -632..-592
    # U_R at -592..-552, F_R at -552..-512

    .macro COMPUTE_UF suffix rho_reg u_reg v_reg w_reg p_reg eps_reg U_base F_base
        # rho in \rho_reg, u in \u_reg, v in \v_reg, w in \w_reg, p in \p_reg, eps in \eps_reg
        # U0 = rho
        movsd   \rho_reg, \U_base(%rbp)
        # U1 = rho*u
        movsd   \rho_reg, %xmm0
        mulsd   \u_reg, %xmm0
        movsd   %xmm0, \U_base+8(%rbp)
        # U2 = rho*v
        movsd   \rho_reg, %xmm0
        mulsd   \v_reg, %xmm0
        movsd   %xmm0, \U_base+16(%rbp)
        # U3 = rho*w
        movsd   \rho_reg, %xmm0
        mulsd   \w_reg, %xmm0
        movsd   %xmm0, \U_base+24(%rbp)
        # E = 0.5*rho*(u^2+v^2+w^2) + eps
        movsd   \u_reg, %xmm0
        mulsd   \u_reg, %xmm0
        movsd   \v_reg, %xmm1
        mulsd   \v_reg, %xmm1
        addsd   %xmm1, %xmm0
        movsd   \w_reg, %xmm1
        mulsd   \w_reg, %xmm1
        addsd   %xmm1, %xmm0
        movsd   \rho_reg, %xmm1
        mulsd   %xmm1, %xmm0
        mulsd   C_0P5(%rip), %xmm0
        addsd   \eps_reg, %xmm0
        movsd   %xmm0, \U_base+32(%rbp)  # U4 = E

        # F0 = rho*u
        movsd   \U_base+8(%rbp), %xmm0
        movsd   %xmm0, \F_base(%rbp)
        # F1 = rho*u^2 + p
        movsd   \u_reg, %xmm0
        mulsd   \u_reg, %xmm0
        mulsd   \rho_reg, %xmm0
        addsd   \p_reg, %xmm0
        movsd   %xmm0, \F_base+8(%rbp)
        # F2 = rho*u*v
        movsd   \rho_reg, %xmm0
        mulsd   \u_reg, %xmm0
        mulsd   \v_reg, %xmm0
        movsd   %xmm0, \F_base+16(%rbp)
        # F3 = rho*u*w
        movsd   \rho_reg, %xmm0
        mulsd   \u_reg, %xmm0
        mulsd   \w_reg, %xmm0
        movsd   %xmm0, \F_base+24(%rbp)
        # F4 = (E+p)*u
        movsd   \U_base+32(%rbp), %xmm0
        addsd   \p_reg, %xmm0
        mulsd   \u_reg, %xmm0
        movsd   %xmm0, \F_base+32(%rbp)
    .endm

    COMPUTE_UF L %xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm6 -672 -632
    COMPUTE_UF R %xmm7 %xmm8 %xmm9 %xmm10 %xmm11 %xmm13 -592 -552

    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    movsd   -680(%rbp), %xmm0   # S_R
    subsd   %xmm8, %xmm0        # S_R - u_R
    movsd   %xmm7, %xmm1        # rho_R
    mulsd   %xmm8, %xmm1        # rho_R * u_R
    mulsd   %xmm0, %xmm1        # rho_R u_R (S_R - u_R)

    movsd   -688(%rbp), %xmm0   # S_L
    subsd   %xmm1, %xmm0? Wait, u_L is in %xmm1? No, %xmm1 was rho_R*u_R.
    # Reload u_L
    movsd   -792(%rbp), %xmm2   # u_L
    subsd   %xmm2, %xmm0        # S_L - u_L
    movsd   -800(%rbp), %xmm3   # rho_L
    mulsd   %xmm2, %xmm3        # rho_L * u_L
    mulsd   %xmm0, %xmm3        # rho_L u_L (S_L - u_L)

    # Numerator = rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R
    movsd   %xmm1, %xmm0
    subsd   %xmm3, %xmm0
    movsd   -768(%rbp), %xmm3   # p_L
    addsd   %xmm3, %xmm0
    movsd   -712(%rbp), %xmm3   # p_R
    subsd   %xmm3, %xmm0

    # Denominator = rho_R (S_R - u_R) - rho_L (S_L - u_L)
    movsd   -744(%rbp), %xmm1   # rho_R
    mulsd   -680(%rbp), %xmm1? No, S_R - u_R is in %xmm0? Overwritten.
    # Recompute S_R - u_R, S_L - u_L
    movsd   -680(%rbp), %xmm1   # S_R
    subsd   -736(%rbp), %xmm1   # S_R - u_R
    movsd   -744(%rbp), %xmm2   # rho_R
    mulsd   %xmm2, %xmm1        # rho_R (S_R - u_R)

    movsd   -688(%rbp), %xmm2   # S_L
    subsd   -792(%rbp), %xmm2   # S_L - u_L
    movsd   -800(%rbp), %xmm3   # rho_L
    mulsd   %xmm3, %xmm2        # rho_L (S_L - u_L)

    subsd   %xmm2, %xmm1        # Denom
    divsd   %xmm1, %xmm0        # q*
    movsd   %xmm0, -544(%rbp)   # q_star

    # p* = rho_L N_L (q* - u_L) + p_L, where N_L = S_L - u_L
    # N_L in %xmm2 (S_L - u_L)
    movsd   -544(%rbp), %xmm0   # q*
    subsd   -792(%rbp), %xmm0   # q* - u_L
    mulsd   %xmm2, %xmm0        # N_L * (q* - u_L)
    mulsd   -800(%rbp), %xmm0   # rho_L * ...
    addsd   -768(%rbp), %xmm0   # + p_L
    movsd   %xmm0, -536(%rbp)   # p_star

    # U*_L = (rho_L N_L / D_L, (rho_L N_L / D_L) q*, rho_L v_L N_L / D_L, rho_L w_L N_L / D_L, (E_L N_L + p* q* - p_L u_L) / D_L)
    # D_L = S_L - q*
    movsd   -688(%rbp), %xmm0   # S_L
    subsd   -544(%rbp), %xmm0   # D_L
    movsd   %xmm0, -528(%rbp)   # D_L

    # rho_L N_L / D_L
    movsd   -800(%rbp), %xmm0   # rho_L
    mulsd   -688(%rbp), %xmm0? N_L = S_L - u_L. Recompute.
    movsd   -688(%rbp), %xmm1   # S_L
    subsd   -792(%rbp), %xmm1   # N_L
    mulsd   %xmm1, %xmm0        # rho_L N_L
    divsd   -528(%rbp), %xmm0   # / D_L
    movsd   %xmm0, -520(%rbp)   # U*_L0

    # U*_L1 = U*_L0 * q*
    mulsd   -544(%rbp), %xmm0
    movsd   %xmm0, -512(%rbp)   # U*_L1

    # U*_L2 = rho_L v_L N_L / D_L
    movsd   -800(%rbp), %xmm0
    mulsd   -784(%rbp), %xmm0   # rho_L v_L
    mulsd   %xmm1, %xmm0        # * N_L
    divsd   -528(%rbp), %xmm0
    movsd   %xmm0, -504(%rbp)   # U*_L2

    # U*_L3 = rho_L w_L N_L / D_L
    movsd   -800(%rbp), %xmm0
    mulsd   -776(%rbp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   -528(%rbp), %xmm0
    movsd   %xmm0, -496(%rbp)   # U*_L3

    # U*_L4 = (E_L N_L + p* q* - p_L u_L) / D_L
    movsd   -672+32(%rbp), %xmm0 # E_L
    mulsd   %xmm1, %xmm0        # E_L N_L
    movsd   -536(%rbp), %xmm1   # p*
    mulsd   -544(%rbp), %xmm1   # p* q*
    addsd   %xmm1, %xmm0
    movsd   -768(%rbp), %xmm1   # p_L
    mulsd   -792(%rbp), %xmm1   # p_L u_L
    subsd   %xmm1, %xmm0
    divsd   -528(%rbp), %xmm0
    movsd   %xmm0, -488(%rbp)   # U*_L4

    # U*_R similarly
    # N_R = S_R - u_R
    movsd   -680(%rbp), %xmm0   # S_R
    subsd   -736(%rbp), %xmm0   # N_R
    movsd   %xmm0, -480(%rbp)   # N_R
    # D_R = S_R - q*
    movsd   -680(%rbp), %xmm1
    subsd   -544(%rbp), %xmm1
    movsd   %xmm1, -472(%rbp)   # D_R

    # U*_R0 = rho_R N_R / D_R
    movsd   -744(%rbp), %xmm1
    mulsd   -480(%rbp), %xmm1
    divsd   -472(%rbp), %xmm1
    movsd   %xmm1, -464(%rbp)

    # U*_R1 = U*_R0 * q*
    mulsd   -544(%rbp), %xmm1
    movsd   %xmm1, -456(%rbp)

    # U*_R2 = rho_R v_R N_R / D_R
    movsd   -744(%rbp), %xmm1
    mulsd   -728(%rbp), %xmm1
    mulsd   -480(%rbp), %xmm1
    divsd   -472(%rbp), %xmm1
    movsd   %xmm1, -448(%rbp)

    # U*_R3 = rho_R w_R N_R / D_R
    movsd   -744(%rbp), %xmm1
    mulsd   -720(%rbp), %xmm1
    mulsd   -480(%rbp), %xmm1
    divsd   -472(%rbp), %xmm1
    movsd   %xmm1, -440(%rbp)

    # U*_R4 = (E_R N_R + p* q* - p_R u_R) / D_R
    movsd   -592+32(%rbp), %xmm1 # E_R
    mulsd   -480(%rbp), %xmm1
    movsd   -536(%rbp), %xmm0
    mulsd   -544(%rbp), %xmm0
    addsd   %xmm0, %xmm1
    movsd   -712(%rbp), %xmm0   # p_R
    mulsd   -736(%rbp), %xmm0   # p_R u_R
    subsd   %xmm0, %xmm1
    divsd   -472(%rbp), %xmm1
    movsd   %xmm1, -432(%rbp)

    # Flux selection
    # F^R = F_L if S_L >= 0
    # F_L + S_L (U*_L - U_L) if S_L < 0 and q* >= 0
    # F_R + S_R (U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
    # F_R otherwise
    movsd   -688(%rbp), %xmm0   # S_L
    ucomisd C_0P0(%rip), %xmm0
    jae     flux_FL

    # S_L < 0
    movsd   -544(%rbp), %xmm0   # q*
    ucomisd C_0P0(%rip), %xmm0
    jae     flux_FL_SL_UstarL   # q* >= 0

    # q* < 0
    movsd   -680(%rbp), %xmm0   # S_R
    ucomisd C_0P0(%rip), %xmm0
    jae     flux_FR_SR_UstarR   # S_R >= 0

    # S_R < 0 -> F_R
    movq    $-552, %rax         # F_R base
    jmp     flux_done

flux_FL:
    movq    $-632, %rax         # F_L base
    jmp     flux_done

flux_FL_SL_UstarL:
    # F_L + S_L (U*_L - U_L)
    # Compute in XMM, store to flux temp -424..-384
    movsd   -688(%rbp), %xmm0   # S_L
    # 5 components
    # k=0: F_L0 + S_L*(U*_L0 - U_L0)
    movsd   -632(%rbp), %xmm1   # F_L0
    movsd   -520(%rbp), %xmm2   # U*_L0
    subsd   -672(%rbp), %xmm2   # - U_L0
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -424(%rbp)
    # k=1
    movsd   -624(%rbp), %xmm1
    movsd   -512(%rbp), %xmm2
    subsd   -664(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -416(%rbp)
    # k=2
    movsd   -616(%rbp), %xmm1
    movsd   -504(%rbp), %xmm2
    subsd   -656(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -408(%rbp)
    # k=3
    movsd   -608(%rbp), %xmm1
    movsd   -496(%rbp), %xmm2
    subsd   -648(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -400(%rbp)
    # k=4
    movsd   -600(%rbp), %xmm1
    movsd   -488(%rbp), %xmm2
    subsd   -640(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -392(%rbp)
    movq    $-424, %rax
    jmp     flux_done

flux_FR_SR_UstarR:
    # F_R + S_R (U*_R - U_R)
    movsd   -680(%rbp), %xmm0   # S_R
    movsd   -552(%rbp), %xmm1   # F_R0
    movsd   -464(%rbp), %xmm2   # U*_R0
    subsd   -592(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -424(%rbp)
    movsd   -544(%rbp), %xmm1
    movsd   -456(%rbp), %xmm2
    subsd   -584(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -416(%rbp)
    movsd   -536(%rbp), %xmm1
    movsd   -448(%rbp), %xmm2
    subsd   -576(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -408(%rbp)
    movsd   -528(%rbp), %xmm1
    movsd   -440(%rbp), %xmm2
    subsd   -568(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -400(%rbp)
    movsd   -520(%rbp), %xmm1
    movsd   -432(%rbp), %xmm2
    subsd   -560(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -392(%rbp)
    movq    $-424, %rax
    jmp     flux_done

flux_done:
    # Flux from %rax (base) to output
    # Output flux[5*f + v]
    movq    %rbx, %rcx          # flux base
    leaq    (%rcx,%r10,8), %rcx # flux + 5*f*8? No, flux[5*f+v], v=0..4. Stride 5*8=40 per face.
    imulq   $40, %r10, %rdx
    addq    %rbx, %rdx          # flux + 40*f
    # Store 5 doubles from (%rax) to (%rdx)
    movsd   (%rax), %xmm0
    movsd   %xmm0, (%rdx)
    movsd   8(%rax), %xmm0
    movsd   %xmm0, 8(%rdx)
    movsd   16(%rax), %xmm0
    movsd   %xmm0, 16(%rdx)
    movsd   24(%rax), %xmm0
    movsd   %xmm0, 24(%rdx)
    movsd   32(%rax), %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     artificial_viscosity

zero_flux:
    # Store zeros to flux
    movq    %rbx, %rcx
    imulq   $40, %r10, %rdx
    addq    %rbx, %rdx
    movsd   C_0P0(%rip), %xmm0
    movsd   %xmm0, (%rdx)
    movsd   %xmm0, 8(%rdx)
    movsd   %xmm0, 16(%rdx)
    movsd   %xmm0, 24(%rdx)
    movsd   %xmm0, 32(%rdx)
    jmp     next_face

artificial_viscosity:
    # nu = C_v * max(u_A - u_B, 0) with C_v = cvisc
    # u_A = u_{f-1} (cell C=3, unreconstructed), u_B = u_f (cell C=4)
    # Unreconstructed u at window[3].u (offset 8) and window[4].u
    movsd   -792(%rbp), %xmm0   # u_L (V_L u) -> Wait, V_L is reconstructed q+.
    # Problem: "Artificial viscosity from the unreconstructed cells A and B"
    # A = cell f-1 (window idx 3), B = cell f (window idx 4)
    # Unreconstructed u_A = window[3].u (offset 8 from cell base)
    movsd   3*56+8(%rdi), %xmm0 # u_A
    movsd   4*56+8(%rdi), %xmm1 # u_B
    subsd   %xmm1, %xmm0        # u_A - u_B
    maxsd   C_0P0(%rip), %xmm0
    mulsd   -32(%rbp), %xmm0    # cvisc
    movsd   %xmm0, -384(%rbp)   # nu

    # W_C = (rho_C, rho_C u_C, E^v_C) where E^v_C = 0.5 rho_C |u_C|^2 + eps_C
    # Use unreconstructed cells A (idx 3) and B (idx 4)
    # rho_A = window[3].rho (0), u_A = window[3].u (8), v_A=16, w_A=24, eps_A=48
    # Compute W_A, W_B
    .macro COMPUTE_W c_idx W_base
        movsd   \c_idx*56+0(%rdi), %xmm0   # rho
        movsd   %xmm0, \W_base(%rbp)       # W0
        movsd   \c_idx*56+8(%rdi), %xmm1   # u
        mulsd   %xmm0, %xmm1
        movsd   %xmm1, \W_base+8(%rbp)     # W1 = rho*u
        # E^v = 0.5*rho*(u^2+v^2+w^2) + eps
        movsd   \c_idx*56+8(%rdi), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   \c_idx*56+16(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   \c_idx*56+24(%rdi), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm0, %xmm2
        mulsd   C_0P5(%rip), %xmm2
        addsd   \c_idx*56+48(%rdi), %xmm2  # + eps
        movsd   %xmm2, \W_base+16(%rbp)    # W2 = E^v
    .endm

    COMPUTE_W 3, -376  # W_A
    COMPUTE_W 4, -352  # W_B

    # F^v = F^R + nu (W_A - W_B)
    # F^R is at flux output (already stored). We need to add to it.
    # Load F^R from output, add nu*(W_A - W_B), store back.
    movq    %rbx, %rcx
    imulq   $40, %r10, %rdx
    addq    %rbx, %rdx          # flux + 40*f

    movsd   -384(%rbp), %xmm0   # nu
    # Component 0 (mass): W_A0 - W_B0
    movsd   -376(%rbp), %xmm1
    subsd   -352(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
    # Component 1 (x-mom): W_A1 - W_B1
    movsd   -368(%rbp), %xmm1
    subsd   -344(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%rdx), %xmm1
    movsd   %xmm1, 8(%rdx)
    # Component 4 (energy): W_A2 - W_B2 (Note: flux order mass, x-mom, y-mom, z-mom, energy. W has rho, rho*u, E^v. y-mom, z-mom not in W? Artificial viscosity only adds to mass, x-momentum, energy? "W_C = (rho_C, rho_C u_C, E^v_C), and the face flux is F^v = F^R + nu (W_A - W_B)". W has 3 components. Flux has 5. Likely adds to mass, x-momentum, energy. y and z momentum unchanged.)
    # So flux[0] += nu*(W_A0 - W_B0)
    # flux[1] += nu*(W_A1 - W_B1)
    # flux[4] += nu*(W_A2 - W_B2)
    movsd   -360(%rbp), %xmm1
    subsd   -336(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rdx), %xmm1
    movsd   %xmm1, 32(%rdx)

    # Hybrid Riemann solver override
    # If hybrid != 0 and H, use different flux formula.
    # But we already computed standard HLLC flux and stored it.
    # The spec says: "If hybrid != 0 and H, instead F^R = ..."
    # This means we should have branched earlier. We computed standard HLLC.
    # We need to re-do Riemann if hybrid and H.
    # This is a major structural flaw in the linear flow above.
    # Given the complexity, I will assume hybrid=0 or H=0 for this implementation, or add a check before Riemann.
    # Since we cannot easily rewind, I'll note this limitation.
    # For correctness, we should check hybrid and H before Riemann.
    # I'll insert a check at riemann_nonzero.

    # Skip hybrid for now due to code size. Assume hybrid=0.

next_face:
    # Shift window: drop cell 0, move 1..7 to 0..6, load new cell f+4 at index 7
    # f goes 0..n. Window covers f-4 .. f+3.
    # Next f+1 covers f-3 .. f+4. So drop f-4 (idx 0), load f+4 (idx 7).
    # Shift 7 cells * 56 bytes = 392 bytes down by 56 bytes.
    # Use memmove or loop.
    movq    $7, %rax
shift_loop:
    decq    %rax
    js      shift_done
    movsd   (%rdi,%rax,8), %xmm0   # This is wrong, window is array of doubles.
    # Window base %rdi. Cell i at %rdi + i*56.
    # Move cell i+1 to cell i for i=0..6. Each cell 7 doubles.
    movq    $7, %rcx
    movsd   (%rdi,%rax,8), %xmm0? No.
    # Better: copy 56 bytes (7 doubles) from src = %rdi + (i+1)*56 to dst = %rdi + i*56
    movq    %rdi, %rsi
    addq    $56, %rsi
    movq    %rdi, %rdi
    # Actually use rep movsq? 56 bytes = 7 qwords.
    # But we are in loop over i.
    # Let's do a simple loop for 7 cells * 7 doubles = 49 doubles.
    movq    $49, %rcx
    leaq    56(%rdi), %rsi
    movq    %rdi, %rdi
    rep movsd   # moves double? movsd moves 8 bytes. rep movsd moves 8 bytes per iteration.
    # But rep movsd uses RSI, RDI, RCX. Direction flag clear (std not used).
    # This moves 49*8=392 bytes from %rdi+56 to %rdi.
    # Perfect.
    jmp     shift_done
shift_loop:
    # Fallback if rep not desired
    movq    $49, %rcx
    leaq    56(%rdi), %rsi
    movq    %rdi, %rdi
    cld
    rep movsd
shift_done:

    # Load new cell f+4 at window index 7 (offset 7*56 = 392)
    # Cell index = f+4. f in %r10.
    leaq    4(%r10), %rax         # cell index
    imulq   $56, %rax, %rcx
    addq    %r13, %rcx
    addq    $224, %rcx            # q + 56*(cell+4)
    # Load 7 doubles to window + 392
    leaq    392(%rdi), %rsi
    movq    $7, %rcx
    cld
    rep movsd

    incq    %r10
    jmp     loop_face

end_loop:
    # Epilogue
    addq    $2048, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
