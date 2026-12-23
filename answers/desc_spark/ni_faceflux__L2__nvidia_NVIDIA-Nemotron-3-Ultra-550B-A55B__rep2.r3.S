.section .rodata
.align 32
const_one_third:        .double 0.33333333333333331
const_seven_sixths:     .double 1.1666666666666667
const_eleven_sixths:    .double 1.8333333333333333
const_one_sixth:        .double 0.16666666666666666
const_five_sixths:      .double 0.83333333333333337
const_thirteen_twelfths: .double 1.0833333333333333
const_one_fourth:       .double 0.25
const_eta:              .double 1e-99
const_epsilon:          .double 1e-36
const_half:             .double 0.5
const_denom_a:          .double 0.1
const_denom_f:          .double 0.5
const_085:              .double 0.85
const_075:              .double 0.75
const_025:              .double 0.25
const_one:              .double 1.0
const_zero:             .double 0.0
const_gplus:            .double 0.1, 0.6, 0.3
const_gminus:           .double 0.3, 0.6, 0.1
const_abs_mask:         .quad 0x7fffffffffffffff
const_sign_mask:        .quad 0x8000000000000000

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
    subq    $1408, %rsp          # Stack frame: 1408 bytes

    # Save arguments
    movq    %rdi, %r15           # n
    movq    %rsi, %r12           # q
    movq    %rdx, %r13           # shock
    movq    %rcx, %r14           # hybrid
    movq    %r8, %r11            # flux
    movsd   %xmm0, -8(%rbp)      # tiny
    movsd   %xmm1, -16(%rbp)     # smalldens
    movsd   %xmm2, -24(%rbp)     # smallpres
    movsd   %xmm3, -32(%rbp)     # cvisc

    # Stack offsets:
    # -1408 to -1129: cell buffer (5 cells × 7 doubles = 35 doubles = 280 bytes)
    # -1128 to -969:  reconstructed left states (7 doubles)
    # -968 to -809:   reconstructed right states (7 doubles)
    # -808 to -649:   face states and Riemann temporaries
    # -648 to -569:   final flux components (5 doubles)
    # -568 to -409:   unreconstructed cells A and B (14 doubles)
    # -408 to -329:   WENO temporaries

    # Initialize: compute reconstruction for cell -1 (C = -1)
    movq    $-1, %rbx
    call    compute_cell_reconstruction

    # Copy reconstructed states to "previous" slots (for face 0, A = cell -1)
    leaq    -1128(%rbp), %rsi    # reconstructed left (Q+_C)
    leaq    -968(%rbp), %rdi     # reconstructed right (Q-_C)
    leaq    -1040(%rbp), %rsi    # previous Q+ (for cell A)
    leaq    -880(%rbp), %rdi     # previous Q- (for cell A)
    movq    $7, %rcx
    rep movsq

    # Main loop over cells C = 0 to n
    movq    $0, %rbx
loop_cells:
    cmpq    %r15, %rbx
    jg      end_loop_cells

    call    compute_cell_reconstruction
    call    compute_face_flux

    # Shift current reconstructed to previous for next iteration
    leaq    -1128(%rbp), %rsi    # current Q+
    leaq    -968(%rbp), %rdi     # current Q-
    leaq    -1040(%rbp), %rsi    # previous Q+
    leaq    -880(%rbp), %rdi     # previous Q-
    movq    $7, %rcx
    rep movsq

    incq    %rbx
    jmp     loop_cells

end_loop_cells:
    addq    $1408, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ------------------------------------------------------------
# compute_cell_reconstruction: computes Q+_C and Q-_C for cell C in %rbx
# Input: %rbx = cell index C (-1 to n)
# Uses: %r12 = q, %r15 = n
# Output: Q+_C at -1128(%rbp), Q-_C at -968(%rbp)
# ------------------------------------------------------------
compute_cell_reconstruction:
    # Load 5 cells (C-2 to C+2) into cell buffer at -1408(%rbp)
    leaq    -1408(%rbp), %r10
    movq    %rbx, %rax
    addq    $1, %rax           # C+1 for q indexing (q base is cell -3)
    imulq   $56, %rax          # 7 doubles × 8 = 56 bytes per cell
    addq    %r12, %rax         # q pointer
    movq    $5, %rcx
load_cells_loop:
    movupd  0(%rax), %xmm0
    movupd  16(%rax), %xmm1
    movupd  32(%rax), %xmm2
    movsd   48(%rax), %xmm3
    movupd  %xmm0, 0(%r10)
    movupd  %xmm1, 16(%r10)
    movupd  %xmm2, 32(%r10)
    movsd   %xmm3, 48(%r10)
    addq    $56, %rax
    addq    $56, %r10
    decq    %rcx
    jnz     load_cells_loop

    # Flattening coefficient f_C using pressure (var 4) and velocity u (var 1), gamma (var 5)
    leaq    -1408(%rbp), %r10
    # p_{C+1} - p_{C-1}: cell C+1 is at offset 3*56=168, var 4 at +32; cell C-1 at offset 1*56=56, var 4 at +32
    movsd   200(%r10), %xmm0   # p_{C+1} (cell index 3, var 4)
    movsd   88(%r10), %xmm1    # p_{C-1} (cell index 1, var 4)
    subsd   %xmm1, %xmm0
    andpd   const_abs_mask(%rip), %xmm0        # Delta_p = |p_{C+1} - p_{C-1}|
    
    # p_{C+2} - p_{C-2}: cell C+2 at offset 4*56=224, var 4 at +32 = 256; cell C-2 at offset 0, var 4 at +32 = 32
    movsd   256(%r10), %xmm2   # p_{C+2}
    movsd   32(%r10), %xmm3    # p_{C-2}
    subsd   %xmm3, %xmm2
    andpd   const_abs_mask(%rip), %xmm2
    movsd   const_eta(%rip), %xmm3
    maxsd   %xmm2, %xmm3       # max(eta, |p_{C+2}-p_{C-2}|)
    divsd   %xmm3, %xmm0       # b_C = Delta_p / max(...)
    
    # Z_C = Delta_p / (gamma_C * p_C)
    # gamma_C at cell C (index 2), var 5 = offset 2*56+40 = 152
    # p_C at cell C (index 2), var 4 = offset 2*56+32 = 144
    movsd   152(%r10), %xmm2   # gamma_C
    mulsd   144(%r10), %xmm2   # gamma_C * p_C
    movsd   144(%r10), %xmm3   # p_C (reload)
    subsd   88(%r10), %xmm3    # p_C - p_{C-1}? Wait, Delta_p already computed in xmm0
    # Actually Delta_p is |p_{C+1}-p_{C-1}|, need to recompute without abs for Z?
    # Spec says: Z_C = Delta p_C / (gamma_C p_C) where Delta p_C = |p_{C+1} - p_{C-1}|
    # So use xmm0 (Delta_p) directly
    divsd   %xmm2, %xmm0       # Z_C in xmm0
    
    # a_C = max(0, min(1, (0.85 - b_C) / 0.1))
    movsd   200(%r10), %xmm2   # reload b_C? We lost it. Recompute b_C.
    # Better: save b_C earlier. Let's restructure.
    # We have Delta_p in xmm0 before division. Save it.
    # Actually we need both b_C and Z_C. Let's recompute cleanly.
    jmp     flattening_recompute

