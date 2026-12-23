.section .rodata
.align 16
const_half: .double 0.5
const_one:  .double 1.0
const_zero: .double 0.0

.section .text
.align 16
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
    subq    $512, %rsp            # 512 bytes for temporaries, 16-byte aligned

    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
    movq    %rdi, %r12            # r12 = n
    movq    %rsi, %r13            # r13 = qm
    movq    %rdx, %r14            # r14 = qp
    movq    %rcx, %r15            # r15 = shock
    movq    %r8,  %r11            # r11 = hybrid (0/1)
    movq    %r9,  %r10            # r10 = flux
    movsd   %xmm0, -8(%rbp)       # save tiny

    # Initialize pointers for face f=0:
    # left_ptr  = qp + 0*56      (cell -1 right face)
    # right_ptr = qm + 1*56      (cell 0 left face)
    # flux_ptr  = flux
    movq    %r14, %rdi            # left_ptr = qp
    leaq    56(%r13), %rsi        # right_ptr = qm + 56
    movq    %r10, %rdx            # flux_ptr = flux
    xorq    %rbx, %rbx            # face index f = 0
    leaq    1(%r12), %rax         # face_count = n+1
    movq    %rax, %r8             # loop counter in r8

    # Load constants
    movsd   const_half(%rip), %xmm14  # 0.5
    movsd   const_one(%rip),  %xmm13  # 1.0
    xorpd   %xmm12, %xmm12          # 0.0

.face_loop:
    # ------------------------------------------------------------
    # Load left state (cell f-1 right face) from qp
    # Offsets: 0=rho, 8=u, 16=v, 24=w, 32=p, 40=gamma, 48=e_int
    # ------------------------------------------------------------
    movsd   (%rdi), %xmm0         # rhoL
    movsd   8(%rdi), %xmm1        # uL
    movsd   16(%rdi), %xmm2       # vL
    movsd   24(%rdi), %xmm3       # wL
    movsd   32(%rdi), %xmm4       # pL
    movsd   40(%rdi), %xmm5       # gammaL
    movsd   48(%rdi), %xmm6       # eL_int

    # Save left primitives to stack
    movsd   %xmm0, -112(%rbp)     # rhoL
    movsd   %xmm1, -120(%rbp)     # uL
    movsd   %xmm2, -128(%rbp)     # vL
    movsd   %xmm3, -136(%rbp)     # wL
    movsd   %xmm4, -144(%rbp)     # pL
    movsd   %xmm5, -152(%rbp)     # gammaL
    movsd   %xmm6, -160(%rbp)     # eL_int

    # ------------------------------------------------------------
    # Load right state (cell f left face) from qm
    # ------------------------------------------------------------
    movsd   (%rsi), %xmm7         # rhoR
    movsd   8(%rsi), %xmm8        # uR
    movsd   16(%rsi), %xmm9       # vR
    movsd   24(%rsi), %xmm10      # wR
    movsd   32(%rsi), %xmm11      # pR
    movsd   40(%rsi), %xmm15      # gammaR
    movsd   48(%rsi), %xmm6       # eR_int (reuse xmm6)

    # Save right primitives to stack
    movsd   %xmm7, -168(%rbp)     # rhoR
    movsd   %xmm8, -176(%rbp)     # uR
    movsd   %xmm9, -184(%rbp)     # vR
    movsd   %xmm10, -192(%rbp)    # wR
    movsd   %xmm11, -200(%rbp)    # pR
    movsd   %xmm15, -208(%rbp)    # gammaR
    movsd   %xmm6, -216(%rbp)     # eR_int

    # ------------------------------------------------------------
    # Tiny check: if any of rhoL, rhoR, pL, pR in (0, tiny) -> zero flux
    # ------------------------------------------------------------
    movapd  %xmm0, %xmm5          # rhoL
    minpd   %xmm7, %xmm5          # min(rhoL, rhoR)
    minpd   %xmm4, %xmm5          # min(..., pL)
    minpd   %xmm11, %xmm5         # min(..., pR)
    movsd   -8(%rbp), %xmm6       # tiny
    comisd  %xmm6, %xmm5          # compare tiny with min
    jb      .zero_flux            # if min < tiny (CF=1) -> zero flux
    # Also need to check >0, but problem states densities and pressures are positive

    # ------------------------------------------------------------
    # Compute sound speeds: cL = sqrt(gammaL * pL / rhoL), cR similarly
    # Store cL at -16(%rbp), cR at -24(%rbp)
    # ------------------------------------------------------------
    # cL
    mulsd   %xmm4, %xmm5          # gammaL * pL (xmm5 = gammaL from load)
    divsd   %xmm0, %xmm5          # / rhoL
    sqrtsd  %xmm5, %xmm5          # cL
    movsd   %xmm5, -16(%rbp)      # store cL

    # cR
    mulsd   %xmm11, %xmm15        # gammaR * pR
    divsd   %xmm7, %xmm15         # / rhoR
    sqrtsd  %xmm15, %xmm15        # cR
    movsd   %xmm15, -24(%rbp)     # store cR

    # ------------------------------------------------------------
    # Compute total energies E_L, E_R
    # E = 0.5 * rho * (u^2+v^2+w^2) + e_int
    # Store E_L at -32(%rbp), E_R at -40(%rbp)
    # ------------------------------------------------------------
    # E_L
    movapd  %xmm1, %xmm5          # uL
    mulsd   %xmm1, %xmm5          # uL^2
    movapd  %xmm2, %xmm6          # vL
    mulsd   %xmm2, %xmm6          # vL^2
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6          # wL
    mulsd   %xmm3, %xmm6          # wL^2
    addsd   %xmm6, %xmm5          # u^2+v^2+w^2
    mulsd   %xmm0, %xmm5          # rhoL * sum
    mulsd   %xmm14, %xmm5         # *0.5
    addsd   -160(%rbp), %xmm5     # + eL_int
    movsd   %xmm5, -32(%rbp)      # E_L

    # E_R
    movapd  %xmm8, %xmm5          # uR
    mulsd   %xmm8, %xmm5          # uR^2
    movapd  %xmm9, %xmm6          # vR
    mulsd   %xmm9, %xmm6          # vR^2
    addsd   %xmm6, %xmm5
    movapd  %xmm10, %xmm6         # wR
    mulsd   %xmm10, %xmm6         # wR^2
    addsd   %xmm6, %xmm5
    mulsd   %xmm7, %xmm5          # rhoR * sum
    mulsd   %xmm14, %xmm5         # *0.5
    addsd   -216(%rbp), %xmm5     # + eR_int
    movsd   %xmm5, -40(%rbp)      # E_R

    # ------------------------------------------------------------
    # Compute conserved vectors U_L, U_R (5 components each)
    # U = (rho, rho*u, rho*v, rho*w, E)
    # Store U_L at -224..-256, U_R at -264..-296
    # ------------------------------------------------------------
    # U_L
    movsd   %xmm0, -224(%rbp)     # rhoL
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -232(%rbp)     # rhoL*uL
    movapd  %xmm0, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -240(%rbp)     # rhoL*vL
    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -248(%rbp)     # rhoL*wL
    movsd   -32(%rbp), %xmm5
    movsd   %xmm5, -256(%rbp)     # E_L

    # U_R
    movsd   %xmm7, -264(%rbp)     # rhoR
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -272(%rbp)     # rhoR*uR
    movapd  %xmm7, %xmm5
    mulsd   %xmm9, %xmm5
    movsd   %xmm5, -280(%rbp)     # rhoR*vR
    movapd  %xmm7, %xmm5
    mulsd   %xmm10, %xmm5
    movsd   %xmm5, -288(%rbp)     # rhoR*wR
    movsd   -40(%rbp), %xmm5
    movsd   %xmm5, -296(%rbp)     # E_R

    # ------------------------------------------------------------
    # Compute physical fluxes F_L, F_R (5 components each)
    # F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    # Store F_L at -304..-336, F_R at -344..-376
    # ------------------------------------------------------------
    # F_L
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -304(%rbp)     # rhoL*uL
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5          # uL^2
    mulsd   %xmm0, %xmm5          # rhoL*uL^2
    addsd   %xmm4, %xmm5          # + pL
    movsd   %xmm5, -312(%rbp)     # rhoL*uL^2 + pL
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5          # rhoL*uL
    mulsd   %xmm2, %xmm5          # * vL
    movsd   %xmm5, -320(%rbp)     # rhoL*uL*vL
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5          # * wL
    movsd   %xmm5, -328(%rbp)     # rhoL*uL*wL
    movsd   -32(%rbp), %xmm5      # E_L
    addsd   %xmm4, %xmm5          # E_L + pL
    mulsd   %xmm1, %xmm5          # * uL
    movsd   %xmm5, -336(%rbp)     # (E_L+pL)*uL

    # F_R
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -344(%rbp)     # rhoR*uR
    movapd  %xmm8, %xmm5
    mulsd   %xmm8, %xmm5          # uR^2
    mulsd   %xmm7, %xmm5          # rhoR*uR^2
    addsd   %xmm11, %xmm5         # + pR
    movsd   %xmm5, -352(%rbp)     # rhoR*uR^2 + pR
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5          # rhoR*uR
    mulsd   %xmm9, %xmm5          # * vR
    movsd   %xmm5, -360(%rbp)     # rhoR*uR*vR
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm10, %xmm5         # * wR
    movsd   %xmm5, -368(%rbp)     # rhoR*uR*wR
    movsd   -40(%rbp), %xmm5      # E_R
    addsd   %xmm11, %xmm5         # E_R + pR
    mulsd   %xmm8, %xmm5          # * uR
    movsd   %xmm5, -376(%rbp)     # (E_R+pR)*uR

    # ------------------------------------------------------------
    # Compute wave speeds SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
    # Store SL at -48(%rbp), SR at -56(%rbp)
    # ------------------------------------------------------------
    movsd   -16(%rbp), %xmm5      # cL
    movapd  %xmm1, %xmm6          # uL
    subsd   %xmm5, %xmm6          # uL - cL
    movsd   -24(%rbp), %xmm5      # cR
    movapd  %xmm8, %xmm7          # uR
    subsd   %xmm5, %xmm7          # uR - cR
    movapd  %xmm6, %xmm5
    minsd   %xmm7, %xmm5          # min(uL-cL, uR-cR)
    movsd   %xmm5, -48(%rbp)      # SL

    movsd   -16(%rbp), %xmm5      # cL
    addsd   %xmm1, %xmm5          # uL + cL
    movsd   -24(%rbp), %xmm6      # cR
    addsd   %xmm8, %xmm6          # uR + cR
    maxsd   %xmm6, %xmm5          # max(uL+cL, uR+cR)
    movsd   %xmm5, -56(%rbp)      # SR

    # ------------------------------------------------------------
    # Check hybrid and shock flags
    # shock[f] corresponds to cell f-1, shock[f+1] to cell f
    # shock_base = r15, f = rbx
    # ------------------------------------------------------------
    testq   %r11, %r11            # hybrid == 0?
    jz      .hllc_path            # if hybrid==0, use HLLC
    # hybrid != 0: check shock flags
    movq    (%r15,%rbx,8), %rax   # shock[f]
    testq   %rax, %rax
    jnz     .hlle_path
    movq    8(%r15,%rbx,8), %rax  # shock[f+1]
    testq   %rax, %rax
    jnz     .hlle_path
    # no shock flags set, fall through to HLLC

