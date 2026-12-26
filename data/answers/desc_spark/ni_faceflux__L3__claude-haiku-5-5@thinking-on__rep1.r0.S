# ni_faceflux - x86-64 System V, GNU as (AT&T syntax)
# Scalar SSE2 only, no calls. Fixed stack frame (independent of n).
#
# Register use (callee-saved, preserved via push/pop):
#   r12 = n, r13 = q, r14 = shock, r15 = flux, rbx = hybrid, rbp = cell/face index c
#   r11 = pointer to q of cell c-2, r9 = variable index, r10 = r11 + 8*v

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

# ---- frame layout (offsets from rsp) ----
        .equ TINY,   0
        .equ SDENS,  8
        .equ SPRES,  16
        .equ CVISC,  24
        .equ COEF,   32
        .equ CL,     40          # left-face states of current cell  (7 doubles)
        .equ CR,     96          # right-face states of current cell (7 doubles)
        .equ PR,     152         # right-face states of previous cell (7 doubles)
        .equ SIDE_L, 208         # side record for left state  (17 doubles)
        .equ SIDE_R, 344         # side record for right state (17 doubles)
        .equ FLX,    480         # flux output (5 doubles)
        .equ SLV,    520
        .equ SRV,    528
        .equ QSV,    536
        .equ PSV,    544
        .equ UA_S,   552         # conserved vector of cell f-1 (5 doubles)
        .equ UB_S,   592         # conserved vector of cell f   (5 doubles)
        .equ FRAME,  640

# ---- offsets inside a 7-variable primitive state ----
        .equ Q_RHO, 0
        .equ Q_U,   8
        .equ Q_V,   16
        .equ Q_W,   24
        .equ Q_P,   32
        .equ Q_G,   40
        .equ Q_EI,  48

# ---- offsets inside a side record ----
        .equ S_RHO, 0
        .equ S_U,   8
        .equ S_V,   16
        .equ S_W,   24
        .equ S_P,   32
        .equ S_E,   40
        .equ S_CS,  48
        .equ S_F0,  56
        .equ S_F1,  64
        .equ S_F2,  72
        .equ S_F3,  80
        .equ S_F4,  88
        .equ S_C0,  96
        .equ S_C1,  104
        .equ S_C2,  112
        .equ S_C3,  120
        .equ S_C4,  128

# ---------------------------------------------------------------
# Macros
# ---------------------------------------------------------------

# Copy 7 doubles: sb -> db (both rsp-relative equ names)
        .macro COPY7 sb, db
        .set ii, 0
        .rept 7
        movsd \sb+8*ii(%rsp), %xmm0
        movsd %xmm0, \db+8*ii(%rsp)
        .set ii, ii+1
        .endr
        .endm

# Copy 5 doubles
        .macro COPY5 sb, db
        .set ii, 0
        .rept 5
        movsd \sb+8*ii(%rsp), %xmm0
        movsd %xmm0, \db+8*ii(%rsp)
        .set ii, ii+1
        .endr
        .endm

# Zero 5 flux slots
        .macro ZERO5
        xorpd %xmm0, %xmm0
        .set ii, 0
        .rept 5
        movsd %xmm0, FLX+8*ii(%rsp)
        .set ii, ii+1
        .endr
        .endm

