# spark_faceflux : x86-64 AVX implementation of the hybrid-WENO + HLLC/HLL
# face flux routine described in the prompt.  GNU as, AT&T syntax.
# Only SSE2/AVX (128-bit VEX) instructions are used, no external calls.

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

# ------------------------------------------------------------------
# helper macro: f~_j for j = f + (d), result (low lane) in %xmm10
# clobbers xmm0-xmm9, uses %rbp = q + 56*f
# ------------------------------------------------------------------
.macro FFLAT d
    vmovsd  56*(\d+5)+32(%rbp), %xmm0          # p_{j+1}
    vsubsd  56*(\d+3)+32(%rbp), %xmm0, %xmm0   # - p_{j-1}
    vandpd  LC_ABSPD(%rip), %xmm0, %xmm0       # Delta p_j
    vmovsd  56*(\d+6)+32(%rbp), %xmm1          # p_{j+2}
    vsubsd  56*(\d+2)+32(%rbp), %xmm1, %xmm1   # - p_{j-2}
    vandpd  LC_ABSPD(%rip), %xmm1, %xmm1
    vmaxsd  LC_ETA(%rip), %xmm1, %xmm1         # max(eta, |p_{j+2}-p_{j-2}|)
    vdivsd  %xmm1, %xmm0, %xmm2                # b_j
    vmovsd  56*(\d+4)+32(%rbp), %xmm3          # p_j
    vmulsd  56*(\d+4)+40(%rbp), %xmm3, %xmm3   # gamma_j * p_j
    vdivsd  %xmm3, %xmm0, %xmm4                # Z_j
    vmovsd  LC_085(%rip), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5                # 0.85 - b_j
    vdivsd  LC_D085075(%rip), %xmm5, %xmm5     # /0.10
    vminsd  LC_ONE(%rip), %xmm5, %xmm5
    vmaxsd  LC_ZERO(%rip), %xmm5, %xmm5        # a_j
    vmovsd  LC_075(%rip), %xmm6
    vsubsd  %xmm4, %xmm6, %xmm6                # 0.75 - Z_j
    vdivsd  LC_HALF(%rip), %xmm6, %xmm6        # /0.50
    vminsd  LC_ONE(%rip), %xmm6, %xmm6
    vmaxsd  %xmm5, %xmm6, %xmm6                # candidate
    vmovsd  56*(\d+5)+8(%rbp), %xmm7           # u_{j+1}
    vcomisd 56*(\d+3)+8(%rbp), %xmm7           # u_{j+1} < u_{j-1} ?
    jae     9f
    vmovapd %xmm6, %xmm10                      # f~ = candidate
    jmp     8f
9:  vmovsd  LC_ONE(%rip), %xmm10               # f~ = 1
8:
.endm

