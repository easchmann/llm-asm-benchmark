.section .rodata
.align 16
const_zero: .double 0.0
const_half: .double 0.5

.section .text
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp            # stack space for temporaries

    # Save arguments
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9 = flux, xmm0 = tiny
    movq    %rdi, %r12            # n
    movq    %rsi, %r13            # qm
    movq    %rdx, %r14            # qp
    movq    %rcx, %r15            # shock
    movq    %r9, %rdi             # flux_ptr = flux
    movsd   %xmm0, (%rsp)         # store tiny at 0(%rsp)
    xorq    %rbx, %rbx            # f = 0

    # Initialize pointers
    # left state: qp (cell -1 right face) at qp[0]
    movq    %r14, %r10            # left_ptr = qp
    # right state: qm (cell 0 left face) at qm[7]
    leaq    56(%r13), %r11        # right_ptr = qm + 56

.Lloop:
    cmpq    %r12, %rbx
    jg      .Lloop_end

    # Load tiny for comparisons
    movsd   (%rsp), %xmm0         # tiny

    # Load left state (7 doubles) from %r10
    movsd   0(%r10), %xmm1        # rhoL
    movsd   8(%r10), %xmm2        # uL
    movsd   16(%r10), %xmm3       # vL
    movsd   24(%r10), %xmm4       # wL
    movsd   32(%r10), %xmm5       # pL
    movsd   40(%r10), %xmm6       # gammaL
    movsd   48(%r10), %xmm7       # eintL

    # Load right state (7 doubles) from %r11
    movsd   0(%r11), %xmm8        # rhoR
    movsd   8(%r11), %xmm9        # uR
    movsd   16(%r11), %xmm10      # vR
    movsd   24(%r11), %xmm11      # wR
    movsd   32(%r11), %xmm12      # pR
    movsd   40(%r11), %xmm13      # gammaR
    movsd   48(%r11), %xmm14      # eintR

    # Check tiny condition: if any density or pressure in (0, tiny) -> zero flux
    xorpd   %xmm15, %xmm15        # zero
    # rhoL
    ucomisd %xmm15, %xmm1
    jbe     .check_rhoR
    ucomisd %xmm0, %xmm1
    jae     .check_rhoR
    jmp     .zero_flux
.check_rhoR:
    ucomisd %xmm15, %xmm8
    jbe     .check_pL
    ucomisd %xmm0, %xmm8
    jae     .check_pL
    jmp     .zero_flux
.check_pL:
    ucomisd %xmm15, %xmm5
    jbe     .check_pR
    ucomisd %xmm0, %xmm5
    jae     .check_pR
    jmp     .zero_flux
.check_pR:
    ucomisd %xmm15, %xmm12
    jbe     .tiny_ok
    ucomisd %xmm0, %xmm12
    jae     .tiny_ok
    jmp     .zero_flux