.hllc_path:
    # ------------------------------------------------------------
    # HLLC Riemann solver
    # ------------------------------------------------------------
    movsd   -48(%rbp), %xmm5      # SL
    ucomisd const_zero(%rip), %xmm5   # SL >= 0?
    jbe     .flux_is_FL           # if SL >= 0, flux = F_L

    # SL < 0: compute contact speed qs and pressure ps
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd   -56(%rbp), %xmm6      # SR
    movapd  %xmm8, %xmm5          # uR
    subsd   %xmm5, %xmm6          # SR - uR
    movapd  %xmm7, %xmm5          # rhoR
    mulsd   %xmm6, %xmm5          # rhoR*(SR-uR)
    movsd   %xmm5, -88(%rbp)      # denom part R

    movsd   -48(%rbp), %xmm5      # SL
    movapd  %xmm1, %xmm6          # uL
    subsd   %xmm6, %xmm5          # SL - uL
    movapd  %xmm0, %xmm6          # rhoL
    mulsd   %xmm5, %xmm6          # rhoL*(SL-uL)
    movsd   %xmm6, -96(%rbp)      # denom part L

    # numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    movapd  %xmm7, %xmm5          # rhoR
    mulsd   %xmm8, %xmm5          # rhoR*uR
    mulsd   -88(%rbp), %xmm5      # rhoR*uR*(SR-uR)
    movapd  %xmm0, %xmm6          # rhoL
    mulsd   %xmm1, %xmm6          # rhoL*uL
    mulsd   -96(%rbp), %xmm6      # rhoL*uL*(SL-uL)
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5          # + pL
    subsd   %xmm11, %xmm5         # - pR
    # denominator: rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd   -88(%rbp), %xmm6
    subsd   -96(%rbp), %xmm6
    divsd   %xmm6, %xmm5          # qs
    movsd   %xmm5, -64(%rbp)      # qs

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd   -64(%rbp), %xmm5      # qs
    subsd   %xmm1, %xmm5          # qs - uL
    mulsd   -96(%rbp), %xmm5      # * rhoL*(SL-uL)
    addsd   %xmm4, %xmm5          # + pL
    movsd   %xmm5, -72(%rbp)      # ps

    # Decide which side to use
    movsd   -64(%rbp), %xmm5      # qs
    ucomisd const_zero(%rip), %xmm5   # qs >= 0?
    jae     .hllc_use_left        # if qs >= 0, use left, S = SL
    movsd   -56(%rbp), %xmm5      # SR
    ucomisd const_zero(%rip), %xmm5   # SR >= 0?
    jae     .hllc_use_right       # if SR >= 0, use right, S = SR
    # SR < 0: flux = F_R
    jmp     .flux_is_FR