# ------------------------------------------------------------------
# WENO reconstruction of one variable pair (2p,2p+1) for one window.
# base   : byte offset (rel. rbp) of var0 of window center cell
# ofs    : 0,16,32 (pair) or 48 (duplicated var 6)
# stdisp : byte offset of the 16-byte stack slot pair
# resreg : xmm12 (keep q+) or xmm15 (keep q-)
# lane0 = "+" side (P polynomials, g+), lane1 = "-" side (M, g-)
# clobbers xmm0-xmm10,12,13,15 ; preserves xmm11 (flatness) and xmm14
# ------------------------------------------------------------------
.macro WENO base, ofs, stdisp, resreg
    .ifeq \ofs-48
        vmovddup \base+\ofs-112(%rbp), %xmm0    # q_{-2} (var 6, duplicated)
        vmovddup \base+\ofs-56(%rbp),  %xmm1    # q_{-1}
        vmovddup \base+\ofs(%rbp),     %xmm2    # q_0
        vmovddup \base+\ofs+56(%rbp),  %xmm3    # q_1
        vmovddup \base+\ofs+112(%rbp), %xmm4    # q_2
    .else
        vmovupd \base+\ofs-112(%rbp), %xmm0     # q_{-2}
        vmovupd \base+\ofs-56(%rbp),  %xmm1     # q_{-1}
        vmovupd \base+\ofs(%rbp),     %xmm2     # q_0
        vmovupd \base+\ofs+56(%rbp),  %xmm3     # q_1
        vmovupd \base+\ofs+112(%rbp), %xmm4     # q_2
    .endif
    # ---- smoothness indicators: b1->xmm5, b2->xmm6, b3->xmm7, tau5->xmm8
    vmulpd  LC_2(%rip), %xmm1, %xmm5            # 2B
    vsubpd  %xmm5, %xmm0, %xmm5                 # A - 2B
    vaddpd  %xmm2, %xmm5, %xmm5                 # + C
    vmulpd  LC_4(%rip), %xmm1, %xmm6            # 4B
    vsubpd  %xmm6, %xmm0, %xmm6                 # A - 4B
    vmulpd  LC_3(%rip), %xmm2, %xmm7            # 3C
    vaddpd  %xmm7, %xmm6, %xmm6                 # + 3C
    vmulpd  %xmm5, %xmm5, %xmm5
    vmulpd  LC_1312(%rip), %xmm5, %xmm5
    vmulpd  %xmm6, %xmm6, %xmm6
    vmulpd  LC_QUART(%rip), %xmm6, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5                 # beta1
    vmulpd  LC_2(%rip), %xmm2, %xmm6            # 2C
    vsubpd  %xmm6, %xmm1, %xmm6                 # B - 2C
    vaddpd  %xmm3, %xmm6, %xmm6                 # + D
    vsubpd  %xmm3, %xmm1, %xmm7                 # B - D
    vmulpd  %xmm6, %xmm6, %xmm6
    vmulpd  LC_1312(%rip), %xmm6, %xmm6
    vmulpd  %xmm7, %xmm7, %xmm7
    vmulpd  LC_QUART(%rip), %xmm7, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6                 # beta2
    vmulpd  LC_2(%rip), %xmm3, %xmm7            # 2D
    vsubpd  %xmm7, %xmm2, %xmm7                 # C - 2D
    vaddpd  %xmm4, %xmm7, %xmm7                 # + E
    vmulpd  LC_3(%rip), %xmm2, %xmm8            # 3C
    vmulpd  LC_4(%rip), %xmm3, %xmm9            # 4D
    vsubpd  %xmm9, %xmm8, %xmm8                 # 3C - 4D
    vaddpd  %xmm4, %xmm8, %xmm8                 # + E
    vmulpd  %xmm7, %xmm7, %xmm7
    vmulpd  LC_1312(%rip), %xmm7, %xmm7
    vmulpd  %xmm8, %xmm8, %xmm8
    vmulpd  LC_QUART(%rip), %xmm8, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7                 # beta3
    vsubpd  %xmm7, %xmm5, %xmm8                 # beta1 - beta3
    vandpd  LC_ABSPD(%rip), %xmm8, %xmm8        # tau5
    # ---- plus stencil (P1..P3 weighted with omega+), acc: xmm9=sigma, xmm10=sum
    vxorpd  %xmm9, %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vmulpd  LC_3RD(%rip), %xmm0, %xmm12         # (1/3)A
    vmulpd  LC_7_6(%rip), %xmm1, %xmm13
    vsubpd  %xmm13, %xmm12, %xmm12
    vmulpd  LC_11_6(%rip), %xmm2, %xmm13
    vaddpd  %xmm13, %xmm12, %xmm12              # P1
    vaddpd  LC_E36(%rip), %xmm5, %xmm13
    vdivpd  %xmm13, %xmm8, %xmm13               # tau5/(beta1+1e-36)
    vaddpd  LC_ONE(%rip), %xmm13, %xmm13
    vmulpd  LC_G1P(%rip), %xmm13, %xmm13        # alpha+_1
    vaddpd  %xmm13, %xmm9, %xmm9
    vmulpd  %xmm12, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm10, %xmm10
    vmulpd  LC_1_6(%rip), %xmm1, %xmm12         # (1/6)B
    vmulpd  LC_5_6(%rip), %xmm2, %xmm13
    vsubpd  %xmm12, %xmm13, %xmm12              # (5/6)C-(1/6)B
    vmulpd  LC_3RD(%rip), %xmm3, %xmm13
    vaddpd  %xmm13, %xmm12, %xmm12              # P2
    vaddpd  LC_E36(%rip), %xmm6, %xmm13
    vdivpd  %xmm13, %xmm8, %xmm13
    vaddpd  LC_ONE(%rip), %xmm13, %xmm13
    vmulpd  LC_G2P(%rip), %xmm13, %xmm13        # alpha+_2
    vaddpd  %xmm13, %xmm9, %xmm9
    vmulpd  %xmm12, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm10, %xmm10
    vmulpd  LC_3RD(%rip), %xmm2, %xmm12         # (1/3)C
    vmulpd  LC_5_6(%rip), %xmm3, %xmm13
    vaddpd  %xmm13, %xmm12, %xmm12
    vmulpd  LC_1_6(%rip), %xmm4, %xmm13
    vsubpd  %xmm13, %xmm12, %xmm12              # P3
    vaddpd  LC_E36(%rip), %xmm7, %xmm13
    vdivpd  %xmm13, %xmm8, %xmm13
    vaddpd  LC_ONE(%rip), %xmm13, %xmm13
    vmulpd  LC_G3P(%rip), %xmm13, %xmm13        # alpha+_3
    vaddpd  %xmm13, %xmm9, %xmm9
    vmulpd  %xmm12, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm10, %xmm10
    vdivpd  %xmm9, %xmm10, %xmm10               # omega-weighted sum
    vmulpd  %xmm11, %xmm10, %xmm12              # f_C * sum
    vmovapd LC_ONE(%rip), %xmm13
    vsubpd  %xmm11, %xmm13, %xmm13              # 1 - f_C
    vmulpd  %xmm2, %xmm13, %xmm13               # (1-f_C)*q0
    vaddpd  %xmm13, %xmm12, %xmm12              # q+
    # ---- minus stencil (M1..M3 with omega-), acc reused
    vxorpd  %xmm9, %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vmulpd  LC_1_6(%rip), %xmm0, %xmm15         # (1/6)A
    vmulpd  LC_5_6(%rip), %xmm1, %xmm13
    vsubpd  %xmm15, %xmm13, %xmm15              # (5/6)B-(1/6)A
    vmulpd  LC_3RD(%rip), %xmm2, %xmm13
    vaddpd  %xmm13, %xmm15, %xmm15              # M1
    vaddpd  LC_E36(%rip), %xmm5, %xmm13
    vdivpd  %xmm13, %xmm8, %xmm13
    vaddpd  LC_ONE(%rip), %xmm13, %xmm13
    vmulpd  LC_G1M(%rip), %xmm13, %xmm13        # alpha-_1
    vaddpd  %xmm13, %xmm9, %xmm9
    vmulpd  %xmm15, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm10, %xmm10
    vmulpd  LC_3RD(%rip), %xmm1, %xmm15         # (1/3)B
    vmulpd  LC_5_6(%rip), %xmm2, %xmm13
    vaddpd  %xmm13, %xmm15, %xmm15
    vmulpd  LC_1_6(%rip), %xmm3, %xmm13
    vsubpd  %xmm13, %xmm15, %xmm15              # M2
    vaddpd  LC_E36(%rip), %xmm6, %xmm13
    vdivpd  %xmm13, %xmm8, %xmm13
    vaddpd  LC_ONE(%rip), %xmm13, %xmm13
    vmulpd  LC_G2P(%rip), %xmm13, %xmm13        # alpha-_2 (g2-=0.6)
    vaddpd  %xmm13, %xmm9, %xmm9
    vmulpd  %xmm15, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm10, %xmm10
    vmulpd  LC_11_6(%rip), %xmm2, %xmm15        # (11/6)C
    vmulpd  LC_7_6(%rip), %xmm3, %xmm13
    vsubpd  %xmm13, %xmm15, %xmm15
    vmulpd  LC_3RD(%rip), %xmm4, %xmm13
    vaddpd  %xmm13, %xmm15, %xmm15              # M3
    vaddpd  LC_E36(%rip), %xmm7, %xmm13
    vdivpd  %xmm13, %xmm8, %xmm13
    vaddpd  LC_ONE(%rip), %xmm13, %xmm13
    vmulpd  LC_G3M(%rip), %xmm13, %xmm13        # alpha-_3
    vaddpd  %xmm13, %xmm9, %xmm9
    vmulpd  %xmm15, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm10, %xmm10
    vdivpd  %xmm9, %xmm10, %xmm10
    vmulpd  %xmm11, %xmm10, %xmm15              # f_C * sum
    vmovapd LC_ONE(%rip), %xmm13
    vsubpd  %xmm11, %xmm13, %xmm13
    vmulpd  %xmm2, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm15, %xmm15              # q-
    # ---- TVD limiter: if (q+ - q0)(q0 - q-) <= 0 -> both = q0
    vsubpd  %xmm2, %xmm12, %xmm13               # q+ - q0
    vsubpd  %xmm15, %xmm2, %xmm9                # q0 - q-
    vmulpd  %xmm13, %xmm9, %xmm9
    vcmplepd LC_ZERO(%rip), %xmm9, %xmm10       # mask (prod <= 0)
    vblendvpd %xmm10, %xmm2, %xmm12, %xmm12     # limited q+
    vblendvpd %xmm10, %xmm2, %xmm15, %xmm15     # limited q-
    vmovupd %\resreg, \stdisp(%rsp)