# Build side record from primitive state at \st (rsp-relative) into \out
        .macro SIDE st, out
        movsd \st+Q_RHO(%rsp), %xmm0      # rho
        movsd \st+Q_U(%rsp), %xmm1        # u
        movsd \st+Q_V(%rsp), %xmm2        # v
        movsd \st+Q_W(%rsp), %xmm3        # w
        movsd \st+Q_P(%rsp), %xmm4        # p
        movsd \st+Q_G(%rsp), %xmm5        # gamma
        movsd \st+Q_EI(%rsp), %xmm6       # e
        movsd %xmm0, \out+S_RHO(%rsp)
        movsd %xmm1, \out+S_U(%rsp)
        movsd %xmm2, \out+S_V(%rsp)
        movsd %xmm3, \out+S_W(%rsp)
        movsd %xmm4, \out+S_P(%rsp)
        # |v|^2
        movapd %xmm1, %xmm7
        mulsd  %xmm7, %xmm7
        movapd %xmm2, %xmm8
        mulsd  %xmm8, %xmm8
        addsd  %xmm8, %xmm7
        movapd %xmm3, %xmm8
        mulsd  %xmm8, %xmm8
        addsd  %xmm8, %xmm7
        # E = 0.5*rho*|v|^2 + e
        mulsd  %xmm0, %xmm7
        mulsd  K_HALF(%rip), %xmm7
        addsd  %xmm6, %xmm7
        movsd  %xmm7, \out+S_E(%rsp)
        # cs = sqrt(gamma*p/rho)
        movapd %xmm5, %xmm8
        mulsd  %xmm4, %xmm8
        divsd  %xmm0, %xmm8
        sqrtsd %xmm8, %xmm8
        movsd  %xmm8, \out+S_CS(%rsp)
        # conserved vector
        movsd  %xmm0, \out+S_C0(%rsp)           # rho
        movapd %xmm0, %xmm9
        mulsd  %xmm1, %xmm9                     # rho u
        movsd  %xmm9, \out+S_C1(%rsp)
        movapd %xmm0, %xmm10
        mulsd  %xmm2, %xmm10                    # rho v
        movsd  %xmm10, \out+S_C2(%rsp)
        movapd %xmm0, %xmm11
        mulsd  %xmm3, %xmm11                    # rho w
        movsd  %xmm11, \out+S_C3(%rsp)
        movsd  %xmm7, \out+S_C4(%rsp)           # E
        # physical flux
        movsd  %xmm9, \out+S_F0(%rsp)           # rho u
        movapd %xmm9, %xmm12
        mulsd  %xmm1, %xmm12
        addsd  %xmm4, %xmm12                    # rho u^2 + p
        movsd  %xmm12, \out+S_F1(%rsp)
        movapd %xmm10, %xmm12
        mulsd  %xmm1, %xmm12                    # rho v u
        movsd  %xmm12, \out+S_F2(%rsp)
        movapd %xmm11, %xmm12
        mulsd  %xmm1, %xmm12                    # rho w u
        movsd  %xmm12, \out+S_F3(%rsp)
        movapd %xmm7, %xmm12
        addsd  %xmm4, %xmm12                    # E + p
        mulsd  %xmm1, %xmm12                    # (E + p) u
        movsd  %xmm12, \out+S_F4(%rsp)
        .endm

# HLL component k: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
#   xmm4=SL, xmm6=SR, xmm8=SR*SL, xmm9=SR-SL
        .macro HLL_ONE k
        movsd SIDE_L+S_F0+8*\k(%rsp), %xmm0
        mulsd %xmm6, %xmm0
        movsd SIDE_R+S_F0+8*\k(%rsp), %xmm1
        mulsd %xmm4, %xmm1
        subsd %xmm1, %xmm0
        movsd SIDE_R+S_C0+8*\k(%rsp), %xmm2
        subsd SIDE_L+S_C0+8*\k(%rsp), %xmm2
        mulsd %xmm8, %xmm2
        addsd %xmm2, %xmm0
        divsd %xmm9, %xmm0
        movsd %xmm0, FLX+8*\k(%rsp)
        .endm

# HLLC finish for component k: flux_k = F_k + S*(star_k - U_k)
#   sreg = star component register, xmm14 = S
        .macro HLLC_FIN sreg, sb, k
        movapd \sreg, %xmm9
        subsd  \sb+S_C0+8*\k(%rsp), %xmm9
        mulsd  %xmm14, %xmm9
        addsd  \sb+S_F0+8*\k(%rsp), %xmm9
        movsd  %xmm9, FLX+8*\k(%rsp)
        .endm

