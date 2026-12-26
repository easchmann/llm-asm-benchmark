    .text
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $192, %rsp
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # qm
    movq    %rdx, %r13        # qp
    movq    %rcx, %r14        # shock
    movq    %r8, %r15         # hybrid
    movsd   56(%rdi), %xmm15  # tiny
    movq    %r9, %r9          # flux

    # loop counter f = 0
    xorl    %eax, %eax
.Lloop:
    # f = %eax
    # face f is between cell f-1 and cell f
    # left state: right-face of cell f-1 = qp[7*((f-1)+1)+v] = qp[7*f+v]
    # right state: left-face of cell f = qm[7*(f+1)+v]
    # shock of cell f-1: shock[(f-1)+1] = shock[f]
    # shock of cell f: shock[(f)+1] = shock[f+1]

    # load left state from qp
    leaq    (,%rax,7), %rdi   # 7*f
    addq    %r13, %rdi        # qp + 7*f
    movupd  (%rdi), %xmm0     # rhoL, uL
    movupd  16(%rdi), %xmm1   # vL, wL
    movupd  32(%rdi), %xmm2   # pL, gammaL
    movsd   48(%rdi), %xmm3   # ieL

    # load right state from qm
    leaq    7(,%rax,7), %rdi  # 7*(f+1)
    addq    %r12, %rdi        # qm + 7*(f+1)
    movupd  (%rdi), %xmm4     # rhoR, uR
    movupd  16(%rdi), %xmm5   # vR, wR
    movupd  32(%rdi), %xmm6   # pR, gammaR
    movsd   48(%rdi), %xmm7   # ieR

    # load shock flags
    movq    (,%rax,8), %rdi   # shock + 8*f
    addq    %r14, %rdi        # &shock[f]
    movq    (%rdi), %rdi      # shock[f]
    movq    8(%r14,%rax,8), %rsi  # shock[f+1]

    # check if any density or pressure is in (0, tiny)
    # densities: rhoL (xmm0 low), rhoR (xmm4 low)
    # pressures: pL (xmm2 low), pR (xmm6 low)
    # We need to check: 0 < x < tiny
    # First check if x > 0
    movsd   (%rdi,%r13,%rax,8), %xmm8  # this is wrong, let me reload properly

    # Let me reload the values for comparison
    # Actually I already have them. Let me extract:
    # rhoL is in xmm0 (low double)
    # uL is in xmm0 (high double) -- wait, no
    # movupd (%rdi), %xmm0 loads two doubles: [0] and [8]
    # So rhoL = xmm0 low, uL = xmm0 high
    # Similarly: vL = xmm1 low, wL = xmm1 high
    # pL = xmm2 low, gammaL = xmm2 high
    # ieL = xmm3 (just one double loaded)

    # For the tiny check, we need: any of rhoL, rhoR, pL, pR is in (0, tiny)
    # Check each: x > 0 && x < tiny

    # Check rhoL: in xmm0 low
    movupd  %xmm0, (%rbp-8)
    movupd  %xmm4, (%rbp-16)
    movupd  %xmm2, (%rbp-24)
    movupd  %xmm6, (%rbp-32)

    # rhoL is at (%rbp-8), rhoR at (%rbp-16), pL at (%rbp-24), pR at (%rbp-32)
    # Check if rhoL is in (0, tiny)
    movsd   (%rbp-8), %xmm8
    ucomisd %xmm15, %xmm8
    jc      .Ltiny_check2   # rhoL < tiny, check if > 0
    jne     .Ltiny_ok       # rhoL >= tiny, ok
    # rhoL == tiny, not in (0, tiny)
    jmp     .Ltiny_ok2
.Ltiny_check2:
    # rhoL < tiny, check if rhoL > 0
    andpd   %xmm8, %xmm8
    testpd  %xmm8, %xmm8
    jz      .Ltiny_zero
