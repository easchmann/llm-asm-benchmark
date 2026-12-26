    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    .cfi_startproc
    # System V calling convention:
    # rdi = n
    # rsi = qm (const double*)
    # rdx = qp (const double*)
    # rcx = shock (const long*)
    # r8  = hybrid (long)
    # xmm0 = tiny (double)
    # r9  = flux (double*)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    .cfi_adjust_cfa_offset 6*8
    .cfi_offset %rbp, -6*8
    .cfi_offset %rbx, -5*8
    .cfi_offset %r12, -4*8
    .cfi_offset %r13, -3*8
    .cfi_offset %r14, -2*8
    .cfi_offset %r15, -1*8

    # Set up frame pointer
    movq    %rsp, %rbp
    .cfi_def_cfa_register %rbp

    # Allocate stack space for intermediates (about 280 bytes)
    subq    $288, %rsp

    # Save tiny to stack
    movsd   %xmm0, 8(%rsp)       # tiny

    # Save parameters to callee-saved registers
    movq    %rdi, %rbx           # rbx = n
    movq    %rsi, %r12           # r12 = qm
    movq    %rdx, %r13           # r13 = qp
    movq    %rcx, %r14           # r14 = shock
    movq    %r8,  %r14           # Wait, I overwrote shock. Let me use r15 for hybrid.
    # Actually let me re-save:
    movq    %r14, %r15           # No, r14 is shock. Let me use a different approach.

    # Let me redo the register assignment:
    # rbx = n
    # r12 = qm
    # r13 = qp
    # r14 = shock
    # r15 = flux
    # rax, rcx, rdi, rdx = temporaries
    # r8 = hybrid flag (0 or 1)

    # Restore and properly save
    movq    %rdi, %rbx           # n
    movq    %rsi, %r12           # qm
    movq    %rdx, %r13           # qp
    movq    %rcx, %r14           # shock

    # hybrid from r8, convert to 0/1
    testq   %r8, %r8
    setne   %r8b
    movzbl  %r8b, %r8            # r8 = (hybrid != 0) as 0 or 1

    # flux from r9, save to r15
    movq    %r9, %r15

    # tiny is at 8(%rsp)

    # Loop variable f, start at 0
    xorl    %ecx, %ecx

.L_loop:
    # Check if f > n
    cmpq    %rbx, %rcx
    jg      .L_done

    # Compute left state pointer: qp + 56*f
    movq    %rcx, %rax
    leaq    (%rax, %rax, 7), %rax   # rax = f*8
    imulq   $7, %rax, %rax           # Wait, f*7*8 = f*56
    # Let me just do: rax = f * 56
    movq    %rcx, %rax
    imulq   $56, %rax, %rax
    addq    %r13, %rax               # rax = qp + 56*f = left base

    # Compute right state pointer: qm + 56*(f+1)
    leaq    1(%rcx), %rdx
    imulq   $56, %rdx, %rdx
    addq    %r12, %rdx               # rdx = qm + 56*(f+1) = right base

    # shock[f] and shock[f+1]
    movq    (%r14, %rcx, 8), %rsi    # shock[f]
    leaq    1(%rcx), %rdi
    movq    (%r14, %rdi, 8), %rdi    # shock[f+1]

    # Load left state from rax: rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    movsd   0(%rax),   %xmm0          # rho_L
    movsd   8(%rax),   %xmm1          # u_L
    movsd   16(%rax),  %xmm2          # v_L
    movsd   24(%rax),  %xmm3          # w_L
    movsd   32(%rax),  %xmm4          # p_L
    movsd   40(%rax),  %xmm5          # gamma_L
    movsd   48(%rax),  %xmm6          # eps_L

    # Load right state from rdx: rho_R, u_R, v_R, w_R, p_R, gamma_R, eps_R
    movsd   0(%rdx),   %xmm7          # rho_R
    movsd   8(%rdx),   %xmm8          # u_R
    movsd   16(%rdx),  %xmm9          # v_R
    movsd   24(%rdx),  %xmm10         # w_R
    movsd   32(%rdx),  %xmm11         # p_R
    movsd   40(%rdx),  %xmm12         # gamma_R
    movsd   48(%rdx),  %xmm13         # eps_R

    # Check for tiny density or pressure
    movsd   8(%rsp), %xmm14           # tiny

    # Check rho_L: (0 < rho_L < tiny)
    # Since rho_L > 0 always, check rho_L < tiny
    ucomisd %xmm0, %xmm14
    ja      .L_check_p_L              # if tiny > rho_L, then rho_L < tiny
    # Actually ucomisd src, dst: sets flags based on dst - src
    # ucomisd %xmm0, %xmm14 computes tiny - rho_L
    # If CF=1 and ZF=0, then tiny > rho_L, meaning rho_L < tiny
    # If PF=1, unordered
    # Let me use a simpler approach:
    # cmpsd: cmpsd %xmm14, %xmm0 sets flags based on rho_L - tiny
    # If rho_L - tiny < 0 (and both positive), then rho_L < tiny

    # Let me restart the tiny check with explicit comparisons
    # For side L: trigger if (rho_L < tiny) or (p_L < tiny)
    # For side R: trigger if (rho_R < tiny) or (p_R < tiny)

    # Check rho_L < tiny
    movsd   %xmm0, %xmm15             # save rho_L
    ucomisd %xmm14, %xmm15            # tiny - rho_L
    jnp     .L_check_p_L_cont         # not unordered, continue
    # unordered (NaN), treat as not triggering (shouldn't happen per problem)
    jmp     .L_check_p_L_cont

.L_check_p_L_cont:
    # If CF=1, then tiny > rho_L (rho_L < tiny)
    jc      .L_zero_flux
    # Check p_L < tiny
    movsd   %xmm4, %xmm15             # p_L
    ucomisd %xmm14, %xmm15            # tiny - p_L
    jnp     .L_check_rho_R
    jmp     .L_check_rho_R

.L_check_rho_R:
    # Check rho_R < tiny
    movsd   %xmm7, %xmm15
    ucomisd %xmm14, %xmm15
    jnp     .L_check_p_R
    jmp     .L_check_p_R

.L_check_p_R:
    # Check p_R < tiny
    movsd   %xmm11, %xmm15
    ucomisd %xmm14, %xmm15
    jnp     .L_no_tiny
    jmp     .L_no_tiny
    jc      .L_zero_flux

.L_no_tiny:
    # All checks passed, compute the Riemann solver

    # Reload values (they might have been clobbered)
    movsd   0(%rax),   %xmm0          # rho_L
    movsd   8(%rax),   %xmm1          # u_L
    movsd   16(%rax),  %xmm2          # v_L
    movsd   24(%rax),  %xmm3          # w_L
    movsd   32(%rax),  %xmm4          # p_L
    movsd   40(%rax),  %xmm5          # gamma_L
    movsd   48(%rax),  %xmm6          # eps_L

    movsd   0(%rdx),   %xmm7          # rho_R
    movsd   8(%rdx),   %xmm8          # u_R
    movsd   16(%rdx),  %xmm9          # v_R
    movsd   24(%rdx),  %xmm10         # w_R
    movsd   32(%rdx),  %xmm11         # p_R
    movsd   40(%rdx),  %xmm12         # gamma_R
    movsd   48(%rdx),  %xmm13         # eps_R

    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    mulsd   %xmm4, %xmm5              # gamma_L * p_L
    divsd   %xmm0, %xmm5              # / rho_L
    sqrtsd  %xmm5, %xmm5              # c_L

    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    mulsd   %xmm11, %xmm12            # gamma_R * p_R
    divsd   %xmm7, %xmm12             # / rho_R
    sqrtsd  %xmm12, %xmm12            # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm14
    subsd   %xmm5, %xmm14             # u_L - c_L
    movsd   %xmm8, %xmm15
    subsd   %xmm12, %xmm15            # u_R - c_R
    minsd   %xmm15, %xmm14            # S_L in xmm14

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm0
    addsd   %xmm5, %xmm0              # u_L + c_L
    movsd   %xmm8, %xmm1
    addsd   %xmm12, %xmm1             # u_R + c_R
    maxsd   %xmm1, %xmm0              # S_R in xmm0

    # Store S_L and S_R to stack
    movsd   %xmm14, 16(%rsp)          # S_L
    movsd   %xmm0,  24(%rsp)          # S_R

    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    movsd   8(%rax), %xmm0
    mulsd   %xmm0, %xmm0              # u_L^2
    movsd   16(%rax), %xmm1
    mulsd   %xmm1, %xmm1              # v_L^2
    addsd   %xmm1, %xmm0
    movsd   24(%rax), %xmm1
    mulsd   %xmm1, %xmm1              # w_L^2
    addsd   %xmm1, %xmm0              # |u_L|^2
    movsd   0(%rax), %xmm1
    mulsd   %xmm1, %xmm0              # rho_L * |u_L|^2
    movsd   $0x3FE0000000000000, %xmm1  # 0.5
    mulsd   %xmm1, %xmm0
    movsd   48(%rax), %xmm1
    addsd   %xmm1, %xmm0              # E_L
    movsd   %xmm0, 32(%rsp)           # store E_L

    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R
    movsd   8(%rdx), %xmm0
    mulsd   %xmm0, %xmm0              # u_R^2
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm1              # v_R^2
    addsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm1              # w_R^2
    addsd   %xmm1, %xmm0              # |u_R|^2
    movsd   0(%rdx), %xmm1
    mulsd   %xmm1, %xmm0              # rho_R * |u_R|^2
    movsd   $0x3FE0000000000000, %xmm1  # 0.5
    mulsd   %xmm1, %xmm0
    movsd   48(%rdx), %xmm1
    addsd   %xmm1, %xmm0              # E_R
    movsd   %xmm0, 40(%rsp)           # store E_R

    # Compute F_L components
    # F_L[0] = rho_L * u_L
    movsd   0(%rax), %xmm0
    movsd   8(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 48(%rsp)

    # F_L[1] = rho_L * u_L^2 + p_L
    movsd   8(%rax), %xmm0
    mulsd   %xmm0, %xmm0              # u_L^2
    movsd   0(%rax), %xmm1
    mulsd   %xmm1, %xmm0              # rho_L * u_L^2
    movsd   32(%rax), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 56(%rsp)

    # F_L[2] = rho_L * u_L * v_L
    movsd   0(%rax), %xmm0
    movsd   8(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   16(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 64(%rsp)

    # F_L[3] = rho_L * u_L * w_L
    movsd   0(%rax), %xmm0
    movsd   8(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   24(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 72(%rsp)

    # F_L[4] = (E_L + p_L) * u_L
    movsd   32(%rsp), %xmm0
    movsd   32(%rax), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 80(%rsp)

    # Compute F_R components
    # F_R[0] = rho_R * u_R
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 88(%rsp)

    # F_R[1] = rho_R * u_R^2 + p_R
    movsd   8(%rdx), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   0(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   32(%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 96(%rsp)

    # F_R[2] = rho_R * u_R * v_R
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 104(%rsp)

    # F_R[3] = rho_R * u_R * w_R
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 112(%rsp)

    # F_R[4] = (E_R + p_R) * u_R
    movsd   40(%rsp), %xmm0
    movsd   32(%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 120(%rsp)

    # Compute N_L = S_L - u_L, N_R = S_R - u_R
    movsd   16(%rsp), %xmm0
    movsd   8(%rax), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)          # N_L

    movsd   24(%rsp), %xmm0
    movsd   8(%rdx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)          # N_R

    # Compute q* = (rho_R*u_R*N_R - rho_L*u_L*N_L + p_L - p_R) / (rho_R*N_R - rho_L*N_L)
    # Numerator:
    # rho_R * u_R * N_R
    movsd   0(%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm0              # rho_R * u_R
    movsd   136(%rsp), %xmm1
    mulsd   %xmm1, %xmm0              # * N_R

    # rho_L * u_L * N_L
    movsd   0(%rax), %xmm1
    movsd   8(%rax), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   %xmm2, %xmm1

    # rho_R*u_R*N_R - rho_L*u_L*N_L
    subsd   %xmm1, %xmm0

    # + p_L - p_R
    movsd   32(%rax), %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rdx), %xmm1
    subsd   %xmm1, %xmm0              # numerator

    # Denominator: rho_R * N_R - rho_L * N_L
    movsd   0(%rdx), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   0(%rax), %xmm2
    movsd   128(%rsp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1              # denominator

    # q* = numerator / denominator
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)          # q*

    # Compute p* = rho_L * N_L * (q* - u_L) + p_L
    movsd   144(%rsp), %xmm0
    movsd   8(%rax), %xmm1
    subsd   %xmm1, %xmm0              # q* - u_L
    movsd   0(%rax), %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   32(%rax), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 152(%rsp)          # p*

    # Compute D_L = S_L - q*, D_R = S_R - q*
    movsd   16(%rsp), %xmm0
    movsd   144(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 160(%rsp)          # D_L

    movsd   24(%rsp), %xmm0
    movsd   144(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 168(%rsp)          # D_R

    # Compute U*_L components
    # U*_L[0] = rho_L * N_L / D_L
    movsd   0(%rax), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 176(%rsp)

    # U*_L[1] = U*_L[0] * q*
    movsd   176(%rsp), %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 184(%rsp)

    # U*_L[2] = rho_L * v_L * N_L / D_L
    movsd   0(%rax), %xmm0
    movsd   16(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 192(%rsp)

    # U*_L[3] = rho_L * w_L * N_L / D_L
    movsd   0(%rax), %xmm0
    movsd   24(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)

    # U*_L[4] = (E_L * N_L + p* * q* - p_L * u_L) / D_L
    movsd   32(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   152(%rsp), %xmm1
    movsd   144(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rax), %xmm1
    movsd   8(%rax), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 208(%rsp)

    # Compute U*_R components
    # U*_R[0] = rho_R * N_R / D_R
    movsd   0(%rdx), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 216(%rsp)

    # U*_R[1] = U*_R[0] * q*
    movsd   216(%rsp), %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 224(%rsp)

    # U*_R[2] = rho_R * v_R * N_R / D_R
    movsd   0(%rdx), %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 232(%rsp)

    # U*_R[3] = rho_R * w_R * N_R / D_R
    movsd   0(%rdx), %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 240(%rsp)

    # U*_R[4] = (E_R * N_R + p* * q* - p_R * u_R) / D_R
    movsd   40(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   152(%rsp), %xmm1
    movsd   144(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rdx), %xmm1
    movsd   8(%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 248(%rsp)

    # Store U_L components
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd   0(%rax), %xmm0
    movsd   %xmm0, 256(%rsp)
    movsd   48(%rsp), %xmm0           # rho_L*u_L
    movsd   %xmm0, 264(%rsp)
    movsd   0(%rax), %xmm0
    movsd   16(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 272(%rsp)
    movsd   0(%rax), %xmm0
    movsd   24(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 280(%rsp)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)

    # Store U_R components
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd   0(%rdx), %xmm0
    movsd   %xmm0, 296(%rsp)
    movsd   88(%rsp), %xmm0           # rho_R*u_R
    movsd   %xmm0, 304(%rsp)
    movsd   0(%rdx), %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 312(%rsp)
    movsd   0(%rdx), %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp)
    movsd   40(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)

    # Determine which flux to use
    # If hybrid != 0 and (shock[f] != 0 or shock[f+1] != 0), use HLLE
    # Otherwise use HLLC

    testq   %r8, %r8
    je      .L_use_hllc
    orq     %rdi, %rsi
    testq   %rsi, %rsi
    jz      .L_use_hllc

.L_use_hlle:
    # F_HLLE:
    # F_L if S_L > 0
    # F_R if S_L <= 0 and S_R < 0
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L) otherwise

    movsd   16(%rsp), %xmm0           # S_L
    # Check if S_L > 0
    # Use the sign bit: if S_L > 0, the sign bit is 0
    movq    %xmm0, %rax
    test    %rax, %rax
    js      .L_hlle_check_SR
    # S_L > 0: use F_L
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, (%r15)
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_hlle_check_SR:
    # S_L <= 0
    movsd   24(%rsp), %xmm0           # S_R
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     .L_hlle_mixed
    # S_R < 0: use F_R
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, (%r15)
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_hlle_mixed:
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    # Precompute S_R - S_L and S_R * S_L
    movsd   24(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 336(%rsp)          # S_R - S_L

    movsd   24(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 344(%rsp)          # S_R * S_L

    # v=0
    movsd   24(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    movsd   88(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    movsd   296(%rsp), %xmm2
    movsd   256(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   336(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)

    # v=1
    movsd   24(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    movsd   96(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    movsd   304(%rsp), %xmm2
    movsd   264(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   336(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r15)

    # v=2
    movsd   24(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    movsd   104(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    movsd   312(%rsp), %xmm2
    movsd   272(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   336(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r15)

    # v=3
    movsd   24(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    movsd   112(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    movsd   320(%rsp), %xmm2
    movsd   280(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   336(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r15)

    # v=4
    movsd   24(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    movsd   120(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    movsd   328(%rsp), %xmm2
    movsd   288(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   336(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_use_hllc:
    # F_HLLC:
    # F_L if S_L >= 0
    # F_L + S_L*(U*_L - U_L) if S_L < 0 and q* >= 0
    # F_R + S_R*(U*_R - U_R) if S_L < 0 and q* < 0 and S_R >= 0
    # F_R otherwise

    movsd   16(%rsp), %xmm0           # S_L
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     .L_hllc_case1             # S_L >= 0
    # S_L < 0
    movsd   144(%rsp), %xmm0          # q*
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     .L_hllc_case2             # q* >= 0
    # q* < 0
    movsd   24(%rsp), %xmm0           # S_R
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     .L_hllc_case3             # S_R >= 0
    # S_R < 0: use F_R
    jmp     .L_hllc_case4

.L_hllc_case1:
    # F_L
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, (%r15)
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_hllc_case2:
    # F_L + S_L*(U*_L - U_L)
    movsd   48(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   176(%rsp), %xmm2
    movsd   256(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)

    movsd   56(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   184(%rsp), %xmm2
    movsd   264(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r15)

    movsd   64(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   192(%rsp), %xmm2
    movsd   272(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r15)

    movsd   72(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   200(%rsp), %xmm2
    movsd   280(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r15)

    movsd   80(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   208(%rsp), %xmm2
    movsd   288(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_hllc_case3:
    # F_R + S_R*(U*_R - U_R)
    movsd   88(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   216(%rsp), %xmm2
    movsd   296(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)

    movsd   96(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   224(%rsp), %xmm2
    movsd   304(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r15)

    movsd   104(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   232(%rsp), %xmm2
    movsd   312(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r15)

    movsd   112(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   240(%rsp), %xmm2
    movsd   320(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r15)

    movsd   120(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   248(%rsp), %xmm2
    movsd   328(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_hllc_case4:
    # F_R
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, (%r15)
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_zero_flux:
    # Write zeros to flux
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    jmp     .L_next_face

.L_next_face:
    # Advance flux pointer by 5*8 = 40 bytes
    addq    $40, %r15
    # Increment f
    incl    %ecx
    jmp     .L_loop

.L_done:
    # Restore registers
    addq    $288, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .cfi_endproc
    .size spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