.tiny_ok:
    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movsd   %xmm6, %xmm0          # gammaL
    mulsd   %xmm5, %xmm0          # gammaL * pL
    divsd   %xmm1, %xmm0          # / rhoL
    sqrtsd  %xmm0, %xmm0          # cL
    movsd   %xmm0, 8(%rsp)        # store cL

    # cR = sqrt(gammaR * pR / rhoR)
    movsd   %xmm13, %xmm0         # gammaR
    mulsd   %xmm12, %xmm0         # gammaR * pR
    divsd   %xmm8, %xmm0          # / rhoR
    sqrtsd  %xmm0, %xmm0          # cR
    movsd   %xmm0, 16(%rsp)       # store cR

    # Compute SL = min(uL - cL, uR - cR)
    movsd   %xmm2, %xmm0          # uL
    subsd   8(%rsp), %xmm0        # uL - cL
    movsd   %xmm9, %xmm15         # uR
    subsd   16(%rsp), %xmm15      # uR - cR
    minsd   %xmm15, %xmm0         # SL in %xmm0
    movsd   %xmm0, 24(%rsp)       # store SL

    # Compute SR = max(uL + cL, uR + cR)
    movsd   %xmm2, %xmm15         # uL
    addsd   8(%rsp), %xmm15       # uL + cL
    movsd   %xmm9, %xmm0          # uR
    addsd   16(%rsp), %xmm0       # uR + cR
    maxsd   %xmm0, %xmm15         # SR in %xmm15
    movsd   %xmm15, 32(%rsp)      # store SR

    # Compute conserved variables U_L, U_R and physical fluxes F_L, F_R
    # U_L at 40(%rsp), U_R at 80(%rsp), F_L at 120(%rsp), F_R at 160(%rsp)
    # Left side
    # U_L[0] = rhoL
    movsd   %xmm1, 40(%rsp)
    # U_L[1] = rhoL*uL = F_L[0]
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 48(%rsp)
    movsd   %xmm0, 120(%rsp)
    # U_L[2] = rhoL*vL
    movsd   %xmm1, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 56(%rsp)
    # U_L[3] = rhoL*wL
    movsd   %xmm1, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 64(%rsp)
    # E_L = 0.5 * rhoL * (uL^2+vL^2+wL^2) + eintL
    movsd   %xmm2, %xmm0
    mulsd   %xmm0, %xmm0          # uL^2
    movsd   %xmm3, %xmm15
    mulsd   %xmm15, %xmm15        # vL^2
    addsd   %xmm15, %xmm0
    movsd   %xmm4, %xmm15
    mulsd   %xmm15, %xmm15        # wL^2
    addsd   %xmm15, %xmm0         # sum squares
    mulsd   %xmm1, %xmm0          # rhoL * sum_sq
    movsd   const_half(%rip), %xmm15
    mulsd   %xmm15, %xmm0         # 0.5 * ...
    addsd   %xmm7, %xmm0          # + eintL
    movsd   %xmm0, 72(%rsp)       # U_L[4]

    # F_L[1] = rhoL*uL^2 + pL
    movsd   %xmm2, %xmm0
    mulsd   %xmm0, %xmm0          # uL^2
    mulsd   %xmm1, %xmm0          # rhoL*uL^2
    addsd   %xmm5, %xmm0
    movsd   %xmm0, 128(%rsp)
    # F_L[2] = rhoL*uL*vL
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 136(%rsp)
    # F_L[3] = rhoL*uL*wL
    movsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 144(%rsp)
    # F_L[4] = (E_L + pL) * uL
    movsd   72(%rsp), %xmm0       # E_L
    addsd   %xmm5, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 152(%rsp)

    # Right side
    # U_R[0] = rhoR
    movsd   %xmm8, 80(%rsp)
    # U_R[1] = rhoR*uR = F_R[0]
    movsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   %xmm0, 160(%rsp)
    # U_R[2] = rhoR*vR
    movsd   %xmm8, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, 96(%rsp)
    # U_R[3] = rhoR*wR
    movsd   %xmm8, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, 104(%rsp)
    # E_R
    movsd   %xmm9, %xmm0
    mulsd   %xmm0, %xmm0
    movsd   %xmm10, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm11, %xmm15
    mulsd   %xmm15, %xmm15
    addsd   %xmm15, %xmm0
    mulsd   %xmm8, %xmm0
    movsd   const_half(%rip), %xmm15
    mulsd   %xmm15, %xmm0
    addsd   %xmm14, %xmm0
    movsd   %xmm0, 112(%rsp)      # U_R[4]

    # F_R[1] = rhoR*uR^2 + pR
    movsd   %xmm9, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, 168(%rsp)
    # F_R[2] = rhoR*uR*vR
    movsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, 176(%rsp)
    # F_R[3] = rhoR*uR*wR
    movsd   %xmm8, %xmm0
    mulsd   %xmm9, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, 184(%rsp)
    # F_R[4] = (E_R + pR) * uR
    movsd   112(%rsp), %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, 192(%rsp)

    # Decide HLLE vs HLLC
    testq   %r8, %r8              # hybrid
    jz      .HLLC
    # hybrid != 0, check shock flags
    movq    (%r15,%rbx,8), %rax   # shock[f]
    testq   %rax, %rax
    jnz     .HLLE
    movq    8(%r15,%rbx,8), %rax  # shock[f+1]
    testq   %rax, %rax
    jnz     .HLLE
    jmp     .HLLC

.HLLE:
    # HLLE flux
    movsd   24(%rsp), %xmm0       # SL
    movsd   32(%rsp), %xmm1       # SR
    xorpd   %xmm15, %xmm15        # zero
    # SL > 0 ?
    ucomisd %xmm0, %xmm15
    ja      .sl_pos
    # SR < 0 ?
    ucomisd %xmm1, %xmm15
    jb      .sr_neg

    # HLLE formula
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2          # SR - SL in %xmm2
    movsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3          # SR*SL in %xmm3

    # Component 0
    movsd   120(%rsp), %xmm4      # F_L0
    movsd   160(%rsp), %xmm5      # F_R0
    movsd   40(%rsp), %xmm6       # U_L0
    movsd   80(%rsp), %xmm7       # U_R0
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8          # SR*F_L0
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9          # SL*F_R0
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9          # U_R0 - U_L0
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    divsd   %xmm2, %xmm8
    movsd   %xmm8, (%rdi)

    # Component 1
    movsd   128(%rsp), %xmm4
    movsd   168(%rsp), %xmm5
    movsd   48(%rsp), %xmm6
    movsd   88(%rsp), %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    divsd   %xmm2, %xmm8
    movsd   %xmm8, 8(%rdi)

    # Component 2
    movsd   136(%rsp), %xmm4
    movsd   176(%rsp), %xmm5
    movsd   56(%rsp), %xmm6
    movsd   96(%rsp), %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    divsd   %xmm2, %xmm8
    movsd   %xmm8, 16(%rdi)

    # Component 3
    movsd   144(%rsp), %xmm4
    movsd   184(%rsp), %xmm5
    movsd   64(%rsp), %xmm6
    movsd   104(%rsp), %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    divsd   %xmm2, %xmm8
    movsd   %xmm8, 24(%rdi)

    # Component 4
    movsd   152(%rsp), %xmm4
    movsd   192(%rsp), %xmm5
    movsd   72(%rsp), %xmm6
    movsd   112(%rsp), %xmm7
    movsd   %xmm1, %xmm8
    mulsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    divsd   %xmm2, %xmm8
    movsd   %xmm8, 32(%rdi)

    jmp     .continue_loop

.sl_pos:
    # flux = F_L
    movsd   120(%rsp), %xmm0; movsd %xmm0, (%rdi)
    movsd   128(%rsp), %xmm0; movsd %xmm0, 8(%rdi)
    movsd   136(%rsp), %xmm0; movsd %xmm0, 16(%rdi)
    movsd   144(%rsp), %xmm0; movsd %xmm0, 24(%rdi)
    movsd   152(%rsp), %xmm0; movsd %xmm0, 32(%rdi)
    jmp     .continue_loop

.sr_neg:
    # flux = F_R
    movsd   160(%rsp), %xmm0; movsd %xmm0, (%rdi)
    movsd   168(%rsp), %xmm0; movsd %xmm0, 8(%rdi)
    movsd   176(%rsp), %xmm0; movsd %xmm0, 16(%rdi)
    movsd   184(%rsp), %xmm0; movsd %xmm0, 24(%rdi)
    movsd   192(%rsp), %xmm0; movsd %xmm0, 32(%rdi)
    jmp     .continue_loop

.HLLC:
    # HLLC flux
    movsd   24(%rsp), %xmm0       # SL
    xorpd   %xmm15, %xmm15
    # SL >= 0 ?
    ucomisd %xmm0, %xmm15
    jae     .sl_ge_0              # SL >= 0 -> flux = F_L

    # SL < 0, compute qs and ps
    # Load SR
    movsd   32(%rsp), %xmm15      # SR

    # Compute SL - uL in %xmm6, SR - uR in %xmm7
    movsd   %xmm0, %xmm6          # SL
    subsd   %xmm2, %xmm6          # SL - uL
    movsd   %xmm15, %xmm7         # SR
    subsd   %xmm9, %xmm7          # SR - uR

    # rhoL*uL*(SL - uL) in %xmm13
    movsd   %xmm1, %xmm13         # rhoL
    mulsd   %xmm2, %xmm13         # rhoL*uL
    mulsd   %xmm6, %xmm13         # * (SL - uL)

    # rhoR*uR*(SR - uR) in %xmm14
    movsd   %xmm8, %xmm14         # rhoR
    mulsd   %xmm9, %xmm14         # rhoR*uR
    mulsd   %xmm7, %xmm14         # * (SR - uR)

    # numerator = rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR
    movsd   %xmm14, %xmm0
    subsd   %xmm13, %xmm0
    addsd   %xmm5, %xmm0          # + pL
    subsd   %xmm12, %xmm0         # - pR

    # denominator = rhoR*(SR - uR) - rhoL*(SL - uL)
    movsd   %xmm8, %xmm13         # rhoR
    mulsd   %xmm7, %xmm13         # rhoR*(SR - uR)
    movsd   %xmm1, %xmm14         # rhoL
    mulsd   %xmm6, %xmm14         # rhoL*(SL - uL)
    subsd   %xmm14, %xmm13        # denominator in %xmm13

    # qs = numerator / denominator
    divsd   %xmm13, %xmm0         # qs in %xmm0

    # ps = rhoL*(SL - uL)*(qs - uL) + pL
    # rhoL*(SL - uL) is in %xmm14
    movsd   %xmm0, %xmm15         # qs
    subsd   %xmm2, %xmm15         # qs - uL
    mulsd   %xmm15, %xmm14        # rhoL*(SL - uL)*(qs - uL)
    addsd   %xmm5, %xmm14         # + pL -> ps in %xmm14

    # Check qs >= 0
    xorpd   %xmm13, %xmm13        # zero
    ucomisd %xmm0, %xmm13         # qs vs 0
    jae     .qs_ge_0              # qs >= 0

.qs_lt_0:
    # Check SR >= 0
    movsd   32(%rsp), %xmm0       # SR
    ucomisd %xmm0, %xmm13         # SR vs 0
    jb      .sr_lt_0              # SR < 0

    # SR >= 0, work with right side, S = SR
    movsd   %xmm0, 232(%rsp)      # store S = SR
    # Load right side F components
    movsd   160(%rsp), %xmm7      # F_R0
    movsd   168(%rsp), %xmm8      # F_R1
    movsd   176(%rsp), %xmm9      # F_R2
    movsd   184(%rsp), %xmm10     # F_R3
    movsd   192(%rsp), %xmm11     # F_R4
    leaq    80(%rsp), %rax        # U_R base
    jmp     .compute_star_flux

.sr_lt_0:
    # flux = F_R
    movsd   160(%rsp), %xmm0; movsd %xmm0, (%rdi)
    movsd   168(%rsp), %xmm0; movsd %xmm0, 8(%rdi)
    movsd   176(%rsp), %xmm0; movsd %xmm0, 16(%rdi)
    movsd   184(%rsp), %xmm0; movsd %xmm0, 24(%rdi)
    movsd   192(%rsp), %xmm0; movsd %xmm0, 32(%rdi)
    jmp     .continue_loop

.qs_ge_0:
    # Work with left side, S = SL
    movsd   24(%rsp), %xmm0       # SL
    movsd   %xmm0, 232(%rsp)      # store S
    # Load left side F components
    movsd   120(%rsp), %xmm7      # F_L0
    movsd   128(%rsp), %xmm8      # F_L1
    movsd   136(%rsp), %xmm9      # F_L2
    movsd   144(%rsp), %xmm10     # F_L3
    movsd   152(%rsp), %xmm11     # F_L4
    leaq    40(%rsp), %rax        # U_L base
    jmp     .compute_star_flux

.sl_ge_0:
    # SL >= 0, flux = F_L
    movsd   120(%rsp), %xmm0; movsd %xmm0, (%rdi)
    movsd   128(%rsp), %xmm0; movsd %xmm0, 8(%rdi)
    movsd   136(%rsp), %xmm0; movsd %xmm0, 16(%rdi)
    movsd   144(%rsp), %xmm0; movsd %xmm0, 24(%rdi)
    movsd   152(%rsp), %xmm0; movsd %xmm0, 32(%rdi)
    jmp     .continue_loop