# HLLC star-state flux on side sb, with S in xmm14; uses QSV, PSV
        .macro HLLC_STAR sb
        movsd \sb+S_U(%rsp), %xmm0          # u
        movapd %xmm14, %xmm1
        subsd  %xmm0, %xmm1                 # k = S - u
        movapd %xmm14, %xmm2
        subsd  QSV(%rsp), %xmm2             # d = S - qs
        movapd %xmm1, %xmm3
        divsd  %xmm2, %xmm3                 # f = k/d
        movsd  \sb+S_RHO(%rsp), %xmm4
        mulsd  %xmm3, %xmm4                 # star0 = rho f
        movapd %xmm4, %xmm5
        mulsd  QSV(%rsp), %xmm5             # star1 = star0 qs
        movsd  \sb+S_V(%rsp), %xmm6
        mulsd  %xmm4, %xmm6                 # star2 = v star0
        movsd  \sb+S_W(%rsp), %xmm7
        mulsd  %xmm4, %xmm7                 # star3 = w star0
        movsd  \sb+S_E(%rsp), %xmm8
        mulsd  %xmm1, %xmm8                 # E k
        movsd  PSV(%rsp), %xmm9
        mulsd  QSV(%rsp), %xmm9             # ps qs
        addsd  %xmm9, %xmm8
        movsd  \sb+S_P(%rsp), %xmm10
        mulsd  %xmm0, %xmm10                # p u
        subsd  %xmm10, %xmm8
        divsd  %xmm2, %xmm8                 # star4 = (E k + ps qs - p u)/d
        HLLC_FIN %xmm4, \sb, 0
        HLLC_FIN %xmm5, \sb, 1
        HLLC_FIN %xmm6, \sb, 2
        HLLC_FIN %xmm7, \sb, 3
        HLLC_FIN %xmm8, \sb, 4
        .endm

# Viscous conserved vector of primitive cell at ptr -> slot (5 doubles)
        .macro VISCU ptr, slot
        movsd 0(\ptr), %xmm0                # rho
        movsd 8(\ptr), %xmm1                # u
        movsd 16(\ptr), %xmm2               # v
        movsd 24(\ptr), %xmm3               # w
        movsd 48(\ptr), %xmm4               # e
        movapd %xmm1, %xmm5
        mulsd  %xmm5, %xmm5
        movapd %xmm2, %xmm6
        mulsd  %xmm6, %xmm6
        addsd  %xmm6, %xmm5
        movapd %xmm3, %xmm6
        mulsd  %xmm6, %xmm6
        addsd  %xmm6, %xmm5                 # |v|^2
        mulsd  %xmm0, %xmm5                 # rho |v|^2
        mulsd  K_HALF(%rip), %xmm5          # 0.5 rho |v|^2
        addsd  %xmm4, %xmm5                 # + e  (energy)
        movsd  %xmm0, \slot+0(%rsp)
        movapd %xmm0, %xmm6
        mulsd  %xmm1, %xmm6
        movsd  %xmm6, \slot+8(%rsp)
        movapd %xmm0, %xmm6
        mulsd  %xmm2, %xmm6
        movsd  %xmm6, \slot+16(%rsp)
        movapd %xmm0, %xmm6
        mulsd  %xmm3, %xmm6
        movsd  %xmm6, \slot+24(%rsp)
        movsd  %xmm5, \slot+32(%rsp)
        .endm

# ---------------------------------------------------------------
# Entry
# ---------------------------------------------------------------
ni_faceflux:
        pushq %rbx
        pushq %rbp
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        subq  $FRAME, %rsp

        movsd %xmm0, TINY(%rsp)
        movsd %xmm1, SDENS(%rsp)
        movsd %xmm2, SPRES(%rsp)
        movsd %xmm3, CVISC(%rsp)

        movq  %rdi, %r12                    # n
        movq  %rsi, %r13                    # q
        movq  %rdx, %r14                    # shock
        movq  %rcx, %rbx                    # hybrid
        movq  %r8,  %r15                    # flux
        movq  $-1, %rbp                     # c = -1

# ---------------------------------------------------------------
# Cell loop: c = -1 .. n
# ---------------------------------------------------------------
.Lcell_loop:
        # r11 = &q[cell c-2] = q + 56*(c+1)
        leaq  1(%rbp), %rax
        imulq $56, %rax, %rax
        leaq  (%r13,%rax), %r11

        # ---- Step 1: flattening coefficient ----
        movsd 200(%r11), %xmm0              # p_{c+1}
        subsd 88(%r11), %xmm0               # - p_{c-1}
        andpd K_ABS(%rip), %xmm0            # d
        movapd %xmm0, %xmm2                 # keep d
        movsd 256(%r11), %xmm1              # p_{c+2}
        subsd 32(%r11), %xmm1               # - p_{c-2}
        andpd K_ABS(%rip), %xmm1
        maxsd K_EPS99(%rip), %xmm1          # max(|...|, 1e-99)
        divsd %xmm1, %xmm2                  # b = d / dd
        movsd 144(%r11), %xmm3              # p_c
        mulsd 152(%r11), %xmm3              # * gamma_c
        movapd %xmm0, %xmm4
        divsd %xmm3, %xmm4                  # z = d / (gamma p_c)
        movsd 176(%r11), %xmm5              # u_{c+1}
        ucomisd 120(%r11), %xmm5            # vs u_c
        jae   .Lcoef_one                    # if u_{c+1} >= u_c, coef = 1
        movsd K_085(%rip), %xmm5
        subsd %xmm2, %xmm5                  # 0.85 - b
        divsd K_010(%rip), %xmm5            # /0.10
        maxsd K_ZERO(%rip), %xmm5
        minsd K_ONE(%rip), %xmm5            # clamp to [0,1]
        movsd K_075(%rip), %xmm6
        subsd %xmm4, %xmm6                  # 0.75 - z
        divsd K_050(%rip), %xmm6
        minsd K_ONE(%rip), %xmm6            # cap at 1
        maxsd %xmm6, %xmm5
        minsd K_ONE(%rip), %xmm5            # cap at 1
        movsd %xmm5, COEF(%rsp)
        jmp   .Lcoef_done
.Lcoef_one:
        movsd K_ONE(%rip), %xmm5
        movsd %xmm5, COEF(%rsp)
.Lcoef_done:

        # ---- Step 2: reconstruction, variables v = 0..6 ----
        xorl  %r9d, %r9d