.hllc_use_left:
    # Use left state, S = SL
    movsd   -48(%rbp), %xmm5      # SL
    movsd   %xmm5, -80(%rbp)      # S
    # Load left primitives: rho, u, v, w, p, E
    movsd   -112(%rbp), %xmm7     # rho
    movsd   -120(%rbp), %xmm8     # u
    movsd   -128(%rbp), %xmm9     # v
    movsd   -136(%rbp), %xmm10    # w
    movsd   -144(%rbp), %xmm11    # p
    movsd   -32(%rbp), %xmm6      # E
    # F_L components at -304..-336
    jmp     .hllc_compute_star

.hllc_use_right:
    # Use right state, S = SR
    movsd   -56(%rbp), %xmm5      # SR
    movsd   %xmm5, -80(%rbp)      # S
    # Load right primitives
    movsd   -168(%rbp), %xmm7     # rho
    movsd   -176(%rbp), %xmm8     # u
    movsd   -184(%rbp), %xmm9     # v
    movsd   -192(%rbp), %xmm10    # w
    movsd   -200(%rbp), %xmm11    # p
    movsd   -40(%rbp), %xmm6      # E
    # F_R components at -344..-376
    jmp     .hllc_compute_star

.hllc_compute_star:
    # Registers at entry:
    # xmm7 = rho, xmm8 = u, xmm9 = v, xmm10 = w, xmm11 = p, xmm6 = E
    # -80(%rbp) = S, -64(%rbp) = qs, -72(%rbp) = ps
    # Compute r = (S - u) / (S - qs)
    movsd   -80(%rbp), %xmm5      # S
    subsd   %xmm8, %xmm5          # S - u
    movsd   -80(%rbp), %xmm0      # S
    subsd   -64(%rbp), %xmm0      # S - qs
    divsd   %xmm0, %xmm5          # r
    movsd   %xmm5, -88(%rbp)      # r (reuse -88)

    # Star state components (5 doubles at -384..-416)
    # rho* = rho * r
    movapd  %xmm7, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, -384(%rbp)     # star rho

    # rhou* = rho * r * qs
    mulsd   -64(%rbp), %xmm0      # * qs
    movsd   %xmm0, -392(%rbp)     # star rhou

    # rhov* = rho * v * r
    movapd  %xmm7, %xmm0
    mulsd   %xmm9, %xmm0          # rho*v
    mulsd   %xmm5, %xmm0          # * r
    movsd   %xmm0, -400(%rbp)     # star rhov

    # rhow* = rho * w * r
    movapd  %xmm7, %xmm0
    mulsd   %xmm10, %xmm0         # rho*w
    mulsd   %xmm5, %xmm0          # * r
    movsd   %xmm0, -408(%rbp)     # star rhow

    # E* = E*r + (ps*qs - p*u)/(S - qs)
    movsd   -72(%rbp), %xmm0      # ps
    mulsd   -64(%rbp), %xmm0      # ps*qs
    movapd  %xmm11, %xmm1         # p
    mulsd   %xmm8, %xmm1          # p*u
    subsd   %xmm1, %xmm0          # ps*qs - p*u
    movsd   -80(%rbp), %xmm1      # S
    subsd   -64(%rbp), %xmm1      # S - qs
    divsd   %xmm1, %xmm0          # (ps*qs - p*u)/(S - qs)
    movapd  %xmm6, %xmm1          # E
    mulsd   %xmm5, %xmm1          # E*r
    addsd   %xmm0, %xmm1          # E*r + ...
    movsd   %xmm1, -416(%rbp)     # star E

    # Flux = F_side + S * (star - U_side)
    # Need to pick F_side and U_side based on left/right
    # We'll compute component by component
    # S is at -80(%rbp)
    movsd   -80(%rbp), %xmm5      # S

    # Component 0: mass
    # F_side[0] = rho*u (already computed in F_L[0] or F_R[0])
    # U_side[0] = rho
    # star[0] = rho*
    # We'll use a register to hold F_side_base
    # For left: F_L at -304, U_L at -224; for right: F_R at -344, U_R at -264
    # Since we jumped from .hllc_use_left or .hllc_use_right, we know which side
    # But we lost that info. We'll recompute by checking S against SL/SR or use a flag.
    # Simpler: save a flag on stack. But we can also check: if S == SL then left else right.
    movsd   -48(%rbp), %xmm0      # SL
    ucomisd %xmm5, %xmm0          # compare S with SL
    jne     .hllc_side_right      # if not equal, assume right (since S is either SL or SR)
    # Left side
    movsd   -304(%rbp), %xmm0     # F_L[0]
    movsd   -224(%rbp), %xmm1     # U_L[0]
    jmp     .hllc_flux_comp0