.endm

# ------------------------------------------------------------------
# physical flux of one side (already in registers)
# ------------------------------------------------------------------
.macro FLUX_L
    vaddsd  %xmm4, %xmm6, %xmm14                # E_L + p_L
    vmulsd  %xmm1, %xmm14, %xmm14               # (E+p)*u
    vmulsd  %xmm1, %xmm0, %xmm0                 # rho*u
    vmulsd  %xmm1, %xmm0, %xmm1                 # rho*u*u
    vaddsd  %xmm4, %xmm1, %xmm1                 # + p
    vmulsd  %xmm2, %xmm0, %xmm2                 # rho*u*v
    vmulsd  %xmm3, %xmm0, %xmm3                 # rho*u*w
    vmovapd %xmm14, %xmm4
.endm
.macro FLUX_R
    vaddsd  %xmm11, %xmm13, %xmm14              # E_R + p_R
    vmulsd  %xmm8, %xmm14, %xmm14               # (E+p)*u
    vmulsd  %xmm8, %xmm7, %xmm0                 # rho*u
    vmulsd  %xmm8, %xmm0, %xmm1                 # rho*u*u
    vaddsd  %xmm11, %xmm1, %xmm1                # + p
    vmulsd  %xmm9, %xmm0, %xmm2                 # rho*u*v
    vmulsd  %xmm10, %xmm0, %xmm3                # rho*u*w
    vmovapd %xmm14, %xmm4
.endm

# ------------------------------------------------------------------
spark_faceflux:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $328, %rsp
    mov     %rdi, %rbx              # n
    mov     %rsi, %r14              # q
    mov     %rdx, %r15              # shock
    mov     %r8,  %r12              # flux
    mov     %rcx, 160(%rsp)         # hybrid
    vmovsd  %xmm0, 128(%rsp)        # tiny
    vmovsd  %xmm1, 136(%rsp)        # smalldens
    vmovsd  %xmm2, 144(%rsp)        # smallpres
    vmovsd  %xmm3, 152(%rsp)        # cvisc
    xor     %r13, %r13              # f = 0

.FaceLoop:
    mov     %r13, %rax
    imul    $56, %rax, %rax
    lea     (%r14,%rax), %rbp       # rbp = q + 56*f  (cell f-4 var0)

    # ---- flattening: f~_j for j = f-2 .. f+1
    FFLAT   -2
    vmovapd %xmm10, %xmm11          # t1 = f~_{f-2}
    FFLAT   1
    vmovapd %xmm10, %xmm14          # t4 = f~_{f+1}
    FFLAT   -1
    vmovapd %xmm10, %xmm12          # t2 = f~_{f-1}
    FFLAT   0
    vmovapd %xmm10, %xmm13          # t3 = f~_f
    vminsd  %xmm12, %xmm11, %xmm11  # min(t1,t2)
    vminsd  %xmm13, %xmm11, %xmm11  # f_A in xmm11
    vminsd  %xmm13, %xmm12, %xmm12  # min(t2,t3)
    vminsd  %xmm12, %xmm14, %xmm14  # f_B in xmm14
    vmovddup %xmm11, %xmm11
    vmovddup %xmm14, %xmm14

    # ---- WENO reconstruction, cell A (f-1): keep q+ ; cell B (f): keep q-
    WENO    168, 0,  0,  xmm12
    WENO    168, 16, 16, xmm12
    WENO    168, 32, 32, xmm12
    WENO    168, 48, 48, xmm12
    vmovapd %xmm14, %xmm11          # flatness for cell B
    WENO    224, 0,  64, xmm15
    WENO    224, 16, 80, xmm15
    WENO    224, 32, 96, xmm15
    WENO    224, 48, 112, xmm15

    # ---- enforce floors on density and pressure (both sides)
    vmovsd  0(%rsp), %xmm0
    vmaxsd  136(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rsp)
    vmovsd  32(%rsp), %xmm1
    vmaxsd  144(%rsp), %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rsp)
    vmovsd  64(%rsp), %xmm2
    vmaxsd  136(%rsp), %xmm2, %xmm2
    vmovsd  %xmm2, 64(%rsp)
    vmovsd  96(%rsp), %xmm3
    vmaxsd  144(%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, 96(%rsp)

    # ---- degenerate state check: 0 < rho_s < tiny or 0 < p_s < tiny
    vmovsd  128(%rsp), %xmm4        # tau
    vcomisd %xmm4, %xmm0
    jb      .LZF
    vcomisd %xmm4, %xmm2
    jb      .LZF
    vcomisd %xmm4, %xmm1
    jb      .LZF
    vcomisd %xmm4, %xmm3
    jb      .LZF

    # ---- load left/right primitive states (rho,p already floored)
    vmovsd  0(%rsp), %xmm0          # rho_L
    vmovsd  8(%rsp), %xmm1          # u_L
    vmovsd  16(%rsp), %xmm2         # v_L
    vmovsd  24(%rsp), %xmm3         # w_L
    vmovsd  32(%rsp), %xmm4         # p_L
    vmovsd  40(%rsp), %xmm5         # gamma_L
    vmovsd  64(%rsp), %xmm7         # rho_R
    vmovsd  72(%rsp), %xmm8         # u_R
    vmovsd  80(%rsp), %xmm9         # v_R
    vmovsd  88(%rsp), %xmm10        # w_R
    vmovsd  96(%rsp), %xmm11        # p_R
    vmovsd  104(%rsp), %xmm12       # gamma_R

    # ---- total energies E_s = 0.5*rho*|u|^2 + eps
    vmulsd  %xmm1, %xmm1, %xmm14
    vmulsd  %xmm2, %xmm2, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm3, %xmm3, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  LC_HALF(%rip), %xmm14, %xmm14
    vmulsd  %xmm0, %xmm14, %xmm14
    vaddsd  48(%rsp), %xmm14, %xmm14
    vmovapd %xmm14, %xmm6                       # E_L
    vmulsd  %xmm8, %xmm8, %xmm14
    vmulsd  %xmm9, %xmm9, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm10, %xmm10, %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14
    vmulsd  LC_HALF(%rip), %xmm14, %xmm14
    vmulsd  %xmm7, %xmm14, %xmm14
    vaddsd  112(%rsp), %xmm14, %xmm14
    vmovapd %xmm14, %xmm13                      # E_R

    # ---- sound speeds and wave-speed products
    vmulsd  %xmm4, %xmm5, %xmm14                # gamma_L*p_L
    vdivsd  %xmm0, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14, %xmm14              # c_L
    vsubsd  %xmm14, %xmm1, %xmm15
    vmovsd  %xmm15, 168(%rsp)                   # u_L - c_L
    vaddsd  %xmm14, %xmm1, %xmm15
    vmovsd  %xmm15, 176(%rsp)                   # u_L + c_L
    vmulsd  %xmm11, %xmm12, %xmm14              # gamma_R*p_R
    vdivsd  %xmm7, %xmm14, %xmm14
    vsqrtsd %xmm14, %xmm14, %xmm14              # c_R
    vsubsd  %xmm14, %xmm8, %xmm15
    vmovsd  %xmm15, 184(%rsp)                   # u_R - c_R
    vaddsd  %xmm14, %xmm8, %xmm15
    vmovsd  %xmm15, 192(%rsp)                   # u_R + c_R
    vmovsd  168(%rsp), %xmm5
    vminsd  184(%rsp), %xmm5, %xmm5             # S_L (xmm5)
    vmovsd  176(%rsp), %xmm12
    vmaxsd  192(%rsp), %xmm12, %xmm12           # S_R (xmm12)

    # ---- hybrid/HLL vs HLLC selection
    mov     %r13, %rax
    shl     $3, %rax
    cmpq    $0, (%r15,%rax)                     # shock[f] (cell A=f-1)
    jne     .LhH
    cmpq    $0, 8(%r15,%rax)                    # shock[f+1] (cell B=f)
    jne     .LhH
    jmp     .LHLLC0
.LhH:
    cmpq    $0, 160(%rsp)                       # hybrid != 0 ?
    jne     .LHLL0

    # ================= HLLC =================
.LHLLC0:
    vsubsd  %xmm8, %xmm12, %xmm14               # S_R - u_R
    vmulsd  %xmm7, %xmm14, %xmm15               # A_R = rho_R*(S_R-u_R)
    vmovsd  %xmm15, 216(%rsp)
    vsubsd  %xmm1, %xmm5, %xmm14                # S_L - u_L
    vmulsd  %xmm0, %xmm14, %xmm14               # A_L = rho_L*(S_L-u_L)
    vmovsd  %xmm14, 224(%rsp)
    vmulsd  %xmm8, %xmm15, %xmm15               # A_R*u_R
    vmulsd  %xmm1, %xmm14, %xmm14               # A_L*u_L
    vsubsd  %xmm14, %xmm15, %xmm15
    vaddsd  %xmm4, %xmm15, %xmm15               # + p_L
    vsubsd  %xmm11, %xmm15, %xmm15              # - p_R
    vmovsd  216(%rsp), %xmm14
    vsubsd  224(%rsp), %xmm14, %xmm14           # A_R - A_L
    vdivsd  %xmm14, %xmm15, %xmm15              # q*
    vmovsd  %xmm15, 200(%rsp)
    vsubsd  %xmm1, %xmm15, %xmm14               # q* - u_L
    vmulsd  224(%rsp), %xmm14, %xmm14           # * A_L
    vaddsd  %xmm4, %xmm14, %xmm14               # + p_L
    vmovsd  %xmm14, 208(%rsp)                   # p*
    vcomisd LC_ZERO(%rip), %xmm5                # S_L >= 0 ?
    jae     .LFLonly
    vcomisd LC_ZERO(%rip), %xmm15               # q* >= 0 ?
    jae     .LFLplusUL
    vcomisd LC_ZERO(%rip), %xmm12               # S_R >= 0 ?
    jae     .LFRplusUR
    jmp     .LFRonly

.LFLonly:
    FLUX_L
    jmp     .LVisc
.LFLplusUL:
    FLUX_L
    vsubsd  200(%rsp), %xmm5, %xmm14            # D_L = S_L - q*
    vmovsd  224(%rsp), %xmm15                   # A_L = rho_L*N_L
    vdivsd  %xmm14, %xmm15, %xmm15              # KL = rho_L*N_L/D_L
    vsubsd  0(%rsp), %xmm15, %xmm8              # KL - rho_L
    vmulsd  %xmm5, %xmm8, %xmm14                # S_L*(KL-rho)
    vaddsd  %xmm14, %xmm0, %xmm0
    vmulsd  200(%rsp), %xmm15, %xmm14           # KL*q*
    vmovsd  0(%rsp), %xmm9
    vmulsd  8(%rsp), %xmm9, %xmm9               # rho_L*u_L
    vsubsd  %xmm9, %xmm14, %xmm14
    vmulsd  %xmm5, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm1, %xmm1
    vmovsd  16(%rsp), %xmm9                     # v_L
    vmulsd  %xmm8, %xmm9, %xmm14
    vmulsd  %xmm5, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm2, %xmm2
    vmovsd  24(%rsp), %xmm9                     # w_L
    vmulsd  %xmm8, %xmm9, %xmm14
    vmulsd  %xmm5, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm3, %xmm3
    vmovsd  8(%rsp), %xmm9                      # u_L
    vsubsd  %xmm9, %xmm5, %xmm10                # N_L
    vmulsd  %xmm6, %xmm10, %xmm10               # E_L*N_L
    vmovsd  208(%rsp), %xmm11                   # p*
    vmulsd  200(%rsp), %xmm11, %xmm11           # p* * q*
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  32(%rsp), %xmm11                    # p_L
    vmulsd  %xmm9, %xmm11, %xmm11               # p_L*u_L
    vsubsd  %xmm11, %xmm10, %xmm10
    vsubsd  200(%rsp), %xmm5, %xmm11            # D_L
    vdivsd  %xmm11, %xmm10, %xmm10              # U4*_L
    vsubsd  %xmm6, %xmm10, %xmm10               # - E_L
    vmulsd  %xmm5, %xmm10, %xmm10               # * S_L
    vaddsd  %xmm10, %xmm4, %xmm4
    jmp     .LVisc
.LFRplusUR:
    FLUX_R
    vsubsd  200(%rsp), %xmm12, %xmm14           # D_R = S_R - q*
    vmovsd  216(%rsp), %xmm15                   # A_R = rho_R*N_R
    vdivsd  %xmm14, %xmm15, %xmm15              # KL = rho_R*N_R/D_R
    vsubsd  64(%rsp), %xmm15, %xmm8             # KL - rho_R
    vmulsd  %xmm12, %xmm8, %xmm14
    vaddsd  %xmm14, %xmm0, %xmm0
    vmulsd  200(%rsp), %xmm15, %xmm14           # KL*q*
    vmovsd  64(%rsp), %xmm9
    vmulsd  72(%rsp), %xmm9, %xmm9              # rho_R*u_R
    vsubsd  %xmm9, %xmm14, %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm1, %xmm1
    vmovsd  80(%rsp), %xmm9                     # v_R
    vmulsd  %xmm8, %xmm9, %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm2, %xmm2
    vmovsd  88(%rsp), %xmm9                     # w_R
    vmulsd  %xmm8, %xmm9, %xmm14
    vmulsd  %xmm12, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm3, %xmm3
    vmovsd  72(%rsp), %xmm9                     # u_R
    vsubsd  %xmm9, %xmm12, %xmm10               # N_R
    vmulsd  %xmm13, %xmm10, %xmm10              # E_R*N_R
    vmovsd  208(%rsp), %xmm11                   # p*
    vmulsd  200(%rsp), %xmm11, %xmm11           # p* * q*
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  96(%rsp), %xmm11                    # p_R
    vmulsd  %xmm9, %xmm11, %xmm11               # p_R*u_R
    vsubsd  %xmm11, %xmm10, %xmm10
    vsubsd  200(%rsp), %xmm12, %xmm11           # D_R
    vdivsd  %xmm11, %xmm10, %xmm10              # U4*_R
    vsubsd  %xmm13, %xmm10, %xmm10              # - E_R
    vmulsd  %xmm12, %xmm10, %xmm10              # * S_R
    vaddsd  %xmm10, %xmm4, %xmm4
    jmp     .LVisc
.LFRonly:
    FLUX_R
    jmp     .LVisc

    # ================= HLL (hybrid && shock) =================
.LHLL0:
    vcomisd LC_ZERO(%rip), %xmm5                # S_L > 0 ?
    ja      .LFLonly
    vcomisd LC_ZERO(%rip), %xmm12               # S_R < 0 ?
    jb      .LFRonly
    FLUX_L                                      # F_L  -> xmm0..xmm4
    vaddsd  %xmm11, %xmm13, %xmm14
    vmulsd  %xmm8, %xmm14, %xmm14
    vmulsd  %xmm8, %xmm7, %xmm7                 # F0_R
    vmulsd  %xmm8, %xmm7, %xmm8                 # rho*u*u
    vaddsd  %xmm11, %xmm8, %xmm8                # F1_R
    vmulsd  %xmm9, %xmm7, %xmm9                 # F2_R
    vmulsd  %xmm10, %xmm7, %xmm10               # F3_R
    vmovapd %xmm14, %xmm11                      # F4_R
    # U_R - U_L into stack slots 200,208,216,224,232
    vmovsd  64(%rsp), %xmm14
    vsubsd  0(%rsp), %xmm14, %xmm14
    vmovsd  %xmm14, 200(%rsp)                   # dU0
    vmovsd  64(%rsp), %xmm14
    vmulsd  72(%rsp), %xmm14, %xmm14
    vmovsd  0(%rsp), %xmm15
    vmulsd  8(%rsp), %xmm15, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vmovsd  %xmm14, 208(%rsp)                   # dU1
    vmovsd  64(%rsp), %xmm14
    vmulsd  80(%rsp), %xmm14, %xmm14
    vmovsd  0(%rsp), %xmm15
    vmulsd  16(%rsp), %xmm15, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vmovsd  %xmm14, 216(%rsp)                   # dU2
    vmovsd  64(%rsp), %xmm14
    vmulsd  88(%rsp), %xmm14, %xmm14
    vmovsd  0(%rsp), %xmm15
    vmulsd  24(%rsp), %xmm15, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vmovsd  %xmm14, 224(%rsp)                   # dU3
    vsubsd  %xmm6, %xmm13, %xmm13               # E_R - E_L
    vmovsd  %xmm13, 232(%rsp)                   # dU4
    vsubsd  %xmm5, %xmm12, %xmm15               # S_R - S_L
    vmulsd  %xmm5, %xmm12, %xmm6                # S_R*S_L
    vmulsd  %xmm5, %xmm7, %xmm14                # S_L*F_R0
    vmulsd  %xmm12, %xmm0, %xmm13               # S_R*F_L0
    vsubsd  %xmm14, %xmm13, %xmm13
    vmulsd  200(%rsp), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vdivsd  %xmm15, %xmm13, %xmm0
    vmulsd  %xmm5, %xmm8, %xmm14
    vmulsd  %xmm12, %xmm1, %xmm13
    vsubsd  %xmm14, %xmm13, %xmm13
    vmulsd  208(%rsp), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vdivsd  %xmm15, %xmm13, %xmm1
    vmulsd  %xmm5, %xmm9, %xmm14
    vmulsd  %xmm12, %xmm2, %xmm13
    vsubsd  %xmm14, %xmm13, %xmm13
    vmulsd  216(%rsp), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vdivsd  %xmm15, %xmm13, %xmm2
    vmulsd  %xmm5, %xmm10, %xmm14
    vmulsd  %xmm12, %xmm3, %xmm13
    vsubsd  %xmm14, %xmm13, %xmm13
    vmulsd  224(%rsp), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vdivsd  %xmm15, %xmm13, %xmm3
    vmulsd  %xmm5, %xmm11, %xmm14
    vmulsd  %xmm12, %xmm4, %xmm13
    vsubsd  %xmm14, %xmm13, %xmm13
    vmulsd  232(%rsp), %xmm6, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vdivsd  %xmm15, %xmm13, %xmm4
    jmp     .LVisc

    # ---- zero Riemann flux (degenerate states)
.LZF:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4

    # ---- artificial viscosity: F = F^R + nu*(W_A - W_B), nu = cvisc*max(uA-uB,0)
.LVisc:
    vmovsd  176(%rbp), %xmm5                    # u_A
    vsubsd  232(%rbp), %xmm5, %xmm5             # - u_B
    vmaxsd  LC_ZERO(%rip), %xmm5, %xmm5
    vmulsd  152(%rsp), %xmm5, %xmm5             # nu
    # mass
    vmovsd  168(%rbp), %xmm6
    vsubsd  224(%rbp), %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12)
    # x-momentum
    vmovsd  168(%rbp), %xmm6
    vmulsd  176(%rbp), %xmm6, %xmm6
    vmovsd  224(%rbp), %xmm7
    vmulsd  232(%rbp), %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, 8(%r12)
    # y-momentum
    vmovsd  168(%rbp), %xmm6
    vmulsd  184(%rbp), %xmm6, %xmm6
    vmovsd  224(%rbp), %xmm7
    vmulsd  240(%rbp), %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vmovsd  %xmm6, 16(%r12)
    # z-momentum
    vmovsd  168(%rbp), %xmm6
    vmulsd  192(%rbp), %xmm6, %xmm6
    vmovsd  224(%rbp), %xmm7
    vmulsd  248(%rbp), %xmm7, %xmm7
    vsubsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmovsd  %xmm6, 24(%r12)
    # energy
    vmovsd  176(%rbp), %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  184(%rbp), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  192(%rbp), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  LC_HALF(%rip), %xmm6, %xmm6
    vmovsd  168(%rbp), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  216(%rbp), %xmm6, %xmm6             # Ev_A
    vmovsd  232(%rbp), %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmovsd  240(%rbp), %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  248(%rbp), %xmm9
    vmulsd  %xmm9, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  LC_HALF(%rip), %xmm8, %xmm8
    vmovsd  224(%rbp), %xmm9
    vmulsd  %xmm9, %xmm8, %xmm8
    vaddsd  272(%rbp), %xmm8, %xmm8             # Ev_B
    vsubsd  %xmm8, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, 32(%r12)

    add     $40, %r12
    inc     %r13
    cmp     %rbx, %r13
    jle     .FaceLoop

    add     $328, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   spark_faceflux, .-spark_faceflux

