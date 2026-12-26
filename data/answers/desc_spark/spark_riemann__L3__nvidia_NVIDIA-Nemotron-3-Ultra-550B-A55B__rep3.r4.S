.section .rodata
.align 16
.Lhalf:     .double 0.5
.Lzero:     .double 0.0

.section .text
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    # Prologue - save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx            # callee-saved: face index
    pushq   %r12            # callee-saved: flux pointer
    pushq   %r13            # callee-saved: left state pointer (qp)
    pushq   %r14            # callee-saved: right state pointer (qm)
    pushq   %r15            # callee-saved: shock pointer
    subq    $800, %rsp      # stack space for temporaries + XMM save area

    # Save callee-saved XMM registers (xmm6-xmm15)
    vmovapd %xmm6,  -800(%rbp)
    vmovapd %xmm7,  -784(%rbp)
    vmovapd %xmm8,  -768(%rbp)
    vmovapd %xmm9,  -752(%rbp)
    vmovapd %xmm10, -736(%rbp)
    vmovapd %xmm11, -720(%rbp)
    vmovapd %xmm12, -704(%rbp)
    vmovapd %xmm13, -688(%rbp)
    vmovapd %xmm14, -672(%rbp)
    vmovapd %xmm15, -656(%rbp)

    # Save arguments
    # RDI = n, RSI = qm, RDX = qp, RCX = shock, R8 = hybrid, XMM0 = tiny, R9 = flux
    vmovsd  %xmm0, -72(%rbp)        # store tiny in local stack
    movq    %r9, %r12               # flux_ptr
    movq    %rdx, %r13              # left_ptr = qp (cell -1 right face)
    movq    %rsi, %r14              # right_ptr = qm + 56 (cell 0 left face)
    addq    $56, %r14
    movq    %rcx, %r15              # shock pointer
    movq    %r8, %r10               # hybrid flag
    movq    %rdi, %r11              # n
    xorq    %rbx, %rbx              # face index f = 0

    # Preload constants
    vmovsd  .Lhalf(%rip), %xmm14    # 0.5
    vmovsd  .Lzero(%rip), %xmm15    # 0.0

.Lloop:
    cmpq    %r11, %rbx
    jge     .Lendloop

    # Load left state (7 doubles) from left_ptr (r13)
    vmovupd (%r13), %xmm0           # rhoL, uL
    vmovupd 16(%r13), %xmm1         # vL, wL
    vmovupd 32(%r13), %xmm2         # pL, gammaL
    vmovupd 48(%r13), %xmm3         # e_intL, _

    # Load right state from right_ptr (r14)
    vmovupd (%r14), %xmm4           # rhoR, uR
    vmovupd 16(%r14), %xmm5         # vR, wR
    vmovupd 32(%r14), %xmm6         # pR, gammaR
    vmovupd 48(%r14), %xmm7         # e_intR, _

    # Tiny check: if any of rhoL, pL, rhoR, pR in (0, tiny) -> zero flux
    vmovsd  -72(%rbp), %xmm8        # tiny

    # Check rhoL
    vmovapd %xmm0, %xmm9            # copy rhoL,uL to xmm9 (low 64 bits is rhoL)
    vucomisd %xmm15, %xmm9
    jbe     .Lcheck_pL              # rhoL <= 0
    vucomisd %xmm9, %xmm8
    jb      .Lzero_flux             # rhoL < tiny -> violation
.Lcheck_pL:
    # Check pL (from xmm2 low)
    vmovapd %xmm2, %xmm9            # copy pL,gammaL
    vucomisd %xmm15, %xmm9
    jbe     .Lcheck_rhoR
    vucomisd %xmm9, %xmm8
    jb      .Lzero_flux
.Lcheck_rhoR:
    # Check rhoR
    vmovapd %xmm4, %xmm9            # copy rhoR,uR
    vucomisd %xmm15, %xmm9
    jbe     .Lcheck_pR
    vucomisd %xmm9, %xmm8
    jb      .Lzero_flux
.Lcheck_pR:
    # Check pR
    vmovapd %xmm6, %xmm9            # copy pR,gammaR
    vucomisd %xmm15, %xmm9
    jbe     .Ltiny_ok
    vucomisd %xmm9, %xmm8
    jb      .Lzero_flux

