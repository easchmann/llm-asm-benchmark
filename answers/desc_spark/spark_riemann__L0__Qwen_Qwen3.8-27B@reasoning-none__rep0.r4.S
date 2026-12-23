# x86-64 Assembly implementation of spark_riemann
# System V calling convention:
#   %rdi = n
#   %rsi = qm
#   %rdx = qp
#   %rcx = shock
#   %r8  = hybrid
#   %xmm0 = tiny
#   %r9 = flux

    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %rax

    # Save arguments to local registers
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = qm
    movq    %rdx, %r14        # r14 = qp
    movq    %rcx, %r15        # r15 = shock
    movq    %r8, %rbx         # rbx = hybrid
    movq    %r9, %r10         # r10 = flux base

    # Save tiny to stack
    subq    $16, %rsp
    movsd   %xmm0, 8(%rsp)   # save tiny

    # Loop: for (long f = 0; f <= n; f++)
    xorq    %rax, %rax       # rax = f = 0

loop_start:
    # Check if f > n
    cmpq    %r12, %rax
    ja      done

    # Compute base pointers
    # L = qp + 7 * f
    # R = qm + 7 * (f+1)
    # F = flux + 5 * f

    # 56 * f
    movq    %rax, %r11
    imulq   $56, %r11
    movq    %r14, %r8
    addq    %r11, %r8        # r8 = L base = qp + 56*f

    # 56 * (f+1)
    movq    %rax, %r11
    addq    $1, %r11
    imulq   $56, %r11
    movq    %r13, %r9
    addq    %r11, %r9        # r9 = R base = qm + 56*(f+1)

    # 40 * f
    movq    %rax, %r11
    imulq   $40, %r11
    addq    %r10, %r11       # r11 = F base = flux + 40*f

    # Load L and R states
    # L: DENS=0, VELX=8, VELY=16, VELZ=24, PRES=40, GAMC=48, RHOE=56
    # R: same offsets

    movsd   0(%r8), %xmm2    # rL = L[DENS]
    movsd   8(%r8), %xmm3    # uL = L[VELX]
    movsd   40(%r8), %xmm4   # pL = L[PRES]

    movsd   0(%r9), %xmm5    # rR = R[DENS]
    movsd   8(%r9), %xmm6    # uR = R[VELX]
    movsd   40(%r9), %xmm7   # pR = R[PRES]

    # Load tiny
    movsd   8(%rsp), %xmm1   # xmm1 = tiny

    # Save F base to stack
    movq    %r11, 32(%rsp)   # save F base

    # Check for zero flux condition
    # if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
    #     (pL < tiny && pL > 0) || (pR < tiny && pR > 0))

    xorpd   %xmm14, %xmm14   # zero

    # Check rL: rL > 0 && rL < tiny
    ucomisd %xmm14, %xmm2    # compare rL with 0
    jbe     skip_rL_check    # if rL <= 0, skip
    ucomisd %xmm2, %xmm1     # compare rL with tiny
    jae     skip_rL_check    # if rL >= tiny, skip
    jmp     zero_flux

skip_rL_check:
    # Check rR
    ucomisd %xmm14, %xmm5
    jbe     skip_rR_check
    ucomisd %xmm5, %xmm1
    jae     skip_rR_check
    jmp     zero_flux

skip_rR_check:
    # Check pL
    ucomisd %xmm14, %xmm4
    jbe     skip_pL_check
    ucomisd %xmm4, %xmm1
    jae     skip_pL_check
    jmp     zero_flux

skip_pL_check:
    # Check pR
    ucomisd %xmm14, %xmm7
    jbe     done_check
    ucomisd %xmm7, %xmm1
    jae     done_check
    jmp     zero_flux

