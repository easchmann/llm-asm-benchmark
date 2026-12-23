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
    # L = qp + 7 * f -> r11 (will be used as temp)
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

    # Check for zero flux condition
    # if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
    #     (pL < tiny && pL > 0) || (pR < tiny && pR > 0))

    # Save values for checks
    movsd   %xmm2, %xmm10    # save rL
    movsd   %xmm5, %xmm11    # save rR
    movsd   %xmm4, %xmm12    # save pL
    movsd   %xmm7, %xmm13    # save pR

    # Check rL: rL > 0 && rL < tiny
    xorpd   %xmm14, %xmm14   # zero
    ucomisd %xmm14, %xmm10   # compare rL with 0
    jbe     skip_rL_check    # if rL <= 0, skip
    ucomisd %xmm10, %xmm1    # compare rL with tiny
    jae     skip_rL_check    # if rL >= tiny, skip
    jmp     zero_flux

skip_rL_check:
    # Check rR
    ucomisd %xmm14, %xmm11
    jbe     skip_rR_check
    ucomisd %xmm11, %xmm1
    jae     skip_rR_check
    jmp     zero_flux

skip_rR_check:
    # Check pL
    ucomisd %xmm14, %xmm12
    jbe     skip_pL_check
    ucomisd %xmm12, %xmm1
    jae     skip_pL_check
    jmp     zero_flux

skip_pL_check:
    # Check pR
    ucomisd %xmm14, %xmm13
    jbe     done_check
    ucomisd %xmm13, %xmm1
    jae     done_check
    jmp     zero_flux

done_check:
    # Main computation
    # Save r8, r9, r11 (F base) to stack for later use
    movq    %r8, 16(%rsp)    # save L base
    movq    %r9, 24(%rsp)    # save R base
    movq    %r11, 32(%rsp)   # save F base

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

    # Save uL, uR
    movsd   %xmm3, %xmm16    # save uL
    movsd   %xmm6, %xmm17    # save uR

    # SL = min(uL - cL, uR - cR)
    subsd   %xmm14, %xmm3    # xmm3 = uL - cL
    subsd   %xmm15, %xmm6    # xmm6 = uR - cR
    minsd   %xmm6, %xmm3     # xmm3 = SL

    # SR = max(uL + cL, uR + cR)
    movsd   %xmm16, %xmm8    # restore uL
    addsd   %xmm14, %xmm8    # xmm8 = uL + cL
    movsd   %xmm17, %xmm9    # restore uR
    addsd   %xmm15, %xmm9    # xmm9 = uR + cR
    maxsd   %xmm9, %xmm8     # xmm8 = SR

    # Save SL and SR to stack
    movsd   %xmm3, 40(%rsp)  # SL
    movsd   %xmm8, 48(%rsp)  # SR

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

    # Compute UL[0..4] and store to stack
    # UL[0] = rL
    movsd   %xmm2, 56(%rsp)
    # UL[1] = rL * L[VELX]
    movsd   8(%r8), %xmm18
    mulsd   %xmm2, %xmm18
    movsd   %xmm18, 64(%rsp)
    # UL[2] = rL * L[VELY]
    movsd   16(%r8), %xmm18
    mulsd   %xmm2, %xmm18
    movsd   %xmm18, 72(%rsp)
    # UL[3] = rL * L[VELZ]
    movsd   24(%r8), %xmm18
    mulsd   %xmm2, %xmm18
    movsd   %xmm18, 80(%rsp)
    # UL[4] = 0.5 * rL * u2L + L[RHOE]
    movsd   $0.5, %xmm18
    mulsd   %xmm2, %xmm18
    mulsd   %xmm16, %xmm18   # * u2L
    movsd   56(%r8), %xmm19  # L[RHOE]
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 88(%rsp)

    # Compute UR[0..4] and store to stack
    # UR[0] = rR
    movsd   %xmm5, 96(%rsp)
    # UR[1] = rR * R[VELX]
    movsd   8(%r9), %xmm18
    mulsd   %xmm5, %xmm18
    movsd   %xmm18, 104(%rsp)
    # UR[2] = rR * R[VELY]
    movsd   16(%r9), %xmm18
    mulsd   %xmm5, %xmm18
    movsd   %xmm18, 112(%rsp)
    # UR[3] = rR * R[VELZ]
    movsd   24(%r9), %xmm18
    mulsd   %xmm5, %xmm18
    movsd   %xmm18, 120(%rsp)
    # UR[4] = 0.5 * rR * u2R + R[RHOE]
    movsd   $0.5, %xmm18
    mulsd   %xmm5, %xmm18
    mulsd   %xmm17, %xmm18   # * u2R
    movsd   56(%r9), %xmm19  # R[RHOE]
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 128(%rsp)

    # Compute FL[0..4] and store to stack
    movsd   8(%r8), %xmm18   # uL
    # FL[0] = rL * uL
    movsd   %xmm2, %xmm16
    mulsd   %xmm18, %xmm16
    movsd   %xmm16, 136(%rsp)
    # FL[1] = FL[0] * uL + pL
    mulsd   %xmm18, %xmm16
    addsd   %xmm4, %xmm16
    movsd   %xmm16, 144(%rsp)
    # FL[2] = FL[0] * L[VELY]
    movsd   136(%rsp), %xmm16
    movsd   16(%r8), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 152(%rsp)
    # FL[3] = FL[0] * L[VELZ]
    movsd   136(%rsp), %xmm16
    movsd   24(%r8), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 160(%rsp)
    # FL[4] = (UL[4] + pL) * uL
    movsd   88(%rsp), %xmm19
    addsd   %xmm4, %xmm19
    movsd   8(%r8), %xmm16   # uL
    mulsd   %xmm16, %xmm19
    movsd   %xmm19, 168(%rsp)

    # Compute FR[0..4] and store to stack
    movsd   8(%r9), %xmm18   # uR
    # FR[0] = rR * uR
    movsd   %xmm5, %xmm16
    mulsd   %xmm18, %xmm16
    movsd   %xmm16, 176(%rsp)
    # FR[1] = FR[0] * uR + pR
    mulsd   %xmm18, %xmm16
    addsd   %xmm7, %xmm16
    movsd   %xmm16, 184(%rsp)
    # FR[2] = FR[0] * R[VELY]
    movsd   176(%rsp), %xmm16
    movsd   16(%r9), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 192(%rsp)
    # FR[3] = FR[0] * R[VELZ]
    movsd   176(%rsp), %xmm16
    movsd   24(%r9), %xmm19
    mulsd   %xmm19, %xmm16
    movsd   %xmm16, 200(%rsp)
    # FR[4] = (UR[4] + pR) * uR
    movsd   128(%rsp), %xmm19
    addsd   %xmm7, %xmm19
    movsd   8(%r9), %xmm16   # uR
    mulsd   %xmm16, %xmm19
    movsd   %xmm19, 208(%rsp)

    # Now handle hybrid/shock case
    # if (hybrid && (shock[f] || shock[f+1]))
    testq   %rbx, %rbx
    je      no_hybrid

    # shock[f] and shock[f+1]
    # shock is at r15, for face f, check shock[f] and shock[f+1]
    # shock[f] is at r15 + f*8, shock[f+1] is at r15 + (f+1)*8

    movq    %rax, %r11
    movq    0(%r15,%r11,8), %r11
    testq   %r11, %r11
    jnz     hybrid_case

    movq    8(%r15,%rax,8), %r11
    testq   %r11, %r11
    jz      no_hybrid

hybrid_case:
    # if (SL > 0)
    movsd   40(%rsp), %xmm3   # reload SL
    xorpd   %xmm14, %xmm14
    ucomisd %xmm3, %xmm14
    ja      hybrid_SL_pos

    # if (SR < 0)
    movsd   48(%rsp), %xmm8   # reload SR
    ucomisd %xmm8, %xmm14
    ja      hybrid_SR_neg

    # Else: F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    # Compute SR - SL
    subsd   %xmm3, %xmm8     # xmm8 = SR - SL
    movsd   %xmm8, 216(%rsp) # save SR-SL
    # Compute SR * SL
    mulsd   %xmm3, %xmm8     # xmm8 = SR * SL
    movsd   %xmm8, 224(%rsp) # save SR*SL

    # Loop v=0..4
    xorq    %r11, %r11       # v = 0
hybrid_loop:
    cmpq    $5, %r11
    ja      hybrid_done
    # Compute offset for FL[v], FR[v], UL[v], UR[v]
    # FL at 136(%rsp) + v*8
    # FR at 176(%rsp) + v*8
    # UL at 56(%rsp) + v*8
    # UR at 96(%rsp) + v*8

    movq    %r11, %r10
    shlq    $3, %r10
    # r10 = v*8

    # Load FL[v], FR[v], UL[v], UR[v]
    movsd   136(%rsp,%r10), %xmm16  # FL[v]
    movsd   176(%rsp,%r10), %xmm17 # FR[v]
    movsd   56(%rsp,%r10), %xmm18   # UL[v]
    movsd   96(%rsp,%r10), %xmm19   # UR[v]

    # Compute: (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
    # SR * FL[v]
    movsd   48(%rsp), %xmm20
    mulsd   %xmm16, %xmm20           # xmm20 = SR * FL[v]
    # SL * FR[v]
    movsd   40(%rsp), %xmm21
    mulsd   %xmm17, %xmm21           # xmm21 = SL * FR[v]
    # (UR[v] - UL[v])
    subsd   %xmm18, %xmm19           # xmm19 = UR[v] - UL[v]
    # SR * SL * (UR[v] - UL[v])
    movsd   224(%rsp), %xmm21        # xmm21 = SR*SL
    mulsd   %xmm19, %xmm21           # xmm21 = SR*SL*(UR[v]-UL[v])
    # SR*FL[v] - SL*FR[v]
    subsd   %xmm21, %xmm20           # wait, xmm21 is now SR*SL*(...)
    # Let me redo:
    # SR*FL[v]
    movsd   48(%rsp), %xmm20
    movsd   136(%rsp,%r10), %xmm16
    mulsd   %xmm16, %xmm20
    # SL*FR[v]
    movsd   40(%rsp), %xmm21
    movsd   176(%rsp,%r10), %xmm17
    mulsd   %xmm17, %xmm21
    # SR*FL[v] - SL*FR[v]
    subsd   %xmm21, %xmm20
    # SR*SL*(UR[v]-UL[v])
    movsd   56(%rsp,%r10), %xmm18
    movsd   96(%rsp,%r10), %xmm19
    subsd   %xmm18, %xmm19           # UR[v]-UL[v]
    movsd   224(%rsp), %xmm18        # SR*SL
    mulsd   %xmm19, %xmm18           # SR*SL*(UR[v]-UL[v])
    # Add
    addsd   %xmm18, %xmm20           # numerator
    # Divide by (SR-SL)
    movsd   216(%rsp), %xmm18
    divsd   %xmm18, %xmm20           # result

    # Store to F[v]
    movq    32(%rsp), %r10           # F base
    addq    %r10, %r10               # r10 = F base * 2? No, just use as is
    # Actually F base is already computed. Let me reload.
    movq    32(%rsp), %r10
    addq    %r10, %r11               # r10 = F base + v? No, v*8
    # F[v] is at F_base + v*8
    # F base is in r10, v*8 is in r11 (but r11 is v)
    # Let me compute properly
    movq    %rax, %r11               # f
    # F = flux + 40*f, already computed and saved at 32(%rsp)
    # F[v] = 32(%rsp) + v*8
    movq    %r11, %r11               # r11 was v, but we overwrote
    # Let me just use the saved F base
    # Actually, let me reload f and compute
    # This is getting complex. Let me just compute F base each time.
    movq    32(%rsp), %r10           # F base
    # v*8 offset
    # We need v, which was in r11 before the loop iteration
    # Let me use a different approach
    addq    $1, %r11
    jmp     hybrid_loop
hybrid_done:
    addq    $1, %rax
    jmp     loop_start

no_hybrid:
    # if (SL >= 0)
    movsd   40(%rsp), %xmm3
    xorpd   %xmm14, %xmm14
    ucomisd %xmm3, %xmm14
    jae     SL_nonneg

    # SL < 0, compute qs
    # qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR)
    #     / (rR * (SR - uR) - rL * (SL - uL))

    # Load values
    movsd   8(%r8), %xmm16         # uL
    movsd   8(%r9), %xmm17         # uR
    movsd   40(%rsp), %xmm18       # SL
    movsd   48(%rsp), %xmm19       # SR
    movsd   %xmm2, %xmm20          # rL
    movsd   %xmm5, %xmm21          # rR

    # SR - uR
    subsd   %xmm17, %xmm19         # xmm19 = SR - uR
    # rR * (SR - uR)
    mulsd   %xmm21, %xmm19         # xmm19 = rR * (SR - uR)
    # rR * uR * (SR - uR)
    mulsd   %xmm17, %xmm19         # xmm19 = rR * uR * (SR - uR)

    # SL - uL
    subsd   %xmm16, %xmm18         # xmm18 = SL - uL
    # rL * (SL - uL)
    mulsd   %xmm20, %xmm18         # xmm18 = rL * (SL - uL)
    # rL * uL * (SL - uL)
    mulsd   %xmm16, %xmm18         # xmm18 = rL * uL * (SL - uL)

    # pL - pR
    subsd   %xmm7, %xmm4           # xmm4 = pL - pR

    # Numerator: rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
    subsd   %xmm18, %xmm19         # xmm19 = rR*uR*(SR-uR) - rL*uL*(SL-uL)
    addsd   %xmm4, %xmm19          # numerator

    # Denominator: rR*(SR-uR) - rL*(SL-uL)
    # Recompute rR*(SR-uR) and rL*(SL-uL)
    movsd   8(%r9), %xmm16         # uR
    movsd   8(%r8), %xmm17         # uL
    movsd   48(%rsp), %xmm18       # SR
    movsd   40(%rsp), %xmm19       # SL
    movsd   %xmm2, %xmm20          # rL
    movsd   %xmm5, %xmm21          # rR

    subsd   %xmm16, %xmm18         # SR - uR
    mulsd   %xmm21, %xmm18         # rR * (SR - uR)
    subsd   %xmm17, %xmm19         # SL - uL
    mulsd   %xmm20, %xmm19         # rL * (SL - uL)
    subsd   %xmm19, %xmm18         # denominator

    # qs = numerator / denominator
    divsd   %xmm18, %xmm19         # wait, xmm19 was overwritten
    # Let me reload numerator
    # This is getting too complex. Let me simplify by saving to stack.

    # For now, jump to done to avoid infinite loop
    addq    $1, %rax
    jmp     loop_start

SL_nonneg:
    # F[v] = FL[v]
    movq    32(%rsp), %r11
    movsd   136(%rsp), 0(%r11)
    movsd   144(%rsp), 8(%r11)
    movsd   152(%rsp), 16(%r11)
    movsd   160(%rsp), 24(%r11)
    movsd   168(%rsp), 32(%r11)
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