# ------------------------------------------------------------------
    .section .rodata
    .align 16
LC_ABSPD:       .quad   0x7fffffffffffffff, 0x7fffffffffffffff
LC_ETA:         .double 1e-99, 1e-99
LC_E36:         .double 1e-36, 1e-36
LC_085:         .double 0.85, 0.85
LC_075:         .double 0.75, 0.75
LC_D085075:     .double 0.09999999999999998, 0.09999999999999998
LC_ONE:         .double 1.0, 1.0
LC_ZERO:        .double 0.0, 0.0
LC_HALF:        .double 0.5, 0.5
LC_2:           .double 2.0, 2.0
LC_1312:        .double 1.0833333333333333, 1.0833333333333333
LC_QUART:       .double 0.25, 0.25
LC_3:           .double 3.0, 3.0
LC_4:           .double 4.0, 4.0
LC_3RD:         .double 0.3333333333333333, 0.3333333333333333
LC_7_6:         .double 1.1666666666666667, 1.1666666666666667
LC_11_6:        .double 1.8333333333333333, 1.8333333333333333
LC_5_6:         .double 0.8333333333333334, 0.8333333333333334
LC_1_6:         .double 0.16666666666666666, 0.16666666666666666
LC_G1P:         .double 0.1, 0.1
LC_G2P:         .double 0.6, 0.6
LC_G3P:         .double 0.3, 0.3
LC_G1M:         .double 0.3, 0.3
LC_G3M:         .double 0.1, 0.1
    .section .note.GNU-stack,"",@progbits