.compute_star_flux:
    # Registers at entry:
    # rax = base of U (5 doubles)
    # xmm7=F0, xmm8=F1, xmm9=F2, xmm10=F3, xmm11=F4
    # xmm14=ps, xmm15=qs
    # S stored at 232(%rsp)

    # Load U
    movsd   (%rax), %xmm0         # rho
    movsd   8(%rax), %xmm1        # rho*u
    movsd   16(%rax), %xmm2       # rho*v
    movsd   24(%rax), %xmm3       # rho*w
    movsd   32(%rax), %xmm5       # E

    # Compute u, v, w
    movsd   %xmm1, %xmm4          # save rho*u
    divsd   %xmm0, %xmm1          # u
    divsd   %xmm0, %xmm2          # v
    divsd   %xmm0, %xmm3          # w

    # Compute p = F1 - rho*u^2
    mulsd   %xmm1, %xmm4          # rho*u^2
    movsd   %xmm8, %xmm13         # F1
    subsd   %xmm4, %xmm13         # p
    movsd   %xmm13, %xmm4         # p in xmm4

    # Load S
    movsd   232(%rsp), %xmm6      # S

    # Compute r = (S - u) / (S - qs)
    movsd   %xmm6, %xmm12         # S
    subsd   %xmm1, %xmm12         # S - u
    movsd   %xmm6, %xmm13         # S
    subsd   %xmm15, %xmm13        # S - qs
    divsd   %xmm13, %xmm12        # r in xmm12

    # Compute Ustar0 = rho * r
    movsd   %xmm0, %xmm13         # rho
    mulsd   %xmm12, %xmm13        # rho*r
    movsd   %xmm13, 200(%rsp)     # Ustar0

    # Ustar1 = Ustar0 * qs
    mulsd   %xmm15, %xmm13        # rho*r*qs
    movsd   %xmm13, 208(%rsp)     # Ustar1

    # Ustar2 = rho * v * r
    movsd   %xmm0, %xmm13         # rho
    mulsd   %xmm2, %xmm13         # rho*v
    mulsd   %xmm12, %xmm13        # rho*v*r
    movsd   %xmm13, 216(%rsp)     # Ustar2

    # Ustar3 = rho * w * r
    movsd   %xmm0, %xmm13         # rho
    mulsd   %xmm3, %xmm13         # rho*w
    mulsd   %xmm12, %xmm13        # rho*w*r
    movsd   %xmm13, 224(%rsp)     # Ustar3

    # Ustar4 = E * r + (ps*qs - p*u) / (S - qs)
    # Compute ps*qs - p*u
    movsd   %xmm14, %xmm13        # ps
    mulsd   %xmm15, %xmm13        # ps*qs
    movsd   %xmm4, %xmm0          # p
    mulsd   %xmm1, %xmm0          # p*u
    subsd   %xmm0, %xmm13         # ps*qs - p*u
    # S - qs
    movsd   %xmm6, %xmm0          # S
    subsd   %xmm15, %xmm0         # S - qs
    divsd   %xmm0, %xmm13         # (ps*qs - p*u)/(S - qs)
    # E * r
    movsd   %xmm5, %xmm0          # E
    mulsd   %xmm12, %xmm0         # E*r
    addsd   %xmm13, %xmm0         # Ustar4
    movsd   %xmm0, 240(%rsp)      # Ustar4

    # Now compute flux = F + S * (Ustar - U)
    # Component 0
    movsd   200(%rsp), %xmm13     # Ustar0
    movsd   (%rax), %xmm0         # U0
    subsd   %xmm0, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm7, %xmm13         # F0
    movsd   %xmm13, (%rdi)

    # Component 1
    movsd   208(%rsp), %xmm13
    movsd   8(%rax), %xmm0
    subsd   %xmm0, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm8, %xmm13
    movsd   %xmm13, 8(%rdi)

    # Component 2
    movsd   216(%rsp), %xmm13
    movsd   16(%rax), %xmm0
    subsd   %xmm0, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm9, %xmm13
    movsd   %xmm13, 16(%rdi)

    # Component 3
    movsd   224(%rsp), %xmm13
    movsd   24(%rax), %xmm0
    subsd   %xmm0, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm10, %xmm13
    movsd   %xmm13, 24(%rdi)

    # Component 4
    movsd   240(%rsp), %xmm13
    movsd   32(%rax), %xmm0
    subsd   %xmm0, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm11, %xmm13
    movsd   %xmm13, 32(%rdi)

    jmp     .continue_loop

.zero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdi)
    movsd   %xmm0, 8(%rdi)
    movsd   %xmm0, 16(%rdi)
    movsd   %xmm0, 24(%rdi)
    movsd   %xmm0, 32(%rdi)

.continue_loop:
    # Advance pointers
    addq    $56, %r10
    addq    $56, %r11
    addq    $40, %rdi
    incq    %rbx
    jmp     .Lloop

.Lloop_end:
    # Epilogue
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann
