# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# Register usage (System V):
#   rdi = n
#   rsi = qm
#   rdx = qp
#   rcx = shock
#   r8  = hybrid
#   xmm0 = tiny
#   r9  = flux

.text
.globl spark_riemann
spark_riemann:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    pushq   %rcx
    # Save xmm0 (tiny) since we will use it heavily
    movsd   %xmm0, (%rsp)

    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9 = flux
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = qm
    movq    %rdx, %r13      # r13 = qp
    movq    %rcx, %r14      # r14 = shock
    movq    %r8,  %r15      # r15 = hybrid
    movq    %r9,  %rax      # rax = flux

    # tiny is at (%rsp)
    # We will loop f = 0 to n (n+1 iterations)
    # Use a counter starting at 0, going up to n

    xorq    %rcx, %rcx      # f = 0

.loop_top:
    # Check if f > n
    cmpq    %rbx, %rcx
    jg      .done

    # Load states for face f:
    # L = qp of cell f-1: qp[7*((f-1)+1) + v] = qp[7*f + v]
    # R = qm of cell f:   qm[7*(f+1) + v]     = qm[7*f + 7 + v]
    #
    # For side L (left, from qp):
    #   rho_L = qp[7*f]
    #   u_L   = qp[7*f + 1]
    #   v_L   = qp[7*f + 2]
    #   w_L   = qp[7*f + 3]
    #   p_L   = qp[7*f + 4]
    #   gamma_L = qp[7*f + 5]
    #   re_L  = qp[7*f + 6]
    #
    # For side R (right, from qm):
    #   rho_R = qm[7*f + 7]
    #   u_R   = qm[7*f + 8]
    #   v_R   = qm[7*f + 9]
    #   w_R   = qm[7*f + 10]
    #   p_R   = qm[7*f + 11]
    #   gamma_R = qm[7*f + 12]
    #   re_R  = qm[7*f + 13]

    # Compute base pointers
    # qp_base = r13 + 7*f
    # qm_base = r12 + 7*f + 7

    leaq    7(%rcx), %rdi
    imulq   $7, %rdi, %rdi   # rdi = 7*(f+1) but we need 7*f for qp and 7*f+7 for qm
    # Actually let me recompute:
    # We want qp offset = 7*f, qm offset = 7*f + 7
    movq    %rcx, %rdi
    imulq   $7, %rdi, %rdi   # rdi = 7*f

    # qp pointers
    movq    %r13, %rsi
    leaq    (%rsi, %rdi), %rsi   # rsi = qp + 7*f

    # qm pointers
    movq    %r12, %rdx
    leaq    7(%rdx, %rdi), %rdx  # rdx = qm + 7*f + 7

    # Load L values into xmm registers
    movsd   (%rsi),          %xmm0   # rho_L
    movsd   8(%rsi),         %xmm1   # u_L
    movsd   16(%rsi),        %xmm2   # v_L
    movsd   24(%rsi),        %xmm3   # w_L
    movsd   32(%rsi),        %xmm4   # p_L
    movsd   40(%rsi),        %xmm5   # gamma_L
    movsd   48(%rsi),        %xmm6   # re_L

    # Load R values
    movsd   (%rdx),          %xmm7   # rho_R
    movsd   8(%rdx),         %xmm8   # u_R
    movsd   16(%rdx),        %xmm9   # v_R
    movsd   24(%rdx),        %xmm10  # w_R
    movsd   32(%rdx),        %xmm11  # p_R
    movsd   40(%rdx),        %xmm12  # gamma_R
    movsd   48(%rdx),        %xmm13  # re_R

    # Check tiny condition: if any of rho_L, rho_R, p_L, p_R is > 0 and < tiny
    # tiny is at (%rsp)
    movsd   (%rsp),          %xmm14  # tiny

    # Check rho_L
    movsd   %xmm0, %xmm15
    # Check if rho_L > 0
    ucomisd $0.0, %xmm15
    ja      .check_p_l
    # rho_L <= 0, not in (0, tiny), check next
    jmp     .check_rho_r
.check_p_l:
    # rho_L > 0, check if rho_L < tiny
    ucomisd %xmm14, %xmm15
    jb      .set_zero_flux
    # rho_L >= tiny, ok

.check_rho_r:
    # Check rho_R
    movsd   %xmm7, %xmm15
    ucomisd $0.0, %xmm15
    ja      .check_p_r
    jmp     .check_p_l2
.check_p_r:
    ucomisd %xmm14, %xmm15
    jb      .set_zero_flux

.check_p_l2:
    # Check p_L
    movsd   %xmm4, %xmm15
    ucomisd $0.0, %xmm15
    ja      .check_p_p
    jmp     .check_p_r2
.check_p_p:
    ucomisd %xmm14, %xmm15
    jb      .set_zero_flux

.check_p_r2:
    # Check p_R
    movsd   %xmm11, %xmm15
    ucomisd $0.0, %xmm15
    ja      .check_p_rp
    jmp     .compute_c
.check_p_rp:
    ucomisd %xmm14, %xmm15
    jb      .set_zero_flux

.compute_c:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    # c_R = sqrt(gamma_R * p_R / rho_R)
    #
    # gamma_L * p_L
    mulsd   %xmm4,  %xmm5     # gamma_L * p_L
    divsd   %xmm0,  %xmm5     # (gamma_L * p_L) / rho_L
    sqrtsd  %xmm5,  %xmm5     # c_L

    # gamma_R * p_R
    mulsd   %xmm11, %xmm12    # gamma_R * p_R
    divsd   %xmm7,  %xmm12    # (gamma_R * p_R) / rho_R
    sqrtsd  %xmm12, %xmm12    # c_R

    # SL = min(u_L - c_L, u_R - c_R)
    # SR = max(u_L + c_L, u_R + c_R)
    #
    # u_L - c_L
    subsd   %xmm5,  %xmm1     # u_L - c_L  (in xmm1)
    # u_R - c_R
    subsd   %xmm12, %xmm8     # u_R - c_R  (in xmm8)
    # SL = min of these
    minsd   %xmm8,  %xmm1     # xmm1 = min(u_L-c_L, u_R-c_R) = SL

    # u_L + c_L
    movsd   %xmm0,  %xmm15    # temp: rho_L (we'll need later, but let's save)
    # Actually let me reorganize. Let me keep SL in xmm1.
    # For SR: u_L + c_L and u_R + c_R
    # We need u_L and c_L, u_R and c_R again
    # Let me reload or keep them. I'll recompute:
    # Actually I still have the original values? No, I modified xmm1 (u_L) and xmm8 (u_R).
    # Let me reload u_L and u_R from memory, or better, save them first.
    # This is getting messy. Let me restart with a cleaner register plan.

    # Let me undo and redo this section more carefully.
    # I'll reload the needed values.

    # For SL: min(u_L - c_L, u_R - c_R)
    # For SR: max(u_L + c_L, u_R + c_R)
    #
    # I have c_L in xmm5, c_R in xmm12.
    # I need u_L and u_R. Let me reload them.

    movsd   8(%rsi),  %xmm16  # u_L (reload)
    movsd   8(%rdx),  %xmm17  # u_R (reload)

    # u_L - c_L
    subsd   %xmm5,  %xmm16    # u_L - c_L
    # u_R - c_R
    subsd   %xmm12, %xmm17    # u_R - c_R
    # SL = min
    minsd   %xmm17, %xmm16    # xmm16 = SL

    # u_L + c_L
    movsd   8(%rsi),  %xmm1   # u_L
    addsd   %xmm5,  %xmm1     # u_L + c_L
    # u_R + c_R
    movsd   8(%rdx),  %xmm2   # u_R
    addsd   %xmm12, %xmm2     # u_R + c_R
    # SR = max
    maxsd   %xmm1,  %xmm2     # xmm2 = SR

    # Now compute E_L, U_L, F_L and E_R, U_R, F_R
    #
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # F_L = (rho_L*u_L, rho_L*u_L*u_L + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    #
    # Similarly for R.

    # Let me save key values in memory to avoid register pressure.
    # I'll use the stack to save intermediate results.

    # Actually, let me just proceed with the computation and use the stack for storing
    # the final flux values and intermediate results as needed.

    # Compute kinetic energy term for L: 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2)
    # u_L^2 + v_L^2 + w_L^2
    movsd   8(%rsi),  %xmm1   # u_L
    mulsd   %xmm1,  %xmm1     # u_L^2
    movsd   16(%rsi), %xmm2   # v_L
    mulsd   %xmm2,  %xmm2     # v_L^2
    addsd   %xmm2,  %xmm1     # u_L^2 + v_L^2
    movsd   24(%rsi), %xmm3   # w_L
    mulsd   %xmm3,  %xmm3     # w_L^2
    addsd   %xmm3,  %xmm1     # u_L^2 + v_L^2 + w_L^2

    # 0.5 * rho_L * (kinetic term)
    movsd   (%rsi),   %xmm4   # rho_L
    mulsd   %xmm1,  %xmm4     # rho_L * (u_L^2 + v_L^2 + w_L^2)
    # Multiply by 0.5
    movsd   $0.5,    %xmm1
    mulsd   %xmm1,  %xmm4     # 0.5 * rho_L * (...)

    # E_L = that + re_L
    movsd   48(%rsi), %xmm5   # re_L
    addsd   %xmm5,  %xmm4     # E_L in xmm4

    # Save E_L to stack
    movsd   %xmm4,  -16(%rsp)

    # Now compute U_L components and F_L components.
    # U_L[0] = rho_L
    # U_L[1] = rho_L * u_L
    # U_L[2] = rho_L * v_L
    # U_L[3] = rho_L * w_L
    # U_L[4] = E_L
    #
    # F_L[0] = rho_L * u_L
    # F_L[1] = rho_L * u_L^2 + p_L
    # F_L[2] = rho_L * u_L * v_L
    # F_L[3] = rho_L * u_L * w_L
    # F_L[4] = (E_L + p_L) * u_L

    # Let me save all needed values to the stack for clarity.
    # Stack layout (relative to rsp):
    #   rsp+0:  tiny (saved at entry)
    #   rsp-8:  (padding)
    #   rsp-16: E_L
    #   rsp-24: E_R
    #   rsp-32: U_L[0..4] (5 doubles = 40 bytes) -> rsp-32 to rsp-72
    #   rsp-72: F_L[0..4] (5 doubles = 40 bytes) -> rsp-72 to rsp-112
    #   rsp-112: U_R[0..4] -> rsp-112 to rsp-152
    #   rsp-152: F_R[0..4] -> rsp-152 to rsp-192

    # Actually, let me just compute and store directly to stack, then use for HLLE/HLLC.

    # Let me define stack offsets:
    # We already have -16(%rsp) for E_L
    # Let me allocate more space. I'll use a different approach - compute and store to a stack-allocated area.

    # For now, let me just compute the flux and write it directly, handling both HLLE and HLLC.
    # This is complex, so let me be systematic.

    # I'll save all state variables to the stack for easier access.

    # Let me push more space and use fixed offsets.

    # Actually, given the complexity, let me just compute everything step by step
    # and store intermediate results on the stack.

    # Define stack offsets (negative from rsp):
    # +0:  tiny
    # -8:  (unused/padding)
    # -16: E_L
    # -24: E_R
    # -32: rho_L
    # -40: u_L
    # -48: v_L
    # -56: w_L
    # -64: p_L
    # -72: rho_R
    # -80: u_R
    # -88: v_R
    # -96: w_R
    # -104: p_R
    # -112: c_L
    # -120: c_R
    # -128: SL
    # -136: SR
    # -144: U_L[0]
    # -152: U_L[1]
    # -160: U_L[2]
    # -168: U_L[3]
    # -176: U_L[4]
    # -184: F_L[0]
    # -192: F_L[1]
    # -200: F_L[2]
    # -208: F_L[3]
    # -216: F_L[4]
    # -224: U_R[0]
    # -232: U_R[1]
    # -240: U_R[2]
    # -248: U_R[3]
    # -256: U_R[4]
    # -264: F_R[0]
    # -272: F_R[1]
    # -280: F_R[2]
    # -288: F_R[3]
    # -296: F_R[4]

    # Save all state to stack
    # rho_L
    movsd   (%rsi),   %xmm15
    movsd   %xmm15, -32(%rsp)
    # u_L
    movsd   8(%rsi),  %xmm15
    movsd   %xmm15, -40(%rsp)
    # v_L
    movsd   16(%rsi), %xmm15
    movsd   %xmm15, -48(%rsp)
    # w_L
    movsd   24(%rsi), %xmm15
    movsd   %xmm15, -56(%rsp)
    # p_L
    movsd   32(%rsi), %xmm15
    movsd   %xmm15, -64(%rsp)
    # rho_R
    movsd   (%rdx),   %xmm15
    movsd   %xmm15, -72(%rsp)
    # u_R
    movsd   8(%rdx),  %xmm15
    movsd   %xmm15, -80(%rsp)
    # v_R
    movsd   16(%rdx), %xmm15
    movsd   %xmm15, -88(%rsp)
    # w_R
    movsd   24(%rdx), %xmm15
    movsd   %xmm15, -96(%rsp)
    # p_R
    movsd   32(%rdx), %xmm15
    movsd   %xmm15, -104(%rsp)

    # c_L and c_R are in xmm5 and xmm12
    movsd   %xmm5,  -112(%rsp)   # c_L
    movsd   %xmm12, -120(%rsp)   # c_R
    # SL in xmm16, SR in xmm2
    movsd   %xmm16, -128(%rsp)   # SL
    movsd   %xmm2,  -136(%rsp)   # SR

    # E_L is at -16(%rsp)
    # Compute E_R
    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd   -72(%rsp), %xmm1     # rho_R
    movsd   -80(%rsp), %xmm2     # u_R
    mulsd   %xmm2,  %xmm2        # u_R^2
    movsd   -88(%rsp), %xmm3     # v_R
    mulsd   %xmm3,  %xmm3        # v_R^2
    addsd   %xmm3,  %xmm2        # u_R^2 + v_R^2
    movsd   -96(%rsp), %xmm4     # w_R
    mulsd   %xmm4,  %xmm4        # w_R^2
    addsd   %xmm4,  %xmm2        # u_R^2 + v_R^2 + w_R^2
    mulsd   %xmm1,  %xmm2        # rho_R * (...)
    movsd   $0.5,    %xmm3
    mulsd   %xmm3,  %xmm2        # 0.5 * rho_R * (...)
    movsd   48(%rdx), %xmm4      # re_R
    addsd   %xmm4,  %xmm2        # E_R
    movsd   %xmm2,  -24(%rsp)    # E_R

    # Compute U_L
    # U_L[0] = rho_L
    movsd   -32(%rsp), %xmm15
    movsd   %xmm15, -144(%rsp)
    # U_L[1] = rho_L * u_L
    movsd   -32(%rsp), %xmm1
    movsd   -40(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -152(%rsp)
    # U_L[2] = rho_L * v_L
    movsd   -32(%rsp), %xmm1
    movsd   -48(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -160(%rsp)
    # U_L[3] = rho_L * w_L
    movsd   -32(%rsp), %xmm1
    movsd   -56(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -168(%rsp)
    # U_L[4] = E_L
    movsd   -16(%rsp), %xmm15
    movsd   %xmm15, -176(%rsp)

    # Compute F_L
    # F_L[0] = rho_L * u_L (same as U_L[1])
    movsd   -152(%rsp), %xmm15
    movsd   %xmm15, -184(%rsp)
    # F_L[1] = rho_L * u_L^2 + p_L
    movsd   -32(%rsp), %xmm1
    movsd   -40(%rsp), %xmm2
    mulsd   %xmm2,  %xmm2        # u_L^2
    mulsd   %xmm1,  %xmm2        # rho_L * u_L^2
    movsd   -64(%rsp), %xmm3     # p_L
    addsd   %xmm3,  %xmm2        # + p_L
    movsd   %xmm2, -192(%rsp)
    # F_L[2] = rho_L * u_L * v_L
    movsd   -152(%rsp), %xmm1    # rho_L * u_L
    movsd   -48(%rsp), %xmm2     # v_L
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -200(%rsp)
    # F_L[3] = rho_L * u_L * w_L
    movsd   -152(%rsp), %xmm1    # rho_L * u_L
    movsd   -56(%rsp), %xmm2     # w_L
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -208(%rsp)
    # F_L[4] = (E_L + p_L) * u_L
    movsd   -16(%rsp), %xmm1     # E_L
    movsd   -64(%rsp), %xmm2     # p_L
    addsd   %xmm2,  %xmm1        # E_L + p_L
    movsd   -40(%rsp), %xmm3     # u_L
    mulsd   %xmm3,  %xmm1
    movsd   %xmm1, -216(%rsp)

    # Compute U_R
    # U_R[0] = rho_R
    movsd   -72(%rsp), %xmm15
    movsd   %xmm15, -224(%rsp)
    # U_R[1] = rho_R * u_R
    movsd   -72(%rsp), %xmm1
    movsd   -80(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -232(%rsp)
    # U_R[2] = rho_R * v_R
    movsd   -72(%rsp), %xmm1
    movsd   -88(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -240(%rsp)
    # U_R[3] = rho_R * w_R
    movsd   -72(%rsp), %xmm1
    movsd   -96(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -248(%rsp)
    # U_R[4] = E_R
    movsd   -24(%rsp), %xmm15
    movsd   %xmm15, -256(%rsp)

    # Compute F_R
    # F_R[0] = rho_R * u_R (same as U_R[1])
    movsd   -232(%rsp), %xmm15
    movsd   %xmm15, -264(%rsp)
    # F_R[1] = rho_R * u_R^2 + p_R
    movsd   -72(%rsp), %xmm1
    movsd   -80(%rsp), %xmm2
    mulsd   %xmm2,  %xmm2        # u_R^2
    mulsd   %xmm1,  %xmm2        # rho_R * u_R^2
    movsd   -104(%rsp), %xmm3    # p_R
    addsd   %xmm3,  %xmm2        # + p_R
    movsd   %xmm2, -272(%rsp)
    # F_R[2] = rho_R * u_R * v_R
    movsd   -232(%rsp), %xmm1    # rho_R * u_R
    movsd   -88(%rsp), %xmm2     # v_R
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -280(%rsp)
    # F_R[3] = rho_R * u_R * w_R
    movsd   -232(%rsp), %xmm1    # rho_R * u_R
    movsd   -96(%rsp), %xmm2     # w_R
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -288(%rsp)
    # F_R[4] = (E_R + p_R) * u_R
    movsd   -24(%rsp), %xmm1     # E_R
    movsd   -104(%rsp), %xmm2    # p_R
    addsd   %xmm2,  %xmm1        # E_R + p_R
    movsd   -80(%rsp), %xmm3     # u_R
    mulsd   %xmm3,  %xmm1
    movsd   %xmm1, -296(%rsp)

    # Now determine HLLE or HLLC
    # Check hybrid and shock conditions
    testq   %r15, %r15          # hybrid != 0?
    je      .hllc               # if hybrid == 0, go to HLLC

    # hybrid != 0, check shock
    # shock[f-1] and shock[f]
    # shock array is at r14, indexed by i+1 for cell i
    # For face f, left cell is f-1, right cell is f
    # shock[left cell] = shock[(f-1)+1] = shock[f]
    # shock[right cell] = shock[f+1]
    # shock is long (8 bytes)

    # shock[f] is at r14 + 8*f
    # shock[f+1] is at r14 + 8*(f+1)
    movq    %rcx, %rdi
    imulq   $8, %rdi, %rdi      # rdi = 8*f
    addq    %r14, %rdi          # rdi = shock + 8*f

    # Check shock[f] (for cell f-1)
    movq    (%rdi), %rdi
    testq   %rdi, %rdi
    jne     .hlle

    # Check shock[f+1] (for cell f)
    movq    8(%rdi), %rdi
    testq   %rdi, %rdi
    je      .hllc
    jmp     .hlle

.hlle:
    # HLLE scheme
    # if SL > 0: F = F_L
    # else if SR < 0: F = F_R
    # else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)

    movsd   -128(%rsp), %xmm1   # SL
    # Check SL > 0
    ucomisd $0.0, %xmm1
    ja      .hlle_fl

    # Check SR < 0
    movsd   -136(%rsp), %xmm1   # SR
    ucomisd $0.0, %xmm1
    jb      .hlle_fr

    # SL <= 0 and SR >= 0, compute mixed flux
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    #
    # Let's compute component by component.
    # For each component v:
    # F[v] = (SR*F_L[v] - SL*F_R[v] + SR*SL*(U_R[v] - U_L[v])) / (SR - SL)

    # Denominator: SR - SL
    movsd   -136(%rsp), %xmm1   # SR
    movsd   -128(%rsp), %xmm2   # SL
    subsd   %xmm2,  %xmm1       # SR - SL

    # Save denominator
    movsd   %xmm1, -304(%rsp)

    # SR*SL
    movsd   -136(%rsp), %xmm2   # SR
    movsd   -128(%rsp), %xmm3   # SL
    mulsd   %xmm3,  %xmm2       # SR*SL
    movsd   %xmm2, -312(%rsp)

    # Now for each component v=0..4:
    # numerator = SR*F_L[v] - SL*F_R[v] + (SR*SL)*(U_R[v] - U_L[v])

    # Component 0 (mass)
    movsd   -136(%rsp), %xmm1   # SR
    movsd   -184(%rsp), %xmm2   # F_L[0]
    mulsd   %xmm2,  %xmm1       # SR*F_L[0]
    movsd   -128(%rsp), %xmm3   # SL
    movsd   -264(%rsp), %xmm4   # F_R[0]
    mulsd   %xmm4,  %xmm3       # SL*F_R[0]
    subsd   %xmm3,  %xmm1       # SR*F_L[0] - SL*F_R[0]
    movsd   -224(%rsp), %xmm3   # U_R[0]
    movsd   -144(%rsp), %xmm4   # U_L[0]
    subsd   %xmm4,  %xmm3       # U_R[0] - U_L[0]
    movsd   -312(%rsp), %xmm4   # SR*SL
    mulsd   %xmm3,  %xmm4       # (SR*SL)*(U_R[0]-U_L[0])
    addsd   %xmm4,  %xmm1       # numerator
    # Divide by (SR-SL)
    movsd   -304(%rsp), %xmm3
    divsd   %xmm3,  %xmm1
    # Store to flux[5*f + 0]
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   %xmm1, (%rdi)

    # Component 1 (x-momentum)
    movsd   -136(%rsp), %xmm1   # SR
    movsd   -192(%rsp), %xmm2   # F_L[1]
    mulsd   %xmm2,  %xmm1
    movsd   -128(%rsp), %xmm3
    movsd   -272(%rsp), %xmm4
    mulsd   %xmm4,  %xmm3
    subsd   %xmm3,  %xmm1
    movsd   -232(%rsp), %xmm3   # U_R[1]
    movsd   -152(%rsp), %xmm4   # U_L[1]
    subsd   %xmm4,  %xmm3
    movsd   -312(%rsp), %xmm4
    mulsd   %xmm3,  %xmm4
    addsd   %xmm4,  %xmm1
    movsd   -304(%rsp), %xmm3
    divsd   %xmm3,  %xmm1
    movsd   %xmm1, 8(%rdi)

    # Component 2 (y-momentum)
    movsd   -136(%rsp), %xmm1
    movsd   -200(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -128(%rsp), %xmm3
    movsd   -280(%rsp), %xmm4
    mulsd   %xmm4,  %xmm3
    subsd   %xmm3,  %xmm1
    movsd   -240(%rsp), %xmm3
    movsd   -160(%rsp), %xmm4
    subsd   %xmm4,  %xmm3
    movsd   -312(%rsp), %xmm4
    mulsd   %xmm3,  %xmm4
    addsd   %xmm4,  %xmm1
    movsd   -304(%rsp), %xmm3
    divsd   %xmm3,  %xmm1
    movsd   %xmm1, 16(%rdi)

    # Component 3 (z-momentum)
    movsd   -136(%rsp), %xmm1
    movsd   -208(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -128(%rsp), %xmm3
    movsd   -288(%rsp), %xmm4
    mulsd   %xmm4,  %xmm3
    subsd   %xmm3,  %xmm1
    movsd   -248(%rsp), %xmm3
    movsd   -168(%rsp), %xmm4
    subsd   %xmm4,  %xmm3
    movsd   -312(%rsp), %xmm4
    mulsd   %xmm3,  %xmm4
    addsd   %xmm4,  %xmm1
    movsd   -304(%rsp), %xmm3
    divsd   %xmm3,  %xmm1
    movsd   %xmm1, 24(%rdi)

    # Component 4 (energy)
    movsd   -136(%rsp), %xmm1
    movsd   -216(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -128(%rsp), %xmm3
    movsd   -296(%rsp), %xmm4
    mulsd   %xmm4,  %xmm3
    subsd   %xmm3,  %xmm1
    movsd   -256(%rsp), %xmm3
    movsd   -176(%rsp), %xmm4
    subsd   %xmm4,  %xmm3
    movsd   -312(%rsp), %xmm4
    mulsd   %xmm3,  %xmm4
    addsd   %xmm4,  %xmm1
    movsd   -304(%rsp), %xmm3
    divsd   %xmm3,  %xmm1
    movsd   %xmm1, 32(%rdi)

    jmp     .next_face

.hlle_fl:
    # F = F_L
    # flux[5*f + v] = F_L[v]
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   -184(%rsp), %xmm1
    movsd   %xmm1, (%rdi)
    movsd   -192(%rsp), %xmm1
    movsd   %xmm1, 8(%rdi)
    movsd   -200(%rsp), %xmm1
    movsd   %xmm1, 16(%rdi)
    movsd   -208(%rsp), %xmm1
    movsd   %xmm1, 24(%rdi)
    movsd   -216(%rsp), %xmm1
    movsd   %xmm1, 32(%rdi)
    jmp     .next_face

.hlle_fr:
    # F = F_R
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   -264(%rsp), %xmm1
    movsd   %xmm1, (%rdi)
    movsd   -272(%rsp), %xmm1
    movsd   %xmm1, 8(%rdi)
    movsd   -280(%rsp), %xmm1
    movsd   %xmm1, 16(%rdi)
    movsd   -288(%rsp), %xmm1
    movsd   %xmm1, 24(%rdi)
    movsd   -296(%rsp), %xmm1
    movsd   %xmm1, 32(%rdi)
    jmp     .next_face

.hllc:
    # HLLC scheme
    # if SL >= 0: F = F_L
    # else:
    #   compute qs, ps, then determine K and S, etc.

    movsd   -128(%rsp), %xmm1   # SL
    # Check SL >= 0
    ucomisd $0.0, %xmm1
    jae     .hllc_fl

    # SL < 0, compute HLLC
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) /
    #      (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    #
    # Let's compute numerator and denominator.
    #
    # rho_R*u_R = U_R[1]
    # SR - u_R
    # rho_L*u_L = U_L[1]
    # SL - u_L
    # p_L, p_R

    movsd   -136(%rsp), %xmm1   # SR
    movsd   -80(%rsp),  %xmm2   # u_R
    subsd   %xmm2,  %xmm1       # SR - u_R
    movsd   -232(%rsp), %xmm3   # U_R[1] = rho_R*u_R
    mulsd   %xmm1,  %xmm3       # rho_R*u_R*(SR-u_R)

    movsd   -128(%rsp), %xmm1   # SL
    movsd   -40(%rsp),  %xmm2   # u_L
    subsd   %xmm2,  %xmm1       # SL - u_L
    movsd   -152(%rsp), %xmm3   # U_L[1] = rho_L*u_L
    mulsd   %xmm1,  %xmm3       # rho_L*u_L*(SL-u_L)

    # numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R
    movsd   %xmm3,  -320(%rsp)  # save rho_L*u_L*(SL-u_L)
    movsd   -320(%rsp), %xmm1
    movsd   -64(%rsp),  %xmm2   # p_L
    addsd   %xmm2,  %xmm1       # ... + p_L
    movsd   -104(%rsp), %xmm2   # p_R
    subsd   %xmm2,  %xmm1       # ... - p_R
    movsd   %xmm1,  -328(%rsp)  # save numerator

    # denominator = rho_R*(SR-u_R) - rho_L*(SL-u_L)
    movsd   -136(%rsp), %xmm1   # SR
    movsd   -80(%rsp),  %xmm2   # u_R
    subsd   %xmm2,  %xmm1       # SR - u_R
    movsd   -72(%rsp),  %xmm3   # rho_R
    mulsd   %xmm1,  %xmm3       # rho_R*(SR-u_R)

    movsd   -128(%rsp), %xmm1   # SL
    movsd   -40(%rsp),  %xmm2   # u_L
    subsd   %xmm2,  %xmm1       # SL - u_L
    movsd   -32(%rsp),  %xmm3   # rho_L
    mulsd   %xmm1,  %xmm3       # rho_L*(SL-u_L)

    movsd   %xmm3,  -336(%rsp)  # save rho_L*(SL-u_L)
    movsd   -336(%rsp), %xmm1
    subsd   %xmm1,  %xmm3       # denom = rho_R*(SR-u_R) - rho_L*(SL-u_L)
    movsd   %xmm3,  -344(%rsp)  # save denominator

    # qs = numerator / denominator
    movsd   -328(%rsp), %xmm1   # numerator
    movsd   -344(%rsp), %xmm2   # denominator
    divsd   %xmm2,  %xmm1       # qs
    movsd   %xmm1,  -352(%rsp)  # save qs

    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd   -336(%rsp), %xmm1   # rho_L*(SL-u_L)
    movsd   -352(%rsp), %xmm2   # qs
    movsd   -40(%rsp),  %xmm3   # u_L
    subsd   %xmm3,  %xmm2       # qs - u_L
    mulsd   %xmm2,  %xmm1       # rho_L*(SL-u_L)*(qs-u_L)
    movsd   -64(%rsp),  %xmm2   # p_L
    addsd   %xmm2,  %xmm1       # + p_L
    movsd   %xmm1,  -360(%rsp)  # save ps

    # Now check qs >= 0
    movsd   -352(%rsp), %xmm1   # qs
    ucomisd $0.0, %xmm1
    jae     .hllc_kl

    # Check SR >= 0
    movsd   -136(%rsp), %xmm1   # SR
    ucomisd $0.0, %xmm1
    jae     .hllc_kr

    # Otherwise, F = F_R
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   -264(%rsp), %xmm1
    movsd   %xmm1, (%rdi)
    movsd   -272(%rsp), %xmm1
    movsd   %xmm1, 8(%rdi)
    movsd   -280(%rsp), %xmm1
    movsd   %xmm1, 16(%rdi)
    movsd   -288(%rsp), %xmm1
    movsd   %xmm1, 24(%rdi)
    movsd   -296(%rsp), %xmm1
    movsd   %xmm1, 32(%rdi)
    jmp     .next_face

.hllc_kl:
    # K = L, S = SL
    movq    $0, -368(%rsp)      # K = 0 (L)
    jmp     .hllc_compute

.hllc_kr:
    # K = R, S = SR
    movq    $1, -368(%rsp)      # K = 1 (R)
    jmp     .hllc_compute

.hllc_fl:
    # F = F_L
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   -184(%rsp), %xmm1
    movsd   %xmm1, (%rdi)
    movsd   -192(%rsp), %xmm1
    movsd   %xmm1, 8(%rdi)
    movsd   -200(%rsp), %xmm1
    movsd   %xmm1, 16(%rdi)
    movsd   -208(%rsp), %xmm1
    movsd   %xmm1, 24(%rdi)
    movsd   -216(%rsp), %xmm1
    movsd   %xmm1, 32(%rdi)
    jmp     .next_face

.hllc_compute:
    # d = S - qs
    # if K == 0 (L): S = SL, u_K = u_L, etc.
    # if K == 1 (R): S = SR, u_K = u_R, etc.

    movq    -368(%rsp), %rdi    # K
    testq   %rdi, %rdi
    jne     .hllc_kr_compute

    # K = L
    movsd   -128(%rsp), %xmm1   # S = SL
    movsd   %xmm1,  -376(%rsp)  # save S
    movsd   -352(%rsp), %xmm2   # qs
    movsd   -376(%rsp), %xmm1
    subsd   %xmm2,  %xmm1       # d = S - qs
    movsd   %xmm1,  -384(%rsp)  # save d

    # Compute Us components:
    # Us[0] = rho_K*(S - u_K)/d
    # Us[1] = rho_K*(S - u_K)/d * qs
    # Us[2] = rho_K*v_K*(S - u_K)/d
    # Us[3] = rho_K*w_K*(S - u_K)/d
    # Us[4] = E_K*(S - u_K)/d + (ps*qs - p_K*u_K)/d

    # S - u_K = SL - u_L
    movsd   -128(%rsp), %xmm1   # SL
    movsd   -40(%rsp),  %xmm2   # u_L
    subsd   %xmm2,  %xmm1       # S - u_K
    movsd   %xmm1,  -392(%rsp)  # save S-u_K

    # rho_K*(S-u_K)/d
    movsd   -32(%rsp),  %xmm1   # rho_L
    movsd   -392(%rsp), %xmm2   # S-u_K
    mulsd   %xmm2,  %xmm1       # rho_K*(S-u_K)
    movsd   -384(%rsp), %xmm2   # d
    divsd   %xmm2,  %xmm1       # rho_K*(S-u_K)/d
    movsd   %xmm1,  -400(%rsp)  # save this factor

    # Us[0] = rho_K*(S-u_K)/d
    movsd   -400(%rsp), %xmm15
    movsd   %xmm15, -408(%rsp)
    # Us[1] = rho_K*(S-u_K)/d * qs
    movsd   -400(%rsp), %xmm1
    movsd   -352(%rsp), %xmm2   # qs
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -416(%rsp)
    # Us[2] = rho_K*v_K*(S-u_K)/d
    movsd   -32(%rsp),  %xmm1   # rho_L
    movsd   -48(%rsp),  %xmm2   # v_L
    mulsd   %xmm2,  %xmm1       # rho_L*v_L
    movsd   -392(%rsp), %xmm2   # S-u_K
    mulsd   %xmm2,  %xmm1       # rho_L*v_L*(S-u_K)
    movsd   -384(%rsp), %xmm2   # d
    divsd   %xmm2,  %xmm1
    movsd   %xmm1, -424(%rsp)
    # Us[3] = rho_K*w_K*(S-u_K)/d
    movsd   -32(%rsp),  %xmm1   # rho_L
    movsd   -56(%rsp),  %xmm2   # w_L
    mulsd   %xmm2,  %xmm1
    movsd   -392(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -384(%rsp), %xmm2
    divsd   %xmm2,  %xmm1
    movsd   %xmm1, -432(%rsp)
    # Us[4] = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d
    movsd   -16(%rsp),  %xmm1   # E_L
    movsd   -392(%rsp), %xmm2   # S-u_K
    mulsd   %xmm2,  %xmm1       # E_L*(S-u_K)
    movsd   -384(%rsp), %xmm2   # d
    divsd   %xmm2,  %xmm1       # E_L*(S-u_K)/d

    movsd   -360(%rsp), %xmm2   # ps
    movsd   -352(%rsp), %xmm3   # qs
    mulsd   %xmm3,  %xmm2       # ps*qs
    movsd   -64(%rsp),  %xmm3   # p_L
    movsd   -40(%rsp),  %xmm4   # u_L
    mulsd   %xmm4,  %xmm3       # p_L*u_L
    subsd   %xmm3,  %xmm2       # ps*qs - p_L*u_L
    movsd   -384(%rsp), %xmm3   # d
    divsd   %xmm3,  %xmm2       # (ps*qs - p_L*u_L)/d
    addsd   %xmm2,  %xmm1       # Us[4]
    movsd   %xmm1, -440(%rsp)

    # F = F_L + S*(Us - U_L)
    # For each component: F[v] = F_L[v] + S*(Us[v] - U_L[v])
    movsd   -376(%rsp), %xmm15  # S

    # Component 0
    movsd   -184(%rsp), %xmm1   # F_L[0]
    movsd   -408(%rsp), %xmm2   # Us[0]
    movsd   -144(%rsp), %xmm3   # U_L[0]
    subsd   %xmm3,  %xmm2       # Us[0] - U_L[0]
    mulsd   %xmm15, %xmm2       # S*(Us[0]-U_L[0])
    addsd   %xmm2,  %xmm1       # F_L[0] + ...
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   %xmm1, (%rdi)

    # Component 1
    movsd   -192(%rsp), %xmm1
    movsd   -416(%rsp), %xmm2
    movsd   -152(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 8(%rdi)

    # Component 2
    movsd   -200(%rsp), %xmm1
    movsd   -424(%rsp), %xmm2
    movsd   -160(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 16(%rdi)

    # Component 3
    movsd   -208(%rsp), %xmm1
    movsd   -432(%rsp), %xmm2
    movsd   -168(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 24(%rdi)

    # Component 4
    movsd   -216(%rsp), %xmm1
    movsd   -440(%rsp), %xmm2
    movsd   -176(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 32(%rdi)
    jmp     .next_face

.hllc_kr_compute:
    # K = R
    movsd   -136(%rsp), %xmm1   # S = SR
    movsd   %xmm1,  -376(%rsp)
    movsd   -352(%rsp), %xmm2   # qs
    movsd   -376(%rsp), %xmm1
    subsd   %xmm2,  %xmm1       # d = S - qs
    movsd   %xmm1,  -384(%rsp)

    # S - u_K = SR - u_R
    movsd   -136(%rsp), %xmm1   # SR
    movsd   -80(%rsp),  %xmm2   # u_R
    subsd   %xmm2,  %xmm1
    movsd   %xmm1,  -392(%rsp)

    # rho_K*(S-u_K)/d
    movsd   -72(%rsp),  %xmm1   # rho_R
    movsd   -392(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -384(%rsp), %xmm2
    divsd   %xmm2,  %xmm1
    movsd   %xmm1,  -400(%rsp)

    # Us[0]
    movsd   -400(%rsp), %xmm15
    movsd   %xmm15, -408(%rsp)
    # Us[1]
    movsd   -400(%rsp), %xmm1
    movsd   -352(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   %xmm1, -416(%rsp)
    # Us[2]
    movsd   -72(%rsp),  %xmm1
    movsd   -88(%rsp),  %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -392(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -384(%rsp), %xmm2
    divsd   %xmm2,  %xmm1
    movsd   %xmm1, -424(%rsp)
    # Us[3]
    movsd   -72(%rsp),  %xmm1
    movsd   -96(%rsp),  %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -392(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -384(%rsp), %xmm2
    divsd   %xmm2,  %xmm1
    movsd   %xmm1, -432(%rsp)
    # Us[4]
    movsd   -24(%rsp),  %xmm1   # E_R
    movsd   -392(%rsp), %xmm2
    mulsd   %xmm2,  %xmm1
    movsd   -384(%rsp), %xmm2
    divsd   %xmm2,  %xmm1
    movsd   -360(%rsp), %xmm2   # ps
    movsd   -352(%rsp), %xmm3   # qs
    mulsd   %xmm3,  %xmm2
    movsd   -104(%rsp), %xmm3   # p_R
    movsd   -80(%rsp),  %xmm4   # u_R
    mulsd   %xmm4,  %xmm3
    subsd   %xmm3,  %xmm2
    movsd   -384(%rsp), %xmm3
    divsd   %xmm3,  %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, -440(%rsp)

    # F = F_R + S*(Us - U_R)
    movsd   -376(%rsp), %xmm15

    # Component 0
    movsd   -264(%rsp), %xmm1
    movsd   -408(%rsp), %xmm2
    movsd   -224(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   %xmm1, (%rdi)

    # Component 1
    movsd   -272(%rsp), %xmm1
    movsd   -416(%rsp), %xmm2
    movsd   -232(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 8(%rdi)

    # Component 2
    movsd   -280(%rsp), %xmm1
    movsd   -424(%rsp), %xmm2
    movsd   -240(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 16(%rdi)

    # Component 3
    movsd   -288(%rsp), %xmm1
    movsd   -432(%rsp), %xmm2
    movsd   -248(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 24(%rdi)

    # Component 4
    movsd   -296(%rsp), %xmm1
    movsd   -440(%rsp), %xmm2
    movsd   -256(%rsp), %xmm3
    subsd   %xmm3,  %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm2,  %xmm1
    movsd   %xmm1, 32(%rdi)
    jmp     .next_face

.set_zero_flux:
    # Set flux to zeros
    movq    %rcx, %rdi
    imulq   $5, %rdi, %rdi
    imulq   $8, %rdi, %rdi
    addq    %rax, %rdi
    movsd   $0.0, %xmm1
    movsd   %xmm1, (%rdi)
    movsd   %xmm1, 8(%rdi)
    movsd   %xmm1, 16(%rdi)
    movsd   %xmm1, 24(%rdi)
    movsd   %xmm1, 32(%rdi)
    jmp     .next_face

.next_face:
    incq    %rcx
    jmp     .loop_top

.done:
    # Clean up
    addq    $8, %rsp
    popq    %rcx
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_riemann, .-spark_riemann