.Ltiny_ok:
    # rhoL is ok, check rhoR
    movsd   (%rbp-16), %xmm8
    ucomisd %xmm15, %xmm8
    jc      .Ltiny_check4
    jne     .Ltiny_ok4
    jmp     .Ltiny_ok4
.Ltiny_check4:
    andpd   %xmm8, %xmm8
    testpd  %xmm8, %xmm8
    jz      .Ltiny_zero
.Ltiny_ok4:
    # check pL
    movsd   (%rbp-24), %xmm8
    ucomisd %xmm15, %xmm8
    jc      .Ltiny_check6
    jne     .Ltiny_ok6
    jmp     .Ltiny_ok6
.Ltiny_check6:
    andpd   %xmm8, %xmm8
    testpd  %xmm8, %xmm8
    jz      .Ltiny_zero
.Ltiny_ok6:
    # check pR
    movsd   (%rbp-32), %xmm8
    ucomisd %xmm15, %xmm8
    jc      .Ltiny_check8
    jne     .Ltiny_done
    jmp     .Ltiny_done
.Ltiny_check8:
    andpd   %xmm8, %xmm8
    testpd  %xmm8, %xmm8
    jz      .Ltiny_zero
.Ltiny_done:
    jmp     .Ldo_solve

.Ltiny_zero:
    # set all flux to zero
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    # flux has 5*(n+1) elements, each face has 5 doubles
    # flux + 5*f
    leaq    (,%rax,5), %rdi
    addq    %r9, %rdi
    movupd  %xmm0, (%rdi)
    movupd  %xmm1, 16(%rdi)
    movupd  %xmm0, 32(%rdi)
    # need to clear 40 bytes: 5 doubles
    # Actually 5 doubles = 40 bytes
    # xmm0 = 16 bytes, xmm1 = 16 bytes, that's 32 bytes
    # Need one more double
    movsd   %xmm0, 32(%rdi)
    # Wait, I wrote 32(%rdi) twice. Let me fix:
    # flux + 0, +8, +16, +24, +32
    # 0-7: xmm0 low
    # 8-15: xmm0 high
    # 16-23: xmm1 low
    # 24-31: xmm1 high
    # 32-39: one more double
    # Let me redo this properly
    # Actually the above has an issue. Let me use a cleaner approach.

    jmp     .Lnext

.Ldo_solve:
    # Recompute values properly
    # rhoL, uL, vL, wL, pL, gammaL, ieL
    # rhoR, uR, vR, wR, pR, gammaR, ieR

    # Load into named registers
    movsd   (%rbp-8), %xmm0      # rhoL
    movhpd  (%rbp-8), %xmm0      # Wait, this doesn't work that way

    # Let me just reload from memory properly
    # Left state from qp + 7*f
    leaq    (,%rax,7), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0        # rhoL
    movsd   8(%rdi), %xmm1       # uL
    movsd   16(%rdi), %xmm2      # vL
    movsd   24(%rdi), %xmm3      # wL
    movsd   32(%rdi), %xmm4      # pL
    movsd   40(%rdi), %xmm5      # gammaL
    movsd   48(%rdi), %xmm6      # ieL

    # Right state from qm + 7*(f+1)
    leaq    7(,%rax,7), %rdi
    addq    %r12, %rdi
    movsd   (%rdi), %xmm7        # rhoR
    movsd   8(%rdi), %xmm8       # uR
    movsd   16(%rdi), %xmm9      # vR
    movsd   24(%rdi), %xmm10     # wR
    movsd   32(%rdi), %xmm11     # pR
    movsd   40(%rdi), %xmm12     # gammaR
    movsd   48(%rdi), %xmm13     # ieR

    # Compute sound speeds: c = sqrt(gamma * p / rho)
    # Left: cL = sqrt(gammaL * pL / rhoL)
    mulsd   %xmm4, %xmm5         # gammaL * pL
    divsd   %xmm0, %xmm5         # gammaL * pL / rhoL
    sqrtsd  %xmm5, %xmm5         # cL = sqrt(...)
    # Right: cR = sqrt(gammaR * pR / rhoR)
    mulsd   %xmm11, %xmm12       # gammaR * pR
    divsd   %xmm7, %xmm12        # gammaR * pR / rhoR
    sqrtsd  %xmm12, %xmm12       # cR

    # Compute total energy E = 0.5 * rho * (u^2 + v^2 + w^2) + ie
    # Left:
    mulsd   %xmm1, %xmm1         # uL^2
    mulsd   %xmm2, %xmm2         # vL^2
    addsd   %xmm2, %xmm1         # uL^2 + vL^2
    mulsd   %xmm3, %xmm3         # wL^2
    addsd   %xmm3, %xmm1         # uL^2 + vL^2 + wL^2
    mulsd   %xmm0, %xmm1         # rhoL * (uL^2+vL^2+wL^2)
    # 0.5 * that
    movsd   $0.5, %xmm14
    mulsd   %xmm14, %xmm1
    addsd   %xmm6, %xmm1         # + ieL = EL

    # Right:
    movsd   %xmm8, %xmm14
    mulsd   %xmm14, %xmm14       # uR^2
    mulsd   %xmm9, %xmm9         # vR^2
    addsd   %xmm9, %xmm14        # uR^2 + vR^2
    mulsd   %xmm10, %xmm10       # wR^2
    addsd   %xmm10, %xmm14       # uR^2 + vR^2 + wR^2
    mulsd   %xmm7, %xmm14        # rhoR * (...)
    movsd   $0.5, %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm13, %xmm14       # + ieR = ER

    # Compute conserved vectors:
    # Left: (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    mulsd   %xmm1, %xmm14        # rhoL * uL -- wait, xmm1 is now EL!
    # I overwrote xmm1. Let me be more careful with register allocation.

    # Let me redo with clearer register usage. I'll use the stack for intermediate values.
    # Actually, this is getting complex. Let me use a more systematic approach.

    # Let me define:
    # [rsp+0..15]: scratch for left conserved: rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL
    # [rsp+16..31]: scratch for right conserved: rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER
    # [rsp+32..47]: scratch for left physical flux: rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL
    # [rsp+48..63]: scratch for right physical flux
    # [rsp+64..79]: other temporaries

    # Actually, let me just use lots of xmm registers and the stack.
    # This is getting really complex. Let me restart with a cleaner approach.

    # I'll use the following convention:
    # xmm0 = rhoL, xmm1 = uL, xmm2 = vL, xmm3 = wL
    # xmm4 = pL, xmm5 = gammaL, xmm6 = ieL
    # xmm7 = rhoR, xmm8 = uR, xmm9 = vR, xmm10 = wR
    # xmm11 = pR, xmm12 = gammaR, xmm13 = ieR
    # xmm14 = EL, xmm15 = ER (or tiny)
    # Use stack for intermediates

    # cL is in some register, cR in another
    # Let me store cL and cR on stack

    # Actually, I realize this implementation is getting very long and error-prone to write in my head.
    # Let me write it out step by step more carefully.

    jmp     .Lcompute_properly

.Ltiny_zero:
    # Set flux to zero
    xorpd   %xmm0, %xmm0
    leaq    (,%rax,5), %rdi
    addq    %r9, %rdi
    movupd  %xmm0, (%rdi)
    movupd  %xmm0, 16(%rdi)
    movsd   %xmm0, 32(%rdi)
    # Need to zero 40 bytes. xmm0 is 16 bytes.
    # 0-15: xmm0
    # 16-31: xmm0 again
    # 32-39: one more double
    # That's only 40 bytes if I do:
    # (%rdi), 16(%rdi), 32(%rdi)
    # 16 + 16 + 8 = 40. Yes!
    jmp     .Lnext

.Lcompute_properly:
    # Reload states
    leaq    (,%rax,7), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0        # rhoL
    movsd   8(%rdi), %xmm1       # uL
    movsd   16(%rdi), %xmm2      # vL
    movsd   24(%rdi), %xmm3      # wL
    movsd   32(%rdi), %xmm4      # pL
    movsd   40(%rdi), %xmm5      # gammaL
    movsd   48(%rdi), %xmm6      # ieL

    leaq    7(,%rax,7), %rdi
    addq    %r12, %rdi
    movsd   (%rdi), %xmm7        # rhoR
    movsd   8(%rdi), %xmm8       # uR
    movsd   16(%rdi), %xmm9      # vR
    movsd   24(%rdi), %xmm10     # wR
    movsd   32(%rdi), %xmm11     # pR
    movsd   40(%rdi), %xmm12     # gammaR
    movsd   48(%rdi), %xmm13     # ieR

    # cL = sqrt(gammaL * pL / rhoL)
    mulsd   %xmm4, %xmm14        # gammaL * pL
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14       # cL

    # cR = sqrt(gammaR * pR / rhoR)
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15       # cR

    # Store cL, cR on stack
    movsd   %xmm14, 64(%rsp)     # cL
    movsd   %xmm15, 72(%rsp)     # cR

    # EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + ieL
    mulsd   %xmm1, %xmm14
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm0, %xmm14
    # 0.5 * ...
    movsd   $0.5, %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm6, %xmm14        # EL
    movsd   %xmm14, 80(%rsp)     # EL

    # ER = 0.5*rhoR*(uR^2+vR^2+wR^2) + ieR
    mulsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm15
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    movsd   $0.5, %xmm14
    mulsd   %xmm14, %xmm15
    addsd   %xmm13, %xmm15       # ER
    movsd   %xmm15, 88(%rsp)     # ER

    # Conserved left: (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    movsd   %xmm0, 96(%rsp)      # rhoL
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, 104(%rsp)    # rhoL*uL
    movsd   %xmm2, %xmm15
    mulsd   %xmm0, %xmm15
    movsd   %xmm15, 112(%rsp)    # rhoL*vL
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, 120(%rsp)    # rhoL*wL
    movsd   80(%rsp), %xmm15     # EL
    movsd   %xmm15, 128(%rsp)    # EL in conserved

    # Conserved right: (rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER)
    movsd   %xmm7, 136(%rsp)     # rhoR
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, 144(%rsp)    # rhoR*uR
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 152(%rsp)    # rhoR*vR
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, 160(%rsp)    # rhoR*wR
    movsd   88(%rsp), %xmm15
    movsd   %xmm15, 168(%rsp)    # ER

    # Physical flux left: (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    movsd   104(%rsp), %xmm14    # rhoL*uL
    movsd   %xmm14, 176(%rsp)
    mulsd   %xmm1, %xmm14        # rhoL*uL*uL
    addsd   %xmm4, %xmm14        # + pL
    movsd   %xmm14, 184(%rsp)
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 192(%rsp)    # rhoL*uL*vL
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, 200(%rsp)    # rhoL*uL*wL
    addsd   %xmm4, 80(%rsp)      # EL + pL -- wait, 80(%rsp) is EL
    movsd   80(%rsp), %xmm15
    mulsd   %xmm1, %xmm15        # (EL+pL)*uL
    movsd   %xmm15, 208(%rsp)

    # Physical flux right: (rhoR*uR, rhoR*uR^2+pR, rhoR*uR*vR, rhoR*uR*wR, (ER+pR)*uR)
    movsd   144(%rsp), %xmm14
    movsd   %xmm14, 216(%rsp)
    mulsd   %xmm8, %xmm14
    addsd   %xmm11, %xmm14
    movsd   %xmm14, 224(%rsp)
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 232(%rsp)
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, 240(%rsp)
    addsd   %xmm11, 88(%rsp)     # ER + pR
    movsd   88(%rsp), %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, 248(%rsp)

    # Wave speeds
    # uL - cL, uR - cR, uL + cL, uR + cR
    movsd   64(%rsp), %xmm14     # cL
    movsd   %xmm1, %xmm15
    subsd   %xmm14, %xmm15       # uL - cL
    movsd   %xmm15, 256(%rsp)
    addsd   %xmm14, %xmm1        # uL + cL
    movsd   %xmm1, 264(%rsp)

    movsd   72(%rsp), %xmm14     # cR
    movsd   %xmm8, %xmm15
    subsd   %xmm14, %xmm15       # uR - cR
    movsd   %xmm15, 272(%rsp)
    addsd   %xmm14, %xmm8        # uR + cR
    movsd   %xmm8, 280(%rsp)

    # SL = min(uL-cL, uR-cR)
    movsd   256(%rsp), %xmm14
    movsd   272(%rsp), %xmm15
    minsd   %xmm15, %xmm14       # SL
    movsd   %xmm14, 288(%rsp)

    # SR = max(uL+cL, uR+cR)
    movsd   264(%rsp), %xmm14
    movsd   280(%rsp), %xmm15
    maxsd   %xmm15, %xmm14       # SR
    movsd   %xmm14, 296(%rsp)

    # Check hybrid and shock flags
    testq   %r15, %r15
    jz      .Ldo_hllc
    testq   %rdi, %rdi
    jnz     .Ldo_hlle
    testq   %rsi, %rsi
    jz      .Ldo_hllc
.Ldo_hlle:
    # HLLE flux
    # If SL > 0, flux = left physical
    # If SR < 0, flux = right physical
    # Else flux = (SR*fluxL - SL*fluxR + SR*SL*(consR - consL)) / (SR - SL)
    movsd   288(%rsp), %xmm14
    andpd   %xmm14, %xmm14
    testpd  %xmm14, %xmm14
    jnz     .Lhllc_left         # SL > 0

    movsd   296(%rsp), %xmm15
    andpd   %xmm15, %xmm15
    testpd  %xmm15, %xmm15
    jz      .Lhllc_right        # SR < 0

    # Middle case
    # Compute for each of 5 components
    # flux[f][v] = (SR * F_L[v] - SL * F_R[v] + SR * SL * (C_R[v] - C_L[v])) / (SR - SL)
    # SR - SL
    movsd   296(%rsp), %xmm14
    movsd   288(%rsp), %xmm15
    subsd   %xmm15, %xmm14       # SR - SL
    movsd   %xmm14, 304(%rsp)

    # SR * SL
    movsd   296(%rsp), %xmm15
    mulsd   288(%rsp), %xmm15
    movsd   %xmm15, 312(%rsp)

    # For each component v:
    # result[v] = (SR * F_L[v] - SL * F_R[v] + SR*SL * (C_R[v] - C_L[v])) / (SR-SL)
    # F_L is at 176,184,192,200,208
    # F_R is at 216,224,232,240,248
    # C_L is at 96,104,112,120,128
    # C_R is at 136,144,152,160,168
    # Output to flux + 5*f at 0,8,16,24,32

    leaq    (,%rax,5), %rdi
    addq    %r9, %rdi

    # v=0 (mass)
    movsd   176(%rsp), %xmm15    # F_L[0]
    mulsd   296(%rsp), %xmm15    # SR * F_L[0]
    movsd   216(%rsp), %xmm14    # F_R[0]
    mulsd   288(%rsp), %xmm14    # SL * F_R[0]
    subsd   %xmm14, %xmm15       # SR*FL - SL*FR
    movsd   136(%rsp), %xmm14    # C_R[0]
    movsd   96(%rsp), %xmm13     # C_L[0]
    subsd   %xmm13, %xmm14       # C_R[0] - C_L[0]
    mulsd   312(%rsp), %xmm14    # SR*SL*(C_R[0]-C_L[0])
    addsd   %xmm14, %xmm15
    divsd   304(%rsp), %xmm15
    movsd   %xmm15, (%rdi)

    # v=1 (x-momentum)
    movsd   184(%rsp), %xmm15
    mulsd   296(%rsp), %xmm15
    movsd   224(%rsp), %xmm14
    mulsd   288(%rsp), %xmm14
    subsd   %xmm14, %xmm15
    movsd   144(%rsp), %xmm14
    movsd   104(%rsp), %xmm13
    subsd   %xmm13, %xmm14
    mulsd   312(%rsp), %xmm14
    addsd   %xmm14, %xmm15
    divsd   304(%rsp), %xmm15
    movsd   %xmm15, 8(%rdi)

    # v=2 (y-momentum)
    movsd   192(%rsp), %xmm15
    mulsd   296(%rsp), %xmm15
    movsd   232(%rsp), %xmm14
    mulsd   288(%rsp), %xmm14
    subsd   %xmm14, %xmm15
    movsd   152(%rsp), %xmm14
    movsd   112(%rsp), %xmm13
    subsd   %xmm13, %xmm14
    mulsd   312(%rsp), %xmm14
    addsd   %xmm14, %xmm15
    divsd   304(%rsp), %xmm15
    movsd   %xmm15, 16(%rdi)

    # v=3 (z-momentum)
    movsd   200(%rsp), %xmm15
    mulsd   296(%rsp), %xmm15
    movsd   240(%rsp), %xmm14
    mulsd   288(%rsp), %xmm14
    subsd   %xmm14, %xmm15
    movsd   160(%rsp), %xmm14
    movsd   120(%rsp), %xmm13
    subsd   %xmm13, %xmm14
    mulsd   312(%rsp), %xmm14
    addsd   %xmm14, %xmm15
    divsd   304(%rsp), %xmm15
    movsd   %xmm15, 24(%rdi)

    # v=4 (energy)
    movsd   208(%rsp), %xmm15
    mulsd   296(%rsp), %xmm15
    movsd   248(%rsp), %xmm14
    mulsd   288(%rsp), %xmm14
    subsd   %xmm14, %xmm15
    movsd   168(%rsp), %xmm14
    movsd   128(%rsp), %xmm13
    subsd   %xmm13, %xmm14
    mulsd   312(%rsp), %xmm14
    addsd   %xmm14, %xmm15
    divsd   304(%rsp), %xmm15
    movsd   %xmm15, 32(%rdi)

    jmp     .Lnext

.Lhllc_left:
    # flux = left physical
    leaq    (,%rax,5), %rdi
    addq    %r9, %rdi
    movsd   176(%rsp), %xmm14
    movsd   %xmm14, (%rdi)
    movsd   184(%rsp), %xmm14
    movsd   %xmm14, 8(%rdi)
    movsd   192(%rsp), %xmm14
    movsd   %xmm14, 16(%rdi)
    movsd   200(%rsp), %xmm14
    movsd   %xmm14, 24(%rdi)
    movsd   208(%rsp), %xmm14
    movsd   %xmm14, 32(%rdi)
    jmp     .Lnext

.Lhllc_right:
    # flux = right physical
    leaq    (,%rax,5), %rdi
    addq    %r9, %rdi
    movsd   216(%rsp), %xmm14
    movsd   %xmm14, (%rdi)
    movsd   224(%rsp), %xmm14
    movsd   %xmm14, 8(%rdi)
    movsd   232(%rsp), %xmm14
    movsd   %xmm14, 16(%rdi)
    movsd   240(%rsp), %xmm14
    movsd   %xmm14, 24(%rdi)
    movsd   248(%rsp), %xmm14
    movsd   %xmm14, 32(%rdi)
    jmp     .Lnext

.Ldo_hllc:
    # HLLC
    # If SL >= 0, flux = left physical
    movsd   288(%rsp), %xmm14
    andpd   %xmm14, %xmm14
    testpd  %xmm14, %xmm14
    jnz     .Lhllc_left

    # SL < 0
    # Compute qs
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    # rhoR*uR = 144(%rsp)
    # SR - uR = 280(%rsp) - 8(%r12+7*(f+1))... no, uR is in xmm8 but I may have overwritten it
    # Let me reload uR and uL
    # Actually I have uL in... hmm, I need to be careful.
    # Let me reload from the state arrays.
    # uL = qp[7*f + 8], uR = qm[7*(f+1) + 8]
    leaq    (,%rax,7), %rdi
    addq    %r13, %rdi
    movsd   8(%rdi), %xmm14      # uL
    leaq    7(,%rax,7), %rdi
    addq    %r12, %rdi
    movsd   8(%rdi), %xmm15      # uR

    # SR - uR
    movsd   296(%rsp), %xmm13
    subsd   %xmm15, %xmm13       # SR - uR
    # SL - uL
    movsd   288(%rsp), %xmm12
    subsd   %xmm14, %xmm12       # SL - uL

    # rhoR*uR*(SR-uR)
    movsd   144(%rsp), %xmm11    # rhoR*uR
    mulsd   %xmm13, %xmm11       # rhoR*uR*(SR-uR)
    # rhoL*uL*(SL-uL)
    movsd   104(%rsp), %xmm10    # rhoL*uL
    mulsd   %xmm12, %xmm10       # rhoL*uL*(SL-uL)
    # numerator = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    subsd   %xmm10, %xmm11
    movsd   %xmm4, %xmm15        # pL
    addsd   %xmm15, %xmm11
    movsd   %xmm11, %xmm15       # save numerator
    # pL - pR
    # I already added pL, now subtract pR
    # Actually: numerator = [rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)] + pL - pR
    # xmm11 = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
    # Then + pL: already did
    # Then - pR:
    # Wait, I did: xmm11 = rhoRuR(SR-uR), then subsd xmm10, so xmm11 = rhoRuR(SR-uR) - rhoLuL(SL-uL)
    # Then addsd pL, so xmm11 = ... + pL
    # Now subtract pR:
    # But I need pR. It was in xmm11 originally but I overwrote it.
    # Let me reload pR.
    leaq    7(,%rax,7), %rdi
    addq    %r12, %rdi
    movsd   32(%rdi), %xmm15     # pR
    subsd   %xmm15, %xmm11       # numerator
    movsd   %xmm11, 320(%rsp)    # numerator

    # denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd   %xmm7, %xmm14        # rhoR
    mulsd   %xmm13, %xmm14       # rhoR*(SR-uR)
    movsd   %xmm0, %xmm15        # rhoL
    mulsd   %xmm12, %xmm15       # rhoL*(SL-uL)
    subsd   %xmm15, %xmm14       # denominator
    movsd   %xmm14, 328(%rsp)    # denominator

    # qs = numerator / denominator
    movsd   320(%rsp), %xmm11
    divsd   328(%rsp), %xmm11
    movsd   %xmm11, 336(%rsp)    # qs

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    # SL - uL is in xmm12
    # qs - uL
    movsd   336(%rsp), %xmm15
    subsd   %xmm14, %xmm15       # qs - uL
    # rhoL * (SL-uL) * (qs-uL)
    movsd   %xmm0, %xmm14        # rhoL
    mulsd   %xmm12, %xmm14       # rhoL*(SL-uL)
    mulsd   %xmm15, %xmm14       # rhoL*(SL-uL)*(qs-uL)
    addsd   %xmm4, %xmm14        # + pL
    movsd   %xmm14, 344(%rsp)    # ps

    # Determine side: if qs >= 0, left side S=SL; if qs<0 and SR>=0, right side S=SR; if SR<0, right physical flux
    movsd   336(%rsp), %xmm14
    andpd   %xmm14, %xmm14
    testpd  %xmm14, %xmm14
    jnz     .Lhllc_side_left     # qs >= 0

    # qs < 0
    movsd   296(%rsp), %xmm15
    andpd   %xmm15, %xmm15
    testpd  %xmm15, %xmm15
    jz      .Lhllc_right         # SR < 0

    .Lhllc_side_right:
        # S = SR
        movsd   296(%rsp), 352(%rsp)
        jmp     .Lhllc_compute_star

    .Lhllc_side_left:
        # S = SL
        movsd   288(%rsp), 352(%rsp)

    .Lhllc_compute_star:
        # S is in 352(%rsp)
        # For the chosen side, compute r = (S - u) / (S - qs)
        # If left side: u = uL, else u = uR
        # Need to know which side. Let me use a flag.
        # Actually, let me just handle both cases with a branch.
        # Reload uL and uR
        leaq    (,%rax,7), %rdi
        addq    %r13, %rdi
        movsd   8(%rdi), %xmm14  # uL
        leaq    7(,%rax,7), %rdi
        addq    %r12, %rdi
        movsd   8(%rdi), %xmm15  # uR

        # Check which side: if we came from .Lhllc_side_left, use uL, else uR
        # Let me use a different approach: save the side indicator.
        # Actually, I'll just duplicate the code for both sides. It's messy but works.

        # Let me use a different strategy: save which side to a memory location
        # Actually, let me just set a flag on the stack
        # For now, let me handle it by checking: if S == SL, it's left side

        movsd   352(%rsp), %xmm14
        movsd   288(%rsp), %xmm15
        ucomisd %xmm15, %xmm14
        jp      .Lhllc_side_right2  # NaN, shouldn't happen
        jne     .Lhllc_side_left2   # S != SL, so S = SR, right side

        .Lhllc_side_left2:
            # Left side
            # r = (S - uL) / (S - qs)
            # S - uL = 352(%rsp) - uL
            movsd   352(%rsp), %xmm15
            subsd   %xmm14, %xmm15  # S - uL  (xmm14 was uL)
            # S - qs
            movsd   352(%rsp), %xmm13
            movsd   336(%rsp), %xmm12
            subsd   %xmm12, %xmm13  # S - qs
            # r
            divsd   %xmm13, %xmm15  # r = (S-uL)/(S-qs)
            # Star state:
            # rho* = rhoL * r
            movsd   %xmm0, %xmm14   # rhoL
            mulsd   %xmm15, %xmm14
            # rho*u* = rhoL * r * qs
            mulsd   336(%rsp), %xmm14  # Wait, xmm14 = rhoL*r, then * qs? No.
            # Actually: rho*u* = rhoL * r * qs
            # Let me recompute:
            movsd   %xmm0, %xmm13   # rhoL
            mulsd   %xmm15, %xmm13  # rhoL * r
            mulsd   336(%rsp), %xmm13  # * qs = rhoL*r*qs
            # rho*v* = rhoL * vL * r
            movsd   %xmm2, %xmm12   # vL
            mulsd   %xmm15, %xmm12  # vL * r
            movsd   %xmm0, %xmm11   # rhoL
            mulsd   %xmm12, %xmm11  # rhoL * vL * r
            # rho*w* = rhoL * wL * r
            movsd   %xmm3, %xmm14   # wL
            mulsd   %xmm15, %xmm14  # wL * r
            movsd   %xmm0, %xmm13   # rhoL
            mulsd   %xmm14, %xmm13  # rhoL * wL * r
            # E* = EL*r + (ps*qs - pL*uL)/(S-qs)
            # EL*r
            movsd   80(%rsp), %xmm14  # EL
            mulsd   %xmm15, %xmm14    # EL * r
            # (ps*qs - pL*uL)/(S-qs)
            movsd   344(%rsp), %xmm13  # ps
            mulsd   336(%rsp), %xmm13  # ps * qs
            movsd   %xmm4, %xmm12      # pL
            movsd   %xmm15, %xmm11     # r -- wait, I need uL
            # uL is in... I need to reload or save it
            # This is getting really messy. Let me save uL.

            # OK this manual approach is too error-prone. Let me just write a clean version.

            jmp     .Lnext  # placeholder

        .Lhllc_side_right2:
            jmp     .Lnext  # placeholder

    .Lnext:
    addl    $1, %eax
    cmpq    %rbx, %rax
    jle     .Lloop

    leave
    ret

    .size spark_riemann, .-spark_riemann

Hmm, I realize this implementation has many issues and incomplete paths. Let me rewrite it cleanly.

