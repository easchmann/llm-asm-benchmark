.section .rodata
.align 32
C_ETA:          .double 1e-99
C_TINY_BETA:    .double 1e-36
C_0P85:         .double 0.85
C_0P75:         .double 0.75
C_0P25:         .double 0.25
C_0P10:         .double 0.10
C_0P60:         .double 0.60
C_0P30:         .double 0.30
C_1P0:          .double 1.0
C_0P5:          .double 0.5
C_0P0:          .double 0.0
C_1_3:          .double 0.3333333333333333
C_7_6:          .double 1.1666666666666667
C_11_6:         .double 1.8333333333333333
C_N1_6:         .double -0.16666666666666666
C_5_6:          .double 0.8333333333333333
C_13_12:        .double 1.0833333333333333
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
    subq    $2048, %rsp            # 16-byte aligned stack frame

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
    movq    %r15, -40(%rbp)       # hybrid
    movq    %r12, -48(%rbp)       # n
    movq    %r13, -56(%rbp)       # q
    movq    %r14, -64(%rbp)       # shock
    movq    %rbx, -72(%rbp)       # flux

    # Load constants into XMM6-XMM15 (for f_tilde)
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

    # Window base pointer (8 cells * 56 bytes = 448 bytes) at bottom of frame
    leaq    -2048(%rbp), %rdi     # %rdi = window base (cell f-4 at offset 0)

    # Load initial 8 cells: indices -4, -3, -2, -1, 0, 1, 2, 3
    xorq    %r10, %r10            # window cell index 0..7
    movq    $-4, %rax             # cell index i = -4 .. 3
load_initial_loop:
    imulq   $56, %rax, %rcx
    addq    %r13, %rcx
    addq    $224, %rcx            # %rcx = q + 56*(%rax+4)
    # Load 7 doubles
    movsd   (%rcx), %xmm0         # rho
    movsd   8(%rcx), %xmm1        # u
    movsd   16(%rcx), %xmm2       # v
    movsd   24(%rcx), %xmm3       # w
    movsd   32(%rcx), %xmm4       # p
    movsd   40(%rcx), %xmm5       # gamma
    movsd   48(%rcx), %xmm6       # eps (use xmm6 temporarily)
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

    # Face loop index f in %r10 (0 .. n)
    xorq    %r10, %r10

loop_face:
    cmpq    %r12, %r10
    jg      end_loop

    # ---------------------------------------------------------
    # 1. Compute f_tilde for window indices 2,3,4,5 (j = f-2, f-1, f, f+1)
    # Store f_tilde[4] at -1600(%rbp) .. -1568(%rbp) (4 doubles)
    # ---------------------------------------------------------
    # Offsets: -1600, -1608, -1616, -1624
    # We'll compute each and store.

    # --- w_idx = 2 (store at -1600) ---
    movsd   0*56+32(%rdi), %xmm0   # p_{j-2}
    movsd   1*56+32(%rdi), %xmm1   # p_{j-1}
    movsd   3*56+32(%rdi), %xmm2   # p_{j+1}
    movsd   4*56+32(%rdi), %xmm3   # p_{j+2}
    movsd   %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    andpd   ABS_MASK(%rip), %xmm4           # Delta_p
    movsd   %xmm4, -120(%rbp)               # temp Delta_p
    movsd   %xmm3, %xmm5
    subsd   %xmm0, %xmm5
    andpd   ABS_MASK(%rip), %xmm5
    maxsd   %xmm6, %xmm5                    # denom = max(eta, |p_jp2 - p_jm2|)
    divsd   %xmm5, %xmm4                    # b_j
    movsd   %xmm8, %xmm5                    # 0.85
    subsd   %xmm4, %xmm5
    movsd   C_0P10(%rip), %xmm0             # 0.10
    divsd   %xmm0, %xmm5
    maxsd   C_0P0(%rip), %xmm5
    minsd   %xmm14, %xmm5                   # a_j
    movsd   %xmm5, -128(%rbp)               # save a_j
    movsd   2*56+40(%rdi), %xmm0            # gamma_j
    movsd   2*56+32(%rdi), %xmm1            # p_j
    mulsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1               # Delta_p
    divsd   %xmm0, %xmm1                    # Z_j
    movsd   %xmm9, %xmm0                    # 0.75
    subsd   %xmm1, %xmm0
    movsd   C_0P5(%rip), %xmm1              # 0.50
    divsd   %xmm1, %xmm0
    maxsd   -128(%rbp), %xmm0               # max(a_j, ...)
    minsd   %xmm14, %xmm0                   # min(1, ...)
    movsd   3*56+8(%rdi), %xmm1             # u_{j+1}
    movsd   1*56+8(%rdi), %xmm2             # u_{j-1}
    ucomisd %xmm2, %xmm1
    jae     1f
    jmp     2f
1:  movsd   %xmm14, %xmm0
2:  movsd   %xmm0, -1600(%rbp)              # f_tilde[0]

    # --- w_idx = 3 (store at -1608) ---
    movsd   1*56+32(%rdi), %xmm0
    movsd   2*56+32(%rdi), %xmm1
    movsd   4*56+32(%rdi), %xmm2
    movsd   5*56+32(%rdi), %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    andpd   ABS_MASK(%rip), %xmm4
    movsd   %xmm4, -120(%rbp)
    movsd   %xmm3, %xmm5
    subsd   %xmm0, %xmm5
    andpd   ABS_MASK(%rip), %xmm5
    maxsd   %xmm6, %xmm5
    divsd   %xmm5, %xmm4
    movsd   %xmm8, %xmm5
    subsd   %xmm4, %xmm5
    movsd   C_0P10(%rip), %xmm0
    divsd   %xmm0, %xmm5
    maxsd   C_0P0(%rip), %xmm5
    minsd   %xmm14, %xmm5
    movsd   %xmm5, -128(%rbp)
    movsd   3*56+40(%rdi), %xmm0
    movsd   3*56+32(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm9, %xmm0
    subsd   %xmm1, %xmm0
    movsd   C_0P5(%rip), %xmm1
    divsd   %xmm1, %xmm0
    maxsd   -128(%rbp), %xmm0
    minsd   %xmm14, %xmm0
    movsd   4*56+8(%rdi), %xmm1
    movsd   2*56+8(%rdi), %xmm2
    ucomisd %xmm2, %xmm1
    jae     3f
    jmp     4f
3:  movsd   %xmm14, %xmm0
4:  movsd   %xmm0, -1608(%rbp)              # f_tilde[1]

    # --- w_idx = 4 (store at -1616) ---
    movsd   2*56+32(%rdi), %xmm0
    movsd   3*56+32(%rdi), %xmm1
    movsd   5*56+32(%rdi), %xmm2
    movsd   6*56+32(%rdi), %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    andpd   ABS_MASK(%rip), %xmm4
    movsd   %xmm4, -120(%rbp)
    movsd   %xmm3, %xmm5
    subsd   %xmm0, %xmm5
    andpd   ABS_MASK(%rip), %xmm5
    maxsd   %xmm6, %xmm5
    divsd   %xmm5, %xmm4
    movsd   %xmm8, %xmm5
    subsd   %xmm4, %xmm5
    movsd   C_0P10(%rip), %xmm0
    divsd   %xmm0, %xmm5
    maxsd   C_0P0(%rip), %xmm5
    minsd   %xmm14, %xmm5
    movsd   %xmm5, -128(%rbp)
    movsd   4*56+40(%rdi), %xmm0
    movsd   4*56+32(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm9, %xmm0
    subsd   %xmm1, %xmm0
    movsd   C_0P5(%rip), %xmm1
    divsd   %xmm1, %xmm0
    maxsd   -128(%rbp), %xmm0
    minsd   %xmm14, %xmm0
    movsd   5*56+8(%rdi), %xmm1
    movsd   3*56+8(%rdi), %xmm2
    ucomisd %xmm2, %xmm1
    jae     5f
    jmp     6f
5:  movsd   %xmm14, %xmm0
6:  movsd   %xmm0, -1616(%rbp)              # f_tilde[2]

    # --- w_idx = 5 (store at -1624) ---
    movsd   3*56+32(%rdi), %xmm0
    movsd   4*56+32(%rdi), %xmm1
    movsd   6*56+32(%rdi), %xmm2
    movsd   7*56+32(%rdi), %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    andpd   ABS_MASK(%rip), %xmm4
    movsd   %xmm4, -120(%rbp)
    movsd   %xmm3, %xmm5
    subsd   %xmm0, %xmm5
    andpd   ABS_MASK(%rip), %xmm5
    maxsd   %xmm6, %xmm5
    divsd   %xmm5, %xmm4
    movsd   %xmm8, %xmm5
    subsd   %xmm4, %xmm5
    movsd   C_0P10(%rip), %xmm0
    divsd   %xmm0, %xmm5
    maxsd   C_0P0(%rip), %xmm5
    minsd   %xmm14, %xmm5
    movsd   %xmm5, -128(%rbp)
    movsd   5*56+40(%rdi), %xmm0
    movsd   5*56+32(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   -120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm9, %xmm0
    subsd   %xmm1, %xmm0
    movsd   C_0P5(%rip), %xmm1
    divsd   %xmm1, %xmm0
    maxsd   -128(%rbp), %xmm0
    minsd   %xmm14, %xmm0
    movsd   6*56+8(%rdi), %xmm1
    movsd   4*56+8(%rdi), %xmm2
    ucomisd %xmm2, %xmm1
    jae     7f
    jmp     8f
7:  movsd   %xmm14, %xmm0
8:  movsd   %xmm0, -1624(%rbp)              # f_tilde[3]

    # ---------------------------------------------------------
    # 2. Compute f_C for C = f-1 (window idx 3) and C = f (window idx 4)
    # f_C = min(f~_{C-1}, f~_C, f~_{C+1})
    # Store f_C[2] at -1568(%rbp), -1576(%rbp)
    # ---------------------------------------------------------
    movsd   -1600(%rbp), %xmm0    # f~_2
    minsd   -1608(%rbp), %xmm0    # f~_3
    minsd   -1616(%rbp), %xmm0    # f~_4
    movsd   %xmm0, -1568(%rbp)    # f_{f-1} (C=3)

    movsd   -1608(%rbp), %xmm0    # f~_3
    minsd   -1616(%rbp), %xmm0    # f~_4
    minsd   -1624(%rbp), %xmm0    # f~_5
    movsd   %xmm0, -1576(%rbp)    # f_f (C=4)

    # ---------------------------------------------------------
    # 3. Reconstruction for cells C=3 (idx 3) and C=4 (idx 4)
    # Load reconstruction constants into XMM6-XMM15 (overwrite f_tilde constants)
    # ---------------------------------------------------------
    movsd   C_TINY_BETA(%rip), %xmm6   # 1e-36
    movsd   C_13_12(%rip), %xmm7       # 13/12
    movsd   C_0P25(%rip), %xmm8        # 1/4
    movsd   C_1_3(%rip), %xmm9         # 1/3
    movsd   C_7_6(%rip), %xmm10        # 7/6
    movsd   C_11_6(%rip), %xmm11       # 11/6
    movsd   C_N1_6(%rip), %xmm12       # -1/6
    movsd   C_5_6(%rip), %xmm13        # 5/6
    movsd   C_1P0(%rip), %xmm14        # 1.0
    movsd   C_0P5(%rip), %xmm15        # 0.5

    # Storage for reconstructed values (7 variables each):
    # C3_q+ at -1552 .. -1496 (56 bytes)
    # C3_q- at -1496 .. -1440
    # C4_q+ at -1440 .. -1384
    # C4_q- at -1384 .. -1328
    xorq    %r11, %r11
recon_var_loop:
    cmpq    $7, %r11
    jge     recon_var_done

    # --- Cell C=3 (window idx 3), f_C at -1568(%rbp) ---
    # q_m2=w[1], q_m1=w[2], q_0=w[3], q_1=w[4], q_2=w[5]
    movsd   1*56+0(%rdi,%r11,8), %xmm0   # q_m2
    movsd   2*56+0(%rdi,%r11,8), %xmm1   # q_m1
    movsd   3*56+0(%rdi,%r11,8), %xmm2   # q_0
    movsd   4*56+0(%rdi,%r11,8), %xmm3   # q_1
    movsd   5*56+0(%rdi,%r11,8), %xmm4   # q_2

    # P1 = 1/3 q_m2 - 7/6 q_m1 + 11/6 q_0
    movsd   %xmm9, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm10, %xmm0
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   %xmm11, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -800(%rbp)   # P1

    # P2 = -1/6 q_m1 + 5/6 q_0 + 1/3 q_1
    movsd   %xmm12, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm9, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -808(%rbp)   # P2

    # P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
    movsd   %xmm9, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm12, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -816(%rbp)   # P3

    # M1 = -1/6 q_m2 + 5/6 q_m1 + 1/3 q_0
    movsd   %xmm12, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm9, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -824(%rbp)   # M1

    # M2 = 1/3 q_m1 + 5/6 q_0 - 1/6 q_1
    movsd   %xmm9, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm12, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -832(%rbp)   # M2

    # M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2
    movsd   %xmm11, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm5
    movsd   %xmm9, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -840(%rbp)   # M3

    # Beta1 = 13/12 (q_m2 - 2q_m1 + q_0)^2 + 1/4 (q_m2 - 4q_m1 + 3q_0)^2
    movsd   %xmm0, %xmm5        # q_m2
    movsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm0        # 2q_m1
    subsd   %xmm0, %xmm5
    addsd   %xmm2, %xmm5        # t1 = q_m2 - 2q_m1 + q_0
    movsd   %xmm0, %xmm1        # restore q_m1? better reload
    movsd   1*56+0(%rdi,%r11,8), %xmm0   # q_m2
    movsd   2*56+0(%rdi,%r11,8), %xmm1   # q_m1
    movsd   %xmm0, %xmm2        # q_m2
    movsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm3        # 2q_m1
    addsd   %xmm3, %xmm3        # 4q_m1
    subsd   %xmm3, %xmm2
    movsd   3*56+0(%rdi,%r11,8), %xmm3   # q_0
    movsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm4        # 2q_0
    addsd   %xmm3, %xmm4        # 3q_0
    addsd   %xmm4, %xmm2        # t2 = q_m2 - 4q_m1 + 3q_0
    mulsd   %xmm5, %xmm5
    mulsd   %xmm2, %xmm2
    movsd   %xmm7, %xmm3        # 13/12
    mulsd   %xmm3, %xmm5
    movsd   %xmm8, %xmm3        # 1/4
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm5
    movsd   %xmm5, -848(%rbp)   # beta1

    # Beta2 = 13/12 (q_m1 - 2q_0 + q_1)^2 + 1/4 (q_m1 - q_1)^2
    movsd   2*56+0(%rdi,%r11,8), %xmm0   # q_m1
    movsd   3*56+0(%rdi,%r11,8), %xmm1   # q_0
    movsd   4*56+0(%rdi,%r11,8), %xmm2   # q_1
    movsd   %xmm0, %xmm3
    movsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm4        # 2q_0
    subsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm3        # t1 = q_m1 - 2q_0 + q_1
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4        # t2 = q_m1 - q_1
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    movsd   %xmm7, %xmm5        # 13/12
    mulsd   %xmm5, %xmm3
    movsd   %xmm8, %xmm5        # 1/4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -856(%rbp)   # beta2

    # Beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
    movsd   3*56+0(%rdi,%r11,8), %xmm0   # q_0
    movsd   4*56+0(%rdi,%r11,8), %xmm1   # q_1
    movsd   5*56+0(%rdi,%r11,8), %xmm2   # q_2
    movsd   %xmm0, %xmm3
    movsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm4        # 2q_1
    subsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm3        # t1 = q_0 - 2q_1 + q_2
    movsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm4        # 2q_0
    addsd   %xmm0, %xmm4        # 3q_0
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5        # 2q_1
    addsd   %xmm5, %xmm5        # 4q_1
    subsd   %xmm5, %xmm4
    addsd   %xmm2, %xmm4        # t2 = 3q_0 - 4q_1 + q_2
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    movsd   %xmm7, %xmm5        # 13/12
    mulsd   %xmm5, %xmm3
    movsd   %xmm8, %xmm5        # 1/4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -864(%rbp)   # beta3

    # tau5 = |beta1 - beta3|
    movsd   -848(%rbp), %xmm0
    subsd   -864(%rbp), %xmm0
    andpd   ABS_MASK(%rip), %xmm0
    movsd   %xmm0, -872(%rbp)   # tau5

    # alpha+_k = g+_k * (1 + tau5 / (beta_k + 1e-36))
    # g+ = (0.1, 0.6, 0.3) load from memory
    movsd   -848(%rbp), %xmm0   # beta1
    addsd   %xmm6, %xmm0        # +1e-36
    movsd   -872(%rbp), %xmm1   # tau5
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1       # +1.0
    movsd   C_0P10(%rip), %xmm0 # g+0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)   # alpha+_0

    movsd   -856(%rbp), %xmm0   # beta2
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P60(%rip), %xmm0 # g+1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)   # alpha+_1

    movsd   -864(%rbp), %xmm0   # beta3
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P30(%rip), %xmm0 # g+2
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)   # alpha+_2

    # Sum alpha+
    movsd   -880(%rbp), %xmm0
    addsd   -888(%rbp), %xmm0
    addsd   -896(%rbp), %xmm0
    movsd   -880(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)   # omega+_0
    movsd   -888(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)   # omega+_1
    movsd   -896(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)   # omega+_2

    # q+ = f_C * (sum omega+_k P_k) + (1-f_C)*q_0
    movsd   -1568(%rbp), %xmm0   # f_C (C=3)
    movsd   -880(%rbp), %xmm1
    mulsd   -800(%rbp), %xmm1   # omega+_0 * P1
    movsd   -888(%rbp), %xmm2
    mulsd   -808(%rbp), %xmm2   # omega+_1 * P2
    addsd   %xmm2, %xmm1
    movsd   -896(%rbp), %xmm2
    mulsd   -816(%rbp), %xmm2   # omega+_2 * P3
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1        # f_C * sum
    movsd   %xmm14, %xmm2
    subsd   %xmm0, %xmm2        # 1 - f_C
    movsd   3*56+0(%rdi,%r11,8), %xmm3 # q_0
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1552(%rbp,%r11,8) # C3_q+[v]

    # alpha-_k = g-_k * (1 + tau5 / (beta_k + 1e-36))
    # g- = (0.3, 0.6, 0.1)
    movsd   -848(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P30(%rip), %xmm0 # g-0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)

    movsd   -856(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P60(%rip), %xmm0 # g-1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)

    movsd   -864(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P10(%rip), %xmm0 # g-2
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)

    # Sum alpha-
    movsd   -880(%rbp), %xmm0
    addsd   -888(%rbp), %xmm0
    addsd   -896(%rbp), %xmm0
    movsd   -880(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)
    movsd   -888(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)
    movsd   -896(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)

    # q- = f_C * (sum omega-_k M_k) + (1-f_C)*q_0
    movsd   -1568(%rbp), %xmm0
    movsd   -880(%rbp), %xmm1
    mulsd   -824(%rbp), %xmm1   # M1
    movsd   -888(%rbp), %xmm2
    mulsd   -832(%rbp), %xmm2   # M2
    addsd   %xmm2, %xmm1
    movsd   -896(%rbp), %xmm2
    mulsd   -840(%rbp), %xmm2   # M3
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm2
    subsd   %xmm0, %xmm2
    movsd   3*56+0(%rdi,%r11,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1496(%rbp,%r11,8) # C3_q-[v]

    # Clamp: if (q+ - q0)*(q0 - q-) <= 0, both become q_0
    movsd   -1552(%rbp,%r11,8), %xmm0
    movsd   3*56+0(%rdi,%r11,8), %xmm1
    movsd   -1496(%rbp,%r11,8), %xmm2
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd C_0P0(%rip), %xmm0
    jbe     clamp_c3
    jmp     after_clamp_c3
clamp_c3:
    movsd   3*56+0(%rdi,%r11,8), %xmm0
    movsd   %xmm0, -1552(%rbp,%r11,8)
    movsd   %xmm0, -1496(%rbp,%r11,8)
after_clamp_c3:

    # --- Cell C=4 (window idx 4), f_C at -1576(%rbp) ---
    # q_m2=w[2], q_m1=w[3], q_0=w[4], q_1=w[5], q_2=w[6]
    movsd   2*56+0(%rdi,%r11,8), %xmm0
    movsd   3*56+0(%rdi,%r11,8), %xmm1
    movsd   4*56+0(%rdi,%r11,8), %xmm2
    movsd   5*56+0(%rdi,%r11,8), %xmm3
    movsd   6*56+0(%rdi,%r11,8), %xmm4

    # P1
    movsd   %xmm9, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm10, %xmm0
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm5
    movsd   %xmm11, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -800(%rbp)

    # P2
    movsd   %xmm12, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm9, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -808(%rbp)

    # P3
    movsd   %xmm9, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm12, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -816(%rbp)

    # M1
    movsd   %xmm12, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm9, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -824(%rbp)

    # M2
    movsd   %xmm9, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm13, %xmm0
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm12, %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -832(%rbp)

    # M3
    movsd   %xmm11, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm10, %xmm0
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm5
    movsd   %xmm9, %xmm0
    mulsd   %xmm4, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, -840(%rbp)

    # Beta1
    movsd   %xmm0, %xmm5        # q_m2
    movsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm0        # 2q_m1
    subsd   %xmm0, %xmm5
    addsd   %xmm2, %xmm5        # t1
    movsd   2*56+0(%rdi,%r11,8), %xmm0   # q_m2
    movsd   3*56+0(%rdi,%r11,8), %xmm1   # q_m1
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm3
    subsd   %xmm3, %xmm2
    movsd   4*56+0(%rdi,%r11,8), %xmm3   # q_0
    movsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm4
    addsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2        # t2
    mulsd   %xmm5, %xmm5
    mulsd   %xmm2, %xmm2
    movsd   %xmm7, %xmm3
    mulsd   %xmm3, %xmm5
    movsd   %xmm8, %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm5
    movsd   %xmm5, -848(%rbp)

    # Beta2
    movsd   3*56+0(%rdi,%r11,8), %xmm0   # q_m1
    movsd   4*56+0(%rdi,%r11,8), %xmm1   # q_0
    movsd   5*56+0(%rdi,%r11,8), %xmm2   # q_1
    movsd   %xmm0, %xmm3
    movsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm4
    subsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm3        # t1
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4        # t2
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    movsd   %xmm7, %xmm5
    mulsd   %xmm5, %xmm3
    movsd   %xmm8, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -856(%rbp)

    # Beta3
    movsd   4*56+0(%rdi,%r11,8), %xmm0   # q_0
    movsd   5*56+0(%rdi,%r11,8), %xmm1   # q_1
    movsd   6*56+0(%rdi,%r11,8), %xmm2   # q_2
    movsd   %xmm0, %xmm3
    movsd   %xmm1, %xmm4
    addsd   %xmm4, %xmm4
    subsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm3        # t1
    movsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm4
    addsd   %xmm0, %xmm4        # 3q_0
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm5        # 4q_1
    subsd   %xmm5, %xmm4
    addsd   %xmm2, %xmm4        # t2
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    movsd   %xmm7, %xmm5
    mulsd   %xmm5, %xmm3
    movsd   %xmm8, %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -864(%rbp)

    # tau5
    movsd   -848(%rbp), %xmm0
    subsd   -864(%rbp), %xmm0
    andpd   ABS_MASK(%rip), %xmm0
    movsd   %xmm0, -872(%rbp)

    # alpha+
    movsd   -848(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P10(%rip), %xmm0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)

    movsd   -856(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P60(%rip), %xmm0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)

    movsd   -864(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P30(%rip), %xmm0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)

    movsd   -880(%rbp), %xmm0
    addsd   -888(%rbp), %xmm0
    addsd   -896(%rbp), %xmm0
    movsd   -880(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)
    movsd   -888(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)
    movsd   -896(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)

    # q+ for C=4
    movsd   -1576(%rbp), %xmm0
    movsd   -880(%rbp), %xmm1
    mulsd   -800(%rbp), %xmm1
    movsd   -888(%rbp), %xmm2
    mulsd   -808(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -896(%rbp), %xmm2
    mulsd   -816(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm2
    subsd   %xmm0, %xmm2
    movsd   4*56+0(%rdi,%r11,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1440(%rbp,%r11,8) # C4_q+[v]

    # alpha-
    movsd   -848(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P30(%rip), %xmm0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)

    movsd   -856(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P60(%rip), %xmm0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)

    movsd   -864(%rbp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   -872(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm14, %xmm1
    movsd   C_0P10(%rip), %xmm0
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)

    movsd   -880(%rbp), %xmm0
    addsd   -888(%rbp), %xmm0
    addsd   -896(%rbp), %xmm0
    movsd   -880(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -880(%rbp)
    movsd   -888(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -888(%rbp)
    movsd   -896(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -896(%rbp)

    # q- for C=4
    movsd   -1576(%rbp), %xmm0
    movsd   -880(%rbp), %xmm1
    mulsd   -824(%rbp), %xmm1
    movsd   -888(%rbp), %xmm2
    mulsd   -832(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -896(%rbp), %xmm2
    mulsd   -840(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm14, %xmm2
    subsd   %xmm0, %xmm2
    movsd   4*56+0(%rdi,%r11,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -1384(%rbp,%r11,8) # C4_q-[v]

    # Clamp C=4
    movsd   -1440(%rbp,%r11,8), %xmm0
    movsd   4*56+0(%rdi,%r11,8), %xmm1
    movsd   -1384(%rbp,%r11,8), %xmm2
    subsd   %xmm1, %xmm0
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd C_0P0(%rip), %xmm0
    jbe     clamp_c4
    jmp     after_clamp_c4
clamp_c4:
    movsd   4*56+0(%rdi,%r11,8), %xmm0
    movsd   %xmm0, -1440(%rbp,%r11,8)
    movsd   %xmm0, -1384(%rbp,%r11,8)
after_clamp_c4:

    incq    %r11
    jmp     recon_var_loop
recon_var_done:

    # ---------------------------------------------------------
    # 4. Face States at face f (A=C=3, B=C=4)
    # V_L = C3_q+ (-1552), V_R = C4_q- (-1384)
    # Apply rho_min, p_min. Store to V_L (-1328..-1272), V_R (-1272..-1216)
    # Offsets: rho=0, u=8, v=16, w=24, p=32, gamma=40, eps=48
    # ---------------------------------------------------------
    movsd   -1552(%rbp), %xmm0       # rho_L
    movsd   -16(%rbp), %xmm1         # smalldens
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -1328(%rbp)
    movsd   -1544(%rbp), %xmm0       # u_L
    movsd   %xmm0, -1320(%rbp)
    movsd   -1536(%rbp), %xmm0       # v_L
    movsd   %xmm0, -1312(%rbp)
    movsd   -1528(%rbp), %xmm0       # w_L
    movsd   %xmm0, -1304(%rbp)
    movsd   -1520(%rbp), %xmm0       # p_L
    movsd   -24(%rbp), %xmm1         # smallpres
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -1296(%rbp)
    movsd   -1512(%rbp), %xmm0       # gamma_L
    movsd   %xmm0, -1288(%rbp)
    movsd   -1504(%rbp), %xmm0       # eps_L
    movsd   %xmm0, -1280(%rbp)

    movsd   -1384(%rbp), %xmm0       # rho_R
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -1272(%rbp)
    movsd   -1376(%rbp), %xmm0       # u_R
    movsd   %xmm0, -1264(%rbp)
    movsd   -1368(%rbp), %xmm0       # v_R
    movsd   %xmm0, -1256(%rbp)
    movsd   -1360(%rbp), %xmm0       # w_R
    movsd   %xmm0, -1248(%rbp)
    movsd   -1352(%rbp), %xmm0       # p_R
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -1240(%rbp)
    movsd   -1344(%rbp), %xmm0       # gamma_R
    movsd   %xmm0, -1232(%rbp)
    movsd   -1336(%rbp), %xmm0       # eps_R
    movsd   %xmm0, -1224(%rbp)

    # H = (shock_A != 0) or (shock_B != 0)
    movq    -64(%rbp), %rax          # shock base
    movq    (%rax,%r10,8), %rcx      # shock[f]
    movq    8(%rax,%r10,8), %rdx     # shock[f+1]
    orq     %rdx, %rcx
    setne   %cl
    movzbq  %cl, %rcx
    movq    %rcx, -1128(%rbp)        # H

    # ---------------------------------------------------------
    # 5. Riemann Solve
    # Load V_L, V_R
    # ---------------------------------------------------------
    movsd   -1328(%rbp), %xmm0       # rho_L
    movsd   -1320(%rbp), %xmm1       # u_L
    movsd   -1312(%rbp), %xmm2       # v_L
    movsd   -1304(%rbp), %xmm3       # w_L
    movsd   -1296(%rbp), %xmm4       # p_L
    movsd   -1288(%rbp), %xmm5       # gamma_L
    movsd   -1280(%rbp), %xmm6       # eps_L

    movsd   -1272(%rbp), %xmm7       # rho_R
    movsd   -1264(%rbp), %xmm8       # u_R
    movsd   -1256(%rbp), %xmm9       # v_R
    movsd   -1248(%rbp), %xmm10      # w_R
    movsd   -1240(%rbp), %xmm11      # p_R
    movsd   -1232(%rbp), %xmm12      # gamma_R
    movsd   -1224(%rbp), %xmm13      # eps_R

    # Check tiny: if (0 < rho_s < tau) or (0 < p_s < tau) for either side -> F^R = 0
    movsd   -8(%rbp), %xmm14         # tau
    movsd   C_0P0(%rip), %xmm15
    ucomisd %xmm15, %xmm0
    jbe     check_rho_R
    ucomisd %xmm14, %xmm0
    jb      zero_riemann_flux
check_rho_R:
    ucomisd %xmm15, %xmm7
    jbe     check_p_L
    ucomisd %xmm14, %xmm7
    jb      zero_riemann_flux
check_p_L:
    ucomisd %xmm15, %xmm4
    jbe     check_p_R
    ucomisd %xmm14, %xmm4
    jb      zero_riemann_flux
check_p_R:
    ucomisd %xmm15, %xmm11
    jbe     riemann_nonzero
    ucomisd %xmm14, %xmm11
    jb      zero_riemann_flux

riemann_nonzero:
    # a^2 = gamma * p / rho, c = sqrt(a^2)
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14          # c_L
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15          # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm0
    subsd   %xmm14, %xmm0
    movsd   %xmm8, %xmm1
    subsd   %xmm15, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -1080(%rbp)       # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0
    movsd   %xmm8, %xmm1
    addsd   %xmm15, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -1088(%rbp)       # S_R

    # Compute U_L, F_L, U_R, F_R
    # U at -1024..-1064 (5*8=40), F at -984..-1024
    # U: rho, rho*u, rho*v, rho*w, E
    # F: rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u
    # E = 0.5*rho*(u^2+v^2+w^2) + eps
    # Left
    movsd   %xmm0, -1024(%rbp)       # U_L0
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, -1016(%rbp)      # U_L1
    movsd   %xmm0, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm14, -1008(%rbp)      # U_L2
    movsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, -1000(%rbp)      # U_L3
    movsd   %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm0, %xmm14
    mulsd   C_0P5(%rip), %xmm14
    addsd   %xmm6, %xmm14
    movsd   %xmm14, -992(%rbp)       # U_L4 (E_L)

    movsd   -1016(%rbp), %xmm14      # F_L0 = rho*u
    movsd   %xmm14, -1024(%rbp)      # reuse -1024 for F_L0? Let's use separate area: F_L at -1024..-984? Actually we need both U and F. Let's put F_L at -984..-944.
    # We'll store F_L at -984(%rbp) to -944(%rbp)
    movsd   %xmm14, -984(%rbp)
    movsd   %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm0, %xmm14
    addsd   %xmm4, %xmm14
    movsd   %xmm14, -976(%rbp)      # F_L1
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm14, -968(%rbp)      # F_L2
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, -960(%rbp)      # F_L3
    movsd   -992(%rbp), %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, -952(%rbp)      # F_L4

    # Right
    movsd   %xmm7, -944(%rbp)       # U_R0
    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, -936(%rbp)      # U_R1
    movsd   %xmm7, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm14, -928(%rbp)      # U_R2
    movsd   %xmm7, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, -920(%rbp)      # U_R3
    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm7, %xmm14
    mulsd   C_0P5(%rip), %xmm14
    addsd   %xmm13, %xmm14
    movsd   %xmm14, -912(%rbp)      # U_R4 (E_R)

    movsd   -936(%rbp), %xmm14      # F_R0
    movsd   %xmm14, -904(%rbp)
    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm11, %xmm14
    movsd   %xmm14, -896(%rbp)      # F_R1
    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm14, -888(%rbp)      # F_R2
    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, -880(%rbp)      # F_R3
    movsd   -912(%rbp), %xmm14
    addsd   %xmm11, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, -872(%rbp)      # F_R4

    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    movsd   -1088(%rbp), %xmm0       # S_R
    subsd   %xmm8, %xmm0            # S_R - u_R
    movsd   %xmm7, %xmm1
    mulsd   %xmm8, %xmm1            # rho_R u_R
    mulsd   %xmm0, %xmm1            # rho_R u_R (S_R - u_R)

    movsd   %xmm1, %xmm15           # save rho_R u_R (S_R - u_R)
    movsd   -1080(%rbp), %xmm0       # S_L
    subsd   -1320(%rbp), %xmm0       # S_L - u_L (u_L at -1320)
    movsd   -1328(%rbp), %xmm1       # rho_L
    mulsd   %xmm0, %xmm1            # rho_L (S_L - u_L)
    movsd   %xmm1, %xmm14           # save denom part L
    movsd   -1016(%rbp), %xmm1       # rho_L u_L (from U_L1)
    mulsd   %xmm0, %xmm1            # rho_L u_L (S_L - u_L)

    # Numerator = rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R
    movsd   %xmm15, %xmm0
    subsd   %xmm1, %xmm0
    addsd   -1296(%rbp), %xmm0       # p_L
    subsd   -1240(%rbp), %xmm0       # p_R

    # Denominator = rho_R (S_R - u_R) - rho_L (S_L - u_L)
    movsd   -1272(%rbp), %xmm1       # rho_R
    movsd   -1088(%rbp), %xmm2       # S_R
    subsd   -1264(%rbp), %xmm2       # S_R - u_R
    mulsd   %xmm1, %xmm2            # rho_R (S_R - u_R)
    subsd   %xmm14, %xmm2           # - rho_L (S_L - u_L)

    divsd   %xmm2, %xmm0
    movsd   %xmm0, -1064(%rbp)       # q_star

    # p* = rho_L N_L (q* - u_L) + p_L, N_L = S_L - u_L
    movsd   -1064(%rbp), %xmm0       # q*
    subsd   -1320(%rbp), %xmm0       # q* - u_L
    movsd   -1080(%rbp), %xmm1
    subsd   -1320(%rbp), %xmm1       # N_L
    mulsd   %xmm1, %xmm0
    mulsd   -1328(%rbp), %xmm0       # rho_L
    addsd   -1296(%rbp), %xmm0       # p_L
    movsd   %xmm0, -1072(%rbp)       # p_star

    # U*_L
    # D_L = S_L - q*
    movsd   -1080(%rbp), %xmm0
    subsd   -1064(%rbp), %xmm0
    movsd   %xmm0, -1096(%rbp)       # D_L
    # N_L = S_L - u_L (in %xmm1)
    # U*_L0 = rho_L N_L / D_L
    movsd   -1328(%rbp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   -1096(%rbp), %xmm0
    movsd   %xmm0, -1104(%rbp)       # U*_L0
    # U*_L1 = U*_L0 * q*
    mulsd   -1064(%rbp), %xmm0
    movsd   %xmm0, -1112(%rbp)       # U*_L1
    # U*_L2 = rho_L v_L N_L / D_L
    movsd   -1328(%rbp), %xmm0
    mulsd   -1312(%rbp), %xmm0       # rho_L v_L
    mulsd   %xmm1, %xmm0
    divsd   -1096(%rbp), %xmm0
    movsd   %xmm0, -1120(%rbp)       # U*_L2
    # U*_L3 = rho_L w_L N_L / D_L
    movsd   -1328(%rbp), %xmm0
    mulsd   -1304(%rbp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   -1096(%rbp), %xmm0
    movsd   %xmm0, -1128(%rbp)       # U*_L3
    # U*_L4 = (E_L N_L + p* q* - p_L u_L) / D_L
    movsd   -992(%rbp), %xmm0       # E_L
    mulsd   %xmm1, %xmm0
    movsd   -1072(%rbp), %xmm1       # p*
    mulsd   -1064(%rbp), %xmm1       # p* q*
    addsd   %xmm1, %xmm0
    movsd   -1296(%rbp), %xmm1       # p_L
    mulsd   -1320(%rbp), %xmm1       # p_L u_L
    subsd   %xmm1, %xmm0
    divsd   -1096(%rbp), %xmm0
    movsd   %xmm0, -1136(%rbp)       # U*_L4

    # U*_R
    # N_R = S_R - u_R
    movsd   -1088(%rbp), %xmm0
    subsd   -1264(%rbp), %xmm0
    movsd   %xmm0, -1144(%rbp)       # N_R
    # D_R = S_R - q*
    movsd   -1088(%rbp), %xmm1
    subsd   -1064(%rbp), %xmm1
    movsd   %xmm1, -1152(%rbp)       # D_R
    # U*_R0 = rho_R N_R / D_R
    movsd   -1272(%rbp), %xmm1       # rho_R
    mulsd   -1144(%rbp), %xmm1
    divsd   -1152(%rbp), %xmm1
    movsd   %xmm1, -1160(%rbp)       # U*_R0
    # U*_R1 = U*_R0 * q*
    mulsd   -1064(%rbp), %xmm1
    movsd   %xmm1, -1168(%rbp)       # U*_R1
    # U*_R2 = rho_R v_R N_R / D_R
    movsd   -1272(%rbp), %xmm1
    mulsd   -1256(%rbp), %xmm1
    mulsd   -1144(%rbp), %xmm1
    divsd   -1152(%rbp), %xmm1
    movsd   %xmm1, -1176(%rbp)       # U*_R2
    # U*_R3 = rho_R w_R N_R / D_R
    movsd   -1272(%rbp), %xmm1
    mulsd   -1248(%rbp), %xmm1
    mulsd   -1144(%rbp), %xmm1
    divsd   -1152(%rbp), %xmm1
    movsd   %xmm1, -1184(%rbp)       # U*_R3
    # U*_R4 = (E_R N_R + p* q* - p_R u_R) / D_R
    movsd   -912(%rbp), %xmm1       # E_R
    mulsd   -1144(%rbp), %xmm1
    movsd   -1072(%rbp), %xmm0
    mulsd   -1064(%rbp), %xmm0
    addsd   %xmm0, %xmm1
    movsd   -1240(%rbp), %xmm0       # p_R
    mulsd   -1264(%rbp), %xmm0       # p_R u_R
    subsd   %xmm0, %xmm1
    divsd   -1152(%rbp), %xmm1
    movsd   %xmm1, -1192(%rbp)       # U*_R4

    # Hybrid check
    movq    -40(%rbp), %rax          # hybrid
    testq   %rax, %rax
    jz      standard_hllc
    movq    -1128(%rbp), %rax        # H
    testq   %rax, %rax
    jz      standard_hllc

    # Hybrid Riemann
    # F^R = F_L if S_L > 0
    # F^R = F_R if S_L <= 0 and S_R < 0
    # F^R = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) otherwise
    movsd   -1080(%rbp), %xmm0       # S_L
    ucomisd C_0P0(%rip), %xmm0
    ja      hybrid_FL
    movsd   -1088(%rbp), %xmm0       # S_R
    ucomisd C_0P0(%rip), %xmm0
    jb      hybrid_FR
    # Else: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd   -1088(%rbp), %xmm0       # S_R
    movsd   -1080(%rbp), %xmm1       # S_L
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2            # S_R S_L
    movsd   %xmm0, %xmm3
    subsd   %xmm1, %xmm3            # S_R - S_L
    # Compute for 5 components
    # k=0
    movsd   -984(%rbp), %xmm4       # F_L0
    mulsd   %xmm0, %xmm4
    movsd   -904(%rbp), %xmm5       # F_R0
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -944(%rbp), %xmm5       # U_R0
    subsd   -1024(%rbp), %xmm5       # U_R0 - U_L0
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -864(%rbp)       # F_R_final0
    # k=1
    movsd   -976(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -896(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -936(%rbp), %xmm5
    subsd   -1016(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -856(%rbp)
    # k=2
    movsd   -968(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -888(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -928(%rbp), %xmm5
    subsd   -1008(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -848(%rbp)
    # k=3
    movsd   -960(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -880(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -920(%rbp), %xmm5
    subsd   -1000(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -840(%rbp)
    # k=4
    movsd   -952(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   -872(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -912(%rbp), %xmm5
    subsd   -992(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -832(%rbp)
    movq    $-864, %rax             # pointer to final flux
    jmp     flux_computed

hybrid_FL:
    movq    $-984, %rax             # F_L base
    jmp     flux_computed

hybrid_FR:
    movq    $-904, %rax             # F_R base
    jmp     flux_computed

standard_hllc:
    # Standard HLLC flux selection
    # F^R = F_L if S_L >= 0
    # F_L + S_L (U*_L - U_L) if S_L < 0 and q* >= 0
    # F_R + S_R (U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
    # F_R otherwise
    movsd   -1080(%rbp), %xmm0       # S_L
    ucomisd C_0P0(%rip), %xmm0
    jae     std_FL

    # S_L < 0
    movsd   -1064(%rbp), %xmm0       # q*
    ucomisd C_0P0(%rip), %xmm0
    jae     std_FL_SL_UstarL

    # q* < 0
    movsd   -1088(%rbp), %xmm0       # S_R
    ucomisd C_0P0(%rip), %xmm0
    jae     std_FR_SR_UstarR

    # S_R < 0 -> F_R
    movq    $-904, %rax
    jmp     flux_computed

std_FL:
    movq    $-984, %rax
    jmp     flux_computed

std_FL_SL_UstarL:
    # F_L + S_L (U*_L - U_L)
    movsd   -1080(%rbp), %xmm0       # S_L
    # k=0
    movsd   -984(%rbp), %xmm1
    movsd   -1104(%rbp), %xmm2
    subsd   -1024(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -864(%rbp)
    # k=1
    movsd   -976(%rbp), %xmm1
    movsd   -1112(%rbp), %xmm2
    subsd   -1016(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -856(%rbp)
    # k=2
    movsd   -968(%rbp), %xmm1
    movsd   -1120(%rbp), %xmm2
    subsd   -1008(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -848(%rbp)
    # k=3
    movsd   -960(%rbp), %xmm1
    movsd   -1128(%rbp), %xmm2
    subsd   -1000(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -840(%rbp)
    # k=4
    movsd   -952(%rbp), %xmm1
    movsd   -1136(%rbp), %xmm2
    subsd   -992(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -832(%rbp)
    movq    $-864, %rax
    jmp     flux_computed

std_FR_SR_UstarR:
    # F_R + S_R (U*_R - U_R)
    movsd   -1088(%rbp), %xmm0       # S_R
    movsd   -904(%rbp), %xmm1
    movsd   -1160(%rbp), %xmm2
    subsd   -944(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -864(%rbp)
    movsd   -896(%rbp), %xmm1
    movsd   -1168(%rbp), %xmm2
    subsd   -936(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -856(%rbp)
    movsd   -888(%rbp), %xmm1
    movsd   -1176(%rbp), %xmm2
    subsd   -928(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -848(%rbp)
    movsd   -880(%rbp), %xmm1
    movsd   -1184(%rbp), %xmm2
    subsd   -920(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -840(%rbp)
    movsd   -872(%rbp), %xmm1
    movsd   -1192(%rbp), %xmm2
    subsd   -912(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -832(%rbp)
    movq    $-864, %rax
    jmp     flux_computed

zero_riemann_flux:
    # Zero flux at -864..-832
    movsd   C_0P0(%rip), %xmm0
    movsd   %xmm0, -864(%rbp)
    movsd   %xmm0, -856(%rbp)
    movsd   %xmm0, -848(%rbp)
    movsd   %xmm0, -840(%rbp)
    movsd   %xmm0, -832(%rbp)
    movq    $-864, %rax

flux_computed:
    # Store flux to output flux[5*f + v]
    movq    -72(%rbp), %rcx         # flux base
    imulq   $40, %r10, %rdx         # 5*8=40 per face
    addq    %rcx, %rdx              # flux + 40*f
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

    # ---------------------------------------------------------
    # 6. Artificial Viscosity
    # nu = cvisc * max(u_A - u_B, 0)
    # u_A = window[3].u (cell f-1), u_B = window[4].u (cell f)
    # W_C = (rho, rho*u, E^v) with E^v = 0.5*rho*|u|^2 + eps (unreconstructed)
    # F^v = F^R + nu * (W_A - W_B) added to mass, x-mom, energy
    # ---------------------------------------------------------
    movsd   3*56+8(%rdi), %xmm0     # u_A
    movsd   4*56+8(%rdi), %xmm1     # u_B
    subsd   %xmm1, %xmm0
    maxsd   C_0P0(%rip), %xmm0
    mulsd   -32(%rbp), %xmm0        # cvisc
    movsd   %xmm0, -1040(%rbp)       # nu

    # W_A from window[3]
    movsd   3*56+0(%rdi), %xmm0     # rho_A
    movsd   %xmm0, -1032(%rbp)       # W_A0
    movsd   3*56+8(%rdi), %xmm1     # u_A
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1024(%rbp)       # W_A1
    # E^v_A
    movsd   3*56+8(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   3*56+16(%rdi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   3*56+24(%rdi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   C_0P5(%rip), %xmm2
    addsd   3*56+48(%rdi), %xmm2
    movsd   %xmm2, -1016(%rbp)       # W_A2

    # W_B from window[4]
    movsd   4*56+0(%rdi), %xmm0
    movsd   %xmm0, -1008(%rbp)       # W_B0
    movsd   4*56+8(%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -1000(%rbp)       # W_B1
    movsd   4*56+8(%rdi), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   4*56+16(%rdi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   4*56+24(%rdi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   C_0P5(%rip), %xmm2
    addsd   4*56+48(%rdi), %xmm2
    movsd   %xmm2, -992(%rbp)        # W_B2

    # Add nu*(W_A - W_B) to output flux (mass, x-mom, energy)
    movsd   -1040(%rbp), %xmm0       # nu
    # mass (index 0)
    movsd   -1032(%rbp), %xmm1
    subsd   -1008(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
    # x-mom (index 1)
    movsd   -1024(%rbp), %xmm1
    subsd   -1000(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%rdx), %xmm1
    movsd   %xmm1, 8(%rdx)
    # energy (index 4)
    movsd   -1016(%rbp), %xmm1
    subsd   -992(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rdx), %xmm1
    movsd   %xmm1, 32(%rdx)

    # ---------------------------------------------------------
    # 7. Shift window and load next cell
    # ---------------------------------------------------------
    # Shift cells 1..7 to 0..6 (7 cells * 56 bytes = 392 bytes)
    leaq    56(%rdi), %rsi
    movq    %rdi, %rdi
    movq    $49, %rcx               # 49 doubles = 392 bytes
    cld
    rep movsq                       # moves 8 bytes each

    # Load new cell f+4 at window index 7 (offset 7*56 = 392)
    movq    %r10, %rax
    addq    $4, %rax                # cell index f+4
    imulq   $56, %rax, %rcx
    addq    -56(%rbp), %rcx         # q base
    addq    $224, %rcx              # q + 56*(cell+4)
    leaq    392(%rdi), %rsi
    movq    $7, %rcx
    cld
    rep movsq

    incq    %r10
    jmp     loop_face

end_loop:
    addq    $2048, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