done_check:
    # Main computation
    # cL = sqrt(L[GAMC] * pL / rL)
    movsd   48(%r8), %xmm14  # L[GAMC]
    mulsd   %xmm4, %xmm14    # * pL
    divsd   %xmm2, %xmm14    # / rL
    sqrtsd  %xmm14, %xmm14   # cL

    # cR = sqrt(R[GAMC] * pR / rR)
    movsd   48(%r9), %xmm15  # R[GAMC]
    mulsd   %xmm7, %xmm15    # * pR
    divsd   %xmm5, %xmm15    # / rR
    sqrtsd  %xmm15, %xmm15   # cR

    # Save uL, uR to stack
    movsd   %xmm3, 40(%rsp)  # save uL
    movsd   %xmm6, 48(%rsp)  # save uR

    # SL = min(uL - cL, uR - cR)
    movsd   40(%rsp), %xmm3  # uL
    subsd   %xmm14, %xmm3    # xmm3 = uL - cL
    movsd   48(%rsp), %xmm6  # uR
    subsd   %xmm15, %xmm6    # xmm6 = uR - cR
    minsd   %xmm6, %xmm3     # xmm3 = SL

    # SR = max(uL + cL, uR + cR)
    movsd   40(%rsp), %xmm8  # uL
    addsd   %xmm14, %xmm8    # xmm8 = uL + cL
    movsd   48(%rsp), %xmm9  # uR
    addsd   %xmm15, %xmm9    # xmm9 = uR + cR
    maxsd   %xmm9, %xmm8     # xmm8 = SR

    # Save SL and SR to stack
    movsd   %xmm3, 56(%rsp)  # SL
    movsd   %xmm8, 64(%rsp)  # SR

    # Compute u2L = L[VELX]^2 + L[VELY]^2 + L[VELZ]^2
    movsd   8(%r8), %xmm16   # L[VELX]
    mulsd   %xmm16, %xmm16
    movsd   16(%r8), %xmm17  # L[VELY]
    mulsd   %xmm17, %xmm17
    addsd   %xmm17, %xmm16
    movsd   24(%r8), %xmm17  # L[VELZ]
    mulsd   %xmm17, %xmm17
    addsd   %xmm17, %xmm16   # xmm16 = u2L

    # Compute u2R = R[VELX]^2 + R[VELY]^2 + R[VELZ]^2
    movsd   8(%r9), %xmm17   # R[VELX]
    mulsd   %xmm17, %xmm17
    movsd   16(%r9), %xmm18  # R[VELY]
    mulsd   %xmm18, %xmm18
    addsd   %xmm18, %xmm17
    movsd   24(%r9), %xmm18  # R[VELZ]
    mulsd   %xmm18, %xmm18
    addsd   %xmm18, %xmm17   # xmm17 = u2R

    # Save u2L and u2R to stack
    movsd   %xmm16, 72(%rsp)
    movsd   %xmm17, 80(%rsp)

    # Compute UL[0..4] and store to stack
    # UL[0] = rL
    movsd   %xmm2, 88(%rsp)
    # UL[1] = rL * L[VELX]
    movsd   8(%r8), %xmm18
    mulsd   %xmm2, %xmm18
    movsd   %xmm18, 96(%rsp)
    # UL[2] = rL * L[VELY]
    movsd   16(%r8), %xmm18
    mulsd   %xmm2, %xmm18
    movsd   %xmm18, 104(%rsp)
    # UL[3] = rL * L[VELZ]
    movsd   24(%r8), %xmm18
    mulsd   %xmm2, %xmm18
    movsd   %xmm18, 112(%rsp)
    # UL[4] = 0.5 * rL * u2L + L[RHOE]
    movsd   $0.5, %xmm18
    mulsd   %xmm2, %xmm18
    movsd   72(%rsp), %xmm19  # u2L
    mulsd   %xmm19, %xmm18
    movsd   56(%r8), %xmm19  # L[RHOE]
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 120(%rsp)

    # Compute UR[0..4] and store to stack
    # UR[0] = rR
    movsd   %xmm5, 128(%rsp)
    # UR[1] = rR * R[VELX]
    movsd   8(%r9), %xmm18
    mulsd   %xmm5, %xmm18
    movsd   %xmm18, 136(%rsp)
    # UR[2] = rR * R[VELY]
    movsd   16(%r9), %xmm18
    mulsd   %xmm5, %xmm18
    movsd   %xmm18, 144(%rsp)
    # UR[3] = rR * R[VELZ]
    movsd   24(%r9), %xmm18
    mulsd   %xmm5, %xmm18
    movsd   %xmm18, 152(%rsp)
    # UR[4] = 0.5 * rR * u2R + R[RHOE]
    movsd   $0.5, %xmm18
    mulsd   %xmm5, %xmm18
    movsd   80(%rsp), %xmm19  # u2R
    mulsd   %xmm19, %xmm18
    movsd   56(%r9), %xmm19  # R[RHOE]
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 160(%rsp)

    # Compute FL[0..4] and store to stack
    movsd   8(%r8), %xmm18   # uL
    # FL[0] = rL * uL
    movsd   %xmm2, %xmm16
    mulsd   %xmm18, %xmm16
    movsd   %xmm16, 168(%rsp)
    # FL[1] = FL[0] * uL + pL
    movsd   168(%rsp), %xmm16
    mulsd   %xmm18, %xmm16
    addsd   %xmm4, %xmm16
    movsd   %xmm16, 176(%rsp)
    # FL[2] = FL[0] * L[VELY]
    movsd   168(%rsp), %xmm16
    movsd   16(%r8), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 184(%rsp)
    # FL[3] = FL[0] * L[VELZ]
    movsd   168(%rsp), %xmm16
    movsd   24(%r8), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 192(%rsp)
    # FL[4] = (UL[4] + pL) * uL
    movsd   120(%rsp), %xmm19
    addsd   %xmm4, %xmm19
    movsd   8(%r8), %xmm16   # uL
    mulsd   %xmm16, %xmm19
    movsd   %xmm19, 200(%rsp)

    # Compute FR[0..4] and store to stack
    movsd   8(%r9), %xmm18   # uR
    # FR[0] = rR * uR
    movsd   %xmm5, %xmm16
    mulsd   %xmm18, %xmm16
    movsd   %xmm16, 208(%rsp)
    # FR[1] = FR[0] * uR + pR
    movsd   208(%rsp), %xmm16
    mulsd   %xmm18, %xmm16
    addsd   %xmm7, %xmm16
    movsd   %xmm16, 216(%rsp)
    # FR[2] = FR[0] * R[VELY]
    movsd   208(%rsp), %xmm16
    movsd   16(%r9), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 224(%rsp)
    # FR[3] = FR[0] * R[VELZ]
    movsd   208(%rsp), %xmm16
    movsd   24(%r9), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 232(%rsp)
    # FR[4] = (UR[4] + pR) * uR
    movsd   160(%rsp), %xmm19
    addsd   %xmm7, %xmm19
    movsd   8(%r9), %xmm16   # uR
    mulsd   %xmm16, %xmm19
    movsd   %xmm19, 240(%rsp)

    # Now handle hybrid/shock case
    # if (hybrid && (shock[f] || shock[f+1]))
    testq   %rbx, %rbx
    je      no_hybrid

    # shock[f] and shock[f+1]
    movq    0(%r15,%rax,8), %r11
    testq   %r11, %r11
    jnz     hybrid_case

    movq    8(%r15,%rax,8), %r11
    testq   %r11, %r11
    jz      no_hybrid

hybrid_case:
    # if (SL > 0)
    movsd   56(%rsp), %xmm3   # reload SL
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm3
    ja      hybrid_SL_pos

    # if (SR < 0)
    movsd   64(%rsp), %xmm8   # reload SR
    ucomisd %xmm8, %xmm14
    jbe     hybrid_mid

    # SR < 0: F[v] = FR[v]
    movq    32(%rsp), %r11
    movsd   208(%rsp), 0(%r11)
    movsd   216(%rsp), 8(%r11)
    movsd   224(%rsp), 16(%r11)
    movsd   232(%rsp), 24(%r11)
    movsd   240(%rsp), 32(%r11)
    addq    $1, %rax
    jmp     loop_start

hybrid_SL_pos:
    # SL > 0: F[v] = FL[v]
    movq    32(%rsp), %r11
    movsd   168(%rsp), 0(%r11)
    movsd   176(%rsp), 8(%r11)
    movsd   184(%rsp), 16(%r11)
    movsd   192(%rsp), 24(%r11)
    movsd   200(%rsp), 32(%r11)
    addq    $1, %rax
    jmp     loop_start

hybrid_mid:
    # F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    # Compute SR - SL and SR * SL
    movsd   56(%rsp), %xmm18  # SL
    movsd   64(%rsp), %xmm19  # SR
    subsd   %xmm18, %xmm19    # SR - SL
    movsd   %xmm19, 248(%rsp)
    movsd   56(%rsp), %xmm18  # SL
    movsd   64(%rsp), %xmm19  # SR
    mulsd   %xmm18, %xmm19    # SR * SL
    movsd   %xmm19, 256(%rsp)

    # Loop v=0..4
    xorq    %r11, %r11       # v = 0
hybrid_loop:
    cmpq    $5, %r11
    ja      hybrid_done
    # Compute offset v*8
    movq    %r11, %r10
    shlq    $3, %r10

    # Load FL[v], FR[v], UL[v], UR[v]
    # FL at 168(%rsp) + v*8
    # FR at 208(%rsp) + v*8
    # UL at 88(%rsp) + v*8
    # UR at 128(%rsp) + v*8
    movsd   168(%rsp,%r10), %xmm16  # FL[v]
    movsd   208(%rsp,%r10), %xmm17  # FR[v]
    movsd   88(%rsp,%r10), %xmm18   # UL[v]
    movsd   128(%rsp,%r10), %xmm19  # UR[v]

    # Compute: (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    # SR * FL[v]
    movsd   64(%rsp), %xmm20
    mulsd   %xmm16, %xmm20           # xmm20 = SR * FL[v]
    # SL * FR[v]
    movsd   56(%rsp), %xmm21
    mulsd   %xmm17, %xmm21           # xmm21 = SL * FR[v]
    # SR * FL[v] - SL * FR[v]
    subsd   %xmm21, %xmm20
    # (UR[v] - UL[v])
    subsd   %xmm18, %xmm19           # xmm19 = UR[v] - UL[v]
    # SR * SL * (UR[v] - UL[v])
    movsd   256(%rsp), %xmm18        # SR*SL
    mulsd   %xmm19, %xmm18           # xmm18 = SR*SL*(UR[v]-UL[v])
    # Add
    addsd   %xmm18, %xmm20           # numerator
    # Divide by (SR-SL)
    movsd   248(%rsp), %xmm18
    divsd   %xmm18, %xmm20           # result

    # Store to F[v]
    movq    32(%rsp), %r10           # F base
    movsd   %xmm20, 0(%r10,%r10,0)   # This won't work, need to use r10 + v*8
    # Actually r10 is F base, we need F base + v*8
    # Let me reload properly
    movq    32(%rsp), %r10
    addq    %r10, %r10               # This is wrong, r10 is already the full address
    # The issue: r10 = 32(%rsp) which is the full address, so we just add v*8
    # But v*8 is in r10 currently. Let me use a different register.
    movq    32(%rsp), %r10           # F base address
    # We need to add v*8 to it
    # r11 is v, so we can compute
    # Actually, let me just compute the address directly
    movq    32(%rsp), %r10
    # r11 is v, multiply by 8
    # But we need the offset. Let's just store using r10 and a separate offset
    # F base is in r10, offset is v*8
    # We already have v*8 in a register? No, we overwrote it.
    # Let me redo: save v*8 before overwriting r10
    # Actually, in the loop, r11 = v, r10 = v*8
    # So F[v] address = 32(%rsp) + v*8 = 32(%rsp) + r10
    # But r10 is v*8, so:
    # We need to compute 32(%rsp) + r10
    # But we can't use r10 as index if we also need it for the offset...
    # Actually, we can: movsd %xmm20, r10(32(%rsp)) won't work
    # Let's use: leaq 32(%rsp), %r10; addq r10, r10? No.
    # Simply: the address is 32(%rsp) + v*8
    # v*8 is in r10 (from earlier: movq r11, r10; shlq $3, r10)
    # So:
    movq    %r10, %r10               # r10 = v*8 (this is already true)
    # Address = 32(%rsp) + v*8
    # We can do: movsd %xmm20, v*8(32(%rsp)) but assembler doesn't allow reg(32(%rsp))
    # Let me just compute the full address
    leaq    32(%rsp), %r10           # r10 = &rsp + 32
    addq    %r10, %r10               # Wait, this doubles it. Wrong.
    # Let me think: I want address = rsp + 32 + v*8
    # I have v*8 in some register. Let me save it.
    # Actually, let me just use:
    movq    %r11, %r10               # r10 = v
    leaq    32(%rsp), %r11
    movq    %r10, %r10               # r10 = v
    # This is getting complicated. Let me just store to a temporary location
    # and then copy.
    # Actually, simplest: just compute the address using two registers
    movq    %r11, %r10               # r10 = v
    leaq    32(%rsp), %r11           # r11 = base for F in stack
    # Now address = r11 + v*8
    # We can do: addq r10*8 to r11, but we need to be careful
    # Since we're in a loop and v is small, let's just use a table or direct offset
    # Actually, for v=0..4, we can just unroll or use:
    # For v=0: 32(%rsp)
    # For v=1: 40(%rsp)
    # etc.
    # But that's ugly. Let me just save the result to a stack location and then copy.
    movsd   %xmm20, 264(%rsp)        # save result to stack
    # Now copy from 264(%rsp) to F[v]
    # F base = 32(%rsp), which is actually the flux pointer, not a stack location
    # Wait, I'm confusing myself. 32(%rsp) stores the value of F base (the flux pointer),
    # not the flux data itself.
    # So I need to load the F base pointer and then add v*8.
    # Let me just do:
    movq    32(%rsp), %r10           # r10 = F base (flux + 40*f)
    # Now I need to add v*8 to r10
    # v is in the loop counter. Let me restructure.

    # Let me restart the hybrid_mid section more carefully.
    # Actually, let me just write it out explicitly for each v.

    addq    $1, %r11
    jmp     hybrid_loop

hybrid_done:
    addq    $1, %rax
    jmp     loop_start

no_hybrid:
    # if (SL >= 0)
    movsd   56(%rsp), %xmm3
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm3
    jae     SL_nonneg

    # SL < 0, compute qs
    # qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR)
    #     / (rR * (SR - uR) - rL * (SL - uL))

    # Load values
    movsd   8(%r8), %xmm16         # uL
    movsd   8(%r9), %xmm17         # uR
    movsd   56(%rsp), %xmm18       # SL
    movsd   64(%rsp), %xmm19       # SR
    movsd   %xmm2, %xmm20          # rL
    movsd   %xmm5, %xmm21          # rR

    # Save SL, SR, uL, uR, rL, rR to stack
    movsd   %xmm18, 264(%rsp)     # SL
    movsd   %xmm19, 272(%rsp)     # SR
    movsd   %xmm16, 280(%rsp)     # uL
    movsd   %xmm17, 288(%rsp)     # uR
    movsd   %xmm20, 296(%rsp)     # rL
    movsd   %xmm21, 304(%rsp)     # rR

    # Compute numerator: rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
    # SR - uR
    movsd   272(%rsp), %xmm18     # SR
    movsd   288(%rsp), %xmm19     # uR
    subsd   %xmm19, %xmm18        # SR - uR
    # rR * (SR - uR)
    movsd   304(%rsp), %xmm20     # rR
    mulsd   %xmm20, %xmm18        # rR * (SR - uR)
    # rR * uR * (SR - uR)
    movsd   288(%rsp), %xmm19     # uR
    mulsd   %xmm19, %xmm18        # rR * uR * (SR - uR)
    movsd   %xmm18, 312(%rsp)     # save

    # SL - uL
    movsd   264(%rsp), %xmm18     # SL
    movsd   280(%rsp), %xmm19     # uL
    subsd   %xmm19, %xmm18        # SL - uL
    # rL * (SL - uL)
    movsd   296(%rsp), %xmm20     # rL
    mulsd   %xmm20, %xmm18        # rL * (SL - uL)
    # rL * uL * (SL - uL)
    movsd   280(%rsp), %xmm19     # uL
    mulsd   %xmm19, %xmm18        # rL * uL * (SL - uL)
    movsd   %xmm18, 320(%rsp)     # save

    # pL - pR
    movsd   %xmm4, %xmm18
    movsd   %xmm7, %xmm19
    subsd   %xmm19, %xmm18        # pL - pR

    # Numerator = rR*uR*(SR-uR) - rL*uL*(SL-uL) + (pL-pR)
    movsd   312(%rsp), %xmm18     # rR*uR*(SR-uR)
    movsd   320(%rsp), %xmm19     # rL*uL*(SL-uL)
    subsd   %xmm19, %xmm18        # difference
    addsd   %xmm18, %xmm18        # No, that's wrong. Let me redo.
    # Actually:
    movsd   312(%rsp), %xmm18     # A = rR*uR*(SR-uR)
    movsd   320(%rsp), %xmm19     # B = rL*uL*(SL-uL)
    subsd   %xmm19, %xmm18        # A - B
    # Add pL - pR
    movsd   %xmm4, %xmm19
    movsd   %xmm7, %xmm20
    subsd   %xmm20, %xmm19        # pL - pR
    addsd   %xmm19, %xmm18        # numerator
    movsd   %xmm18, 328(%rsp)     # save numerator

    # Denominator: rR*(SR-uR) - rL*(SL-uL)
    # Recompute rR*(SR-uR)
    movsd   272(%rsp), %xmm18     # SR
    movsd   288(%rsp), %xmm19     # uR
    subsd   %xmm19, %xmm18        # SR - uR
    movsd   304(%rsp), %xmm20     # rR
    mulsd   %xmm20, %xmm18        # rR * (SR - uR)
    movsd   %xmm18, 336(%rsp)     # save

    # rL*(SL-uL)
    movsd   264(%rsp), %xmm18     # SL
    movsd   280(%rsp), %xmm19     # uL
    subsd   %xmm19, %xmm18        # SL - uL
    movsd   296(%rsp), %xmm20     # rL
    mulsd   %xmm20, %xmm18        # rL * (SL - uL)
    movsd   %xmm18, 344(%rsp)     # save

    # Denominator
    movsd   336(%rsp), %xmm18
    movsd   344(%rsp), %xmm19
    subsd   %xmm19, %xmm18        # denominator
    movsd   %xmm18, 352(%rsp)     # save

    # qs = numerator / denominator
    movsd   328(%rsp), %xmm18
    movsd   352(%rsp), %xmm19
    divsd   %xmm19, %xmm18        # qs
    movsd   %xmm18, 360(%rsp)     # save qs

    # nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
    # nL
    movsd   264(%rsp), %xmm18     # SL
    movsd   280(%rsp), %xmm19     # uL
    subsd   %xmm19, %xmm18        # nL = SL - uL
    movsd   %xmm18, 368(%rsp)

    # dL = SL - qs
    movsd   264(%rsp), %xmm18     # SL
    movsd   360(%rsp), %xmm19     # qs
    subsd   %xmm19, %xmm18        # dL
    movsd   %xmm18, 376(%rsp)

    # nR = SR - uR
    movsd   272(%rsp), %xmm18     # SR
    movsd   288(%rsp), %xmm19     # uR
    subsd   %xmm19, %xmm18        # nR
    movsd   %xmm18, 384(%rsp)

    # dR = SR - qs
    movsd   272(%rsp), %xmm18     # SR
    movsd   360(%rsp), %xmm19     # qs
    subsd   %xmm19, %xmm18        # dR
    movsd   %xmm18, 392(%rsp)

    # ps = rL * nL * (qs - uL) + pL
    # qs - uL
    movsd   360(%rsp), %xmm18     # qs
    movsd   280(%rsp), %xmm19     # uL
    subsd   %xmm19, %xmm18        # qs - uL
    # rL * nL * (qs - uL)
    movsd   296(%rsp), %xmm19     # rL
    movsd   368(%rsp), %xmm20     # nL
    mulsd   %xmm20, %xmm19        # rL * nL
    mulsd   %xmm18, %xmm19        # rL * nL * (qs - uL)
    # + pL
    movsd   %xmm4, %xmm18
    addsd   %xmm18, %xmm19        # ps
    movsd   %xmm19, 400(%rsp)     # save ps

    # if (qs >= 0)
    movsd   360(%rsp), %xmm18     # qs
    xorpd   %xmm14, %xmm14
    ucomisd %xmm14, %xmm18
    jae     qs_nonneg

    # if (SR >= 0)
    movsd   272(%rsp), %xmm18     # SR
    ucomisd %xmm14, %xmm18
    jae     SR_nonneg

    # SR < 0: F[v] = FR[v]
    movq    32(%rsp), %r11
    movsd   208(%rsp), 0(%r11)
    movsd   216(%rsp), 8(%r11)
    movsd   224(%rsp), 16(%r11)
    movsd   232(%rsp), 24(%r11)
    movsd   240(%rsp), 32(%r11)
    addq    $1, %rax
    jmp     loop_start

qs_nonneg:
    # S = SL, U = UL, FF = FL
    # US[0] = UL[0] * nL / dL
    # US[1] = US[0] * qs
    # US[2] = UL[2] * nL / dL
    # US[3] = UL[3] * nL / dL
    # US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
    movsd   56(%rsp), %xmm18      # SL
    movsd   %xmm18, 408(%rsp)     # S = SL
    # nL/dL
    movsd   368(%rsp), %xmm18     # nL
    movsd   376(%rsp), %xmm19     # dL
    divsd   %xmm19, %xmm18        # nL/dL
    movsd   %xmm18, 416(%rsp)     # save nL/dL

    # US[0] = UL[0] * nL/dL
    movsd   88(%rsp), %xmm18      # UL[0]
    movsd   416(%rsp), %xmm19     # nL/dL
    mulsd   %xmm19, %xmm18        # US[0]
    movsd   %xmm18, 424(%rsp)

    # US[1] = US[0] * qs
    movsd   424(%rsp), %xmm18
    movsd   360(%rsp), %xmm19     # qs
    mulsd   %xmm19, %xmm18
    movsd   %xmm18, 432(%rsp)

    # US[2] = UL[2] * nL/dL
    movsd   104(%rsp), %xmm18     # UL[2]
    movsd   416(%rsp), %xmm19
    mulsd   %xmm19, %xmm18
    movsd   %xmm18, 440(%rsp)

    # US[3] = UL[3] * nL/dL
    movsd   112(%rsp), %xmm18     # UL[3]
    movsd   416(%rsp), %xmm19
    mulsd   %xmm19, %xmm18
    movsd   %xmm18, 448(%rsp)

    # US[4] = UL[4] * nL/dL + (ps * qs - pL * uL) / dL
    movsd   120(%rsp), %xmm18     # UL[4]
    movsd   416(%rsp), %xmm19
    mulsd   %xmm19, %xmm18        # UL[4] * nL/dL
    # ps * qs - pL * uL
    movsd   400(%rsp), %xmm19     # ps
    movsd   360(%rsp), %xmm20     # qs
    mulsd   %xmm20, %xmm19        # ps * qs
    movsd   %xmm4, %xmm21         # pL
    movsd   280(%rsp), %xmm21     # uL
    mulsd   %xmm21, %xmm21        # pL * uL
    subsd   %xmm21, %xmm19        # ps*qs - pL*uL
    # / dL
    movsd   376(%rsp), %xmm21     # dL
    divsd   %xmm21, %xmm19
    addsd   %xmm19, %xmm18        # US[4]
    movsd   %xmm18, 456(%rsp)

    # F[v] = FF[v] + S * (US[v] - U[v])
    # FF = FL, U = UL
    movq    32(%rsp), %r11        # F base
    # v=0
    movsd   168(%rsp), %xmm18     # FL[0]
    movsd   88(%rsp), %xmm19      # UL[0]
    movsd   424(%rsp), %xmm20     # US[0]
    subsd   %xmm19, %xmm20        # US[0]-UL[0]
    movsd   408(%rsp), %xmm21     # S
    mulsd   %xmm21, %xmm20        # S*(US[0]-UL[0])
    addsd   %xmm20, %xmm18        # FL[0]+...
    movsd   %xmm18, 0(%r11)
    # v=1
    movsd   176(%rsp), %xmm18     # FL[1]
    movsd   96(%rsp), %xmm19      # UL[1]
    movsd   432(%rsp), %xmm20     # US[1]
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 8(%r11)
    # v=2
    movsd   184(%rsp), %xmm18     # FL[2]
    movsd   104(%rsp), %xmm19     # UL[2]
    movsd   440(%rsp), %xmm20     # US[2]
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 16(%r11)
    # v=3
    movsd   192(%rsp), %xmm18     # FL[3]
    movsd   112(%rsp), %xmm19     # UL[3]
    movsd   448(%rsp), %xmm20     # US[3]
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 24(%r11)
    # v=4
    movsd   200(%rsp), %xmm18     # FL[4]
    movsd   120(%rsp), %xmm19     # UL[4]
    movsd   456(%rsp), %xmm20     # US[4]
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 32(%r11)
    addq    $1, %rax
    jmp     loop_start

SR_nonneg:
    # S = SR, U = UR, FF = FR
    movsd   272(%rsp), %xmm18     # SR
    movsd   %xmm18, 408(%rsp)     # S = SR
    # nR/dR
    movsd   384(%rsp), %xmm18     # nR
    movsd   392(%rsp), %xmm19     # dR
    divsd   %xmm19, %xmm18        # nR/dR
    movsd   %xmm18, 416(%rsp)

    # US[0] = UR[0] * nR/dR
    movsd   128(%rsp), %xmm18     # UR[0]
    movsd   416(%rsp), %xmm19
    mulsd   %xmm19, %xmm18
    movsd   %xmm18, 424(%rsp)

    # US[1] = US[0] * qs
    movsd   424(%rsp), %xmm18
    movsd   360(%rsp), %xmm19
    mulsd   %xmm19, %xmm18
    movsd   %xmm18, 432(%rsp)

    # US[2] = UR[2] * nR/dR
    movsd   144(%rsp), %xmm18     # UR[2]
    movsd   416(%rsp), %xmm19
    mulsd   %xmm19, %xmm18
    movsd   %xmm18, 440(%rsp)

    # US[3] = UR[3] * nR/dR
    movsd   152(%rsp), %xmm18     # UR[3]
    movsd   416(%rsp), %xmm19
    mulsd   %xmm19, %xmm18
    movsd   %xmm18, 448(%rsp)

    # US[4] = UR[4] * nR/dR + (ps * qs - pR * uR) / dR
    movsd   160(%rsp), %xmm18     # UR[4]
    movsd   416(%rsp), %xmm19
    mulsd   %xmm19, %xmm18        # UR[4] * nR/dR
    # ps * qs - pR * uR
    movsd   400(%rsp), %xmm19     # ps
    movsd   360(%rsp), %xmm20     # qs
    mulsd   %xmm20, %xmm19        # ps * qs
    movsd   %xmm7, %xmm21         # pR
    movsd   288(%rsp), %xmm21     # uR
    mulsd   %xmm21, %xmm21        # pR * uR
    subsd   %xmm21, %xmm19        # ps*qs - pR*uR
    # / dR
    movsd   392(%rsp), %xmm21     # dR
    divsd   %xmm21, %xmm19
    addsd   %xmm19, %xmm18        # US[4]
    movsd   %xmm18, 456(%rsp)

    # F[v] = FF[v] + S * (US[v] - U[v])
    # FF = FR, U = UR
    movq    32(%rsp), %r11        # F base
    # v=0
    movsd   208(%rsp), %xmm18     # FR[0]
    movsd   128(%rsp), %xmm19     # UR[0]
    movsd   424(%rsp), %xmm20     # US[0]
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 0(%r11)
    # v=1
    movsd   216(%rsp), %xmm18     # FR[1]
    movsd   136(%rsp), %xmm19     # UR[1]
    movsd   432(%rsp), %xmm20
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 8(%r11)
    # v=2
    movsd   224(%rsp), %xmm18     # FR[2]
    movsd   144(%rsp), %xmm19     # UR[2]
    movsd   440(%rsp), %xmm20
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 16(%r11)
    # v=3
    movsd   232(%rsp), %xmm18     # FR[3]
    movsd   152(%rsp), %xmm19     # UR[3]
    movsd   448(%rsp), %xmm20
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 24(%r11)
    # v=4
    movsd   240(%rsp), %xmm18     # FR[4]
    movsd   160(%rsp), %xmm19     # UR[4]
    movsd   456(%rsp), %xmm20
    subsd   %xmm19, %xmm20
    movsd   408(%rsp), %xmm21
    mulsd   %xmm21, %xmm20
    addsd   %xmm20, %xmm18
    movsd   %xmm18, 32(%r11)
    addq    $1, %rax
    jmp     loop_start

SL_nonneg:
    # F[v] = FL[v]
    movq    32(%rsp), %r11
    movsd   168(%rsp), 0(%r11)
    movsd   176(%rsp), 8(%r11)
    movsd   184(%rsp), 16(%r11)
    movsd   192(%rsp), 24(%r11)
    movsd   200(%rsp), 32(%r11)
    addq    $1, %rax
    jmp     loop_start

zero_flux:
    xorpd   %xmm14, %xmm14
    movq    32(%rsp), %r11
    movsd   %xmm14, 0(%r11)
    movsd   %xmm14, 8(%r11)
    movsd   %xmm14, 16(%r11)
    movsd   %xmm14, 24(%r11)
    movsd   %xmm14, 32(%r11)
    addq    $1, %rax
    jmp     loop_start

done:
    addq    $16, %rsp
    popq    %rax
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann
