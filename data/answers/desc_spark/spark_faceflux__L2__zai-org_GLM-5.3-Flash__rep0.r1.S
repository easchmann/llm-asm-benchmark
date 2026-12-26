# ============================================================================
# spark_faceflux -- WENO5 + flattening face fluxes, HLLC / hybrid Riemann,
# scalar SSE2. GNU as, AT&T syntax, System V x86-64. No external calls.
#
# C ABI: spark_faceflux(long n, const double *q, const long *shock,
#                       long hybrid, double tiny, double smalldens,
#                       double smallpres, double cvisc, double *flux)
# ============================================================================

    .set SFL,   0            # F_L  (5 doubles)
    .set SFR,   40           # F_R  (5 doubles)
    .set SSL,   80
    .set SSR,   88
    .set SEL,   96
    .set SER,   104
    .set SQS,   112          # q*
    .set SPS,   120          # p*
    .set SNL,   128          # S_L - u_L
    .set SNR,   136          # S_R - u_R
    .set SDL,   144          # S_L - q*
    .set SDR,   152          # S_R - q*
    .set STINY, 240
    .set SSMLD, 248
    .set SSMLP, 256
    .set SCVIS, 264
    .set SHYB,  272
    .set SFCB,  280          # f_C for current cell
    .set FIXED, 288          # fixed part of frame (q+ / q- arrays follow)

# ---------------- flattening coefficient f~_j ------------------------------
# \b = &q[7*(j+4)] ; result f~_j in %xmm0. Clobbers xmm0-xmm5.
    .macro FT b
    movsd  88(\b), %xmm0          # p_{j+1}
    subsd -24(\b), %xmm0          # - p_{j-1}
    andpd .Labs(%rip), %xmm0      # Delta p_j
    movsd 144(\b), %xmm1          # p_{j+2}
    subsd -80(\b), %xmm1          # - p_{j-2}
    andpd .Labs(%rip), %xmm1
    movsd .Leta(%rip), %xmm2
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0            # b_j
    movsd .Lc085(%rip), %xmm2
    subsd %xmm0, %xmm2            # 0.85 - b_j
    mulsd .Lten(%rip), %xmm2      # /(0.85-0.75)
    movsd .Lone(%rip), %xmm3
    minsd %xmm2, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3            # a_j
    movsd 40(\b), %xmm5           # gamma_j
    mulsd 32(\b), %xmm5           # * p_j
    movsd 88(\b), %xmm0           # Delta p_j
    subsd -24(\b), %xmm0
    andpd .Labs(%rip), %xmm0
    divsd %xmm5, %xmm0            # Z_j
    movsd .Lc075(%rip), %xmm2
    subsd %xmm0, %xmm2            # 0.75 - Z_j
    addsd %xmm2, %xmm2            # /(0.75-0.25)
    movsd .Lone(%rip), %xmm5
    minsd %xmm2, %xmm5
    maxsd %xmm5, %xmm3            # candidate
    movsd 64(\b), %xmm0           # u_{j+1}
    comisd -48(\b), %xmm0         # vs u_{j-1}
    jae 9f
    movaps %xmm3, %xmm0
    jmp 10f
9:  movsd .Lone(%rip), %xmm0
10:
    .endm

# ---------------- WENO5 reconstruction of one variable ---------------------
# %r11 = &q0 (advances by 8), %rsi = &q+ store, %rdi = &q- store.
# f_C read from SFCB(%rsp). Clobbers xmm0-xmm15, bumps r11/rsi/rdi by 8.
    .macro WENO
    movsd -112(%r11), %xmm0       # q_{-2}
    movsd -56(%r11),  %xmm1       # q_{-1}
    movsd (%r11),     %xmm2       # q_0
    movsd 56(%r11),   %xmm3       # q_{+1}
    movsd 112(%r11),  %xmm4       # q_{+2}
    # beta1
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7
    mulsd .Lc13_12(%rip), %xmm7
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lc1_4(%rip), %xmm8
    addsd %xmm8, %xmm7            # beta1
    # beta2
    movsd %xmm1, %xmm8
    subsd %xmm2, %xmm8
    subsd %xmm2, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm8, %xmm9
    mulsd .Lc13_12(%rip), %xmm9
    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .Lc1_4(%rip), %xmm10
    addsd %xmm10, %xmm9           # beta2
    # beta3
    movsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    addsd %xmm4, %xmm8
    movsd %xmm8, %xmm10
    mulsd %xmm8, %xmm10
    mulsd .Lc13_12(%rip), %xmm10
    movsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11           # 3 q0
    subsd %xmm3, %xmm11
    subsd %xmm3, %xmm11
    subsd %xmm3, %xmm11
    subsd %xmm3, %xmm11
    addsd %xmm4, %xmm11           # -4 q1 + q2
    mulsd %xmm11, %xmm11
    mulsd .Lc1_4(%rip), %xmm11
    addsd %xmm11, %xmm10          # beta3
    # tau5 = |beta1 - beta3|
    movsd %xmm7, %xmm5
    subsd %xmm10, %xmm5
    andpd .Labs(%rip), %xmm5
    # linear weights u_k = 1 + tau5/(beta_k + 1e-36)
    addsd .Leps36(%rip), %xmm7
    movsd %xmm5, %xmm6
    divsd %xmm7, %xmm6
    addsd .Lone(%rip), %xmm6      # u1
    addsd .Leps36(%rip), %xmm9
    movsd %xmm5, %xmm14
    divsd %xmm9, %xmm14
    addsd .Lone(%rip), %xmm14     # u2
    addsd .Leps36(%rip), %xmm10
    movsd %xmm5, %xmm15
    divsd %xmm10, %xmm15
    addsd .Lone(%rip), %xmm15     # u3
    # alpha_k: g+ = (0.1,0.6,0.3), g- = (0.3,0.6,0.1)
    movsd %xmm6, %xmm7
    mulsd .Lgp1(%rip), %xmm7      # a1p
    movsd %xmm14, %xmm12
    mulsd .Lgp2(%rip), %xmm12     # a2p = a2m
    movsd %xmm15, %xmm8
    mulsd .Lgp3(%rip), %xmm8      # a3p
    mulsd .Lgp3(%rip), %xmm6      # a1m
    mulsd .Lgp1(%rip), %xmm15     # a3m
    movsd %xmm7, %xmm5
    addsd %xmm12, %xmm5
    addsd %xmm8, %xmm5            # sum+
    movsd %xmm6, %xmm10
    addsd %xmm12, %xmm10
    addsd %xmm15, %xmm10          # sum-
    # t+ = (a1p P1 + a2p P2 + a3p P3)/sum+
    movsd %xmm0, %xmm11
    mulsd .Lc1_3(%rip), %xmm11
    movsd %xmm1, %xmm13
    mulsd .Lc7_6(%rip), %xmm13
    subsd %xmm13, %xmm11
    movsd %xmm2, %xmm13
    mulsd .Lc11_6(%rip), %xmm13
    addsd %xmm13, %xmm11          # P1
    mulsd %xmm7, %xmm11
    movsd %xmm1, %xmm13
    mulsd .Lc1_6(%rip), %xmm13
    movsd %xmm2, %xmm14
    mulsd .Lc5_6(%rip), %xmm14
    subsd %xmm13, %xmm14
    movsd %xmm3, %xmm13
    mulsd .Lc1_3(%rip), %xmm13
    addsd %xmm13, %xmm14          # P2
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm11
    movsd %xmm2, %xmm13
    mulsd .Lc1_3(%rip), %xmm13
    movsd %xmm3, %xmm14
    mulsd .Lc5_6(%rip), %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm4, %xmm14
    mulsd .Lc1_6(%rip), %xmm14
    subsd %xmm14, %xmm13          # P3
    mulsd %xmm8, %xmm13
    addsd %xmm13, %xmm11
    divsd %xmm5, %xmm11
    # t- = (a1m M1 + a2m M2 + a3m M3)/sum-
    movsd %xmm0, %xmm14
    mulsd .Lc1_6(%rip), %xmm14
    movsd %xmm1, %xmm13
    mulsd .Lc5_6(%rip), %xmm13
    subsd %xmm14, %xmm13
    movsd %xmm2, %xmm14
    mulsd .Lc1_3(%rip), %xmm14
    addsd %xmm14, %xmm13          # M1
    mulsd %xmm6, %xmm13
    movsd %xmm13, %xmm14
    movsd %xmm1, %xmm13
    mulsd .Lc1_3(%rip), %xmm13
    movsd %xmm2, %xmm5
    mulsd .Lc5_6(%rip), %xmm5
    addsd %xmm5, %xmm13
    movsd %xmm3, %xmm5
    mulsd .Lc1_6(%rip), %xmm5
    subsd %xmm5, %xmm13           # M2
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm14
    movsd %xmm2, %xmm13
    mulsd .Lc11_6(%rip), %xmm13
    movsd %xmm3, %xmm5
    mulsd .Lc7_6(%rip), %xmm5
    subsd %xmm5, %xmm13
    movsd %xmm4, %xmm5
    mulsd .Lc1_3(%rip), %xmm5
    addsd %xmm5, %xmm13           # M3
    mulsd %xmm15, %xmm13
    addsd %xmm13, %xmm14
    divsd %xmm10, %xmm14
    # flattening blend
    movsd SFCB(%rsp), %xmm0
    mulsd %xmm0, %xmm11
    mulsd %xmm0, %xmm14
    movsd .Lone(%rip), %xmm0
    subsd SFCB(%rsp), %xmm0
    mulsd %xmm2, %xmm0            # (1-fC) q0
    addsd %xmm0, %xmm11           # q+
    addsd %xmm0, %xmm14           # q-
    # bump limiter: if (q+-q0)(q0-q-) <= 0 -> both q0 (keep only if > 0)
    movsd %xmm11, %xmm5
    subsd %xmm2, %xmm5            # q+ - q0
    movsd %xmm2, %xmm7
    subsd %xmm14, %xmm7           # q0 - q-
    mulsd %xmm7, %xmm5
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm5
    ja 3f                         # product > 0: straddles q0, keep
    movsd %xmm2, %xmm11
    movsd %xmm2, %xmm14
3:
    movsd %xmm11, (%rsi)
    movsd %xmm14, (%rdi)
    add $8, %rsi
    add $8, %rdi
    add $8, %r11
    .endm

    .text
    .p2align 4
    .globl spark_faceflux
    .type  spark_faceflux, @function
spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov  %rdi, %r12               # n
    mov  %rsi, %r13               # q
    mov  %rdx, %r14               # shock
    mov  %r8,  %r15               # flux
    lea  2(%r12), %rax
    imul $112, %rax, %rax         # 112*(n+2)
    mov  %rax, %r9
    mov  %rax, %r8
    shr  $1, %r8                  # 56*(n+2)
    add  $FIXED, %r9
    sub  %r9, %rsp
    mov  %rcx, SHYB(%rsp)
    movsd %xmm0, STINY(%rsp)
    movsd %xmm1, SSMLD(%rsp)
    movsd %xmm2, SSMLP(%rsp)
    movsd %xmm3, SCVIS(%rsp)
    lea  FIXED(%rsp), %rbp        # q+ base (index 0 == cell -1)
    lea  (%rbp,%r8,1), %rbx       # q- base

# ---------------- reconstruction loop: cells C = -1 .. n -------------------
    mov  %r12, %rdx
    add  $2, %rdx                 # n+2 cells
    lea  112(%r13), %r8           # &cell C-1
    lea  168(%r13), %r9           # &cell C
    lea  224(%r13), %rcx          # &cell C+1
    xor  %r10, %r10               # k = C+1
.Lcell:
    FT %r8
    movsd %xmm0, %xmm6            # f~_{C-1}
    FT %r9
    minsd %xmm0, %xmm6
    FT %rcx
    minsd %xmm0, %xmm6
    movsd %xmm6, SFCB(%rsp)       # f_C
    imul $56, %r10, %rax
    lea  (%rbp,%rax,1), %rsi
    lea  (%rbx,%rax,1), %rdi
    mov  %r9, %r11                # &q0 of cell C
    WENO
    WENO
    WENO
    WENO
    WENO
    WENO
    WENO
    add  $56, %r8
    add  $56, %r9
    add  $56, %rcx
    inc  %r10
    dec  %rdx
    jnz  .Lcell

# ---------------- face loop: f = 0 .. n ------------------------------------
    xor  %r10, %r10               # f
    mov  %r12, %r11
    inc  %r11                     # n+1 faces
    mov  %rbp, %r8                # &q+[cell f-1]
    lea  56(%rbx), %r9            # &q-[cell f]   (cell f is index f+1)
    lea  168(%r13), %rsi          # &cell A = f-1
    lea  224(%r13), %rdi          # &cell B = f
.Lface:
    # clamp rho and p on both face states
    movsd SSMLD(%rsp), %xmm0
    movsd (%r8), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    movsd (%r9), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    movsd SSMLP(%rsp), %xmm0
    movsd 32(%r8), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r8)
    movsd 32(%r9), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9)
    # zero flux if (0 < rho < tau) or (0 < p < tau) on either side
    # (rho,p are strictly positive after clamping, so test x < tau)
    movsd (%r8), %xmm0
    comisd STINY(%rsp), %xmm0
    jb .Lzero
    movsd 32(%r8), %xmm0
    comisd STINY(%rsp), %xmm0
    jb .Lzero
    movsd (%r9), %xmm0
    comisd STINY(%rsp), %xmm0
    jb .Lzero
    movsd 32(%r9), %xmm0
    comisd STINY(%rsp), %xmm0
    jb .Lzero
    # wave speeds
    movsd 40(%r8), %xmm0
    mulsd 32(%r8), %xmm0
    divsd (%r8), %xmm0
    sqrtsd %xmm0, %xmm0           # c_L
    movsd 8(%r8), %xmm2
    subsd %xmm0, %xmm2            # uL - cL
    movsd 40(%r9), %xmm0
    mulsd 32(%r9), %xmm0
    divsd (%r9), %xmm0
    sqrtsd %xmm0, %xmm0           # c_R
    movsd 8(%r9), %xmm3
    subsd %xmm0, %xmm3            # uR - cR
    minsd %xmm3, %xmm2
    movsd %xmm2, SSL(%rsp)        # S_L
    movsd 40(%r8), %xmm0
    mulsd 32(%r8), %xmm0
    divsd (%r8), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd 8(%r8), %xmm2
    addsd %xmm0, %xmm2            # uL + cL
    movsd 40(%r9), %xmm0
    mulsd 32(%r9), %xmm0
    divsd (%r9), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd 8(%r9), %xmm3
    addsd %xmm0, %xmm3            # uR + cR
    maxsd %xmm3, %xmm2
    movsd %xmm2, SSR(%rsp)        # S_R
    # energies
    movsd 8(%r8), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd (%r8), %xmm3
    mulsd .Lhalf(%rip), %xmm3
    mulsd %xmm3, %xmm1
    addsd 48(%r8), %xmm1
    movsd %xmm1, SEL(%rsp)        # E_L
    movsd 8(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd (%r9), %xmm3
    mulsd .Lhalf(%rip), %xmm3
    mulsd %xmm3, %xmm1
    addsd 48(%r9), %xmm1
    movsd %xmm1, SER(%rsp)        # E_R
    # F_L vector
    movsd (%r8), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, SFL(%rsp)
    movsd 8(%r8), %xmm0
    movsd (%r8), %xmm3
    mulsd %xmm3, %xmm0
    mulsd %xmm3, %xmm0
    addsd 32(%r8), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd (%r8), %xmm0
    mulsd 8(%r8), %xmm0
    mulsd 16(%r8), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd (%r8), %xmm0
    mulsd 8(%r8), %xmm0
    mulsd 24(%r8), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd SEL(%rsp), %xmm0
    addsd 32(%r8), %xmm0
    mulsd 8(%r8), %xmm0
    movsd %xmm0, 32(%rsp)
    # F_R vector
    movsd (%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 8(%r9), %xmm0
    movsd (%r9), %xmm3
    mulsd %xmm3, %xmm0
    mulsd %xmm3, %xmm0
    addsd 32(%r9), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd (%r9), %xmm0
    mulsd 8(%r9), %xmm0
    mulsd 16(%r9), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd (%r9), %xmm0
    mulsd 8(%r9), %xmm0
    mulsd 24(%r9), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd SER(%rsp), %xmm0
    addsd 32(%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd %xmm0, 72(%rsp)
    # N_L, N_R
    movsd SSR(%rsp), %xmm0
    subsd 8(%r9), %xmm0
    movsd %xmm0, SNR(%rsp)
    movsd SSL(%rsp), %xmm0
    subsd 8(%r8), %xmm0
    movsd %xmm0, SNL(%rsp)
    # q* = (rhoR uR NR - rhoL uL NL + pL - pR)/(rhoR NR - rhoL NL)
    movsd (%r9), %xmm0
    mulsd 8(%r9), %xmm0
    mulsd SNR(%rsp), %xmm0        # rhoR uR NR
    movsd (%r8), %xmm1
    mulsd 8(%r8), %xmm1
    mulsd SNL(%rsp), %xmm1        # rhoL uL NL
    subsd %xmm1, %xmm0
    addsd 32(%r8), %xmm0
    subsd 32(%r9), %xmm0
    movsd (%r9), %xmm1
    mulsd SNR(%rsp), %xmm1        # rhoR NR
    movsd (%r8), %xmm2
    mulsd SNL(%rsp), %xmm2        # rhoL NL
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, SQS(%rsp)
    # p* = rhoL NL (q* - uL) + pL
    movsd (%r8), %xmm1
    mulsd SNL(%rsp), %xmm1
    movsd SQS(%rsp), %xmm2
    subsd 8(%r8), %xmm2
    mulsd %xmm2, %xmm1
    addsd 32(%r8), %xmm1
    movsd %xmm1, SPS(%rsp)
    # D_L = S_L - q*, D_R = S_R - q*
    movsd SSL(%rsp), %xmm1
    subsd SQS(%rsp), %xmm1
    movsd %xmm1, SDL(%rsp)
    movsd SSR(%rsp), %xmm1
    subsd SQS(%rsp), %xmm1
    movsd %xmm1, SDR(%rsp)
    # hybrid+shock -> HLL type, otherwise HLLC
    mov  SHYB(%rsp), %rax
    test %rax, %rax
    jz .Lhllc
    mov  (%r14,%r10,8), %rax      # shock[f]   (cell f-1)
    or   8(%r14,%r10,8), %rax     # shock[f+1] (cell f)
    test %rax, %rax
    jz .Lhllc
    movsd SSL(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .LcpFL                     # S_L > 0 -> F_L
    movsd SSR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .LcpFR                     # S_L <= 0 and S_R < 0 -> F_R
    jmp .Lhstar                   # otherwise HLLE average
.Lhllc:
    xorpd %xmm1, %xmm1
    movsd SSL(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .LcpFL                    # S_L >= 0 -> F_L
    movsd SQS(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Llstar                   # q* >= 0 -> left star
    movsd SSR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lrstar                   # S_R >= 0 -> right star
    # fall through: F_R
.LcpFR:
    xor %rcx, %rcx
1:  movsd SFR(%rsp,%rcx), %xmm0
    movsd %xmm0, (%r15,%rcx)
    add $8, %rcx
    cmp $40, %rcx
    jb 1b
    jmp .Lvisc
.LcpFL:
    xor %rcx, %rcx
1:  movsd SFL(%rsp,%rcx), %xmm0
    movsd %xmm0, (%r15,%rcx)
    add $8, %rcx
    cmp $40, %rcx
    jb 1b
    jmp .Lvisc
.Llstar:
    movsd SSL(%rsp), %xmm1        # S_L
    # c0: F + S*(rho N/D - rho)
    movsd SFL(%rsp), %xmm0
    movsd (%r8), %xmm2
    mulsd SNL(%rsp), %xmm2
    divsd SDL(%rsp), %xmm2
    subsd (%r8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r15)
    # c1: F + S*((rho N/D) q* - rho u)
    movsd 8(%rsp), %xmm0
    movsd (%r8), %xmm2
    mulsd SNL(%rsp), %xmm2
    divsd SDL(%rsp), %xmm2
    mulsd SQS(%rsp), %xmm2
    movsd (%r8), %xmm3
    mulsd 8(%r8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%r15)
    # c2: F + S*((rho N/D) v - rho v)
    movsd 16(%rsp), %xmm0
    movsd (%r8), %xmm2
    mulsd 16(%r8), %xmm2
    mulsd SNL(%rsp), %xmm2
    divsd SDL(%rsp), %xmm2
    movsd (%r8), %xmm3
    mulsd 16(%r8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%r15)
    # c3: same for w
    movsd 24(%rsp), %xmm0
    movsd (%r8), %xmm2
    mulsd 24(%r8), %xmm2
    mulsd SNL(%rsp), %xmm2
    divsd SDL(%rsp), %xmm2
    movsd (%r8), %xmm3
    mulsd 24(%r8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%r15)
    # c4: F + S*((E N + p* q* - p u)/D - E)
    movsd 32(%rsp), %xmm0
    movsd SEL(%rsp), %xmm2
    mulsd SNL(%rsp), %xmm2
    movsd SPS(%rsp), %xmm3
    mulsd SQS(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd 32(%r8), %xmm3
    mulsd 8(%r8), %xmm3
    subsd %xmm3, %xmm2
    divsd SDL(%rsp), %xmm2
    subsd SEL(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%r15)
    jmp .Lvisc
.Lrstar:
    movsd SSR(%rsp), %xmm1        # S_R
    # c0
    movsd 40(%rsp), %xmm0
    movsd (%r9), %xmm2
    mulsd SNR(%rsp), %xmm2
    divsd SDR(%rsp), %xmm2
    subsd (%r9), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r15)
    # c1
    movsd 48(%rsp), %xmm0
    movsd (%r9), %xmm2
    mulsd SNR(%rsp), %xmm2
    divsd SDR(%rsp), %xmm2
    mulsd SQS(%rsp), %xmm2
    movsd (%r9), %xmm3
    mulsd 8(%r9), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%r15)
    # c2
    movsd 56(%rsp), %xmm0
    movsd (%r9), %xmm2
    mulsd 16(%r9), %xmm2
    mulsd SNR(%rsp), %xmm2
    divsd SDR(%rsp), %xmm2
    movsd (%r9), %xmm3
    mulsd 16(%r9), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%r15)
    # c3
    movsd 64(%rsp), %xmm0
    movsd (%r9), %xmm2
    mulsd 24(%r9), %xmm2
    mulsd SNR(%rsp), %xmm2
    divsd SDR(%rsp), %xmm2
    movsd (%r9), %xmm3
    mulsd 24(%r9), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%r15)
    # c4
    movsd 72(%rsp), %xmm0
    movsd SER(%rsp), %xmm2
    mulsd SNR(%rsp), %xmm2
    movsd SPS(%rsp), %xmm3
    mulsd SQS(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd 32(%r9), %xmm3
    mulsd 8(%r9), %xmm3
    subsd %xmm3, %xmm2
    divsd SDR(%rsp), %xmm2
    subsd SER(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%r15)
    jmp .Lvisc
.Lhstar:
    # F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd SSR(%rsp), %xmm5
    movsd SSL(%rsp), %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7            # SR*SL
    movsd %xmm5, %xmm8
    subsd %xmm6, %xmm8            # SR - SL
    # c0
    movsd SFL(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd (%r9), %xmm2
    subsd (%r8), %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, (%r15)
    # c1
    movsd 8(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd (%r9), %xmm2
    mulsd 8(%r9), %xmm2
    movsd (%r8), %xmm3
    mulsd 8(%r8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 8(%r15)
    # c2
    movsd 16(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd (%r9), %xmm2
    mulsd 16(%r9), %xmm2
    movsd (%r8), %xmm3
    mulsd 16(%r8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 16(%r15)
    # c3
    movsd 24(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd (%r9), %xmm2
    mulsd 24(%r9), %xmm2
    movsd (%r8), %xmm3
    mulsd 24(%r8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 24(%r15)
    # c4
    movsd 32(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd SER(%rsp), %xmm2
    subsd SEL(%rsp), %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm8, %xmm0
    movsd %xmm0, 32(%r15)
    jmp .Lvisc
.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15)
    movsd %xmm0, 8(%r15)
    movsd %xmm0, 16(%r15)
    movsd %xmm0, 24(%r15)
    movsd %xmm0, 32(%r15)
.Lvisc:
    # nu = cvisc * max(uA - uB, 0)
    movsd 8(%rsi), %xmm0
    subsd 8(%rdi), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd SCVIS(%rsp), %xmm0
    # W = (rho, rho*u, E^v): applied to flux components 0, 1, 4
    # mass
    movsd (%rsi), %xmm1
    subsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r15), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r15)
    # x-momentum
    movsd (%rsi), %xmm1
    mulsd 8(%rsi), %xmm1
    movsd (%rdi), %xmm3
    mulsd 8(%rdi), %xmm3
    subsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd 8(%r15), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r15)
    # energy: E = 0.5 rho |u|^2 + eps
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd (%rsi), %xmm1
    mulsd .Lhalf(%rip), %xmm1
    addsd 48(%rsi), %xmm1         # E_A
    movsd 8(%rdi), %xmm3
    mulsd %xmm3, %xmm3
    movsd 16(%rdi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%rdi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd (%rdi), %xmm3
    mulsd .Lhalf(%rip), %xmm3
    addsd 48(%rdi), %xmm3         # E_B
    subsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%r15), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%r15)
.Lfadv:
    add $56, %r8
    add $56, %r9
    add $56, %rsi
    add $56, %rdi
    add $40, %r15
    inc %r10
    dec %r11
    jnz .Lface
.Ldone:
    lea 2(%r12), %rax
    imul $112, %rax, %rax
    add $FIXED, %rax
    add %rax, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lc1_3:    .double 0.3333333333333333333
.Lc7_6:    .double 1.1666666666666666667
.Lc11_6:   .double 1.8333333333333333333
.Lc5_6:    .double 0.8333333333333333333
.Lc1_6:    .double 0.1666666666666666667
.Lc13_12:  .double 1.0833333333333333333
.Lc1_4:    .double 0.25
.Lc085:    .double 0.85
.Lc075:    .double 0.75
.Lten:     .double 10.0
.Lhalf:    .double 0.5
.Lone:     .double 1.0
.Leps36:   .double 1e-36
.Leta:     .double 1e-99
.Lgp1:     .double 0.1
.Lgp2:     .double 0.6
.Lgp3:     .double 0.3