.Lvar_loop:
        leaq  (%r11,%r9,8), %r10            # &q[cell c-2][v]
        movsd (%r10), %xmm0                 # s0
        movsd 56(%r10), %xmm1               # s1
        movsd 112(%r10), %xmm2              # s2
        movsd 168(%r10), %xmm3              # s3
        movsd 224(%r10), %xmm4              # s4

        # b1 -> xmm8
        movapd %xmm0, %xmm5
        movapd %xmm1, %xmm6
        addsd  %xmm6, %xmm6
        subsd  %xmm6, %xmm5
        addsd  %xmm2, %xmm5                 # A1 = s0-2s1+s2
        mulsd  %xmm5, %xmm5
        mulsd  K_13_12(%rip), %xmm5
        movapd %xmm0, %xmm6
        movapd %xmm1, %xmm7
        addsd  %xmm1, %xmm7                 # 2s1
        addsd  %xmm7, %xmm7                 # 4s1
        subsd  %xmm7, %xmm6                 # s0-4s1
        movapd %xmm2, %xmm7
        addsd  %xmm2, %xmm7                 # 2s2
        addsd  %xmm2, %xmm7                 # 3s2
        addsd  %xmm7, %xmm6                 # B1 = s0-4s1+3s2
        mulsd  %xmm6, %xmm6
        mulsd  K_0_25(%rip), %xmm6
        addsd  %xmm6, %xmm5
        movapd %xmm5, %xmm8                 # b1

        # b2 -> xmm9
        movapd %xmm1, %xmm5
        movapd %xmm2, %xmm6
        addsd  %xmm6, %xmm6
        subsd  %xmm6, %xmm5
        addsd  %xmm3, %xmm5                 # A2 = s1-2s2+s3
        mulsd  %xmm5, %xmm5
        mulsd  K_13_12(%rip), %xmm5
        movapd %xmm1, %xmm6
        subsd  %xmm3, %xmm6                 # B2 = s1-s3
        mulsd  %xmm6, %xmm6
        mulsd  K_0_25(%rip), %xmm6
        addsd  %xmm6, %xmm5
        movapd %xmm5, %xmm9                 # b2

        # b3 -> xmm10
        movapd %xmm2, %xmm5
        movapd %xmm3, %xmm6
        addsd  %xmm6, %xmm6
        subsd  %xmm6, %xmm5
        addsd  %xmm4, %xmm5                 # A3 = s2-2s3+s4
        mulsd  %xmm5, %xmm5
        mulsd  K_13_12(%rip), %xmm5
        movapd %xmm2, %xmm6
        addsd  %xmm2, %xmm6
        addsd  %xmm2, %xmm6                 # 3s2
        movapd %xmm3, %xmm7
        addsd  %xmm3, %xmm7
        addsd  %xmm7, %xmm7                 # 4s3
        subsd  %xmm7, %xmm6
        addsd  %xmm4, %xmm6                 # B3 = 3s2-4s3+s4
        mulsd  %xmm6, %xmm6
        mulsd  K_0_25(%rip), %xmm6
        addsd  %xmm6, %xmm5
        movapd %xmm5, %xmm10                # b3

        # tau = |b1 - b3| -> xmm5
        movapd %xmm8, %xmm5
        subsd  %xmm10, %xmm5
        andpd  K_ABS(%rip), %xmm5

        # c1 -> xmm7, c2 -> xmm11, c3 -> xmm12
        movapd %xmm8, %xmm6
        addsd  K_EPS36(%rip), %xmm6
        movapd %xmm5, %xmm7
        divsd  %xmm6, %xmm7
        addsd  K_ONE(%rip), %xmm7
        movapd %xmm9, %xmm6
        addsd  K_EPS36(%rip), %xmm6
        movapd %xmm5, %xmm11
        divsd  %xmm6, %xmm11
        addsd  K_ONE(%rip), %xmm11
        movapd %xmm10, %xmm6
        addsd  K_EPS36(%rip), %xmm6
        movapd %xmm5, %xmm12
        divsd  %xmm6, %xmm12
        addsd  K_ONE(%rip), %xmm12

        # weights
        movapd %xmm7, %xmm13
        mulsd  K_0_1(%rip), %xmm13          # wr1 = 0.1 c1
        mulsd  K_0_3(%rip), %xmm7           # wl1 = 0.3 c1
        movapd %xmm11, %xmm14
        mulsd  K_0_6(%rip), %xmm14          # w2  = 0.6 c2 (both sides)
        movapd %xmm12, %xmm15
        mulsd  K_0_3(%rip), %xmm15          # wr3 = 0.3 c3
        mulsd  K_0_1(%rip), %xmm12          # wl3 = 0.1 c3

        # ---- right-face value ----
        movapd %xmm0, %xmm5
        addsd  %xmm0, %xmm5                 # 2 s0
        movapd %xmm1, %xmm6
        mulsd  K_SEVEN(%rip), %xmm6
        subsd  %xmm6, %xmm5                 # - 7 s1
        movapd %xmm2, %xmm6
        mulsd  K_ELEVEN(%rip), %xmm6
        addsd  %xmm6, %xmm5                 # + 11 s2
        mulsd  %xmm13, %xmm5                # * wr1
        movapd %xmm2, %xmm6
        mulsd  K_FIVE(%rip), %xmm6          # 5 s2
        movapd %xmm3, %xmm9
        addsd  %xmm3, %xmm9                 # 2 s3
        addsd  %xmm9, %xmm6
        subsd  %xmm1, %xmm6                 # - s1
        mulsd  %xmm14, %xmm6                # * w2
        addsd  %xmm6, %xmm5
        movapd %xmm2, %xmm6
        addsd  %xmm2, %xmm6                 # 2 s2
        movapd %xmm3, %xmm9
        mulsd  K_FIVE(%rip), %xmm9          # 5 s3
        addsd  %xmm9, %xmm6
        subsd  %xmm4, %xmm6                 # - s4
        mulsd  %xmm15, %xmm6                # * wr3
        addsd  %xmm6, %xmm5
        movapd %xmm13, %xmm6
        addsd  %xmm14, %xmm6
        addsd  %xmm15, %xmm6                # sum of weights
        mulsd  K_SIX(%rip), %xmm6
        divsd  %xmm6, %xmm5                 # right raw
        mulsd  COEF(%rsp), %xmm5            # coef * right
        movsd  K_ONE(%rip), %xmm6
        subsd  COEF(%rsp), %xmm6            # 1 - coef
        mulsd  %xmm2, %xmm6                 # (1-coef) s2
        addsd  %xmm6, %xmm5
        movsd  %xmm5, CR(%rsp,%r9,8)

        # ---- left-face value ----
        movapd %xmm1, %xmm5
        mulsd  K_FIVE(%rip), %xmm5          # 5 s1
        movapd %xmm2, %xmm6
        addsd  %xmm2, %xmm6                 # 2 s2
        addsd  %xmm6, %xmm5
        subsd  %xmm0, %xmm5                 # - s0
        mulsd  %xmm7, %xmm5                 # * wl1
        movapd %xmm1, %xmm6
        addsd  %xmm1, %xmm6                 # 2 s1
        movapd %xmm2, %xmm8
        mulsd  K_FIVE(%rip), %xmm8          # 5 s2
        addsd  %xmm8, %xmm6
        subsd  %xmm3, %xmm6                 # - s3
        mulsd  %xmm14, %xmm6                # * w2
        addsd  %xmm6, %xmm5
        movapd %xmm2, %xmm6
        mulsd  K_ELEVEN(%rip), %xmm6        # 11 s2
        movapd %xmm3, %xmm8
        mulsd  K_SEVEN(%rip), %xmm8         # 7 s3
        subsd  %xmm8, %xmm6
        movapd %xmm4, %xmm8
        addsd  %xmm4, %xmm8                 # 2 s4
        addsd  %xmm8, %xmm6
        mulsd  %xmm12, %xmm6                # * wl3
        addsd  %xmm6, %xmm5
        movapd %xmm7, %xmm6
        addsd  %xmm14, %xmm6
        addsd  %xmm12, %xmm6
        mulsd  K_SIX(%rip), %xmm6
        divsd  %xmm6, %xmm5                 # left raw
        mulsd  COEF(%rsp), %xmm5
        movsd  K_ONE(%rip), %xmm6
        subsd  COEF(%rsp), %xmm6
        mulsd  %xmm2, %xmm6
        addsd  %xmm6, %xmm5
        movsd  %xmm5, CL(%rsp,%r9,8)

        # ---- monotonicity: if (R-s2)(s2-L) <= 0, both become s2 ----
        movsd  CR(%rsp,%r9,8), %xmm5
        movsd  CL(%rsp,%r9,8), %xmm6
        movapd %xmm5, %xmm7
        subsd  %xmm2, %xmm7                 # R - s2
        movapd %xmm2, %xmm8
        subsd  %xmm6, %xmm8                 # s2 - L
        mulsd  %xmm8, %xmm7
        ucomisd K_ZERO(%rip), %xmm7
        ja    .Lmono_ok
        movapd %xmm2, %xmm5
        movapd %xmm2, %xmm6
.Lmono_ok:
        movsd  %xmm5, CR(%rsp,%r9,8)
        movsd  %xmm6, CL(%rsp,%r9,8)

        incq  %r9
        cmpq  $7, %r9
        jb    .Lvar_loop

        # ---- density and pressure floors (both face states) ----
        movsd  CR+Q_RHO(%rsp), %xmm0
        maxsd  SDENS(%rsp), %xmm0
        movsd  %xmm0, CR+Q_RHO(%rsp)
        movsd  CL+Q_RHO(%rsp), %xmm0
        maxsd  SDENS(%rsp), %xmm0
        movsd  %xmm0, CL+Q_RHO(%rsp)
        movsd  CR+Q_P(%rsp), %xmm0
        maxsd  SPRES(%rsp), %xmm0
        movsd  %xmm0, CR+Q_P(%rsp)
        movsd  CL+Q_P(%rsp), %xmm0
        maxsd  SPRES(%rsp), %xmm0
        movsd  %xmm0, CL+Q_P(%rsp)

        # ---- faces: only for c >= 0 (face f = c) ----
        testq %rbp, %rbp
        js    .Lskip_face

        SIDE  PR, SIDE_L                    # left state  = R-state of cell f-1
        SIDE  CL, SIDE_R                    # right state = L-state of cell f

        # tiny check: any density/pressure below tiny -> zero flux
        movsd  SIDE_L+S_RHO(%rsp), %xmm0
        ucomisd TINY(%rsp), %xmm0
        jb    .Lzero_flux
        movsd  SIDE_R+S_RHO(%rsp), %xmm0
        ucomisd TINY(%rsp), %xmm0
        jb    .Lzero_flux
        movsd  SIDE_L+S_P(%rsp), %xmm0
        ucomisd TINY(%rsp), %xmm0
        jb    .Lzero_flux
        movsd  SIDE_R+S_P(%rsp), %xmm0
        ucomisd TINY(%rsp), %xmm0
        jb    .Lzero_flux

        # wave speeds
        movsd  SIDE_L+S_U(%rsp), %xmm0      # uL
        movsd  SIDE_R+S_U(%rsp), %xmm1      # uR
        movsd  SIDE_L+S_CS(%rsp), %xmm2     # csL
        movsd  SIDE_R+S_CS(%rsp), %xmm3     # csR
        movapd %xmm0, %xmm4
        subsd  %xmm2, %xmm4                 # uL - csL
        movapd %xmm1, %xmm5
        subsd  %xmm3, %xmm5                 # uR - csR
        minsd  %xmm5, %xmm4                 # SL
        movapd %xmm0, %xmm6
        addsd  %xmm2, %xmm6                 # uL + csL
        movapd %xmm1, %xmm7
        addsd  %xmm3, %xmm7                 # uR + csR
        maxsd  %xmm7, %xmm6                 # SR
        movsd  %xmm4, SLV(%rsp)
        movsd  %xmm6, SRV(%rsp)

        # hybrid with shock flag on cell f-1 (shock[f]) or cell f (shock[f+1])
        testq %rbx, %rbx
        jz    .Lhllc
        movq  (%r14,%rbp,8), %rax
        orq   8(%r14,%rbp,8), %rax
        jz    .Lhllc

        # ---- HLL ----
        movsd  SLV(%rsp), %xmm4
        movsd  SRV(%rsp), %xmm6
        xorpd  %xmm7, %xmm7
        ucomisd %xmm7, %xmm4
        ja    .Lh_left                      # SL > 0
        ucomisd %xmm7, %xmm6
        jb    .Lh_right                     # SR < 0
        movapd %xmm6, %xmm8
        mulsd  %xmm4, %xmm8                 # SR*SL
        movapd %xmm6, %xmm9
        subsd  %xmm4, %xmm9                 # SR - SL
        HLL_ONE 0
        HLL_ONE 1
        HLL_ONE 2
        HLL_ONE 3
        HLL_ONE 4
        jmp   .Lflux_done
.Lh_left:
        COPY5 SIDE_L+S_F0, FLX
        jmp   .Lflux_done
.Lh_right:
        COPY5 SIDE_R+S_F0, FLX
        jmp   .Lflux_done

        # ---- HLLC ----
.Lhllc:
        movsd  SLV(%rsp), %xmm4
        movsd  SRV(%rsp), %xmm6
        xorpd  %xmm7, %xmm7
        ucomisd %xmm7, %xmm4
        jae   .Lhc_left                     # SL >= 0
        ucomisd %xmm7, %xmm6
        jb    .Lhc_right                    # SR < 0

        movsd  SIDE_L+S_U(%rsp), %xmm0      # uL
        movsd  SIDE_R+S_U(%rsp), %xmm1      # uR
        movsd  SIDE_L+S_RHO(%rsp), %xmm8
        movapd %xmm4, %xmm9
        subsd  %xmm0, %xmm9                 # SL - uL
        mulsd  %xmm8, %xmm9                 # mL
        movsd  SIDE_R+S_RHO(%rsp), %xmm10
        movapd %xmm6, %xmm11
        subsd  %xmm1, %xmm11                # SR - uR
        mulsd  %xmm10, %xmm11               # mR
        movapd %xmm11, %xmm12
        mulsd  %xmm1, %xmm12                # mR uR
        movapd %xmm9, %xmm13
        mulsd  %xmm0, %xmm13                # mL uL
        subsd  %xmm13, %xmm12
        addsd  SIDE_L+S_P(%rsp), %xmm12     # + pL
        subsd  SIDE_R+S_P(%rsp), %xmm12     # - pR
        movapd %xmm11, %xmm13
        subsd  %xmm9, %xmm13                # mR - mL
        divsd  %xmm13, %xmm12               # qs
        movsd  %xmm12, QSV(%rsp)
        movapd %xmm12, %xmm13
        subsd  %xmm0, %xmm13                # qs - uL
        mulsd  %xmm9, %xmm13                # mL (qs - uL)
        addsd  SIDE_L+S_P(%rsp), %xmm13     # ps
        movsd  %xmm13, PSV(%rsp)

        ucomisd %xmm7, %xmm12
        jb    .Lhc_sideR                    # qs < 0 -> right side
        movapd %xmm4, %xmm14                # S = SL
        HLLC_STAR SIDE_L
        jmp   .Lflux_done
.Lhc_sideR:
        movapd %xmm6, %xmm14                # S = SR
        HLLC_STAR SIDE_R
        jmp   .Lflux_done
.Lhc_left:
        COPY5 SIDE_L+S_F0, FLX
        jmp   .Lflux_done
.Lhc_right:
        COPY5 SIDE_R+S_F0, FLX
        jmp   .Lflux_done

.Lzero_flux:
        ZERO5

        # ---- Step 4: viscosity ----
.Lflux_done:
        xorpd  %xmm7, %xmm7
        movsd  CVISC(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        je    .Lstore_flux                  # cvisc == 0

        # A = cell f-1 = q + 56*(f+2), B = cell f = A + 56
        leaq  2(%rbp), %rax
        imulq $56, %rax, %rax
        leaq  (%r13,%rax), %rsi
        leaq  56(%rsi), %rdi
        VISCU %rsi, UA_S
        VISCU %rdi, UB_S
        xorpd %xmm7, %xmm7
        movsd 8(%rsi), %xmm0                # uA
        subsd 8(%rdi), %xmm0                # uA - uB
        maxsd %xmm7, %xmm0                  # max(., 0)
        mulsd CVISC(%rsp), %xmm0            # nu
        .set ii, 0
        .rept 5
        movsd UA_S+8*ii(%rsp), %xmm1
        subsd UB_S+8*ii(%rsp), %xmm1
        mulsd %xmm0, %xmm1
        addsd FLX+8*ii(%rsp), %xmm1
        movsd %xmm1, FLX+8*ii(%rsp)
        .set ii, ii+1
        .endr

        # ---- store flux[5f + 0..4] ----
.Lstore_flux:
        imulq $40, %rbp, %rax
        addq  %r15, %rax
        .set ii, 0
        .rept 5
        movsd FLX+8*ii(%rsp), %xmm0
        movsd %xmm0, 8*ii(%rax)
        .set ii, ii+1
        .endr

.Lskip_face:
        # previous R-state <- current R-state
        COPY7 CR, PR

        incq  %rbp
        cmpq  %r12, %rbp
        jle   .Lcell_loop

        addq  $FRAME, %rsp
        popq  %r15
        popq  %r14
        popq  %r13
        popq  %r12
        popq  %rbp
        popq  %rbx
        ret
        .size ni_faceflux, .-ni_faceflux

# ---------------------------------------------------------------
# Constants
# ---------------------------------------------------------------
        .section .rodata
        .p2align 4
K_ABS:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
K_ONE:    .double 1.0
K_ZERO:   .double 0.0
K_HALF:   .double 0.5
K_FIVE:   .double 5.0
K_SIX:    .double 6.0
K_SEVEN:  .double 7.0
K_ELEVEN: .double 11.0
K_0_1:    .double 0.1
K_0_3:    .double 0.3
K_0_6:    .double 0.6
K_085:    .double 0.85
K_010:    .double 0.10
K_075:    .double 0.75
K_050:    .double 0.50
K_EPS36:  .double 1e-36
K_EPS99:  .double 1e-99
K_13_12:  .double 1.0833333333333333
K_0_25:   .double 0.25

        .section .note.GNU-stack,"",@progbits
