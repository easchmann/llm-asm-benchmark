.text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, set up stack frame
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $512, %rsp            # 512 bytes for temporaries (64 doubles)

    # Save callee-saved XMM registers
    movapd  %xmm14, 464(%rsp)
    movapd  %xmm15, 472(%rsp)

    # ------------------------------------------------------------
    # Load arguments (System V AMD64 ABI)
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
    # xmm0 = tiny, 7th arg (flux) on stack at 8(%rsp) before pushes.
    # After 6 pushes, flux is at 56(%rsp).
    # ------------------------------------------------------------
    movq    %rdi, %r12            # r12 = n
    movq    %rdx, %r15            # r15 = qp_base
    movq    %rsi, %r10            # r10 = qm_base
    movq    %rcx, %r11            # r11 = shock_base
    movq    56(%rsp), %r13        # r13 = flux_base
    movsd   %xmm0, %xmm15         # xmm15 = tiny
    xorpd   %xmm14, %xmm14        # xmm14 = 0.0

    # ------------------------------------------------------------
    # Loop initialization
    # ------------------------------------------------------------
    xorq    %r14, %r14            # r14 = f = 0
    xorq    %rbx, %rbx            # rbx = qp_offset = 56*f
    movq    $56, %rbp             # rbp = qm_offset = 56*(f+1) = 56
    xorq    %r9, %r9              # r9 = flux_offset = 40*f

.Lloop:
    cmpq    %r12, %r14
    jg      .Lend_loop            # if f > n, exit

    # ------------------------------------------------------------
    # Address calculations
    # ------------------------------------------------------------
    leaq    (%r15,%rbx), %rsi     # rsi = qp + 56*f (left state)
    leaq    (%r10,%rbp), %rdi     # rdi = qm + 56*(f+1) (right state)
    leaq    (%r13,%r9), %rdx      # rdx = flux + 40*f

    # ------------------------------------------------------------
    # Load left state (qp of cell f-1) into xmm0-xmm6
    # ------------------------------------------------------------
    movsd   (%rsi), %xmm0         # L_rho
    movsd   8(%rsi), %xmm1        # L_u
    movsd   16(%rsi), %xmm2       # L_v
    movsd   24(%rsi), %xmm3       # L_w
    movsd   32(%rsi), %xmm4       # L_p
    movsd   40(%rsi), %xmm5       # L_gam
    movsd   48(%rsi), %xmm6       # L_eps

    # ------------------------------------------------------------
    # Load right state (qm of cell f) into xmm7-xmm13
    # ------------------------------------------------------------
    movsd   (%rdi), %xmm7         # R_rho
    movsd   8(%rdi), %xmm8        # R_u
    movsd   16(%rdi), %xmm9       # R_v
    movsd   24(%rdi), %xmm10      # R_w
    movsd   32(%rdi), %xmm11      # R_p
    movsd   40(%rdi), %xmm12      # R_gam
    movsd   48(%rdi), %xmm13      # R_eps

    # ------------------------------------------------------------
    # Check tiny conditions: if (0 < rho < tiny) or (0 < p < tiny) for either side -> zero flux
    # ------------------------------------------------------------
    # Left rho
    ucomisd %xmm14, %xmm0         # compare L_rho with 0
    jbe     .Lcheck_L_p           # if L_rho <= 0, skip rho check
    ucomisd %xmm15, %xmm0         # compare L_rho with tiny
    jb      .Lzero_flux           # if L_rho < tiny -> zero flux
.Lcheck_L_p:
    ucomisd %xmm14, %xmm4         # compare L_p with 0
    jbe     .Lcheck_R_rho         # if L_p <= 0, skip
    ucomisd %xmm15, %xmm4         # compare L_p with tiny
    jb      .Lzero_flux           # if L_p < tiny -> zero flux
.Lcheck_R_rho:
    ucomisd %xmm14, %xmm7         # compare R_rho with 0
    jbe     .Lcheck_R_p
    ucomisd %xmm15, %xmm7
    jb      .Lzero_flux
.Lcheck_R_p:
    ucomisd %xmm14, %xmm11
    jbe     .Lcompute
    ucomisd %xmm15, %xmm11
    jb      .Lzero_flux

    # ------------------------------------------------------------
    # Main computation
    # ------------------------------------------------------------
.Lcompute:
    # Stack offsets (relative to %rsp after sub 512):
    #  0: c_L,   8: c_R,   16: S_L,  24: S_R,
    # 32: qstar, 40: pstar, 48: N_L,  56: N_R,
    # 64: D_L,   72: D_R,   80: E_L,  88: E_R,
    # 96: F_L0, 104: F_L1, 112: F_L2, 120: F_L3, 128: F_L4,
    # 136: F_R0, 144: F_R1, 152: F_R2, 160: F_R3, 168: F_R4,
    # 176: U_L0, 184: U_L1, 192: U_L2, 200: U_L3, 208: U_L4,
    # 216: U_R0, 224: U_R1, 232: U_R2, 240: U_R3, 248: U_R4,
    # 256: U*_L0, 264: U*_L1, 272: U*_L2, 280: U*_L3, 288: U*_L4,
    # 296: U*_R0, 304: U*_R1, 312: U*_R2, 320: U*_R3, 328: U*_R4,
    # 336: F_HLLC0, 344: F_HLLC1, 352: F_HLLC2, 360: F_HLLC3, 368: F_HLLC4,
    # 376: F_HLLE0, 384: F_HLLE1, 392: F_HLLE2, 400: F_HLLE3, 408: F_HLLE4,
    # 416: scratch

    # ---- a2_L = L_gam * L_p / L_rho ----
    mulsd   %xmm4, %xmm5        # L_gam * L_p
    divsd   %xmm0, %xmm5        # / L_rho -> a2_L in xmm5
    # ---- a2_R = R_gam * R_p / R_rho ----
    mulsd   %xmm11, %xmm12      # R_gam * R_p
    divsd   %xmm7, %xmm12       # / R_rho -> a2_R in xmm12

    # ---- c_L = sqrt(a2_L), c_R = sqrt(a2_R) ----
    sqrtsd  %xmm5, %xmm5        # c_L
    sqrtsd  %xmm12, %xmm12      # c_R
    movsd   %xmm5, 0(%rsp)      # store c_L
    movsd   %xmm12, 8(%rsp)     # store c_R

    # ---- S_L = min(L_u - c_L, R_u - c_R) ----
    movsd   %xmm1, %xmm5        # L_u
    subsd   0(%rsp), %xmm5      # L_u - c_L
    movsd   %xmm8, %xmm12       # R_u
    subsd   8(%rsp), %xmm12     # R_u - c_R
    minsd   %xmm12, %xmm5       # min
    movsd   %xmm5, 16(%rsp)     # store S_L

    # ---- S_R = max(L_u + c_L, R_u + c_R) ----
    movsd   %xmm1, %xmm5        # L_u
    addsd   0(%rsp), %xmm5      # L_u + c_L
    movsd   %xmm8, %xmm12       # R_u
    addsd   8(%rsp), %xmm12     # R_u + c_R
    maxsd   %xmm12, %xmm5       # max
    movsd   %xmm5, 24(%rsp)     # store S_R

    # ---- E_L = 0.5 * L_rho * (L_u^2 + L_v^2 + L_w^2) + L_eps ----
    movapd  %xmm1, %xmm5        # L_u
    mulsd   %xmm5, %xmm5        # L_u^2
    movapd  %xmm2, %xmm12       # L_v
    mulsd   %xmm12, %xmm12      # L_v^2
    addsd   %xmm12, %xmm5
    movapd  %xmm3, %xmm12       # L_w
    mulsd   %xmm12, %xmm12      # L_w^2
    addsd   %xmm12, %xmm5       # |u|^2
    mulsd   %xmm0, %xmm5        # L_rho * |u|^2
    mulsd   .LC_half(%rip), %xmm5  # * 0.5
    addsd   %xmm6, %xmm5        # + L_eps
    movsd   %xmm5, 80(%rsp)     # store E_L

    # ---- E_R = 0.5 * R_rho * (R_u^2 + R_v^2 + R_w^2) + R_eps ----
    movapd  %xmm8, %xmm5        # R_u
    mulsd   %xmm5, %xmm5
    movapd  %xmm9, %xmm12       # R_v
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm5
    movapd  %xmm10, %xmm12      # R_w
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm5
    mulsd   %xmm7, %xmm5        # R_rho * |u|^2
    mulsd   .LC_half(%rip), %xmm5
    addsd   %xmm13, %xmm5       # + R_eps
    movsd   %xmm5, 88(%rsp)     # store E_R

    # ---- U_L = (L_rho, L_rho*L_u, L_rho*L_v, L_rho*L_w, E_L) ----
    movapd  %xmm0, %xmm5        # L_rho
    movsd   %xmm5, 176(%rsp)    # U_L0
    mulsd   %xmm1, %xmm5        # L_rho * L_u
    movsd   %xmm5, 184(%rsp)    # U_L1
    movapd  %xmm0, %xmm5        # L_rho
    mulsd   %xmm2, %xmm5        # L_rho * L_v
    movsd   %xmm5, 192(%rsp)    # U_L2
    movapd  %xmm0, %xmm5        # L_rho
    mulsd   %xmm3, %xmm5        # L_rho * L_w
    movsd   %xmm5, 200(%rsp)    # U_L3
    movsd   80(%rsp), %xmm5     # E_L
    movsd   %xmm5, 208(%rsp)    # U_L4

    # ---- U_R = (R_rho, R_rho*R_u, R_rho*R_v, R_rho*R_w, E_R) ----
    movapd  %xmm7, %xmm5        # R_rho
    movsd   %xmm5, 216(%rsp)    # U_R0
    mulsd   %xmm8, %xmm5        # R_rho * R_u
    movsd   %xmm5, 224(%rsp)    # U_R1
    movapd  %xmm7, %xmm5        # R_rho
    mulsd   %xmm9, %xmm5        # R_rho * R_v
    movsd   %xmm5, 232(%rsp)    # U_R2
    movapd  %xmm7, %xmm5        # R_rho
    mulsd   %xmm10, %xmm5       # R_rho * R_w
    movsd   %xmm5, 240(%rsp)    # U_R3
    movsd   88(%rsp), %xmm5     # E_R
    movsd   %xmm5, 248(%rsp)    # U_R4

    # ---- F_L = (L_rho*L_u, L_rho*L_u^2 + L_p, L_rho*L_u*L_v, L_rho*L_u*L_w, (E_L+L_p)*L_u) ----
    movapd  %xmm0, %xmm5        # L_rho
    mulsd   %xmm1, %xmm5        # L_rho * L_u
    movsd   %xmm5, 96(%rsp)     # F_L0
    movapd  %xmm5, %xmm12       # L_rho*L_u
    mulsd   %xmm1, %xmm12       # L_rho * L_u^2
    addsd   %xmm4, %xmm12       # + L_p
    movsd   %xmm12, 104(%rsp)   # F_L1
    movapd  %xmm5, %xmm12       # L_rho*L_u
    mulsd   %xmm2, %xmm12       # L_rho * L_u * L_v
    movsd   %xmm12, 112(%rsp)   # F_L2
    movapd  %xmm5, %xmm12
    mulsd   %xmm3, %xmm12       # L_rho * L_u * L_w
    movsd   %xmm12, 120(%rsp)   # F_L3
    movsd   80(%rsp), %xmm12    # E_L
    addsd   %xmm4, %xmm12       # E_L + L_p
    mulsd   %xmm1, %xmm12       # * L_u
    movsd   %xmm12, 128(%rsp)   # F_L4

    # ---- F_R = (R_rho*R_u, R_rho*R_u^2 + R_p, R_rho*R_u*R_v, R_rho*R_u*R_w, (E_R+R_p)*R_u) ----
    movapd  %xmm7, %xmm5        # R_rho
    mulsd   %xmm8, %xmm5        # R_rho * R_u
    movsd   %xmm5, 136(%rsp)    # F_R0
    movapd  %xmm5, %xmm12
    mulsd   %xmm8, %xmm12       # R_rho * R_u^2
    addsd   %xmm11, %xmm12      # + R_p
    movsd   %xmm12, 144(%rsp)   # F_R1
    movapd  %xmm5, %xmm12
    mulsd   %xmm9, %xmm12       # R_rho * R_u * R_v
    movsd   %xmm12, 152(%rsp)   # F_R2
    movapd  %xmm5, %xmm12
    mulsd   %xmm10, %xmm12      # R_rho * R_u * R_w
    movsd   %xmm12, 160(%rsp)   # F_R3
    movsd   88(%rsp), %xmm12    # E_R
    addsd   %xmm11, %xmm12      # E_R + R_p
    mulsd   %xmm8, %xmm12       # * R_u
    movsd   %xmm12, 168(%rsp)   # F_R4

    # ---- qstar = (R_rho*R_u*(S_R - R_u) - L_rho*L_u*(S_L - L_u) + L_p - R_p) / (R_rho*(S_R - R_u) - L_rho*(S_L - L_u)) ----
    # Compute S_R - R_u and S_L - L_u
    movsd   24(%rsp), %xmm5     # S_R
    subsd   %xmm8, %xmm5        # S_R - R_u
    movsd   %xmm5, 416(%rsp)    # scratch: S_R_minus_R_u
    movsd   16(%rsp), %xmm12    # S_L
    subsd   %xmm1, %xmm12       # S_L - L_u
    movsd   %xmm12, 424(%rsp)   # scratch: S_L_minus_L_u

    # Numerator: R_rho*R_u*(S_R - R_u) - L_rho*L_u*(S_L - L_u) + L_p - R_p
    movapd  %xmm7, %xmm5        # R_rho
    mulsd   %xmm8, %xmm5        # R_rho * R_u
    mulsd   416(%rsp), %xmm5    # * (S_R - R_u)
    movapd  %xmm0, %xmm12       # L_rho
    mulsd   %xmm1, %xmm12       # L_rho * L_u
    mulsd   424(%rsp), %xmm12   # * (S_L - L_u)
    subsd   %xmm12, %xmm5       # R_part - L_part
    addsd   %xmm4, %xmm5        # + L_p
    subsd   %xmm11, %xmm5       # - R_p
    movsd   %xmm5, 432(%rsp)    # scratch: numerator

    # Denominator: R_rho*(S_R - R_u) - L_rho*(S_L - L_u)
    movapd  %xmm7, %xmm5        # R_rho
    mulsd   416(%rsp), %xmm5    # R_rho * (S_R - R_u)
    movapd  %xmm0, %xmm12       # L_rho
    mulsd   424(%rsp), %xmm12   # L_rho * (S_L - L_u)
    subsd   %xmm12, %xmm5       # denominator
    movsd   %xmm5, 440(%rsp)    # scratch: denominator

    # qstar = numerator / denominator
    movsd   432(%rsp), %xmm5
    divsd   440(%rsp), %xmm5
    movsd   %xmm5, 32(%rsp)     # store qstar

    # ---- N_L = S_L - L_u, N_R = S_R - R_u (already computed) ----
    movsd   424(%rsp), %xmm5    # S_L - L_u
    movsd   %xmm5, 48(%rsp)     # N_L
    movsd   416(%rsp), %xmm5    # S_R - R_u
    movsd   %xmm5, 56(%rsp)     # N_R

    # ---- D_L = S_L - qstar, D_R = S_R - qstar ----
    movsd   16(%rsp), %xmm5     # S_L
    subsd   32(%rsp), %xmm5     # - qstar
    movsd   %xmm5, 64(%rsp)     # D_L
    movsd   24(%rsp), %xmm5     # S_R
    subsd   32(%rsp), %xmm5     # - qstar
    movsd   %xmm5, 72(%rsp)     # D_R

    # ---- pstar = L_rho * N_L * (qstar - L_u) + L_p ----
    movsd   32(%rsp), %xmm5     # qstar
    subsd   %xmm1, %xmm5        # qstar - L_u
    mulsd   48(%rsp), %xmm5     # * N_L
    mulsd   %xmm0, %xmm5        # * L_rho
    addsd   %xmm4, %xmm5        # + L_p
    movsd   %xmm5, 40(%rsp)     # pstar

    # ---- U*_L = (L_rho*N_L/D_L, (L_rho*N_L/D_L)*qstar, L_rho*L_v*N_L/D_L, L_rho*L_w*N_L/D_L, (E_L*N_L + pstar*qstar - L_p*L_u)/D_L) ----
    # Compute common factor: L_rho * N_L / D_L
    movapd  %xmm0, %xmm5        # L_rho
    mulsd   48(%rsp), %xmm5     # * N_L
    divsd   64(%rsp), %xmm5     # / D_L
    movsd   %xmm5, 256(%rsp)    # U*_L0
    # U*_L1 = U*_L0 * qstar
    mulsd   32(%rsp), %xmm5
    movsd   %xmm5, 264(%rsp)    # U*_L1
    # U*_L2 = L_rho * L_v * N_L / D_L
    movapd  %xmm0, %xmm12
    mulsd   %xmm2, %xmm12       # L_rho * L_v
    mulsd   48(%rsp), %xmm12    # * N_L
    divsd   64(%rsp), %xmm12
    movsd   %xmm12, 272(%rsp)   # U*_L2
    # U*_L3 = L_rho * L_w * N_L / D_L
    movapd  %xmm0, %xmm12
    mulsd   %xmm3, %xmm12
    mulsd   48(%rsp), %xmm12
    divsd   64(%rsp), %xmm12
    movsd   %xmm12, 280(%rsp)   # U*_L3
    # U*_L4 = (E_L * N_L + pstar * qstar - L_p * L_u) / D_L
    movsd   80(%rsp), %xmm12    # E_L
    mulsd   48(%rsp), %xmm12    # E_L * N_L
    movsd   40(%rsp), %xmm5     # pstar
    mulsd   32(%rsp), %xmm5     # pstar * qstar
    addsd   %xmm5, %xmm12
    movapd  %xmm4, %xmm5        # L_p
    mulsd   %xmm1, %xmm5        # L_p * L_u
    subsd   %xmm5, %xmm12
    divsd   64(%rsp), %xmm12
    movsd   %xmm12, 288(%rsp)   # U*_L4

    # ---- U*_R = (R_rho*N_R/D_R, (R_rho*N_R/D_R)*qstar, R_rho*R_v*N_R/D_R, R_rho*R_w*N_R/D_R, (E_R*N_R + pstar*qstar - R_p*R_u)/D_R) ----
    movapd  %xmm7, %xmm5        # R_rho
    mulsd   56(%rsp), %xmm5     # * N_R
    divsd   72(%rsp), %xmm5     # / D_R
    movsd   %xmm5, 296(%rsp)    # U*_R0
    mulsd   32(%rsp), %xmm5     # * qstar
    movsd   %xmm5, 304(%rsp)    # U*_R1
    movapd  %xmm7, %xmm12
    mulsd   %xmm9, %xmm12       # R_rho * R_v
    mulsd   56(%rsp), %xmm12
    divsd   72(%rsp), %xmm12
    movsd   %xmm12, 312(%rsp)   # U*_R2
    movapd  %xmm7, %xmm12
    mulsd   %xmm10, %xmm12
    mulsd   56(%rsp), %xmm12
    divsd   72(%rsp), %xmm12
    movsd   %xmm12, 320(%rsp)   # U*_R3
    movsd   88(%rsp), %xmm12    # E_R
    mulsd   56(%rsp), %xmm12    # E_R * N_R
    movsd   40(%rsp), %xmm5     # pstar
    mulsd   32(%rsp), %xmm5     # pstar * qstar
    addsd   %xmm5, %xmm12
    movapd  %xmm11, %xmm5       # R_p
    mulsd   %xmm8, %xmm5        # R_p * R_u
    subsd   %xmm5, %xmm12
    divsd   72(%rsp), %xmm12
    movsd   %xmm12, 328(%rsp)   # U*_R4

    # ------------------------------------------------------------
    # Compute F_HLLC
    # ------------------------------------------------------------
    # Condition 1: S_L >= 0 -> F_HLLC = F_L
    movsd   16(%rsp), %xmm5     # load S_L
    ucomisd %xmm14, %xmm5       # compare S_L with 0
    jae     .Lhlc_F_L

    # Condition 2: S_L < 0 and qstar >= 0 -> F_HLLC = F_L + S_L * (U*_L - U_L)
    movsd   32(%rsp), %xmm5     # load qstar
    ucomisd %xmm14, %xmm5       # compare qstar with 0
    jae     .Lhlc_F_L_plus

    # Condition 3: S_L < 0, qstar < 0, S_R >= 0 -> F_HLLC = F_R + S_R * (U*_R - U_R)
    movsd   24(%rsp), %xmm5     # load S_R
    ucomisd %xmm14, %xmm5       # compare S_R with 0
    jae     .Lhlc_F_R_plus

    # Condition 4: otherwise -> F_HLLC = F_R
    # Load F_R into F_HLLC slots
    movsd   136(%rsp), %xmm5
    movsd   %xmm5, 336(%rsp)
    movsd   144(%rsp), %xmm5
    movsd   %xmm5, 344(%rsp)
    movsd   152(%rsp), %xmm5
    movsd   %xmm5, 352(%rsp)
    movsd   160(%rsp), %xmm5
    movsd   %xmm5, 360(%rsp)
    movsd   168(%rsp), %xmm5
    movsd   %xmm5, 368(%rsp)
    jmp     .Lhlle_compute

.Lhlc_F_L:
    # F_HLLC = F_L
    movsd   96(%rsp), %xmm5
    movsd   %xmm5, 336(%rsp)
    movsd   104(%rsp), %xmm5
    movsd   %xmm5, 344(%rsp)
    movsd   112(%rsp), %xmm5
    movsd   %xmm5, 352(%rsp)
    movsd   120(%rsp), %xmm5
    movsd   %xmm5, 360(%rsp)
    movsd   128(%rsp), %xmm5
    movsd   %xmm5, 368(%rsp)
    jmp     .Lhlle_compute

.Lhlc_F_L_plus:
    # F_HLLC = F_L + S_L * (U*_L - U_L)
    movsd   16(%rsp), %xmm5     # S_L
    # Component 0
    movsd   256(%rsp), %xmm12   # U*_L0
    subsd   176(%rsp), %xmm12   # - U_L0
    mulsd   %xmm5, %xmm12       # * S_L
    addsd   96(%rsp), %xmm12    # + F_L0
    movsd   %xmm12, 336(%rsp)
    # Component 1
    movsd   264(%rsp), %xmm12
    subsd   184(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   104(%rsp), %xmm12
    movsd   %xmm12, 344(%rsp)
    # Component 2
    movsd   272(%rsp), %xmm12
    subsd   192(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   112(%rsp), %xmm12
    movsd   %xmm12, 352(%rsp)
    # Component 3
    movsd   280(%rsp), %xmm12
    subsd   200(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   120(%rsp), %xmm12
    movsd   %xmm12, 360(%rsp)
    # Component 4
    movsd   288(%rsp), %xmm12
    subsd   208(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   128(%rsp), %xmm12
    movsd   %xmm12, 368(%rsp)
    jmp     .Lhlle_compute

.Lhlc_F_R_plus:
    # F_HLLC = F_R + S_R * (U*_R - U_R)
    movsd   24(%rsp), %xmm5     # S_R
    movsd   296(%rsp), %xmm12   # U*_R0
    subsd   216(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   136(%rsp), %xmm12
    movsd   %xmm12, 336(%rsp)
    movsd   304(%rsp), %xmm12
    subsd   224(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   144(%rsp), %xmm12
    movsd   %xmm12, 344(%rsp)
    movsd   312(%rsp), %xmm12
    subsd   232(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   152(%rsp), %xmm12
    movsd   %xmm12, 352(%rsp)
    movsd   320(%rsp), %xmm12
    subsd   240(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   160(%rsp), %xmm12
    movsd   %xmm12, 360(%rsp)
    movsd   328(%rsp), %xmm12
    subsd   248(%rsp), %xmm12
    mulsd   %xmm5, %xmm12
    addsd   168(%rsp), %xmm12
    movsd   %xmm12, 368(%rsp)

    # ------------------------------------------------------------
    # Compute F_HLLE
    # ------------------------------------------------------------
.Lhlle_compute:
    # Condition 1: S_L > 0 -> F_HLLE = F_L
    movsd   16(%rsp), %xmm5     # load S_L
    ucomisd %xmm14, %xmm5       # compare S_L with 0
    ja      .Lhlle_F_L          # ja = above (strictly greater)

    # Condition 2: S_R < 0 -> F_HLLE = F_R
    movsd   24(%rsp), %xmm5     # load S_R
    ucomisd %xmm14, %xmm5       # compare S_R with 0
    jb      .Lhlle_F_R

    # Condition 3: otherwise -> F_HLLE = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    # Compute S_R - S_L
    movsd   24(%rsp), %xmm5     # S_R
    subsd   16(%rsp), %xmm5     # - S_L
    movsd   %xmm5, 448(%rsp)    # denom = S_R - S_L

    # Compute S_R * S_L
    movsd   24(%rsp), %xmm5
    mulsd   16(%rsp), %xmm5     # S_R * S_L
    movsd   %xmm5, 456(%rsp)    # S_R_S_L

    # For each component v = 0..4:
    # F_HLLE_v = (S_R * F_L_v - S_L * F_R_v + S_R_S_L * (U_R_v - U_L_v)) / denom
    movsd   448(%rsp), %xmm12   # denom (keep in xmm12)
    # v=0
    movsd   24(%rsp), %xmm5     # S_R
    mulsd   96(%rsp), %xmm5     # S_R * F_L0
    movsd   16(%rsp), %xmm13    # S_L
    mulsd   136(%rsp), %xmm13   # S_L * F_R0
    subsd   %xmm13, %xmm5
    movsd   456(%rsp), %xmm13   # S_R_S_L
    movsd   216(%rsp), %xmm14   # U_R0
    subsd   176(%rsp), %xmm14   # U_R0 - U_L0
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm5
    divsd   %xmm12, %xmm5
    movsd   %xmm5, 376(%rsp)    # F_HLLE0
    # v=1
    movsd   24(%rsp), %xmm5
    mulsd   104(%rsp), %xmm5
    movsd   16(%rsp), %xmm13
    mulsd   144(%rsp), %xmm13
    subsd   %xmm13, %xmm5
    movsd   456(%rsp), %xmm13
    movsd   224(%rsp), %xmm14
    subsd   184(%rsp), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm5
    divsd   %xmm12, %xmm5
    movsd   %xmm5, 384(%rsp)
    # v=2
    movsd   24(%rsp), %xmm5
    mulsd   112(%rsp), %xmm5
    movsd   16(%rsp), %xmm13
    mulsd   152(%rsp), %xmm13
    subsd   %xmm13, %xmm5
    movsd   456(%rsp), %xmm13
    movsd   232(%rsp), %xmm14
    subsd   192(%rsp), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm5
    divsd   %xmm12, %xmm5
    movsd   %xmm5, 392(%rsp)
    # v=3
    movsd   24(%rsp), %xmm5
    mulsd   120(%rsp), %xmm5
    movsd   16(%rsp), %xmm13
    mulsd   160(%rsp), %xmm13
    subsd   %xmm13, %xmm5
    movsd   456(%rsp), %xmm13
    movsd   240(%rsp), %xmm14
    subsd   200(%rsp), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm5
    divsd   %xmm12, %xmm5
    movsd   %xmm5, 400(%rsp)
    # v=4
    movsd   24(%rsp), %xmm5
    mulsd   128(%rsp), %xmm5
    movsd   16(%rsp), %xmm13
    mulsd   168(%rsp), %xmm13
    subsd   %xmm13, %xmm5
    movsd   456(%rsp), %xmm13
    movsd   248(%rsp), %xmm14
    subsd   208(%rsp), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm5
    divsd   %xmm12, %xmm5
    movsd   %xmm5, 408(%rsp)
    jmp     .Lchoose_flux

.Lhlle_F_L:
    movsd   96(%rsp), %xmm5
    movsd   %xmm5, 376(%rsp)
    movsd   104(%rsp), %xmm5
    movsd   %xmm5, 384(%rsp)
    movsd   112(%rsp), %xmm5
    movsd   %xmm5, 392(%rsp)
    movsd   120(%rsp), %xmm5
    movsd   %xmm5, 400(%rsp)
    movsd   128(%rsp), %xmm5
    movsd   %xmm5, 408(%rsp)
    jmp     .Lchoose_flux

.Lhlle_F_R:
    movsd   136(%rsp), %xmm5
    movsd   %xmm5, 376(%rsp)
    movsd   144(%rsp), %xmm5
    movsd   %xmm5, 384(%rsp)
    movsd   152(%rsp), %xmm5
    movsd   %xmm5, 392(%rsp)
    movsd   160(%rsp), %xmm5
    movsd   %xmm5, 400(%rsp)
    movsd   168(%rsp), %xmm5
    movsd   %xmm5, 408(%rsp)

    # ------------------------------------------------------------
    # Choose flux: if hybrid != 0 and (shock[f] != 0 or shock[f+1] != 0) -> F_HLLE else F_HLLC
    # ------------------------------------------------------------
.Lchoose_flux:
    testq   %r8, %r8            # hybrid == 0?
    jz      .Luse_hlc           # if hybrid == 0, use HLLC

    # Check shock[f] and shock[f+1]
    # shock_base in r11, f in r14. shock[f] at r11 + 8*f, shock[f+1] at r11 + 8*(f+1)
    movq    (%r11,%r14,8), %rax     # shock[f]
    testq   %rax, %rax
    jnz     .Luse_hle
    movq    8(%r11,%r14,8), %rax    # shock[f+1]
    testq   %rax, %rax
    jnz     .Luse_hle

.Luse_hlc:
    # Use F_HLLC (slots 336-368)
    movsd   336(%rsp), %xmm5
    movsd   %xmm5, (%rdx)         # flux[5*f+0]
    movsd   344(%rsp), %xmm5
    movsd   %xmm5, 8(%rdx)        # flux[5*f+1]
    movsd   352(%rsp), %xmm5
    movsd   %xmm5, 16(%rdx)       # flux[5*f+2]
    movsd   360(%rsp), %xmm5
    movsd   %xmm5, 24(%rdx)       # flux[5*f+3]
    movsd   368(%rsp), %xmm5
    movsd   %xmm5, 32(%rdx)       # flux[5*f+4]
    jmp     .Lnext_face

.Luse_hle:
    # Use F_HLLE (slots 376-408)
    movsd   376(%rsp), %xmm5
    movsd   %xmm5, (%rdx)
    movsd   384(%rsp), %xmm5
    movsd   %xmm5, 8(%rdx)
    movsd   392(%rsp), %xmm5
    movsd   %xmm5, 16(%rdx)
    movsd   400(%rsp), %xmm5
    movsd   %xmm5, 24(%rdx)
    movsd   408(%rsp), %xmm5
    movsd   %xmm5, 32(%rdx)
    jmp     .Lnext_face

    # ------------------------------------------------------------
    # Zero flux case
    # ------------------------------------------------------------
.Lzero_flux:
    movapd  %xmm14, %xmm5         # zero
    movsd   %xmm5, (%rdx)
    movsd   %xmm5, 8(%rdx)
    movsd   %xmm5, 16(%rdx)
    movsd   %xmm5, 24(%rdx)
    movsd   %xmm5, 32(%rdx)

    # ------------------------------------------------------------
    # Next face
    # ------------------------------------------------------------
.Lnext_face:
    incq    %r14                  # f++
    addq    $56, %rbx             # qp_offset += 56
    addq    $56, %rbp             # qm_offset += 56
    addq    $40, %r9              # flux_offset += 40
    jmp     .Lloop

.Lend_loop:
    # ------------------------------------------------------------
    # Epilogue: restore callee-saved XMM registers
    # ------------------------------------------------------------
    movapd  464(%rsp), %xmm14
    movapd  472(%rsp), %xmm15
    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lend_spark_riemann:
.size spark_riemann, .Lend_spark_riemann - spark_riemann

.section .rodata
.align 8
.LC_half:
    .long 0x00000000
    .long 0x3fe00000        # 0.5 in double