.Ltiny_ok:
    # Extract primitives to stack
    # Left: rhoL, uL, vL, wL, pL, gammaL, e_intL
    vmovsd  %xmm0, -80(%rbp)        # rhoL
    vshufpd $1, %xmm0, %xmm0, %xmm9
    vmovsd  %xmm9, -88(%rbp)        # uL
    vmovsd  %xmm1, -96(%rbp)        # vL
    vshufpd $1, %xmm1, %xmm1, %xmm9
    vmovsd  %xmm9, -104(%rbp)       # wL
    vmovsd  %xmm2, -112(%rbp)       # pL
    vshufpd $1, %xmm2, %xmm2, %xmm9
    vmovsd  %xmm9, -120(%rbp)       # gammaL
    vmovsd  %xmm3, -128(%rbp)       # e_intL

    # Right: rhoR, uR, vR, wR, pR, gammaR, e_intR
    vmovsd  %xmm4, -136(%rbp)       # rhoR
    vshufpd $1, %xmm4, %xmm4, %xmm9
    vmovsd  %xmm9, -144(%rbp)       # uR
    vmovsd  %xmm5, -152(%rbp)       # vR
    vshufpd $1, %xmm5, %xmm5, %xmm9
    vmovsd  %xmm9, -160(%rbp)       # wR
    vmovsd  %xmm6, -168(%rbp)       # pR
    vshufpd $1, %xmm6, %xmm6, %xmm9
    vmovsd  %xmm9, -176(%rbp)       # gammaR
    vmovsd  %xmm7, -184(%rbp)       # e_intR

    # Compute sound speeds cL, cR
    # cL = sqrt(gammaL * pL / rhoL)
    vmovsd  -120(%rbp), %xmm0       # gammaL
    vmulsd  -112(%rbp), %xmm0, %xmm0 # gammaL * pL
    vdivsd  -80(%rbp), %xmm0, %xmm0  # / rhoL
    vsqrtsd %xmm0, %xmm0, %xmm0      # cL
    vmovsd  %xmm0, -192(%rbp)        # cL

    # cR = sqrt(gammaR * pR / rhoR)
    vmovsd  -176(%rbp), %xmm0       # gammaR
    vmulsd  -168(%rbp), %xmm0, %xmm0 # gammaR * pR
    vdivsd  -136(%rbp), %xmm0, %xmm0  # / rhoR
    vsqrtsd %xmm0, %xmm0, %xmm0      # cR
    vmovsd  %xmm0, -200(%rbp)        # cR

    # Compute total energy E_L = 0.5 * rhoL * (uL^2+vL^2+wL^2) + e_intL
    vmovsd  -88(%rbp), %xmm0        # uL
    vmulsd  %xmm0, %xmm0, %xmm0     # uL^2
    vmovsd  -96(%rbp), %xmm1        # vL
    vmulsd  %xmm1, %xmm1, %xmm1     # vL^2
    vmovsd  -104(%rbp), %xmm2       # wL
    vmulsd  %xmm2, %xmm2, %xmm2     # wL^2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0     # u^2+v^2+w^2
    vmulsd  -80(%rbp), %xmm0, %xmm0 # rhoL * (..)
    vmulsd  %xmm14, %xmm0, %xmm0    # 0.5 * ...
    vaddsd  -128(%rbp), %xmm0, %xmm0 # + e_intL
    vmovsd  %xmm0, -208(%rbp)       # E_L

    # E_R
    vmovsd  -144(%rbp), %xmm0       # uR
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  -152(%rbp), %xmm1       # vR
    vmulsd  %xmm1, %xmm1, %xmm1
    vmovsd  -160(%rbp), %xmm2       # wR
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  -136(%rbp), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vaddsd  -184(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -216(%rbp)       # E_R

    # Conserved vectors U_L, U_R (5 components each)
    # U_L = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, E_L)
    vmovsd  -80(%rbp), %xmm0        # rhoL
    vmovsd  %xmm0, -224(%rbp)       # U_L0
    vmulsd  -88(%rbp), %xmm0, %xmm1 # rhoL*uL
    vmovsd  %xmm1, -232(%rbp)       # U_L1
    vmulsd  -96(%rbp), %xmm0, %xmm1 # rhoL*vL
    vmovsd  %xmm1, -240(%rbp)       # U_L2
    vmulsd  -104(%rbp), %xmm0, %xmm1 # rhoL*wL
    vmovsd  %xmm1, -248(%rbp)       # U_L3
    vmovsd  -208(%rbp), %xmm0       # E_L
    vmovsd  %xmm0, -256(%rbp)       # U_L4

    # U_R
    vmovsd  -136(%rbp), %xmm0       # rhoR
    vmovsd  %xmm0, -264(%rbp)       # U_R0
    vmulsd  -144(%rbp), %xmm0, %xmm1 # rhoR*uR
    vmovsd  %xmm1, -272(%rbp)       # U_R1
    vmulsd  -152(%rbp), %xmm0, %xmm1 # rhoR*vR
    vmovsd  %xmm1, -280(%rbp)       # U_R2
    vmulsd  -160(%rbp), %xmm0, %xmm1 # rhoR*wR
    vmovsd  %xmm1, -288(%rbp)       # U_R3
    vmovsd  -216(%rbp), %xmm0       # E_R
    vmovsd  %xmm0, -296(%rbp)       # U_R4

    # Physical fluxes F_L, F_R
    # F_L = (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL)
    vmovsd  -232(%rbp), %xmm0       # rhoL*uL -> F_L0
    vmovsd  %xmm0, -304(%rbp)
    vmovsd  -88(%rbp), %xmm1        # uL
    vmulsd  %xmm1, %xmm1, %xmm1     # uL^2
    vmulsd  -80(%rbp), %xmm1, %xmm1 # rhoL*uL^2
    vaddsd  -112(%rbp), %xmm1, %xmm1 # + pL -> F_L1
    vmovsd  %xmm1, -312(%rbp)
    vmovsd  -232(%rbp), %xmm1       # rhoL*uL
    vmulsd  -96(%rbp), %xmm1, %xmm1 # rhoL*uL*vL -> F_L2
    vmovsd  %xmm1, -320(%rbp)
    vmulsd  -232(%rbp), %xmm1, %xmm1 # rhoL*uL*wL -> F_L3
    vmovsd  %xmm1, -328(%rbp)
    vmovsd  -208(%rbp), %xmm1       # E_L
    vaddsd  -112(%rbp), %xmm1, %xmm1 # E_L + pL
    vmulsd  -88(%rbp), %xmm1, %xmm1  # * uL -> F_L4
    vmovsd  %xmm1, -336(%rbp)

    # F_R
    vmovsd  -272(%rbp), %xmm0       # rhoR*uR -> F_R0
    vmovsd  %xmm0, -344(%rbp)
    vmovsd  -144(%rbp), %xmm1       # uR
    vmulsd  %xmm1, %xmm1, %xmm1
    vmulsd  -136(%rbp), %xmm1, %xmm1
    vaddsd  -168(%rbp), %xmm1, %xmm1 # F_R1
    vmovsd  %xmm1, -352(%rbp)
    vmovsd  -272(%rbp), %xmm1       # rhoR*uR
    vmulsd  -152(%rbp), %xmm1, %xmm1 # F_R2
    vmovsd  %xmm1, -360(%rbp)
    vmulsd  -272(%rbp), %xmm1, %xmm1 # F_R3
    vmovsd  %xmm1, -368(%rbp)
    vmovsd  -216(%rbp), %xmm1       # E_R
    vaddsd  -168(%rbp), %xmm1, %xmm1 # E_R + pR
    vmulsd  -144(%rbp), %xmm1, %xmm1 # F_R4
    vmovsd  %xmm1, -376(%rbp)

    # Wave speeds SL, SR
    # SL = min(uL - cL, uR - cR)
    vmovsd  -88(%rbp), %xmm0        # uL
    vsubsd  -192(%rbp), %xmm0, %xmm0 # uL - cL
    vmovsd  -144(%rbp), %xmm1       # uR
    vsubsd  -200(%rbp), %xmm1, %xmm1 # uR - cR
    vminsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -384(%rbp)       # SL

    # SR = max(uL + cL, uR + cR)
    vmovsd  -88(%rbp), %xmm0        # uL
    vaddsd  -192(%rbp), %xmm0, %xmm0
    vmovsd  -144(%rbp), %xmm1       # uR
    vaddsd  -200(%rbp), %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -392(%rbp)       # SR

    # Load shock flags for left cell (f-1) and right cell (f)
    movq    (%r15, %rbx, 8), %rax   # shock[f]
    movq    8(%r15, %rbx, 8), %rdx  # shock[f+1]

    # Decide HLLE vs HLLC
    testq   %r10, %r10              # hybrid
    jz      .Lhllc
    testq   %rax, %rax
    jnz     .Lhlle
    testq   %rdx, %rdx
    jnz     .Lhlle
    jmp     .Lhllc

.Lhlle:
    # HLLE flux - use strict inequalities per specification
    vmovsd  -384(%rbp), %xmm0       # SL
    vucomisd %xmm15, %xmm0
    ja      .Lhlle_use_FL           # SL > 0 (strict)

    vmovsd  -392(%rbp), %xmm0       # SR
    vucomisd %xmm0, %xmm15          # compare SR with 0
    jb      .Lhlle_use_FR           # SR < 0 (strict)

    # General HLLE: flux = (SR*F_L - SL*F_R + SL*SR*(U_R - U_L)) / (SR - SL)
    vmovsd  -384(%rbp), %xmm0       # SL
    vmovsd  -392(%rbp), %xmm1       # SR
    vsubsd  %xmm0, %xmm1, %xmm2     # denom = SR - SL
    vmulsd  %xmm0, %xmm1, %xmm3     # SL*SR

    # Component 0 (mass)
    vmovsd  -304(%rbp), %xmm4       # F_L0
    vmovsd  -344(%rbp), %xmm5       # F_R0
    vmovsd  -224(%rbp), %xmm6       # U_L0
    vmovsd  -264(%rbp), %xmm7       # U_R0
    vmulsd  %xmm1, %xmm4, %xmm4     # SR * F_L0
    vmulsd  %xmm0, %xmm5, %xmm5     # SL * F_R0
    vsubsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm6, %xmm7, %xmm5     # U_R0 - U_L0
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12)           # flux[0]

    # Component 1 (x-momentum)
    vmovsd  -312(%rbp), %xmm4       # F_L1
    vmovsd  -352(%rbp), %xmm5       # F_R1
    vmovsd  -232(%rbp), %xmm6       # U_L1
    vmovsd  -272(%rbp), %xmm7       # U_R1
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm6, %xmm7, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, 8(%r12)

    # Component 2 (y-momentum)
    vmovsd  -320(%rbp), %xmm4
    vmovsd  -360(%rbp), %xmm5
    vmovsd  -240(%rbp), %xmm6
    vmovsd  -280(%rbp), %xmm7
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm6, %xmm7, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, 16(%r12)

    # Component 3 (z-momentum)
    vmovsd  -328(%rbp), %xmm4
    vmovsd  -368(%rbp), %xmm5
    vmovsd  -248(%rbp), %xmm6
    vmovsd  -288(%rbp), %xmm7
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm6, %xmm7, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, 24(%r12)

    # Component 4 (energy)
    vmovsd  -336(%rbp), %xmm4
    vmovsd  -376(%rbp), %xmm5
    vmovsd  -256(%rbp), %xmm6
    vmovsd  -296(%rbp), %xmm7
    vmulsd  %xmm1, %xmm4, %xmm4
    vmulsd  %xmm0, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vsubsd  %xmm6, %xmm7, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, 32(%r12)

    jmp     .Lnext_face

.Lhlle_use_FL:
    vmovsd  -304(%rbp), %xmm0
    vmovsd  %xmm0, (%r12)
    vmovsd  -312(%rbp), %xmm0
    vmovsd  %xmm0, 8(%r12)
    vmovsd  -320(%rbp), %xmm0
    vmovsd  %xmm0, 16(%r12)
    vmovsd  -328(%rbp), %xmm0
    vmovsd  %xmm0, 24(%r12)
    vmovsd  -336(%rbp), %xmm0
    vmovsd  %xmm0, 32(%r12)
    jmp     .Lnext_face

.Lhlle_use_FR:
    vmovsd  -344(%rbp), %xmm0
    vmovsd  %xmm0, (%r12)
    vmovsd  -352(%rbp), %xmm0
    vmovsd  %xmm0, 8(%r12)
    vmovsd  -360(%rbp), %xmm0
    vmovsd  %xmm0, 16(%r12)
    vmovsd  -368(%rbp), %xmm0
    vmovsd  %xmm0, 24(%r12)
    vmovsd  -376(%rbp), %xmm0
    vmovsd  %xmm0, 32(%r12)
    jmp     .Lnext_face

.Lhllc:
    # HLLC flux
    vmovsd  -384(%rbp), %xmm0       # SL
    vucomisd %xmm15, %xmm0
    jae     .Lhllc_use_FL           # SL >= 0

    # Compute contact speed qs and pressure ps
    # qs = (rhoR*uR*(SR - uR) - rhoL*uL*(SL - uL) + pL - pR) / (rhoR*(SR - uR) - rhoL*(SL - uL))
    # ps = rhoL*(SL - uL)*(qs - uL) + pL

    # term1 = rhoR * uR * (SR - uR)
    vmovsd  -392(%rbp), %xmm0       # SR
    vsubsd  -144(%rbp), %xmm0, %xmm0 # SR - uR
    vmulsd  -136(%rbp), %xmm0, %xmm0 # rhoR * (SR - uR)
    vmulsd  -144(%rbp), %xmm0, %xmm0 # rhoR * uR * (SR - uR) -> term1

    # term2 = rhoL * uL * (SL - uL)
    vmovsd  -384(%rbp), %xmm1       # SL
    vsubsd  -88(%rbp), %xmm1, %xmm1 # SL - uL
    vmulsd  -80(%rbp), %xmm1, %xmm1 # rhoL * (SL - uL)
    vmulsd  -88(%rbp), %xmm1, %xmm1 # rhoL * uL * (SL - uL) -> term2

    # numerator = term1 - term2 + pL - pR
    vsubsd  %xmm1, %xmm0, %xmm0     # term1 - term2
    vaddsd  -112(%rbp), %xmm0, %xmm0 # + pL
    vsubsd  -168(%rbp), %xmm0, %xmm0 # - pR -> numerator

    # denominator = rhoR*(SR - uR) - rhoL*(SL - uL)
    vmovsd  -392(%rbp), %xmm1       # SR
    vsubsd  -144(%rbp), %xmm1, %xmm1 # SR - uR
    vmulsd  -136(%rbp), %xmm1, %xmm1 # rhoR*(SR-uR)
    vmovsd  -384(%rbp), %xmm2       # SL
    vsubsd  -88(%rbp), %xmm2, %xmm2 # SL - uL
    vmulsd  -80(%rbp), %xmm2, %xmm2 # rhoL*(SL-uL)
    vsubsd  %xmm2, %xmm1, %xmm1     # denominator

    vdivsd  %xmm1, %xmm0, %xmm0     # qs
    vmovsd  %xmm0, -400(%rbp)       # qs

    # ps = rhoL*(SL - uL)*(qs - uL) + pL
    vmovsd  -400(%rbp), %xmm0       # qs
    vsubsd  -88(%rbp), %xmm0, %xmm0 # qs - uL
    vmovsd  -384(%rbp), %xmm1       # SL
    vsubsd  -88(%rbp), %xmm1, %xmm1 # SL - uL
    vmulsd  -80(%rbp), %xmm1, %xmm1 # rhoL*(SL-uL)
    vmulsd  %xmm0, %xmm1, %xmm1     # rhoL*(SL-uL)*(qs-uL)
    vaddsd  -112(%rbp), %xmm1, %xmm1 # + pL
    vmovsd  %xmm1, -408(%rbp)       # ps

    # Decide side
    vmovsd  -400(%rbp), %xmm0       # qs
    vucomisd %xmm15, %xmm0
    jae     .Lhllc_left             # qs >= 0 -> left side, S = SL

    vmovsd  -392(%rbp), %xmm0       # SR
    vucomisd %xmm15, %xmm0
    jae     .Lhllc_right            # SR >= 0 -> right side, S = SR

    # SR < 0 -> flux = F_R
    vmovsd  -344(%rbp), %xmm0
    vmovsd  %xmm0, (%r12)
    vmovsd  -352(%rbp), %xmm0
    vmovsd  %xmm0, 8(%r12)
    vmovsd  -360(%rbp), %xmm0
    vmovsd  %xmm0, 16(%r12)
    vmovsd  -368(%rbp), %xmm0
    vmovsd  %xmm0, 24(%r12)
    vmovsd  -376(%rbp), %xmm0
    vmovsd  %xmm0, 32(%r12)
    jmp     .Lnext_face

.Lhllc_left:
    # Use left state, S = SL
    vmovsd  -384(%rbp), %xmm0       # S = SL
    vmovsd  -80(%rbp), %xmm1        # rho
    vmovsd  -88(%rbp), %xmm2        # u
    vmovsd  -96(%rbp), %xmm3        # v
    vmovsd  -104(%rbp), %xmm4       # w
    vmovsd  -112(%rbp), %xmm5       # p
    vmovsd  -208(%rbp), %xmm6       # E
    vmovsd  -400(%rbp), %xmm7       # qs
    vmovsd  -408(%rbp), %xmm8       # ps
    # Compute r = (S - u) / (S - qs)
    vsubsd  %xmm2, %xmm0, %xmm9     # S - u
    vsubsd  %xmm7, %xmm0, %xmm10    # S - qs
    vdivsd  %xmm10, %xmm9, %xmm9    # r

    # Star state components:
    vmulsd  %xmm1, %xmm9, %xmm11    # U*0
    vmulsd  %xmm7, %xmm11, %xmm12   # U*1
    vmulsd  %xmm3, %xmm11, %xmm13   # U*2
    vmulsd  %xmm4, %xmm11, %xmm0    # U*3 (in %xmm0 temporarily)
    vmovapd %xmm0, %xmm3            # save U*3 to %xmm3
    # U*4 = E * r + (ps*qs - p*u) / (S - qs)
    vmulsd  %xmm8, %xmm7, %xmm1     # ps*qs
    vmulsd  %xmm5, %xmm2, %xmm2     # p*u
    vsubsd  %xmm2, %xmm1, %xmm1     # ps*qs - p*u
    vdivsd  %xmm10, %xmm1, %xmm1    # (ps*qs - p*u) / (S - qs)
    vmulsd  %xmm6, %xmm9, %xmm2     # E * r
    vaddsd  %xmm1, %xmm2, %xmm2     # U*4 in %xmm2

    # Flux = F_L + S * (U* - U_L)
    vmovsd  -384(%rbp), %xmm0       # S
    # Component 0
    vmovsd  -304(%rbp), %xmm1       # F_L0
    vsubsd  -224(%rbp), %xmm11, %xmm11 # U*0 - U_L0
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)
    # Component 1
    vmovsd  -312(%rbp), %xmm1       # F_L1
    vsubsd  -232(%rbp), %xmm12, %xmm11 # U*1 - U_L1
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r12)
    # Component 2
    vmovsd  -320(%rbp), %xmm1       # F_L2
    vsubsd  -240(%rbp), %xmm13, %xmm11 # U*2 - U_L2
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 16(%r12)
    # Component 3
    vmovsd  -328(%rbp), %xmm1       # F_L3
    vsubsd  -248(%rbp), %xmm3, %xmm11 # U*3 - U_L3
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 24(%r12)
    # Component 4
    vmovsd  -336(%rbp), %xmm1       # F_L4
    vsubsd  -256(%rbp), %xmm2, %xmm11 # U*4 - U_L4
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%r12)
    jmp     .Lnext_face

.Lhllc_right:
    # Use right state, S = SR
    vmovsd  -392(%rbp), %xmm0       # S = SR
    vmovsd  -136(%rbp), %xmm1       # rho
    vmovsd  -144(%rbp), %xmm2       # u
    vmovsd  -152(%rbp), %xmm3       # v
    vmovsd  -160(%rbp), %xmm4       # w
    vmovsd  -168(%rbp), %xmm5       # p
    vmovsd  -216(%rbp), %xmm6       # E
    vmovsd  -400(%rbp), %xmm7       # qs
    vmovsd  -408(%rbp), %xmm8       # ps
    # Compute r = (S - u) / (S - qs)
    vsubsd  %xmm2, %xmm0, %xmm9     # S - u
    vsubsd  %xmm7, %xmm0, %xmm10    # S - qs
    vdivsd  %xmm10, %xmm9, %xmm9    # r

    # Star state components:
    vmulsd  %xmm1, %xmm9, %xmm11    # U*0
    vmulsd  %xmm7, %xmm11, %xmm12   # U*1
    vmulsd  %xmm3, %xmm11, %xmm13   # U*2
    vmulsd  %xmm4, %xmm11, %xmm0    # U*3 (in %xmm0 temporarily)
    vmovapd %xmm0, %xmm3            # save U*3 to %xmm3
    # U*4 = E * r + (ps*qs - p*u) / (S - qs)
    vmulsd  %xmm8, %xmm7, %xmm1     # ps*qs
    vmulsd  %xmm5, %xmm2, %xmm2     # p*u
    vsubsd  %xmm2, %xmm1, %xmm1     # ps*qs - p*u
    vdivsd  %xmm10, %xmm1, %xmm1    # (ps*qs - p*u) / (S - qs)
    vmulsd  %xmm6, %xmm9, %xmm2     # E * r
    vaddsd  %xmm1, %xmm2, %xmm2     # U*4 in %xmm2

    # Flux = F_R + S * (U* - U_R)
    vmovsd  -392(%rbp), %xmm0       # S
    # Component 0
    vmovsd  -344(%rbp), %xmm1       # F_R0
    vsubsd  -264(%rbp), %xmm11, %xmm11 # U*0 - U_R0
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)
    # Component 1
    vmovsd  -352(%rbp), %xmm1       # F_R1
    vsubsd  -272(%rbp), %xmm12, %xmm11 # U*1 - U_R1
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r12)
    # Component 2
    vmovsd  -360(%rbp), %xmm1       # F_R2
    vsubsd  -280(%rbp), %xmm13, %xmm11 # U*2 - U_R2
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 16(%r12)
    # Component 3
    vmovsd  -368(%rbp), %xmm1       # F_R3
    vsubsd  -288(%rbp), %xmm3, %xmm11 # U*3 - U_R3
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 24(%r12)
    # Component 4
    vmovsd  -376(%rbp), %xmm1       # F_R4
    vsubsd  -296(%rbp), %xmm2, %xmm11 # U*4 - U_R4
    vmulsd  %xmm0, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%r12)
    jmp     .Lnext_face

.Lhllc_use_FL:
    vmovsd  -304(%rbp), %xmm0
    vmovsd  %xmm0, (%r12)
    vmovsd  -312(%rbp), %xmm0
    vmovsd  %xmm0, 8(%r12)
    vmovsd  -320(%rbp), %xmm0
    vmovsd  %xmm0, 16(%r12)
    vmovsd  -328(%rbp), %xmm0
    vmovsd  %xmm0, 24(%r12)
    vmovsd  -336(%rbp), %xmm0
    vmovsd  %xmm0, 32(%r12)
    jmp     .Lnext_face

.Lzero_flux:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12)
    vmovsd  %xmm0, 8(%r12)
    vmovsd  %xmm0, 16(%r12)
    vmovsd  %xmm0, 24(%r12)
    vmovsd  %xmm0, 32(%r12)

.Lnext_face:
    addq    $56, %r13
    addq    $56, %r14
    addq    $40, %r12
    incq    %rbx
    jmp     .Lloop

.Lendloop:
    # Restore callee-saved XMM registers
    vmovapd -800(%rbp), %xmm6
    vmovapd -784(%rbp), %xmm7
    vmovapd -768(%rbp), %xmm8
    vmovapd -752(%rbp), %xmm9
    vmovapd -736(%rbp), %xmm10
    vmovapd -720(%rbp), %xmm11
    vmovapd -704(%rbp), %xmm12
    vmovapd -688(%rbp), %xmm13
    vmovapd -672(%rbp), %xmm14
    vmovapd -656(%rbp), %xmm15

    addq    $800, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann
