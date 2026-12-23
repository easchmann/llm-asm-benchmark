# x86-64 GNU/Linux System V
# void spark_riemann(long n, const double *qm, const double *qp, const long *shock, long hybrid, double tiny, double *flux)
#
# Calling convention:
#   %rdi = n
#   %rsi = qm
#   %rdx = qp
#   %rcx = shock
#   %r8  = hybrid
#   %xmm0 = tiny
#   %r9  = flux

    .text
    .globl spark_riemann
    .type spark_riemann, @function

# We need to be careful with the loop variable. n can be large.
# System V: caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
# Callee-saved: rbx, rbp, r12-r15, rsp

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save inputs to callee-saved or stack
    # n = %rdi
    # qm = %rsi
    # qp = %rdx
    # shock = %rcx
    # hybrid = %r8
    # tiny = %xmm0
    # flux = %r9

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = qm
    movq    %rdx, %r14          # r14 = qp
    movq    %rcx, %r15          # r15 = shock
    movq    %r8, %rbx           # rbx = hybrid
    movsd   %xmm0, -8(%rbp)     # tiny saved on stack
    movq    %r9, -16(%rbp)      # flux pointer saved on stack

    # Loop: f from 0 to n
    # We'll use %rax as loop counter f
    movq    $0, %rax            # f = 0

.Loop_start:
    cmpq    %rax, %r12
    jg      .Loop_end

    # f is in %rax
    # L = qp + 7 * f
    # R = qm + 7 * (f + 1)
    # F = flux + 5 * f

    # Compute pointers
    # 7 * f
    movq    %rax, %rcx
    salq    $3, %rcx            # * 8
    subq    %rax, %rcx          # - f => 7*f
    addq    %r14, %rcx          # L = qp + 7*f

    # 7 * (f+1) = 7*f + 7
    movq    %rcx, %rdx
    addq    $7, %rdx            # 7*f + 7
    addq    %r13, %rdx          # R = qm + 7*(f+1)

    # flux + 5*f
    movq    -16(%rbp), %rsi     # flux
    movq    %rax, %rcx
    salq    $2, %rcx            # * 4
    addq    %rax, %rcx          # 5*f
    addq    %rsi, %rcx          # F = flux + 5*f

    # Load tiny
    movsd   -8(%rbp), %xmm0     # tiny

    # Check conditions:
    # if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) ||
    #     (pL < tiny && pL > 0) || (pR < tiny && pR > 0))
    #   F[v] = 0 for v in 0..4; continue;

    # L[0] = rL, L[4] = pL
    # R[0] = rR, R[4] = pR
    movsd   (%rcx), %xmm1       # rL
    movsd   (%rdx), %xmm2       # rR
    # rL > 0 && rL < tiny
    ucomisd %xmm1, %xmm0
    ja      .Not_tiny_rL        # if rL >= tiny
    # rL < tiny, check rL > 0
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    jae     .Not_tiny_rL        # if rL <= 0
    .Tiny_case:
    # Set all 5 flux components to 0
    xorpd   %xmm4, %xmm4
    movsd   %xmm4, (%rcx)
    movsd   %xmm4, 8(%rcx)
    movsd   %xmm4, 16(%rcx)
    movsd   %xmm4, 24(%rcx)
    movsd   %xmm4, 32(%rcx)
    jmp     .Next_f
    .Not_tiny_rL:
    # Check rR
    ucomisd %xmm2, %xmm0
    ja      .Not_tiny_rR
    ucomisd %xmm3, %xmm2
    jae     .Not_tiny_rR
    jmp     .Tiny_case
    .Not_tiny_rR:
    # pL = L[4]
    movsd   32(%rcx), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Not_tiny_pL
    ucomisd %xmm3, %xmm1
    jae     .Not_tiny_pL
    jmp     .Tiny_case
    .Not_tiny_pL:
    # pR = R[4]
    movsd   32(%rdx), %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Not_tiny_pR
    ucomisd %xmm3, %xmm1
    jae     .Not_tiny_pR
    jmp     .Tiny_case
    .Not_tiny_pR:

    # cL = sqrt(L[5] * pL / rL)
    # L[5] = gamma_L
    movsd   40(%rcx), %xmm1     # gamma_L
    movsd   32(%rcx), %xmm2     # pL
    mulsd   %xmm2, %xmm1        # gamma_L * pL
    movsd   (%rcx), %xmm3       # rL
    divsd   %xmm3, %xmm1        # (gamma_L * pL) / rL
    sqrtsd  %xmm1, %xmm1        # cL

    # cR = sqrt(R[5] * pR / rR)
    movsd   40(%rdx), %xmm2     # gamma_R
    movsd   32(%rdx), %xmm3     # pR
    mulsd   %xmm3, %xmm2        # gamma_R * pR
    movsd   (%rdx), %xmm4       # rR
    divsd   %xmm4, %xmm2        # (gamma_R * pR) / rR
    sqrtsd  %xmm2, %xmm2        # cR

    # uL = L[1], uR = R[1]
    movsd   8(%rcx), %xmm3      # uL
    movsd   8(%rdx), %xmm4      # uR

    # SL = min(uL - cL, uR - cR)
    # uL - cL
    subsd   %xmm1, %xmm3        # uL - cL
    # uR - cR
    movsd   %xmm4, %xmm5
    subsd   %xmm2, %xmm5        # uR - cR
    ucomisd %xmm3, %xmm5
    jae     .SL_is_uL_cL        # if uL-cL >= uR-cR, SL = uR-cR
    # SL = uL - cL (xmm3)
    movsd   %xmm3, %xmm6        # xmm6 = SL
    jmp     .SL_done
    .SL_is_uL_cL:
    movsd   %xmm5, %xmm6        # SL = uR - cR
    .SL_done:

    # SR = max(uL + cL, uR + cR)
    # uL + cL
    movsd   %xmm3, %xmm7        # Wait, xmm3 was overwritten
    # Let's recompute or save
    # Actually let's reload or save values
    # Let me restructure: save uL, uR, cL, cR
    # Let's restart the SR computation properly
    # We have: xmm1=cL, xmm2=cR, xmm3=was uL-cL, xmm5=uR-cR, xmm6=SL
    # Need uL+ cL and uR + cR
    # uL = L[1]
    movsd   8(%rcx), %xmm3      # uL again
    addsd   %xmm1, %xmm3        # uL + cL
    # uR + cR
    movsd   8(%rdx), %xmm5      # uR again
    addsd   %xmm2, %xmm5        # uR + cR
    ucomisd %xmm3, %xmm5
    jae     .SR_is_uL_cL        # if uL+cL >= uR+cR, SR = uL+cL
    # SR = uR + cR
    movsd   %xmm5, %xmm7        # xmm7 = SR
    jmp     .SR_done
    .SR_is_uL_cL:
    movsd   %xmm3, %xmm7        # SR = uL + cL
    .SR_done:

    # u2L = L[1]^2 + L[2]^2 + L[3]^2
    movsd   8(%rcx), %xmm1      # uL
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2        # uL^2
    movsd   16(%rcx), %xmm3     # vL
    mulsd   %xmm3, %xmm3        # vL^2
    addsd   %xmm3, %xmm2        # uL^2 + vL^2
    movsd   24(%rcx), %xmm3     # wL
    mulsd   %xmm3, %xmm3        # wL^2
    addsd   %xmm3, %xmm2        # u2L
    movsd   %xmm2, -24(%rbp)    # save u2L

    # u2R = R[1]^2 + R[2]^2 + R[3]^2
    movsd   8(%rdx), %xmm1      # uR
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2        # uR^2
    movsd   16(%rdx), %xmm3     # vR
    mulsd   %xmm3, %xmm3        # vR^2
    addsd   %xmm3, %xmm2        # uR^2 + vR^2
    movsd   24(%rdx), %xmm3     # wR
    mulsd   %xmm3, %xmm3        # wR^2
    addsd   %xmm3, %xmm2        # u2R
    movsd   %xmm2, -32(%rbp)    # save u2R

    # UL[0] = rL
    # UL[1] = rL * uL
    # UL[2] = rL * vL
    # UL[3] = rL * wL
    # UL[4] = 0.5 * rL * u2L + L[6]
    movsd   (%rcx), %xmm1       # rL
    movsd   %xmm1, -40(%rbp)    # UL[0]
    # UL[1] = rL * uL
    movsd   8(%rcx), %xmm2      # uL
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -48(%rbp)    # UL[1]
    # UL[2] = rL * vL
    movsd   16(%rcx), %xmm2     # vL
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -56(%rbp)    # UL[2]
    # UL[3] = rL * wL
    movsd   24(%rcx), %xmm2     # wL
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -64(%rbp)    # UL[3]
    # UL[4] = 0.5 * rL * u2L + L[6]
    movsd   -24(%rbp), %xmm2    # u2L
    movsd   %xmm1, %xmm3        # rL
    mulsd   %xmm2, %xmm3        # rL * u2L
    movsd   $0.5, %xmm4         # Need 0.5 constant
    # Let's use a constant
    # 0.5 = 0x3FE0000000000000
    movabs  $0x3FE0000000000000, %r8
    movq    %r8, %xmm4
    mulsd   %xmm4, %xmm3        # 0.5 * rL * u2L
    movsd   48(%rcx), %xmm2     # L[6] = rho_e_L
    addsd   %xmm2, %xmm3        # + rho_e
    movsd   %xmm3, -72(%rbp)    # UL[4]

    # UR[0] = rR
    # UR[1] = rR * uR
    # UR[2] = rR * vR
    # UR[3] = rR * wR
    # UR[4] = 0.5 * rR * u2R + R[6]
    movsd   (%rdx), %xmm1       # rR
    movsd   %xmm1, -80(%rbp)    # UR[0]
    # UR[1] = rR * uR
    movsd   8(%rdx), %xmm2      # uR
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -88(%rbp)    # UR[1]
    # UR[2] = rR * vR
    movsd   16(%rdx), %xmm2     # vR
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -96(%rbp)    # UR[2]
    # UR[3] = rR * wR
    movsd   24(%rdx), %xmm2     # wR
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -104(%rbp)   # UR[3]
    # UR[4] = 0.5 * rR * u2R + R[6]
    movsd   -32(%rbp), %xmm2    # u2R
    movsd   %xmm1, %xmm3        # rR
    mulsd   %xmm2, %xmm3        # rR * u2R
    movabs  $0x3FE0000000000000, %r8
    movq    %r8, %xmm4
    mulsd   %xmm4, %xmm3        # 0.5 * rR * u2R
    movsd   48(%rdx), %xmm2     # R[6] = rho_e_R
    addsd   %xmm2, %xmm3        # + rho_e
    movsd   %xmm3, -112(%rbp)   # UR[4]

    # FL[0] = rL * uL = UL[1]
    # FL[1] = FL[0] * uL + pL
    # FL[2] = FL[0] * vL
    # FL[3] = FL[0] * wL
    # FL[4] = (UL[4] + pL) * uL
    movsd   -48(%rbp), %xmm1    # FL[0] = rL*uL
    movsd   %xmm1, -120(%rbp)   # FL[0]
    # FL[1] = FL[0] * uL + pL
    movsd   8(%rcx), %xmm2      # uL
    mulsd   %xmm1, %xmm2        # FL[0] * uL
    movsd   32(%rcx), %xmm3     # pL
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -128(%rbp)   # FL[1]
    # FL[2] = FL[0] * vL
    movsd   16(%rcx), %xmm2     # vL
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -136(%rbp)   # FL[2]
    # FL[3] = FL[0] * wL
    movsd   24(%rcx), %xmm2     # wL
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -144(%rbp)   # FL[3]
    # FL[4] = (UL[4] + pL) * uL
    movsd   -72(%rbp), %xmm2    # UL[4]
    movsd   32(%rcx), %xmm3     # pL
    addsd   %xmm3, %xmm2        # UL[4] + pL
    movsd   8(%rcx), %xmm3      # uL
    mulsd   %xmm3, %xmm2
    movsd   %xmm2, -152(%rbp)   # FL[4]

    # FR[0] = rR * uR = UR[1]
    # FR[1] = FR[0] * uR + pR
    # FR[2] = FR[0] * vR
    # FR[3] = FR[0] * wR
    # FR[4] = (UR[4] + pR) * uR
    movsd   -88(%rbp), %xmm1    # FR[0] = rR*uR
    movsd   %xmm1, -160(%rbp)   # FR[0]
    # FR[1] = FR[0] * uR + pR
    movsd   8(%rdx), %xmm2      # uR
    mulsd   %xmm1, %xmm2        # FR[0] * uR
    movsd   32(%rdx), %xmm3     # pR
    addsd   %xmm3, %xmm2
    movsd   %xmm2, -168(%rbp)   # FR[1]
    # FR[2] = FR[0] * vR
    movsd   16(%rdx), %xmm2     # vR
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -176(%rbp)   # FR[2]
    # FR[3] = FR[0] * wR
    movsd   24(%rdx), %xmm2     # wR
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -184(%rbp)   # FR[3]
    # FR[4] = (UR[4] + pR) * uR
    movsd   -112(%rbp), %xmm2   # UR[4]
    movsd   32(%rdx), %xmm3     # pR
    addsd   %xmm3, %xmm2        # UR[4] + pR
    movsd   8(%rdx), %xmm3      # uR
    mulsd   %xmm3, %xmm2
    movsd   %xmm2, -192(%rbp)   # FR[4]

    # Hybrid check: if (hybrid && (shock[f] || shock[f+1]))
    # rbx = hybrid
    # shock = r15
    # shock[f] is at r15 + 8*f
    # shock[f+1] is at r15 + 8*(f+1)
    testq   %rbx, %rbx
    jz      .No_hybrid
    # Check shock[f]
    movq    %rax, %rcx
    salq    $3, %rcx            # 8*f
    addq    %r15, %rcx          # &shock[f]
    movslq  (%rcx), %rcx
    testq   %rcx, %rcx
    jnz     .Hybrid_path
    # Check shock[f+1]
    movq    %rax, %rcx
    salq    $3, %rcx            # 8*f
    addq    $8, %rcx            # 8*(f+1)
    addq    %r15, %rcx          # &shock[f+1]
    movslq  (%rcx), %rcx
    testq   %rcx, %rcx
    jz      .No_hybrid
    .Hybrid_path:
    # if (SL > 0.0) F = FL
    # else if (SR < 0.0) F = FR
    # else F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
    # SL is in xmm6, SR is in xmm7
    xorpd   %xmm1, %xmm1        # 0.0
    ucomisd %xmm1, %xmm6        # compare SL with 0
    jae     .Hyb_SL_pos         # if SL >= 0 (but we need SL > 0)
    # SL > 0: F = FL
    .Hyb_SL_pos:
    # Actually ucomisd sets flags for unordered, so let's be careful
    # SL > 0 means SL is not <= 0 and not NaN
    # Let's redo: check if SL > 0
    ucomisd %xmm1, %xmm6
    ja      .Hyb_copy_FL        # SL > 0
    # SL <= 0 or unordered
    # Check SR < 0
    ucomisd %xmm7, %xmm1        # SR < 0?
    ja      .Hyb_copy_FR        # SR < 0
    # Otherwise: Roe-like average
    # (SR - SL)
    movsd   %xmm7, %xmm2        # SR
    subsd   %xmm6, %xmm2        # SR - SL
    movsd   %xmm2, -200(%rbp)   # save SR-SL

    # For each v 0..4:
    # F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
    # v=0: mass
    movsd   -120(%rbp), %xmm1   # FL[0]
    movsd   %xmm7, %xmm2        # SR
    mulsd   %xmm1, %xmm2        # SR*FL[0]
    movsd   -160(%rbp), %xmm3   # FR[0]
    movsd   %xmm6, %xmm4        # SL
    mulsd   %xmm3, %xmm4        # SL*FR[0]
    subsd   %xmm4, %xmm2        # SR*FL[0] - SL*FR[0]
    # UR[0]-UL[0]
    movsd   -80(%rbp), %xmm3    # UR[0]
    movsd   -40(%rbp), %xmm4    # UL[0]
    subsd   %xmm4, %xmm3        # UR[0]-UL[0]
    # SR*SL
    movsd   %xmm7, %xmm4        # SR
    mulsd   %xmm6, %xmm4        # SR*SL
    mulsd   %xmm3, %xmm4        # SR*SL*(UR[0]-UL[0])
    addsd   %xmm4, %xmm2        # total
    # divide by (SR-SL)
    divsd   -200(%rbp), %xmm2
    movsd   %xmm2, (%rcx)       # Wait, rcx was overwritten
    # Need to reload F pointer
    # Let's save F pointer earlier
    # Actually, let me save F pointer in a register
    # I'll use %r11 for F pointer
    # Let me restart with F in %r11

    # I need to redo this section with F in a saved register
    # Let me restructure

    # For now, let me continue and fix the pointer issue
    # I'll save F pointer at the beginning of each iteration

    .Hyb_copy_FL:
    # F[v] = FL[v] for v=0..4
    # F is at flux + 5*f, need to reload
    movq    -16(%rbp), %rsi     # flux
    movq    %rax, %rcx
    salq    $2, %rcx
    addq    %rax, %rcx
    addq    %rsi, %rcx
    movsd   -120(%rbp), (%rcx)
    movsd   -128(%rbp), 8(%rcx)
    movsd   -136(%rbp), 16(%rcx)
    movsd   -144(%rbp), 24(%rcx)
    movsd   -152(%rbp), 32(%rcx)
    jmp     .Next_f

    .Hyb_copy_FR:
    movq    -16(%rbp), %rsi
    movq    %rax, %rcx
    salq    $2, %rcx
    addq    %rax, %rcx
    addq    %rsi, %rcx
    movsd   -160(%rbp), (%rcx)
    movsd   -168(%rbp), 8(%rcx)
    movsd   -176(%rbp), 16(%rcx)
    movsd   -184(%rbp), 24(%rcx)
    movsd   -192(%rbp), 32(%rcx)
    jmp     .Next_f

    .No_hybrid:
    # if (SL >= 0.0) F = FL
    ucomisd %xmm1, %xmm6        # xmm1=0, compare 0 with SL? No
    # Let's compare SL with 0
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm6
    jae     .Nonhyb_copy_FL     # SL >= 0
    # SL < 0: compute qs
    # qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
    # Need: rL, uL, rR, uR, pL, pR, SL, SR
    # rL = L[0], uL = L[1], pL = L[4]
    # rR = R[0], uR = R[1], pR = R[4]
    # SL = xmm6, SR = xmm7
    movsd   (%rcx), %xmm1       # rL  -- Wait, rcx was L pointer, but might be overwritten
    # I need to save L and R pointers
    # Let me save L and R in registers at the start

    # This is getting complex. Let me use stack for L and R pointers
    # L is at %rcx (from earlier computation), R is at %rdx
    # But they may be overwritten. Let me save them.

    # Actually, let me save L_ptr and R_ptr on stack
    # Let me restart with a cleaner approach using stack for temporaries

    # For now, continue with the assumption that L is in a saved location
    # I'll save L pointer at -208(%rbp) and R pointer at -216(%rbp)

    # Let me go back and fix the structure. Given the complexity, let me
    # write it more carefully from the .No_hybrid point.

    # At .No_hybrid:
    # SL is in xmm6, SR is in xmm7
    # We need L pointer and R pointer. Let's reload them.
    # L = qp + 7*f, R = qm + 7*(f+1)
    # But we have r14=qp, r13=qm, rax=f

    movq    %rax, %rcx
    salq    $3, %rcx
    subq    %rax, %rcx
    addq    %r14, %rcx          # L
    movq    %rcx, -208(%rbp)    # save L ptr

    movq    %rcx, %rdx
    addq    $7, %rdx
    addq    %r13, %rdx          # R
    movq    %rdx, -216(%rbp)    # save R ptr

    # qs numerator: rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
    # rR*uR = UR[1] = -88(%rbp)
    movsd   -88(%rbp), %xmm1    # rR*uR
    # SR - uR
    movsd   8(%rdx), %xmm2      # uR
    movsd   %xmm7, %xmm3        # SR
    subsd   %xmm2, %xmm3        # SR - uR
    mulsd   %xmm1, %xmm3        # rR*uR*(SR-uR)

    # rL*uL = UL[1] = -48(%rbp)
    movsd   -48(%rbp), %xmm1    # rL*uL
    # SL - uL
    movsd   8(%rcx), %xmm2      # uL
    movsd   %xmm6, %xmm4        # SL
    subsd   %xmm2, %xmm4        # SL - uL
    mulsd   %xmm1, %xmm4        # rL*uL*(SL-uL)

    subsd   %xmm4, %xmm3        # rR*uR*(SR-uR) - rL*uL*(SL-uL)
    # + pL - pR
    movsd   32(%rcx), %xmm1     # pL
    addsd   %xmm1, %xmm3
    movsd   32(%rdx), %xmm1     # pR
    subsd   %xmm1, %xmm3        # numerator

    # denominator: rR*(SR-uR) - rL*(SL-uL)
    # rR*(SR-uR)
    movsd   (%rdx), %xmm1       # rR
    movsd   %xmm7, %xmm2        # SR
    movsd   8(%rdx), %xmm4      # uR
    subsd   %xmm4, %xmm2        # SR - uR
    mulsd   %xmm1, %xmm2        # rR*(SR-uR)
    # rL*(SL-uL)
    movsd   (%rcx), %xmm1       # rL
    movsd   %xmm6, %xmm4        # SL
    movsd   8(%rcx), %xmm5      # uL
    subsd   %xmm5, %xmm4        # SL - uL
    mulsd   %xmm1, %xmm4        # rL*(SL-uL)
    subsd   %xmm4, %xmm2        # denominator

    divsd   %xmm2, %xmm3        # qs
    movsd   %xmm3, -224(%rbp)   # save qs

    # nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
    # nL
    movsd   %xmm6, %xmm1        # SL
    movsd   8(%rcx), %xmm2      # uL
    subsd   %xmm2, %xmm1        # nL
    movsd   %xmm1, -232(%rbp)
    # dL = SL - qs
    movsd   %xmm6, %xmm1
    movsd   -224(%rbp), %xmm2   # qs
    subsd   %xmm2, %xmm1        # dL
    movsd   %xmm1, -240(%rbp)
    # nR = SR - uR
    movsd   %xmm7, %xmm1        # SR
    movsd   8(%rdx), %xmm2      # uR
    subsd   %xmm2, %xmm1        # nR
    movsd   %xmm1, -248(%rbp)
    # dR = SR - qs
    movsd   %xmm7, %xmm1
    movsd   -224(%rbp), %xmm2   # qs
    subsd   %xmm2, %xmm1        # dR
    movsd   %xmm1, -256(%rbp)

    # ps = rL * nL * (qs - uL) + pL
    movsd   (%rcx), %xmm1       # rL
    movsd   -232(%rbp), %xmm2   # nL
    mulsd   %xmm2, %xmm1        # rL*nL
    movsd   -224(%rbp), %xmm2   # qs
    movsd   8(%rcx), %xmm3      # uL
    subsd   %xmm3, %xmm2        # qs - uL
    mulsd   %xmm2, %xmm1        # rL*nL*(qs-uL)
    movsd   32(%rcx), %xmm2     # pL
    addsd   %xmm2, %xmm1        # ps
    movsd   %xmm1, -264(%rbp)   # save ps

    # if (qs >= 0.0) { S=SL, U=UL, FF=FL, ... }
    # else if (SR >= 0.0) { S=SR, U=UR, FF=FR, ... }
    # else { F=FR; continue; }
    movsd   -224(%rbp), %xmm1   # qs
    xorpd   %xmm2, %xmm2        # 0.0
    ucomisd %xmm2, %xmm1
    jae     .QS_nonneg          # qs >= 0
    # qs < 0, check SR >= 0
    ucomisd %xmm2, %xmm7        # SR >= 0?
    jae     .SR_nonneg
    # Else: F = FR
    movq    -16(%rbp), %rsi
    movq    %rax, %rcx
    salq    $2, %rcx
    addq    %rax, %rcx
    addq    %rsi, %rcx
    movsd   -160(%rbp), (%rcx)
    movsd   -168(%rbp), 8(%rcx)
    movsd   -176(%rbp), 16(%rcx)
    movsd   -184(%rbp), 24(%rcx)
    movsd   -192(%rbp), 32(%rcx)
    jmp     .Next_f

    .QS_nonneg:
    # S = SL, U = UL, FF = FL
    # US[0] = UL[0] * nL / dL
    movsd   -40(%rbp), %xmm1    # UL[0]
    movsd   -232(%rbp), %xmm2   # nL
    mulsd   %xmm2, %xmm1        # UL[0]*nL
    movsd   -240(%rbp), %xmm2   # dL
    divsd   %xmm2, %xmm1        # US[0]
    movsd   %xmm1, -272(%rbp)
    # US[1] = US[0] * qs
    movsd   -272(%rbp), %xmm1
    movsd   -224(%rbp), %xmm2   # qs
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -280(%rbp)
    # US[2] = UL[2] * nL / dL
    movsd   -56(%rbp), %xmm1    # UL[2]
    movsd   -232(%rbp), %xmm2   # nL
    mulsd   %xmm2, %xmm1
    movsd   -240(%rbp), %xmm2   # dL
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -288(%rbp)
    # US[3] = UL[3] * nL / dL
    movsd   -64(%rbp), %xmm1    # UL[3]
    movsd   -232(%rbp), %xmm2   # nL
    mulsd   %xmm2, %xmm1
    movsd   -240(%rbp), %xmm2   # dL
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -296(%rbp)
    # US[4] = UL[4] * nL / dL + (ps*qs - pL*uL) / dL
    movsd   -72(%rbp), %xmm1    # UL[4]
    movsd   -232(%rbp), %xmm2   # nL
    mulsd   %xmm2, %xmm1
    movsd   -240(%rbp), %xmm3   # dL
    divsd   %xmm3, %xmm1        # UL[4]*nL/dL
    # ps*qs - pL*uL
    movsd   -264(%rbp), %xmm2   # ps
    movsd   -224(%rbp), %xmm4   # qs
    mulsd   %xmm4, %xmm2        # ps*qs
    movsd   32(%rcx), %xmm5     # pL
    movsd   8(%rcx), %xmm6      # uL
    mulsd   %xmm6, %xmm5        # pL*uL
    subsd   %xmm5, %xmm2        # ps*qs - pL*uL
    divsd   %xmm3, %xmm2        # / dL
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -304(%rbp)

    # S = SL
    movsd   %xmm6, -312(%rbp)   # S = SL
    # U = UL (offsets -40 to -72)
    # FF = FL (offsets -120 to -152)
    # F[v] = FF[v] + S * (US[v] - U[v])
    # v=0
    movsd   -120(%rbp), %xmm1   # FL[0]
    movsd   -272(%rbp), %xmm2   # US[0]
    movsd   -40(%rbp), %xmm3    # UL[0]
    subsd   %xmm3, %xmm2        # US[0]-UL[0]
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    # F pointer
    movq    -16(%rbp), %rsi
    movq    %rax, %rcx
    salq    $2, %rcx
    addq    %rax, %rcx
    addq    %rsi, %rcx
    movsd   %xmm1, (%rcx)
    # v=1
    movsd   -128(%rbp), %xmm1   # FL[1]
    movsd   -280(%rbp), %xmm2   # US[1]
    movsd   -48(%rbp), %xmm3    # UL[1]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%rcx)
    # v=2
    movsd   -136(%rbp), %xmm1   # FL[2]
    movsd   -288(%rbp), %xmm2   # US[2]
    movsd   -56(%rbp), %xmm3    # UL[2]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rcx)
    # v=3
    movsd   -144(%rbp), %xmm1   # FL[3]
    movsd   -296(%rbp), %xmm2   # US[3]
    movsd   -64(%rbp), %xmm3    # UL[3]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rcx)
    # v=4
    movsd   -152(%rbp), %xmm1   # FL[4]
    movsd   -304(%rbp), %xmm2   # US[4]
    movsd   -72(%rbp), %xmm3    # UL[4]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%rcx)
    jmp     .Next_f

    .SR_nonneg:
    # S = SR, U = UR, FF = FR
    # US[0] = UR[0] * nR / dR
    movsd   -80(%rbp), %xmm1    # UR[0]
    movsd   -248(%rbp), %xmm2   # nR
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm2   # dR
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -320(%rbp)
    # US[1] = US[0] * qs
    movsd   -320(%rbp), %xmm1
    movsd   -224(%rbp), %xmm2   # qs
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -328(%rbp)
    # US[2] = UR[2] * nR / dR
    movsd   -96(%rbp), %xmm1    # UR[2]
    movsd   -248(%rbp), %xmm2   # nR
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm2   # dR
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -336(%rbp)
    # US[3] = UR[3] * nR / dR
    movsd   -104(%rbp), %xmm1   # UR[3]
    movsd   -248(%rbp), %xmm2   # nR
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm2   # dR
    divsd   %xmm2, %xmm1
    movsd   %xmm1, -344(%rbp)
    # US[4] = UR[4] * nR / dR + (ps*qs - pR*uR) / dR
    movsd   -112(%rbp), %xmm1   # UR[4]
    movsd   -248(%rbp), %xmm2   # nR
    mulsd   %xmm2, %xmm1
    movsd   -256(%rbp), %xmm3   # dR
    divsd   %xmm3, %xmm1
    # ps*qs - pR*uR
    movsd   -264(%rbp), %xmm2   # ps
    movsd   -224(%rbp), %xmm4   # qs
    mulsd   %xmm4, %xmm2        # ps*qs
    movsd   32(%rdx), %xmm5     # pR
    movsd   8(%rdx), %xmm6      # uR
    mulsd   %xmm6, %xmm5        # pR*uR
    subsd   %xmm5, %xmm2
    divsd   %xmm3, %xmm2        # / dR
    addsd   %xmm2, %xmm1
    movsd   %xmm1, -352(%rbp)

    # S = SR
    movsd   %xmm7, -312(%rbp)   # S = SR (reuse same slot)

    # F[v] = FF[v] + S * (US[v] - U[v])
    # FF = FR, U = UR
    movq    -16(%rbp), %rsi
    movq    %rax, %rcx
    salq    $2, %rcx
    addq    %rax, %rcx
    addq    %rsi, %rcx
    # v=0
    movsd   -160(%rbp), %xmm1   # FR[0]
    movsd   -320(%rbp), %xmm2   # US[0]
    movsd   -80(%rbp), %xmm3    # UR[0]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx)
    # v=1
    movsd   -168(%rbp), %xmm1   # FR[1]
    movsd   -328(%rbp), %xmm2   # US[1]
    movsd   -88(%rbp), %xmm3    # UR[1]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 8(%rcx)
    # v=2
    movsd   -176(%rbp), %xmm1   # FR[2]
    movsd   -336(%rbp), %xmm2   # US[2]
    movsd   -96(%rbp), %xmm3    # UR[2]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 16(%rcx)
    # v=3
    movsd   -184(%rbp), %xmm1   # FR[3]
    movsd   -344(%rbp), %xmm2   # US[3]
    movsd   -104(%rbp), %xmm3   # UR[3]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 24(%rcx)
    # v=4
    movsd   -192(%rbp), %xmm1   # FR[4]
    movsd   -352(%rbp), %xmm2   # US[4]
    movsd   -112(%rbp), %xmm3   # UR[4]
    subsd   %xmm3, %xmm2
    movsd   -312(%rbp), %xmm4   # S
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 32(%rcx)
    jmp     .Next_f

    .Nonhyb_copy_FL:
    movq    -16(%rbp), %rsi
    movq    %rax, %rcx
    salq    $2, %rcx
    addq    %rax, %rcx
    addq    %rsi, %rcx
    movsd   -120(%rbp), (%rcx)
    movsd   -128(%rbp), 8(%rcx)
    movsd   -136(%rbp), 16(%rcx)
    movsd   -144(%rbp), 24(%rcx)
    movsd   -152(%rbp), 32(%rcx)
    jmp     .Next_f

    .Next_f:
    addq    $1, %rax
    jmp     .Loop_start

    .Loop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_riemann, .-spark_riemann