flattening_recompute:
    # Reload pressures
    movsd   200(%r10), %xmm0   # p_{C+1}
    movsd   88(%r10), %xmm1    # p_{C-1}
    subsd   %xmm1, %xmm0
    andpd   const_abs_mask(%rip), %xmm0        # Delta_p
    movsd   %xmm0, -408(%rbp)  # save Delta_p
    
    movsd   256(%r10), %xmm2   # p_{C+2}
    movsd   32(%r10), %xmm3    # p_{C-2}
    subsd   %xmm3, %xmm2
    andpd   const_abs_mask(%rip), %xmm2
    movsd   const_eta(%rip), %xmm3
    maxsd   %xmm2, %xmm3
    divsd   %xmm3, %xmm0       # b_C
    movsd   %xmm0, -416(%rbp)  # save b_C
    
    # Z_C = Delta_p / (gamma_C * p_C)
    movsd   -408(%rbp), %xmm0  # Delta_p
    movsd   152(%r10), %xmm2   # gamma_C
    mulsd   144(%r10), %xmm2   # gamma_C * p_C
    divsd   %xmm2, %xmm0       # Z_C
    
    # a_C
    movsd   const_085(%rip), %xmm2
    movsd   -416(%rbp), %xmm3  # b_C
    subsd   %xmm3, %xmm2
    divsd   const_denom_a(%rip), %xmm2
    maxsd   const_zero(%rip), %xmm2
    minsd   const_one(%rip), %xmm2
    
    # f_C: if u_{C+1} < u_C then f_C = max(a_C, min(1, (0.75 - Z_C)/0.5)) else f_C = 1
    movsd   120(%r10), %xmm3   # u_{C+1} (cell 3, var 1 at offset 3*56+8=176? Wait)
    # Cell layout: each cell 7 doubles: 0:rho, 1:u, 2:v, 3:w, 4:p, 5:gamma, 6:eps
    # Cell k at offset k*56
    # Cell C-2: k=0, offset 0
    # Cell C-1: k=1, offset 56
    # Cell C:   k=2, offset 112
    # Cell C+1: k=3, offset 168
    # Cell C+2: k=4, offset 224
    # u is var 1, offset 8 within cell
    # u_{C+1} at 168+8=176
    # u_C at 112+8=120
    movsd   176(%r10), %xmm3   # u_{C+1}
    movsd   120(%r10), %xmm4   # u_C
    ucomisd %xmm4, %xmm3       # compare u_C (xmm4) with u_{C+1} (xmm3)
    jae     f_is_one           # if u_C > u_{C+1} (i.e., u_{C+1} < u_C), compute f
    movsd   const_one(%rip), %xmm0
    jmp     flattening_done
f_is_one:
    movsd   const_075(%rip), %xmm3
    subsd   %xmm0, %xmm3       # 0.75 - Z_C (xmm0 has Z_C)
    divsd   const_denom_f(%rip), %xmm3
    maxsd   const_zero(%rip), %xmm3
    minsd   const_one(%rip), %xmm3
    maxsd   %xmm2, %xmm3       # max(a_C, ...)
    movsd   %xmm3, %xmm0
flattening_done:
    movsd   %xmm0, -400(%rbp)  # save f_C

    # WENO reconstruction for each of 7 variables
    xorq    %rcx, %rcx         # variable index 0..6
recon_var_loop:
    cmpq    $7, %rcx
    jge     recon_var_done

    # Load q_{-2}..q_{+2} for this variable
    leaq    -1408(%rbp), %r10
    movq    %rcx, %rax
    shlq    $3, %rax           # *8
    movsd   0(%r10,%rax), %xmm0     # q_{-2} (cell 0)
    movsd   56(%r10,%rax), %xmm1    # q_{-1} (cell 1)
    movsd   112(%r10,%rax), %xmm2   # q_0 (cell 2)
    movsd   168(%r10,%rax), %xmm3   # q_1 (cell 3)
    movsd   224(%r10,%rax), %xmm4   # q_2 (cell 4)

    # P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0
    movsd   const_one_third(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_seven_sixths(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_eleven_sixths(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -424(%rbp)   # P1

    # P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_1
    movsd   const_one_sixth(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    xorpd   const_sign_mask(%rip), %xmm5
    movsd   const_five_sixths(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_one_third(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -432(%rbp)   # P2

    # P3 = 1/3 q_0 + 5/6 q_1 - 1/6 q_2
    movsd   const_one_third(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_five_sixths(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_one_sixth(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -440(%rbp)   # P3

    # M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0
    movsd   const_one_sixth(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    xorpd   const_sign_mask(%rip), %xmm5
    movsd   const_five_sixths(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_one_third(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -448(%rbp)   # M1

    # M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_1
    movsd   const_one_third(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_five_sixths(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_one_sixth(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -456(%rbp)   # M2

    # M3 = 11/6 q_0 - 7/6 q_1 + 1/3 q_2
    movsd   const_eleven_sixths(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_seven_sixths(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_one_third(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -464(%rbp)   # M3

    # Smoothness indicators
    # beta1 = 13/12 (q_{-2} - 2q_{-1} + q_0)^2 + 1/4 (q_{-2} - 4q_{-1} + 3q_0)^2
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5       # 2q_{-1}
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6       # q_{-2} - 2q_{-1} + q_0
    movsd   %xmm1, %xmm7
    addsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm7       # 4q_{-1}
    movsd   %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7       # 3q_0
    addsd   %xmm7, %xmm8       # q_{-2} - 4q_{-1} + 3q_0
    mulsd   %xmm6, %xmm6
    mulsd   %xmm8, %xmm8
    movsd   const_thirteen_twelfths(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    movsd   const_one_fourth(%rip), %xmm6
    mulsd   %xmm8, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -472(%rbp)   # beta1

    # beta2 = 13/12 (q_{-1} - 2q_0 + q_1)^2 + 1/4 (q_{-1} - q_1)^2
    movsd   %xmm2, %xmm5
    addsd   %xmm2, %xmm5       # 2q_0
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6       # q_{-1} - 2q_0 + q_1
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7       # q_{-1} - q_1
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    movsd   const_thirteen_twelfths(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    movsd   const_one_fourth(%rip), %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -480(%rbp)   # beta2

    # beta3 = 13/12 (q_0 - 2q_1 + q_2)^2 + 1/4 (3q_0 - 4q_1 + q_2)^2
    movsd   %xmm3, %xmm5
    addsd   %xmm3, %xmm5       # 2q_1
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6       # q_0 - 2q_1 + q_2
    movsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm7       # 3q_0
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm8       # 4q_1
    movsd   %xmm7, %xmm7
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7       # 3q_0 - 4q_1 + q_2
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm7
    movsd   const_thirteen_twelfths(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    movsd   const_one_fourth(%rip), %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -488(%rbp)   # beta3

    # tau5 = |beta1 - beta3|
    movsd   -472(%rbp), %xmm5
    subsd   -488(%rbp), %xmm5
    andpd   const_abs_mask(%rip), %xmm5
    movsd   %xmm5, -496(%rbp)   # tau5

    # Weights for + (g+ = 0.1, 0.6, 0.3)
    movsd   const_gplus(%rip), %xmm6
    movsd   const_gplus+8(%rip), %xmm7
    movsd   const_gplus+16(%rip), %xmm8
    # Weights for - (g- = 0.3, 0.6, 0.1)
    movsd   const_gminus(%rip), %xmm9
    movsd   const_gminus+8(%rip), %xmm10
    movsd   const_gminus+16(%rip), %xmm11

    # alpha^+_k = g^+_k * (1 + tau5/(beta_k + eps))
    movsd   -472(%rbp), %xmm5
    addsd   const_epsilon(%rip), %xmm5
    movsd   -496(%rbp), %xmm12
    divsd   %xmm5, %xmm12
    addsd   const_one(%rip), %xmm12
    mulsd   %xmm12, %xmm6
    mulsd   %xmm12, %xmm9

    movsd   -480(%rbp), %xmm5
    addsd   const_epsilon(%rip), %xmm5
    movsd   -496(%rbp), %xmm12
    divsd   %xmm5, %xmm12
    addsd   const_one(%rip), %xmm12
    mulsd   %xmm12, %xmm7
    mulsd   %xmm12, %xmm10

    movsd   -488(%rbp), %xmm5
    addsd   const_epsilon(%rip), %xmm5
    movsd   -496(%rbp), %xmm12
    divsd   %xmm5, %xmm12
    addsd   const_one(%rip), %xmm12
    mulsd   %xmm12, %xmm8
    mulsd   %xmm12, %xmm11

    # Normalize weights
    movsd   %xmm6, %xmm12
    addsd   %xmm7, %xmm12
    addsd   %xmm8, %xmm12       # sum alpha^+
    movsd   %xmm9, %xmm13
    addsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13      # sum alpha^-

    divsd   %xmm12, %xmm6
    divsd   %xmm12, %xmm7
    divsd   %xmm12, %xmm8       # omega^+_k
    divsd   %xmm13, %xmm9
    divsd   %xmm13, %xmm10
    divsd   %xmm13, %xmm11      # omega^-_k

    # q+_C = f_C * sum(omega^+_k P_k) + (1-f_C) q_0
    movsd   -400(%rbp), %xmm12  # f_C
    movsd   const_one(%rip), %xmm13
    subsd   %xmm12, %xmm13      # 1-f_C

    movsd   -424(%rbp), %xmm5   # P1
    mulsd   %xmm6, %xmm5
    movsd   -432(%rbp), %xmm14  # P2
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm5
    movsd   -440(%rbp), %xmm14  # P3
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm5       # sum omega^+ P
    mulsd   %xmm12, %xmm5
    movsd   %xmm2, %xmm14       # q_0
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm5       # q+_C

    # q-_C = f_C * sum(omega^-_k M_k) + (1-f_C) q_0
    movsd   -448(%rbp), %xmm14  # M1
    mulsd   %xmm9, %xmm14
    movsd   -456(%rbp), %xmm15  # M2
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    movsd   -464(%rbp), %xmm15  # M3
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm14      # sum omega^- M
    mulsd   %xmm12, %xmm14
    movsd   %xmm2, %xmm15       # q_0
    mulsd   %xmm13, %xmm15
    addsd   %xmm15, %xmm14      # q-_C

    # Limiter: if (q+_C - q_0)(q_0 - q-_C) <= 0, both become q_0
    movsd   %xmm2, %xmm15
    subsd   %xmm5, %xmm15       # q_0 - q+
    movsd   %xmm2, %xmm0
    subsd   %xmm14, %xmm0       # q_0 - q-
    mulsd   %xmm0, %xmm15
    ucomisd const_zero(%rip), %xmm15
    jg      limiter_done
    movsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm14
limiter_done:
    # Store Q+_C and Q-_C
    leaq    -1128(%rbp), %r10   # Q+_C base
    leaq    -968(%rbp), %r11    # Q-_C base
    movsd   %xmm5, (%r10,%rcx,8)
    movsd   %xmm14, (%r11,%rcx,8)

    incq    %rcx
    jmp     recon_var_loop
recon_var_done:
    ret

# ------------------------------------------------------------
# compute_face_flux: computes flux for face f = %rbx (between cells %rbx-1 and %rbx)
# Uses previous reconstructed states (cell A = %rbx-1) at -1040/-880
# and current reconstructed states (cell B = %rbx) at -1128/-968
# ------------------------------------------------------------
compute_face_flux:
    # Load unreconstructed cells A (C-1) and B (C) for artificial viscosity
    # Cell A = %rbx-1, Cell B = %rbx
    movq    %rbx, %rax
    decq    %rax                # A = C-1
    addq    $3, %rax            # q index offset (+3 for guard cells)
    imulq   $56, %rax
    addq    %r12, %rax
    movupd  0(%rax), %xmm0      # rho_A, u_A
    movupd  16(%rax), %xmm1     # v_A, w_A
    movupd  32(%rax), %xmm2     # p_A, gamma_A
    movsd   48(%rax), %xmm3     # eps_A
    # Store to stack for later use
    movupd  %xmm0, -568(%rbp)   # rho_A, u_A
    movupd  %xmm1, -552(%rbp)   # v_A, w_A
    movupd  %xmm2, -536(%rbp)   # p_A, gamma_A
    movsd   %xmm3, -520(%rbp)   # eps_A

    movq    %rbx, %rax
    addq    $3, %rax            # B = C
    imulq   $56, %rax
    addq    %r12, %rax
    movupd  0(%rax), %xmm0      # rho_B, u_B
    movupd  16(%rax), %xmm1     # v_B, w_B
    movupd  32(%rax), %xmm2     # p_B, gamma_B
    movsd   48(%rax), %xmm3     # eps_B
    movupd  %xmm0, -504(%rbp)   # rho_B, u_B
    movupd  %xmm1, -488(%rbp)   # v_B, w_B
    movupd  %xmm2, -472(%rbp)   # p_B, gamma_B
    movsd   %xmm3, -456(%rbp)   # eps_B

    # Load reconstructed states
    # V_L = Q+_A (previous Q+)
    # V_R = Q-_B (current Q-)
    leaq    -1040(%rbp), %r10   # previous Q+_A
    leaq    -968(%rbp), %r11    # current Q-_B
    movupd  0(%r10), %xmm4      # rho_L, u_L
    movupd  16(%r10), %xmm5     # v_L, w_L
    movupd  32(%r10), %xmm6     # p_L, gamma_L
    movsd   48(%r10), %xmm7     # eps_L
    movupd  0(%r11), %xmm8      # rho_R, u_R
    movupd  16(%r11), %xmm9     # v_R, w_R
    movupd  32(%r11), %xmm10    # p_R, gamma_R
    movsd   48(%r11), %xmm11    # eps_R

    # Apply density and pressure floors
    movsd   -16(%rbp), %xmm0    # smalldens
    movsd   -24(%rbp), %xmm1    # smallpres
    maxsd   %xmm0, %xmm4        # rho_L = max(rho_L, smalldens)
    maxsd   %xmm0, %xmm8        # rho_R = max(rho_R, smalldens)
    maxsd   %xmm1, %xmm6        # p_L = max(p_L, smallpres)
    maxsd   %xmm1, %xmm10       # p_R = max(p_R, smallpres)

    # Check tiny condition: if (0 < rho < tiny) or (0 < p < tiny) for either side -> F^R = 0
    movsd   -8(%rbp), %xmm0     # tiny
    movsd   %xmm4, %xmm12       # rho_L
    ucomisd %xmm0, %xmm12
    jbe     check_left_p
    ucomisd const_zero(%rip), %xmm12
    jbe     check_left_p
    movsd   %xmm6, %xmm12       # p_L
    ucomisd %xmm0, %xmm12
    jbe     zero_riemann
    ucomisd const_zero(%rip), %xmm12
    jbe     zero_riemann
check_left_p:
    movsd   %xmm8, %xmm12       # rho_R
    ucomisd %xmm0, %xmm12
    jbe     check_right_p
    ucomisd const_zero(%rip), %xmm12
    jbe     check_right_p
    movsd   %xmm10, %xmm12      # p_R
    ucomisd %xmm0, %xmm12
    jbe     zero_riemann
    ucomisd const_zero(%rip), %xmm12
    jbe     zero_riemann
check_right_p:
    jmp     riemann_solve

zero_riemann:
    movsd   const_zero(%rip), %xmm0
    movsd   %xmm0, -648(%rbp)   # flux[0]
    movsd   %xmm0, -640(%rbp)   # flux[1]
    movsd   %xmm0, -632(%rbp)   # flux[2]
    movsd   %xmm0, -624(%rbp)   # flux[3]
    movsd   %xmm0, -616(%rbp)   # flux[4]
    jmp     artificial_viscosity

riemann_solve:
    # Extract all variables from xmm registers to named stack slots for clarity
    # Left state
    movsd   %xmm4, -800(%rbp)   # rho_L
    movhpd  %xmm4, -792(%rbp)   # u_L (high 64 bits of xmm4)
    movsd   %xmm5, -784(%rbp)   # v_L
    movhpd  %xmm5, -776(%rbp)   # w_L
    movsd   %xmm6, -768(%rbp)   # p_L
    movhpd  %xmm6, -760(%rbp)   # gamma_L
    movsd   %xmm7, -752(%rbp)   # eps_L
    # Right state
    movsd   %xmm8, -744(%rbp)   # rho_R
    movhpd  %xmm8, -736(%rbp)   # u_R
    movsd   %xmm9, -728(%rbp)   # v_R
    movhpd  %xmm9, -720(%rbp)   # w_R
    movsd   %xmm10, -712(%rbp)  # p_R
    movhpd  %xmm10, -704(%rbp)  # gamma_R
    movsd   %xmm11, -696(%rbp)  # eps_R

    # Load into xmm for computation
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

    # Sound speeds
    mulsd   %xmm4, %xmm5        # gamma_L * p_L
    divsd   %xmm0, %xmm5
    sqrtsd  %xmm5, %xmm5        # c_L
    mulsd   %xmm11, %xmm12
    divsd   %xmm7, %xmm12
    sqrtsd  %xmm12, %xmm12      # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm14
    subsd   %xmm5, %xmm14
    movsd   %xmm8, %xmm15
    subsd   %xmm12, %xmm15
    minsd   %xmm15, %xmm14      # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5? No, xmm5 is c_L. Let's do:
    movsd   %xmm1, %xmm5        # u_L
    addsd   %xmm5, %xmm5? No.
    # Better:
    movsd   -792(%rbp), %xmm5   # u_L
    addsd   %xmm5, %xmm5? No, xmm5 was c_L but we overwrote. Reload c_L.
    # We have c_L in xmm5? No, we used xmm5 for gamma_L. c_L is in xmm5? No, c_L computed in xmm5.
    # After sqrtsd %xmm5, %xmm5, c_L is in xmm5. But then we did movsd %xmm1, %xmm5.
    # Let's save c_L, c_R first.
    movsd   %xmm5, -688(%rbp)   # c_L (xmm5 still has c_L? No, we moved u_L to xmm5)
    # Actually after sqrtsd %xmm5, %xmm5, c_L is in xmm5. Then we did movsd %xmm1, %xmm14 etc.
    # xmm5 is still c_L! Good.
    movsd   %xmm12, -680(%rbp)  # c_R (xmm12 has c_R)
    # Now compute S_R
    movsd   -792(%rbp), %xmm0   # u_L
    addsd   %xmm5, %xmm0        # u_L + c_L
    movsd   -736(%rbp), %xmm1   # u_R
    addsd   %xmm12, %xmm1       # u_R + c_R
    maxsd   %xmm1, %xmm0        # S_R

    movsd   %xmm14, -672(%rbp)  # S_L
    movsd   %xmm0, -664(%rbp)   # S_R

    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    movsd   %xmm1, %xmm0        # u_L
    mulsd   %xmm0, %xmm0
    movsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -800(%rbp), %xmm0   # rho_L
    mulsd   const_half(%rip), %xmm0
    addsd   %xmm6, %xmm0        # E_L
    movsd   %xmm0, -656(%rbp)

    # E_R
    movsd   %xmm8, %xmm0        # u_R
    mulsd   %xmm0, %xmm0
    movsd   %xmm9, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm10, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -744(%rbp), %xmm0   # rho_R
    mulsd   const_half(%rip), %xmm0
    addsd   %xmm13, %xmm0       # E_R
    movsd   %xmm0, -648(%rbp)

    # F_L components
    # mass = rho_L * u_L
    movsd   -800(%rbp), %xmm0
    mulsd   -792(%rbp), %xmm0
    movsd   %xmm0, -640(%rbp)   # F_L_mass
    # xmom = rho_L * u_L^2 + p_L
    movsd   -792(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   -800(%rbp), %xmm1
    addsd   -768(%rbp), %xmm1
    movsd   %xmm1, -632(%rbp)
    # ymom = rho_L * u_L * v_L
    movsd   -800(%rbp), %xmm1
    mulsd   -792(%rbp), %xmm1
    mulsd   -784(%rbp), %xmm1
    movsd   %xmm1, -624(%rbp)
    # zmom = rho_L * u_L * w_L
    movsd   -800(%rbp), %xmm1
    mulsd   -792(%rbp), %xmm1
    mulsd   -776(%rbp), %xmm1
    movsd   %xmm1, -616(%rbp)
    # energy = (E_L + p_L) * u_L
    movsd   -656(%rbp), %xmm1
    addsd   -768(%rbp), %xmm1
    mulsd   -792(%rbp), %xmm1
    movsd   %xmm1, -608(%rbp)

    # F_R components
    movsd   -744(%rbp), %xmm0
    mulsd   -736(%rbp), %xmm0
    movsd   %xmm0, -600(%rbp)   # F_R_mass
    movsd   -736(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   -744(%rbp), %xmm1
    addsd   -712(%rbp), %xmm1
    movsd   %xmm1, -592(%rbp)
    movsd   -744(%rbp), %xmm1
    mulsd   -736(%rbp), %xmm1
    mulsd   -728(%rbp), %xmm1
    movsd   %xmm1, -584(%rbp)
    movsd   -744(%rbp), %xmm1
    mulsd   -736(%rbp), %xmm1
    mulsd   -720(%rbp), %xmm1
    movsd   %xmm1, -576(%rbp)
    movsd   -648(%rbp), %xmm1
    addsd   -712(%rbp), %xmm1
    mulsd   -736(%rbp), %xmm1
    movsd   %xmm1, -568(%rbp)

    # q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / (rho_R*(S_R - u_R) - rho_L*(S_L - u_L))
    movsd   -600(%rbp), %xmm0   # rho_R*u_R
    movsd   -664(%rbp), %xmm1   # S_R
    subsd   -736(%rbp), %xmm1   # S_R - u_R
    mulsd   %xmm1, %xmm0        # rho_R*u_R*(S_R-u_R)
    movsd   -640(%rbp), %xmm2   # rho_L*u_L
    movsd   -672(%rbp), %xmm3   # S_L
    subsd   -792(%rbp), %xmm3   # S_L - u_L
    mulsd   %xmm3, %xmm2        # rho_L*u_L*(S_L-u_L)
    movsd   %xmm0, %xmm4
    subsd   %xmm2, %xmm4
    addsd   -768(%rbp), %xmm4
    subsd   -712(%rbp), %xmm4   # numerator
    # denominator
    movsd   -744(%rbp), %xmm0   # rho_R
    mulsd   %xmm1, %xmm0        # rho_R*(S_R-u_R)
    movsd   -800(%rbp), %xmm2   # rho_L
    mulsd   %xmm3, %xmm2        # rho_L*(S_L-u_L)
    subsd   %xmm2, %xmm0        # denominator
    divsd   %xmm0, %xmm4        # q*
    movsd   %xmm4, -560(%rbp)   # q_star

    # p* = rho_L*(S_L-u_L)*(q*-u_L) + p_L
    movsd   -800(%rbp), %xmm0
    mulsd   %xmm3, %xmm0        # rho_L*(S_L-u_L)
    movsd   -560(%rbp), %xmm1   # q*
    subsd   -792(%rbp), %xmm1   # q*-u_L
    mulsd   %xmm0, %xmm1
    addsd   -768(%rbp), %xmm1   # p*
    movsd   %xmm1, -552(%rbp)   # p_star

    # U*_L and U*_R
    # D_L = S_L - q*
    movsd   -672(%rbp), %xmm0
    subsd   -560(%rbp), %xmm0   # D_L
    # N_L = S_L - u_L (in xmm3)
    # U*_L[0] = rho_L*N_L/D_L
    movsd   -800(%rbp), %xmm2
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -544(%rbp)
    # U*_L[1] = U*_L[0] * q*
    mulsd   -560(%rbp), %xmm2
    movsd   %xmm2, -536(%rbp)
    # U*_L[2] = rho_L*v_L*N_L/D_L
    movsd   -800(%rbp), %xmm2
    mulsd   -784(%rbp), %xmm2
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -528(%rbp)
    # U*_L[3] = rho_L*w_L*N_L/D_L
    movsd   -800(%rbp), %xmm2
    mulsd   -776(%rbp), %xmm2
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -520(%rbp)
    # U*_L[4] = (E_L*N_L + p**q* - p_L*u_L)/D_L
    movsd   -656(%rbp), %xmm2   # E_L
    mulsd   %xmm3, %xmm2
    movsd   -552(%rbp), %xmm4   # p*
    mulsd   -560(%rbp), %xmm4   # p**q*
    movsd   -768(%rbp), %xmm5   # p_L
    mulsd   -792(%rbp), %xmm5   # p_L*u_L
    subsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -512(%rbp)

    # U*_R
    # D_R = S_R - q*
    movsd   -664(%rbp), %xmm0
    subsd   -560(%rbp), %xmm0   # D_R
    # N_R = S_R - u_R
    movsd   -664(%rbp), %xmm3
    subsd   -736(%rbp), %xmm3   # N_R
    # U*_R[0] = rho_R*N_R/D_R
    movsd   -744(%rbp), %xmm2
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -504(%rbp)
    # U*_R[1] = U*_R[0] * q*
    mulsd   -560(%rbp), %xmm2
    movsd   %xmm2, -496(%rbp)
    # U*_R[2] = rho_R*v_R*N_R/D_R
    movsd   -744(%rbp), %xmm2
    mulsd   -728(%rbp), %xmm2
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -488(%rbp)
    # U*_R[3] = rho_R*w_R*N_R/D_R
    movsd   -744(%rbp), %xmm2
    mulsd   -720(%rbp), %xmm2
    mulsd   %xmm3, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -480(%rbp)
    # U*_R[4] = (E_R*N_R + p**q* - p_R*u_R)/D_R
    movsd   -648(%rbp), %xmm2   # E_R
    mulsd   %xmm3, %xmm2
    movsd   -552(%rbp), %xmm4   # p*
    mulsd   -560(%rbp), %xmm4
    movsd   -712(%rbp), %xmm5   # p_R
    mulsd   -736(%rbp), %xmm5   # p_R*u_R
    subsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -472(%rbp)

    # Select Riemann flux F^R
    movsd   -672(%rbp), %xmm0   # S_L
    ucomisd const_zero(%rip), %xmm0
    jae     flux_F_L
    movsd   -560(%rbp), %xmm0   # q*
    ucomisd const_zero(%rip), %xmm0
    jae     flux_SL_neg_qstar_pos
    movsd   -664(%rbp), %xmm0   # S_R
    ucomisd const_zero(%rip), %xmm0
    jae     flux_SL_neg_qstar_neg_SR_pos
    jmp     flux_F_R

flux_F_L:
    movsd   -640(%rbp), %xmm0
    movsd   %xmm0, -648(%rbp)
    movsd   -632(%rbp), %xmm0
    movsd   %xmm0, -640(%rbp)
    movsd   -624(%rbp), %xmm0
    movsd   %xmm0, -632(%rbp)
    movsd   -616(%rbp), %xmm0
    movsd   %xmm0, -624(%rbp)
    movsd   -608(%rbp), %xmm0
    movsd   %xmm0, -616(%rbp)
    jmp     after_flux_select

flux_SL_neg_qstar_pos:
    movsd   -672(%rbp), %xmm7   # S_L
    # mass
    movsd   -800(%rbp), %xmm0
    movsd   -544(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -640(%rbp), %xmm1
    movsd   %xmm1, -648(%rbp)
    # xmom
    movsd   -640(%rbp), %xmm0
    movsd   -536(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -632(%rbp), %xmm1
    movsd   %xmm1, -640(%rbp)
    # ymom
    movsd   -800(%rbp), %xmm0
    mulsd   -784(%rbp), %xmm0
    movsd   -528(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -624(%rbp), %xmm1
    movsd   %xmm1, -632(%rbp)
    # zmom
    movsd   -800(%rbp), %xmm0
    mulsd   -776(%rbp), %xmm0
    movsd   -520(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -616(%rbp), %xmm1
    movsd   %xmm1, -624(%rbp)
    # energy
    movsd   -656(%rbp), %xmm0
    movsd   -512(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -608(%rbp), %xmm1
    movsd   %xmm1, -616(%rbp)
    jmp     after_flux_select

flux_SL_neg_qstar_neg_SR_pos:
    movsd   -664(%rbp), %xmm7   # S_R
    movsd   -744(%rbp), %xmm0
    movsd   -504(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -600(%rbp), %xmm1
    movsd   %xmm1, -648(%rbp)
    movsd   -600(%rbp), %xmm0
    movsd   -496(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -592(%rbp), %xmm1
    movsd   %xmm1, -640(%rbp)
    movsd   -744(%rbp), %xmm0
    mulsd   -728(%rbp), %xmm0
    movsd   -488(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -584(%rbp), %xmm1
    movsd   %xmm1, -632(%rbp)
    movsd   -744(%rbp), %xmm0
    mulsd   -720(%rbp), %xmm0
    movsd   -480(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -576(%rbp), %xmm1
    movsd   %xmm1, -624(%rbp)
    movsd   -648(%rbp), %xmm0
    movsd   -472(%rbp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   -568(%rbp), %xmm1
    movsd   %xmm1, -616(%rbp)
    jmp     after_flux_select

flux_F_R:
    movsd   -600(%rbp), %xmm0
    movsd   %xmm0, -648(%rbp)
    movsd   -592(%rbp), %xmm0
    movsd   %xmm0, -640(%rbp)
    movsd   -584(%rbp), %xmm0
    movsd   %xmm0, -632(%rbp)
    movsd   -576(%rbp), %xmm0
    movsd   %xmm0, -624(%rbp)
    movsd   -568(%rbp), %xmm0
    movsd   %xmm0, -616(%rbp)

after_flux_select:
    # Hybrid flux if hybrid != 0 and (shock_A or shock_B)
    testq   %r14, %r14
    jz      artificial_viscosity
    movq    %rbx, %rax
    decq    %rax                # A = C-1
    addq    $1, %rax            # shock index offset (+1 for guard)
    movq    (%r13,%rax,8), %rdx # shock_A
    movq    %rbx, %rax
    addq    $1, %rax            # B = C
    movq    (%r13,%rax,8), %rax # shock_B
    testq   %rdx, %rdx
    jnz     hybrid_compute
    testq   %rax, %rax
    jz      artificial_viscosity

hybrid_compute:
    # Hybrid HLL: if S_L > 0: F_L; else if S_R < 0: F_R; else (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L)
    movsd   -672(%rbp), %xmm0   # S_L
    ucomisd const_zero(%rip), %xmm0
    ja      hybrid_F_L
    movsd   -664(%rbp), %xmm0   # S_R
    ucomisd const_zero(%rip), %xmm0
    jb      hybrid_F_R

    # Full hybrid formula
    # Denominator: S_R - S_L
    movsd   -664(%rbp), %xmm0
    subsd   -672(%rbp), %xmm0   # S_R - S_L
    # Compute for each component
    # mass
    movsd   -664(%rbp), %xmm1   # S_R
    mulsd   -640(%rbp), %xmm1   # S_R * F_L_mass
    movsd   -672(%rbp), %xmm2   # S_L
    mulsd   -600(%rbp), %xmm2   # S_L * F_R_mass
    subsd   %xmm2, %xmm1
    movsd   -664(%rbp), %xmm2
    mulsd   -672(%rbp), %xmm2   # S_R * S_L
    movsd   -744(%rbp), %xmm3   # rho_R
    subsd   -800(%rbp), %xmm3   # rho_R - rho_L
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -648(%rbp)
    # xmom
    movsd   -664(%rbp), %xmm1
    mulsd   -632(%rbp), %xmm1
    movsd   -672(%rbp), %xmm2
    mulsd   -592(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -664(%rbp), %xmm2
    mulsd   -672(%rbp), %xmm2
    movsd   -744(%rbp), %xmm3
    mulsd   -736(%rbp), %xmm3   # rho_R*u_R
    movsd   -800(%rbp), %xmm4
    mulsd   -792(%rbp), %xmm4   # rho_L*u_L
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -640(%rbp)
    # ymom
    movsd   -664(%rbp), %xmm1
    mulsd   -624(%rbp), %xmm1
    movsd   -672(%rbp), %xmm2
    mulsd   -584(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -664(%rbp), %xmm2
    mulsd   -672(%rbp), %xmm2
    movsd   -744(%rbp), %xmm3
    mulsd   -728(%rbp), %xmm3   # rho_R*v_R
    movsd   -800(%rbp), %xmm4
    mulsd   -784(%rbp), %xmm4   # rho_L*v_L
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -632(%rbp)
    # zmom
    movsd   -664(%rbp), %xmm1
    mulsd   -616(%rbp), %xmm1
    movsd   -672(%rbp), %xmm2
    mulsd   -576(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -664(%rbp), %xmm2
    mulsd   -672(%rbp), %xmm2
    movsd   -744(%rbp), %xmm3
    mulsd   -720(%rbp), %xmm3   # rho_R*w_R
    movsd   -800(%rbp), %xmm4
    mulsd   -776(%rbp), %xmm4   # rho_L*w_L
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -624(%rbp)
    # energy
    movsd   -664(%rbp), %xmm1
    mulsd   -608(%rbp), %xmm1
    movsd   -672(%rbp), %xmm2
    mulsd   -568(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -664(%rbp), %xmm2
    mulsd   -672(%rbp), %xmm2
    movsd   -648(%rbp), %xmm3   # E_R
    subsd   -656(%rbp), %xmm3   # E_R - E_L
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -616(%rbp)
    jmp     artificial_viscosity

hybrid_F_L:
    movsd   -640(%rbp), %xmm0
    movsd   %xmm0, -648(%rbp)
    movsd   -632(%rbp), %xmm0
    movsd   %xmm0, -640(%rbp)
    movsd   -624(%rbp), %xmm0
    movsd   %xmm0, -632(%rbp)
    movsd   -616(%rbp), %xmm0
    movsd   %xmm0, -624(%rbp)
    movsd   -608(%rbp), %xmm0
    movsd   %xmm0, -616(%rbp)
    jmp     artificial_viscosity

hybrid_F_R:
    movsd   -600(%rbp), %xmm0
    movsd   %xmm0, -648(%rbp)
    movsd   -592(%rbp), %xmm0
    movsd   %xmm0, -640(%rbp)
    movsd   -584(%rbp), %xmm0
    movsd   %xmm0, -632(%rbp)
    movsd   -576(%rbp), %xmm0
    movsd   %xmm0, -624(%rbp)
    movsd   -568(%rbp), %xmm0
    movsd   %xmm0, -616(%rbp)

artificial_viscosity:
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   -32(%rbp), %xmm0    # cvisc
    movsd   -568(%rbp), %xmm1   # u_A (from -568: rho_A, u_A)
    movhpd  -568(%rbp), %xmm1   # Actually u_A is high 64 bits of -568? 
    # We stored unreconstructed cells at -568: rho_A, u_A (xmm0 was rho_A, u_A)
    # So -568 has rho_A (low), u_A (high). Let's load properly.
    movsd   -560(%rbp), %xmm1   # u_A (we stored rho_A at -568, u_A at -560? No, movupd stores 16 bytes)
    # Actually movupd %xmm0, -568(%rbp) stores 16 bytes: low=rho_A, high=u_A at -568 and -560.
    # So u_A is at -560(%rbp).
    movsd   -504(%rbp), %xmm2   # rho_B at -504, u_B at -496? Wait.
    # We stored B at -504: movupd %xmm0, -504(%rbp) -> rho_B at -504, u_B at -496.
    movsd   -496(%rbp), %xmm2   # u_B
    subsd   %xmm2, %xmm1        # u_A - u_B
    maxsd   const_zero(%rip), %xmm1
    mulsd   %xmm1, %xmm0        # nu

    # W_A - W_B = (rho_A - rho_B, rho_A*u_A - rho_B*u_B, rho_A*v_A - rho_B*v_B, rho_A*w_A - rho_B*w_B, E_A - E_B)
    movsd   -568(%rbp), %xmm1   # rho_A
    movsd   -504(%rbp), %xmm2   # rho_B
    subsd   %xmm2, %xmm1        # rho diff
    movsd   -560(%rbp), %xmm2   # u_A
    mulsd   -568(%rbp), %xmm2   # rho_A*u_A
    movsd   -496(%rbp), %xmm3   # u_B
    mulsd   -504(%rbp), %xmm3   # rho_B*u_B
    subsd   %xmm3, %xmm2        # rho*u diff
    # v
    movsd   -552(%rbp), %xmm3   # v_A (from -552: v_A, w_A)
    movsd   -568(%rbp), %xmm4
    mulsd   %xmm3, %xmm4        # rho_A*v_A
    movsd   -488(%rbp), %xmm3   # v_B (from -488: v_B, w_B)
    movsd   -504(%rbp), %xmm5
    mulsd   %xmm3, %xmm5        # rho_B*v_B
    subsd   %xmm5, %xmm4        # rho*v diff
    # w
    movhpd  -552(%rbp), %xmm3   # w_A
    movsd   -568(%rbp), %xmm5
    mulsd   %xmm3, %xmm5        # rho_A*w_A
    movhpd  -488(%rbp), %xmm3   # w_B
    movsd   -504(%rbp), %xmm6
    mulsd   %xmm3, %xmm6        # rho_B*w_B
    subsd   %xmm6, %xmm5        # rho*w diff
    # E
    movsd   -520(%rbp), %xmm3   # eps_A
    movsd   -656(%rbp), %xmm6   # E_A (computed earlier)
    # Actually E_A is at -656(%rbp) from Riemann solve. But we need E from unreconstructed.
    # E^v_C = 0.5*rho_C*|u_C|^2 + eps_C
    # We have E_A at -656? That was for reconstructed state. Need unreconstructed E_A.
    # Compute E_A from unreconstructed:
    movsd   -560(%rbp), %xmm6   # u_A
    mulsd   %xmm6, %xmm6
    movsd   -552(%rbp), %xmm7   # v_A
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    movhpd  -552(%rbp), %xmm7   # w_A
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   -568(%rbp), %xmm6   # rho_A
    mulsd   const_half(%rip), %xmm6
    addsd   -520(%rbp), %xmm6   # E_A
    # E_B
    movsd   -496(%rbp), %xmm7   # u_B
    mulsd   %xmm7, %xmm7
    movsd   -488(%rbp), %xmm3   # v_B
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm7
    movhpd  -488(%rbp), %xmm3   # w_B
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm7
    mulsd   -504(%rbp), %xmm7   # rho_B
    mulsd   const_half(%rip), %xmm7
    addsd   -456(%rbp), %xmm7   # E_B (eps_B at -456)
    subsd   %xmm7, %xmm6        # E diff

    # F^v = F^R + nu * (W_A - W_B)
    movsd   -648(%rbp), %xmm7   # F^R_mass
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm7
    movsd   %xmm7, -648(%rbp)
    movsd   -640(%rbp), %xmm7   # F^R_xmom
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm7
    movsd   %xmm7, -640(%rbp)
    movsd   -632(%rbp), %xmm7   # F^R_ymom
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm7
    movsd   %xmm7, -632(%rbp)
    movsd   -624(%rbp), %xmm7   # F^R_zmom
    mulsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -624(%rbp)
    movsd   -616(%rbp), %xmm7   # F^R_energy
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -616(%rbp)

    # Write to flux array: flux[5*f + v] for f = %rbx
    movq    %rbx, %rax
    imulq   $40, %rax           # 5 doubles * 8 = 40 bytes per face
    addq    %r11, %rax          # flux pointer
    movsd   -648(%rbp), 0(%rax)
    movsd   -640(%rbp), 8(%rax)
    movsd   -632(%rbp), 16(%rax)
    movsd   -624(%rbp), 24(%rax)
    movsd   -616(%rbp), 32(%rax)
    ret