.hllc_side_right:
    movsd   -344(%rbp), %xmm0     # F_R[0]
    movsd   -264(%rbp), %xmm1     # U_R[0]
.hllc_flux_comp0:
    movsd   -384(%rbp), %xmm2     # star[0]
    subsd   %xmm1, %xmm2          # star - U
    mulsd   %xmm5, %xmm2          # S * (star - U)
    addsd   %xmm2, %xmm0          # F + S*(star-U)
    movsd   %xmm0, (%rdx)         # flux[0]

    # Component 1: x-momentum
    movsd   -48(%rbp), %xmm0
    ucomisd %xmm5, %xmm0
    jne     .hllc_side_right1
    movsd   -312(%rbp), %xmm0     # F_L[1]
    movsd   -232(%rbp), %xmm1     # U_L[1]
    jmp     .hllc_flux_comp1
.hllc_side_right1:
    movsd   -352(%rbp), %xmm0     # F_R[1]
    movsd   -272(%rbp), %xmm1     # U_R[1]
.hllc_flux_comp1:
    movsd   -392(%rbp), %xmm2     # star[1]
    subsd   %xmm1, %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 8(%rdx)        # flux[1]

    # Component 2: y-momentum
    movsd   -48(%rbp), %xmm0
    ucomisd %xmm5, %xmm0
    jne     .hllc_side_right2
    movsd   -320(%rbp), %xmm0     # F_L[2]
    movsd   -240(%rbp), %xmm1     # U_L[2]
    jmp     .hllc_flux_comp2
.hllc_side_right2:
    movsd   -360(%rbp), %xmm0     # F_R[2]
    movsd   -280(%rbp), %xmm1     # U_R[2]
.hllc_flux_comp2:
    movsd   -400(%rbp), %xmm2     # star[2]
    subsd   %xmm1, %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 16(%rdx)       # flux[2]

    # Component 3: z-momentum
    movsd   -48(%rbp), %xmm0
    ucomisd %xmm5, %xmm0
    jne     .hllc_side_right3
    movsd   -328(%rbp), %xmm0     # F_L[3]
    movsd   -248(%rbp), %xmm1     # U_L[3]
    jmp     .hllc_flux_comp3
.hllc_side_right3:
    movsd   -368(%rbp), %xmm0     # F_R[3]
    movsd   -288(%rbp), %xmm1     # U_R[3]
.hllc_flux_comp3:
    movsd   -408(%rbp), %xmm2     # star[3]
    subsd   %xmm1, %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 24(%rdx)       # flux[3]

    # Component 4: energy
    movsd   -48(%rbp), %xmm0
    ucomisd %xmm5, %xmm0
    jne     .hllc_side_right4
    movsd   -336(%rbp), %xmm0     # F_L[4]
    movsd   -256(%rbp), %xmm1     # U_L[4]
    jmp     .hllc_flux_comp4
.hllc_side_right4:
    movsd   -376(%rbp), %xmm0     # F_R[4]
    movsd   -296(%rbp), %xmm1     # U_R[4]
.hllc_flux_comp4:
    movsd   -416(%rbp), %xmm2     # star[4]
    subsd   %xmm1, %xmm2
    mulsd   %xmm5, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 32(%rdx)       # flux[4]

    jmp     .face_done

.hlle_path:
    # ------------------------------------------------------------
    # HLLE flux
    # ------------------------------------------------------------
    movsd   -48(%rbp), %xmm5      # SL
    ucomisd const_zero(%rip), %xmm5   # SL > 0?
    ja      .flux_is_FL           # if SL > 0, flux = F_L
    movsd   -56(%rbp), %xmm5      # SR
    ucomisd const_zero(%rip), %xmm5   # SR < 0?
    jb      .flux_is_FR           # if SR < 0, flux = F_R
    # Otherwise: flux = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd   -56(%rbp), %xmm5      # SR
    movsd   -48(%rbp), %xmm6      # SL
    subsd   %xmm6, %xmm5          # SR - SL
    movsd   %xmm5, -88(%rbp)      # denom = SR - SL
    mulsd   %xmm6, %xmm5          # SR*SL
    movsd   %xmm5, -96(%rbp)      # SR*SL

    # Component 0: mass
    movsd   -304(%rbp), %xmm5     # F_L0
    mulsd   -56(%rbp), %xmm5      # SR * F_L0
    movsd   -344(%rbp), %xmm6     # F_R0
    mulsd   -48(%rbp), %xmm6      # SL * F_R0
    subsd   %xmm6, %xmm5          # SR*F_L - SL*F_R
    movsd   -264(%rbp), %xmm6     # U_R0
    subsd   -224(%rbp), %xmm6     # U_R0 - U_L0
    mulsd   -96(%rbp), %xmm6      # SR*SL*(U_R-U_L)
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5      # / (SR-SL)
    movsd   %xmm5, (%rdx)         # flux[0]

    # Component 1: x-momentum
    movsd   -312(%rbp), %xmm5     # F_L1
    mulsd   -56(%rbp), %xmm5
    movsd   -352(%rbp), %xmm6     # F_R1
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -272(%rbp), %xmm6     # U_R1
    subsd   -232(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 8(%rdx)        # flux[1]

    # Component 2: y-momentum
    movsd   -320(%rbp), %xmm5     # F_L2
    mulsd   -56(%rbp), %xmm5
    movsd   -360(%rbp), %xmm6     # F_R2
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -280(%rbp), %xmm6     # U_R2
    subsd   -240(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 16(%rdx)       # flux[2]

    # Component 3: z-momentum
    movsd   -328(%rbp), %xmm5     # F_L3
    mulsd   -56(%rbp), %xmm5
    movsd   -368(%rbp), %xmm6     # F_R3
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -288(%rbp), %xmm6     # U_R3
    subsd   -248(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 24(%rdx)       # flux[3]

    # Component 4: energy
    movsd   -336(%rbp), %xmm5     # F_L4
    mulsd   -56(%rbp), %xmm5
    movsd   -376(%rbp), %xmm6     # F_R4
    mulsd   -48(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   -296(%rbp), %xmm6     # U_R4
    subsd   -256(%rbp), %xmm6
    mulsd   -96(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    divsd   -88(%rbp), %xmm5
    movsd   %xmm5, 32(%rdx)       # flux[4]

    jmp     .face_done

.flux_is_FL:
    # Store F_L (5 components) to flux
    movsd   -304(%rbp), %xmm5
    movsd   %xmm5, (%rdx)
    movsd   -312(%rbp), %xmm5
    movsd   %xmm5, 8(%rdx)
    movsd   -320(%rbp), %xmm5
    movsd   %xmm5, 16(%rdx)
    movsd   -328(%rbp), %xmm5
    movsd   %xmm5, 24(%rdx)
    movsd   -336(%rbp), %xmm5
    movsd   %xmm5, 32(%rdx)
    jmp     .face_done

.flux_is_FR:
    # Store F_R (5 components) to flux
    movsd   -344(%rbp), %xmm5
    movsd   %xmm5, (%rdx)
    movsd   -352(%rbp), %xmm5
    movsd   %xmm5, 8(%rdx)
    movsd   -360(%rbp), %xmm5
    movsd   %xmm5, 16(%rdx)
    movsd   -368(%rbp), %xmm5
    movsd   %xmm5, 24(%rdx)
    movsd   -376(%rbp), %xmm5
    movsd   %xmm5, 32(%rdx)
    jmp     .face_done

.zero_flux:
    # Store zero flux (5 zeros)
    xorpd   %xmm5, %xmm5
    movsd   %xmm5, (%rdx)
    movsd   %xmm5, 8(%rdx)
    movsd   %xmm5, 16(%rdx)
    movsd   %xmm5, 24(%rdx)
    movsd   %xmm5, 32(%rdx)
    jmp     .face_done

.face_done:
    # Increment pointers for next face
    addq    $56, %rdi             # left_ptr += 56
    addq    $56, %rsi             # right_ptr += 56
    addq    $40, %rdx             # flux_ptr += 40 (5*8)
    incq    %rbx                  # f++
    decq    %r8                   # face_count--
    jnz     .face_loop

    # Epilogue
    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann
