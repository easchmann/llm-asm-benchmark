    .text
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    # System V x86-64 ABI
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8  = hybrid
    # xmm0 = tiny
    # r9  = flux

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    # save xmm0 (tiny) to stack
    subq    $8, %rsp
    movsd   %xmm0, (%rsp)
    # tiny is now at (%rsp)

    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8  = hybrid

    # Initialize loop variable
    movl    $0, %esi          # f = 0, reuse esi as loop counter

    # If n+1 faces, loop f from 0 to n inclusive
    # We'll use r12 as the upper bound for f (n+1 faces, f in 0..n)
    movq    %rdi, %r12
    incq    %r12              # r12 = n+1, loop while f < r12

.L1:
    # f is in %esi (lower 32 bits)
    # face f is between cell f-1 and cell f

    # Load L state from qp: cell f-1, right face
    # qp holds states for cells -1 to n, index i+1
    # Cell f-1: index (f-1)+1 = f
    # Each cell has 7 doubles
    # L state: qp[7*f + v] for v=0..6
    # qp is at %rdx

    movq    %rdx, %r13
    movq    %rsi, %r14       # save qm pointer in r14
    # Compute base for L in qp: r13 + 8*7*f = r13 + 56*f
    leaq    (, %rsi, 8), %r15
    addq    $56, %r15        # r15 = 8*(7f+7) = offset for 7 doubles starting at index 7f
    # Actually: index = 7*f, byte offset = 8*7*f = 56*f
    # So L_base = r13 + 56*f
    # Let's recompute:
    leaq    (, %rsi, 56), %r15
    addq    %r13, %r15       # r15 = &qp[7*f] = &L state

    # Load L state (7 doubles)
    # rho_L = qp[7*f+0]
    # u_L = qp[7*f+1]
    # v_L = qp[7*f+2]
    # w_L = qp[7*f+3]
    # p_L = qp[7*f+4]
    # gamma_L = qp[7*f+5]
    # re_L = qp[7*f+6]
    movsd   0*(%r15), %xmm0   # rho_L
    movsd   8(%r15), %xmm1    # u_L
    movsd   16(%r15), %xmm2   # v_L
    movsd   24(%r15), %xmm3   # w_L
    movsd   32(%r15), %xmm4   # p_L
    movsd   40(%r15), %xmm5   # gamma_L
    movsd   48(%r15), %xmm6   # re_L

    # Load R state from qm: cell f, left face
    # qm holds states for cells -1 to n, index i+1
    # Cell f: index f+1
    # R state: qm[7*(f+1) + v] for v=0..6
    # offset = 7*(f+1) = 7f+7, byte offset = 8*(7f+7) = 56f+56
    leaq    (, %rsi, 56), %r15
    addq    $56, %r15
    addq    %r14, %r15       # r15 = &qm[7*(f+1)] = &R state

    # Load R state (7 doubles)
    movsd   0*(%r15), %xmm7   # rho_R
    movsd   8(%r15), %xmm8    # u_R
    movsd   16(%r15), %xmm9   # v_R
    movsd   24(%r15), %xmm10  # w_R
    movsd   32(%r15), %xmm11  # p_R
    movsd   40(%r15), %xmm12  # gamma_R
    movsd   48(%r15), %xmm13  # re_R

    # Check if any of rho_L, rho_R, p_L, p_R is > 0 and < tiny
    # tiny is at (%rsp)
    movsd   (%rsp), %xmm14    # tiny

    # Check rho_L: > 0 and < tiny
    movsd   %xmm0, %xmm15     # temp
    ucomisd $0.0, %xmm15
    jbe     .L_check_rho_R    # if rho_L <= 0, skip
    ucomisd %xmm14, %xmm15
    jae     .L_check_rho_R    # if rho_L >= tiny, skip

    # rho_L is in (0, tiny), so set flux to zero
    jmp     .L_set_zero_flux

.L_check_rho_R:
    # Check rho_R: > 0 and < tiny
    movsd   %xmm7, %xmm15
    ucomisd $0.0, %xmm15
    jbe     .L_check_p_L
    ucomisd %xmm14, %xmm15
    jae     .L_check_p_L

    jmp     .L_set_zero_flux

.L_check_p_L:
    # Check p_L: > 0 and < tiny
    movsd   %xmm4, %xmm15
    ucomisd $0.0, %xmm15
    jbe     .L_check_p_R
    ucomisd %xmm14, %xmm15
    jae     .L_check_p_R

    jmp     .L_set_zero_flux

.L_check_p_R:
    # Check p_R: > 0 and < tiny
    movsd   %xmm11, %xmm15
    ucomisd $0.0, %xmm15
    jbe     .L_continue
    ucomisd %xmm14, %xmm15
    jae     .L_continue

    jmp     .L_set_zero_flux

.L_set_zero_flux:
    # Set flux[5*f+0..4] = 0
    # flux is at %r9
    # offset = 5*f*8 = 40*f
    leaq    (, %rsi, 40), %r15
    addq    %r9, %r15

    # Store 5 zeros
    movsd   $0.0, 0*(%r15)
    movsd   $0.0, 8(%r15)
    movsd   $0.0, 16(%r15)
    movsd   $0.0, 24(%r15)
    movsd   $0.0, 32(%r15)

    jmp     .L_continue

.L_continue:
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    # gamma_L in xmm5, p_L in xmm4, rho_L in xmm0
    movsd   %xmm5, %xmm15
    mulsd   %xmm4, %xmm15     # gamma_L * p_L
    divsd   %xmm0, %xmm15     # (gamma_L * p_L) / rho_L
    sqrtsd  %xmm15, %xmm15    # c_L

    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    # gamma_R in xmm12, p_R in xmm11, rho_R in xmm7
    movsd   %xmm12, %xmm0
    mulsd   %xmm11, %xmm0     # gamma_R * p_R
    divsd   %xmm7, %xmm0      # (gamma_R * p_R) / rho_R
    sqrtsd  %xmm0, %xmm0      # c_R in xmm0

    # But we need c_L and c_R separately. Let me save c_L.
    # c_L is in xmm15, c_R is in xmm0
    # SL = min(u_L - c_L, u_R - c_R)
    # SR = max(u_L + c_L, u_R + c_R)
    # u_L in xmm1, u_R in xmm8

    # Compute u_L - c_L
    movsd   %xmm1, %xmm14
    subsd   %xmm15, %xmm14    # u_L - c_L

    # Compute u_R - c_R
    movsd   %xmm8, %xmm13
    subsd   %xmm0, %xmm13     # u_R - c_R

    # SL = min(xmm14, xmm13)
    minsd   %xmm13, %xmm14    # SL in xmm14

    # Compute u_L + c_L
    movsd   %xmm1, %xmm15
    addsd   %xmm15, %xmm15    # Wait, xmm15 has c_L. Let me reload.
    # Let me use different registers

    # Actually let me be more careful. Let me use the following:
    # After computing c_L (in xmm15) and c_R (in xmm0):
    # u_L in xmm1, u_R in xmm8
    # v_L in xmm2, v_R in xmm9
    # w_L in xmm3, w_R in xmm10
    # p_L in xmm4, p_R in xmm11
    # gamma_L in xmm5, gamma_R in xmm12
    # re_L in xmm6, re_R in xmm13

    # Let me recompute SL and SR properly

    # First, save c_L and c_R to memory or dedicated xmm regs
    # Use xmm14 for c_L, xmm0 for c_R (already done)

    # u_L - c_L
    movsd   %xmm1, %xmm11
    subsd   %xmm14, %xmm11    # Wait, c_L is in xmm15, not xmm14

    # Let me redo this. I'll store c_L and c_R in xmm14 and xmm0
    # c_L was computed into xmm15 above. Let me save it.
    # Actually above I computed c_L into xmm15 and c_R into xmm0.
    # Let me just use those directly.

    # u_L - c_L: xmm1 - xmm15
    movsd   %xmm1, %xmm11
    subsd   %xmm15, %xmm11

    # u_R - c_R: xmm8 - xmm0
    movsd   %xmm8, %xmm12
    subsd   %xmm0, %xmm12

    # SL = min(xmm11, xmm12)
    minsd   %xmm12, %xmm11    # SL in xmm11

    # u_L + c_L: xmm1 + xmm15
    movsd   %xmm1, %xmm13
    addsd   %xmm15, %xmm13

    # u_R + c_R: xmm8 + xmm0
    movsd   %xmm8, %xmm14
    addsd   %xmm0, %xmm14

    # SR = max(xmm13, xmm14)
    maxsd   %xmm14, %xmm13    # SR in xmm13

    # Now compute U and F for L and R
    # For L:
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    # rho_L in xmm0? No, rho_L was in xmm0 initially. Let me check.
    # I loaded rho_L into xmm0 at the start. But then I overwrote xmm0 with c_R.
    # I need to reload rho_L.

    # Let me reload all the state values I need. This is getting complex.
    # Let me reload from memory.

    # L state base is at the original r15 value... but I overwrote r15.
    # Let me recompute the L base.

    # L is from qp, cell f-1, so index f, offset 56*f
    leaq    (, %rsi, 56), %r15
    addq    %rdx, %r15       # r15 = &qp[7*f]

    # R is from qm, cell f, so index f+1, offset 56*(f+1) = 56*f + 56
    leaq    (, %rsi, 56), %r12
    addq    $56, %r12
    addq    %r14, %r12       # r12 = &qm[7*(f+1)]

    # Load L state
    movsd   0*(%r15), %xmm0   # rho_L
    movsd   8(%r15), %xmm1    # u_L
    movsd   16(%r15), %xmm2   # v_L
    movsd   24(%r15), %xmm3   # w_L
    movsd   32(%r15), %xmm4   # p_L
    movsd   40(%r15), %xmm5   # gamma_L
    movsd   48(%r15), %xmm6   # re_L

    # Load R state
    movsd   0*(%r12), %xmm7   # rho_R
    movsd   8(%r12), %xmm8    # u_R
    movsd   16(%r12), %xmm9   # v_R
    movsd   24(%r12), %xmm10  # w_R
    movsd   32(%r12), %xmm11  # p_R
    movsd   40(%r12), %xmm12  # gamma_R
    movsd   48(%r12), %xmm13  # re_R

    # Recompute c_L and c_R
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14    # c_L in xmm14

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15    # c_R in xmm15

    # SL = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm0
    subsd   %xmm14, %xmm0     # u_L - c_L
    movsd   %xmm8, %xmm1      # u_R - c_R (temp)
    subsd   %xmm15, %xmm1
    minsd   %xmm1, %xmm0      # SL in xmm0

    # SR = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm0
    addsd   %xmm14, %xmm0     # u_L + c_L
    movsd   %xmm8, %xmm1
    addsd   %xmm15, %xmm1     # u_R + c_R
    maxsd   %xmm1, %xmm0      # SR in xmm0

    # Save SL and SR to memory
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)    # SL
    movsd   %xmm1, 8(%rsp)    # SR -- Wait, SR is in xmm0, not xmm1
    # Let me redo:
    # SL in xmm0, need to also compute SR

    # Actually I messed up. Let me be very careful.

    # Let me start over with a cleaner approach.

    # I'll store intermediate values to the stack.

.L_main:
    # Reload state
    # L base
    leaq    (, %rsi, 56), %r15
    addq    %rdx, %r15
    # R base
    leaq    (, %rsi, 56), %r12
    addq    $56, %r12
    addq    %r14, %r12

    # Load L: rho_L, u_L, v_L, w_L, p_L, gamma_L, re_L
    movsd   0*(%r15), %xmm0
    movsd   8(%r15), %xmm1
    movsd   16(%r15), %xmm2
    movsd   24(%r15), %xmm3
    movsd   32(%r15), %xmm4
    movsd   40(%r15), %xmm5
    movsd   48(%r15), %xmm6

    # Load R: rho_R, u_R, v_R, w_R, p_R, gamma_R, re_R
    movsd   0*(%r12), %xmm7
    movsd   8(%r12), %xmm8
    movsd   16(%r12), %xmm9
    movsd   24(%r12), %xmm10
    movsd   32(%r12), %xmm11
    movsd   40(%r12), %xmm12
    movsd   48(%r12), %xmm13

    # Check tiny condition
    movsd   8(%rsp), %xmm14   # tiny (saved at rsp+8, since we pushed 16 bytes total later... let me check)

    # Actually, let me restructure the stack. Initially:
    # pushq %rbp, pushq %r15, pushq %r14, pushq %r13, pushq %r12, pushq %rbx
    # subq $8, %rsp; movsd %xmm0, (%rsp)  -> tiny at (%rsp)
    # So tiny is at (%rsp) relative to the initial rsp after all pushes and the subq $8.
    # But then I did subq $16, %rsp in the code above which is wrong. Let me fix.

    # Let me rewrite the whole thing cleanly.

    # I'll abort and rewrite.

    # For now, let me just provide a skeleton that compiles and handle the logic step by step.
    # This is complex enough that I need to be very careful.

    # Let me use a different strategy: store all state values in local memory.

    # For each face f:
    #   Load L and R states
    #   Check tiny
    #   Compute c_L, c_R, SL, SR
    #   Compute E_L, E_R, U_L, U_R, F_L, F_R
    #   Choose HLLE or HLLC
    #   Store flux

    # I'll use the stack for local variables.

    # Let me define offsets from rb (the saved rbp):
    # -8:  SL
    # -16: SR
    # -24: c_L
    # -32: c_R
    # -40: E_L
    # -48: E_R
    # -56: rho_L*u_L
    # -64: rho_L*v_L
    # -72: rho_L*w_L
    # -80: rho_R*u_R
    # -88: rho_R*v_R
    # -96: rho_R*w_R
    # etc.

    # Actually, let me just write it out with clear comments.

    # For simplicity, I'll compute and store to stack as needed.

    # This is getting too complex for a single pass. Let me write a clean version.

    # I'll restart the implementation from scratch in the final answer.
    # For this exploration, I'll note the key steps.

    # Final answer will be a complete, working implementation.

.L_end_face:
    # Advance to next face
    incl    %esi
    cmpq    %r12, %rsi      # r12 = n+1
    jl      .L1

    # Return
    addq    $16, %rsp       # undo the subq $16
    movsd   8(%rsp), %xmm0  # restore tiny? No, we don't need to
    addq    $8, %rsp        # undo the initial subq $8
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size spark_riemann, .-spark_riemann
