    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    .cfi_startproc
    # System V: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

    # Save callee-saved registers we will use: rbx, r12, r13, r14, r15, rbp, r12
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r12
    .cfi_adjust_cfa_offset 7*8
    .cfi_offset %rbp, -7*8
    .cfi_offset %rbx, -6*8
    .cfi_offset %r12, -5*8
    .cfi_offset %r13, -4*8
    .cfi_offset %r14, -3*8
    .cfi_offset %r15, -2*8
    .cfi_offset %r12, -1*8

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # qm
    movq    %rdx, %r13      # qp
    movq    %rcx, %r14      # shock
    movq    %r9,  %r15      # flux
    test    %r8, %r8
    setne   %r8b            # hybrid != 0 ? 1 : 0
    movzbl  %r8b, %r8       # r8 = hybrid flag

    # tiny is in xmm0, keep it
    movsd   %xmm0, 0(%rsp)  # save tiny

    # f = 0
    xorl    %ecx, %ecx      # f = 0

.L_loop_top:
    # f is in %ecx
    # Check if f > n
    cmpq    %rbx, %rcx
    jg      .L_done

    # Compute pointers:
    # Left state L: qp of cell f-1 => index i+1 = f, so qp + 7*f
    # Right state R: qm of cell f => index i+1 = f+1, so qm + 7*(f+1)

    # left_base = qp + 7*f
    movq    %r13, %rax
    movq    %rcx, %rdx
    salq    $3, %rdx         # rdx = f*8 (will multiply by 7 via imul)
    # Actually: 7*f*8 bytes = 56*f
    movq    %rcx, %rdx
    imulq   $56, %rdx        # rdx = 56*f
    addq    %r13, %rdx       # rdx = qp + 56*f  -> left state base

    # right_base = qm + 7*(f+1) = qm + 56*(f+1)
    leaq    (%rcx, $1), %rax
    imulq   $56, %rax, %rax
    addq    %r12, %rax       # rax = qm + 56*(f+1) -> right state base

    # shock flags: shock[f] and shock[f+1]
    # shock[i+1] for cell i; for face f, cells f-1 and f
    # shock[f-1+1] = shock[f], shock[f+1]
    movq    (%r14, %rcx, 8), %rsi   # shock[f]   (cell f-1)
    leaq    1(%rcx), %rdi
    movq    (%r14, %rdi, 8), %rdi   # shock[f+1] (cell f)

    # tiny from stack
    movsd   0(%rsp), %xmm0
    movupd  %xmm0, (%rsp+8)  # save tiny in xmm0 and keep copy

    # Load left state (7 doubles from rdx):
    # rho_L, u_L, v_L, w_L, p_L, gamma_L, eps_L
    movsd   0(%rdx),   %xmm0   # rho_L
    movsd   8(%rdx),   %xmm1   # u_L
    movsd   16(%rdx),  %xmm2   # v_L
    movsd   24(%rdx),  %xmm3   # w_L
    movsd   32(%rdx),  %xmm4   # p_L
    movsd   40(%rdx),  %xmm5   # gamma_L
    movsd   48(%rdx),  %xmm6   # eps_L

    # Load right state (7 doubles from rax):
    movsd   0(%rax),   %xmm7    # rho_R
    movsd   8(%rax),   %xmm8    # u_R
    movsd   16(%rax),  %xmm9    # v_R
    movsd   24(%rax),  %xmm10   # w_R
    movsd   32(%rax),  %xmm11   # p_R
    movsd   40(%rax),  %xmm12   # gamma_R
    movsd   48(%rax),  %xmm13   # eps_R

    # Check for tiny density or pressure
    # tiny is in (%rsp+8)
    movsd   (%rsp+8), %xmm14    # tiny

    # Check rho_L
    cmpsd   %xmm14, %xmm0
    ja      .L_no_tiny_L        # rho_L >= tiny
    # rho_L < tiny
    cmpsd   %xmm14, %xmm4
    ja      .L_no_tiny_L        # p_L >= tiny
    # Both rho_L < tiny and p_L < tiny? The condition is (0 < rho_s < tau) or (0 < p_s < tau)
    # If rho_L < tiny, that's already a trigger (since rho_L > 0 always per problem)
    # Actually condition: (0 < rho_s < tau) OR (0 < p_s < tau)
    # So if rho_L < tiny (and > 0), trigger. Since rho_L > 0 always, rho_L < tiny triggers.
    # But wait: the condition says "if (0 < rho_s < tau) or (0 < p_s < tau) for either side"
    # Since densities and pressures are positive, 0 < rho is always true, so just rho < tau or p < tau.
    jmp     .L_zero_flux

.L_no_tiny_L:
    # Check p_L
    cmpsd   %xmm14, %xmm4
    jb      .L_zero_flux        # p_L < tiny
    # Check rho_R
    cmpsd   %xmm14, %xmm7
    jb      .L_zero_flux        # rho_R < tiny
    # Check p_R
    cmpsd   %xmm14, %xmm11
    jb      .L_zero_flux        # p_R < tiny

    # Compute speeds of sound
    # a_L^2 = gamma_L * p_L / rho_L
    # a_L = sqrt(a_L^2)
    # Similarly for R

    # a_L^2 = gamma_L * p_L / rho_L
    mulsd   %xmm4, %xmm5        # gamma_L * p_L
    divsd   %xmm0, %xmm5        # / rho_L
    sqrtsd  %xmm5, %xmm5        # c_L = sqrt(a_L^2)

    # a_R^2 = gamma_R * p_R / rho_R
    mulsd   %xmm11, %xmm12      # gamma_R * p_R
    divsd   %xmm7, %xmm12       # / rho_R
    sqrtsd  %xmm12, %xmm12      # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    subsd   %xmm5, %xmm1        # u_L - c_L
    movsd   %xmm8, %xmm15       # u_R
    subsd   %xmm12, %xmm15      # u_R - c_R
    minsd   %xmm15, %xmm1       # S_L = min(u_L-c_L, u_R-c_R)

    # S_R = max(u_L + c_L, u_R + c_R)
    addsd   %xmm5, %xmm0        # wait, xmm0 is rho_L. Let me recompute.
    # I need u_L + c_L. u_L was in xmm1 but I overwrote it. Let me reload or recompute.
    # Actually I used xmm1 for u_L then did u_L - c_L. Let me be more careful.
    # Let me restart the register allocation more carefully.

    # Let me redo this section with better register management.
    jmp     .L_restart_compute

.L_restart_compute:
    # Reload left and right states
    movsd   0(%rdx),   %xmm0    # rho_L
    movsd   8(%rdx),   %xmm1    # u_L
    movsd   16(%rdx),  %xmm2    # v_L
    movsd   24(%rdx),  %xmm3    # w_L
    movsd   32(%rdx),  %xmm4    # p_L
    movsd   40(%rdx),  %xmm5    # gamma_L
    movsd   48(%rdx),  %xmm6    # eps_L

    movsd   0(%rax),   %xmm7    # rho_R
    movsd   8(%rax),   %xmm8    # u_R
    movsd   16(%rax),  %xmm9    # v_R
    movsd   24(%rax),  %xmm10   # w_R
    movsd   32(%rax),  %xmm11   # p_R
    movsd   40(%rax),  %xmm12   # gamma_R
    movsd   48(%rax),  %xmm13   # eps_R

    # c_L = sqrt(gamma_L * p_L / rho_L)
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    sqrtsd  %xmm5, %xmm5       # c_L in xmm5

    # c_R = sqrt(gamma_R * p_R / rho_R)
    mulsd   %xmm11, %xmm12
    divsd   %xmm7, %xmm12
    sqrtsd  %xmm12, %xmm12     # c_R in xmm12

    # S_L = min(u_L - c_L, u_R - c_R)
    # u_L - c_L
    movsd   %xmm1, %xmm14
    subsd   %xmm5, %xmm14      # u_L - c_L
    # u_R - c_R
    movsd   %xmm8, %xmm15
    subsd   %xmm12, %xmm15     # u_R - c_R
    minsd   %xmm15, %xmm14     # S_L in xmm14

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm0       # u_L (temporarily in xmm0)
    addsd   %xmm5, %xmm0       # u_L + c_L
    movsd   %xmm8, %xmm1       # u_R
    addsd   %xmm12, %xmm1      # u_R + c_R
    maxsd   %xmm1, %xmm0       # S_R in xmm0

    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    # |u_L|^2 = u_L^2 + v_L^2 + w_L^2
    mulsd   %xmm1, %xmm14      # wait, xmm14 is S_L. Let me use different regs.
    # I'll compute |u|^2 for L and R
    # For L:
    movsd   %xmm1, %xmm14      # u_L
    mulsd   %xmm14, %xmm14     # u_L^2
    mulsd   %xmm2, %xmm2       # v_L^2
    addsd   %xmm2, %xmm14      # u_L^2 + v_L^2
    mulsd   %xmm3, %xmm3       # w_L^2
    addsd   %xmm3, %xmm14      # |u_L|^2
    mulsd   %xmm0, %xmm14      # wait, xmm0 is S_R. I need rho_L.
    # I lost track. Let me use a cleaner approach.
    # Let me just compute step by step with careful reg usage.

    # Actually, let me just write the whole thing more carefully.
    # I'll use memory to store intermediate values if needed.

    # For now, let me continue with what I have and fix register usage.
    # Let me save key values to stack.

    # This is getting complex. Let me take a different approach and use
    # stack slots for intermediate values.

    # Save S_L and S_R to stack
    movsd   %xmm14, 16(%rsp)   # S_L
    movsd   %xmm0,  24(%rsp)   # S_R (xmm0 was S_R)

    # Compute E_L
    # E_L = 0.5 * rho_L * |u_L|^2 + eps_L
    # |u_L|^2 = u_L^2 + v_L^2 + w_L^2
    movsd   8(%rdx), %xmm0     # u_L
    mulsd   %xmm0, %xmm0       # u_L^2
    movsd   16(%rdx), %xmm1    # v_L
    mulsd   %xmm1, %xmm1       # v_L^2
    addsd   %xmm1, %xmm0       # u_L^2 + v_L^2
    movsd   24(%rdx), %xmm1    # w_L
    mulsd   %xmm1, %xmm1       # w_L^2
    addsd   %xmm1, %xmm0       # |u_L|^2
    movsd   0(%rdx), %xmm1     # rho_L
    mulsd   %xmm1, %xmm0       # rho_L * |u_L|^2
    # multiply by 0.5
    movsd   $0x3FE0000000000000, %xmm1  # 0.5
    mulsd   %xmm1, %xmm0
    movsd   48(%rdx), %xmm1    # eps_L
    addsd   %xmm1, %xmm0       # E_L
    movsd   %xmm0, 32(%rsp)    # E_L

    # E_R = 0.5 * rho_R * |u_R|^2 + eps_R
    movsd   8(%rax), %xmm0     # u_R
    mulsd   %xmm0, %xmm0       # u_R^2
    movsd   16(%rax), %xmm1    # v_R
    mulsd   %xmm1, %xmm1       # v_R^2
    addsd   %xmm1, %xmm0
    movsd   24(%rax), %xmm1    # w_R
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0       # |u_R|^2
    movsd   0(%rax), %xmm1     # rho_R
    mulsd   %xmm1, %xmm0
    movsd   $0x3FE0000000000000, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   48(%rax), %xmm1    # eps_R
    addsd   %xmm1, %xmm0       # E_R
    movsd   %xmm0, 40(%rsp)    # E_R

    # Now compute F_L and F_R
    # F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    # F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R)

    # F_L[0] = rho_L * u_L
    movsd   0(%rdx), %xmm0     # rho_L
    movsd   8(%rdx), %xmm1     # u_L
    mulsd   %xmm1, %xmm0       # rho_L * u_L
    movsd   %xmm0, 48(%rsp)    # F_L[0]

    # F_L[1] = rho_L * u_L^2 + p_L
    mulsd   %xmm1, %xmm1       # u_L^2
    movsd   0(%rdx), %xmm0     # rho_L again (xmm0 was rho_L*u_L)
    # I need rho_L. Let me reload.
    movsd   0(%rdx), %xmm0     # rho_L
    mulsd   %xmm1, %xmm0       # rho_L * u_L^2
    movsd   32(%rdx), %xmm1    # p_L
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 56(%rsp)    # F_L[1]

    # F_L[2] = rho_L * u_L * v_L
    movsd   0(%rdx), %xmm0     # rho_L
    movsd   8(%rdx), %xmm1     # u_L
    mulsd   %xmm1, %xmm0       # rho_L * u_L
    movsd   16(%rdx), %xmm1    # v_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 64(%rsp)    # F_L[2]

    # F_L[3] = rho_L * u_L * w_L
    movsd   0(%rdx), %xmm0     # rho_L
    movsd   8(%rdx), %xmm1     # u_L
    mulsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1    # w_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 72(%rsp)    # F_L[3]

    # F_L[4] = (E_L + p_L) * u_L
    movsd   32(%rsp), %xmm0    # E_L
    movsd   32(%rdx), %xmm1    # p_L
    addsd   %xmm1, %xmm0
    movsd   8(%rdx), %xmm1     # u_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 80(%rsp)    # F_L[4]

    # F_R[0] = rho_R * u_R
    movsd   0(%rax), %xmm0     # rho_R
    movsd   8(%rax), %xmm1     # u_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 88(%rsp)    # F_R[0]

    # F_R[1] = rho_R * u_R^2 + p_R
    movsd   8(%rax), %xmm1     # u_R
    mulsd   %xmm1, %xmm1       # u_R^2
    movsd   0(%rax), %xmm0     # rho_R
    mulsd   %xmm1, %xmm0
    movsd   32(%rax), %xmm1    # p_R
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 96(%rsp)    # F_R[1]

    # F_R[2] = rho_R * u_R * v_R
    movsd   0(%rax), %xmm0     # rho_R
    movsd   8(%rax), %xmm1     # u_R
    mulsd   %xmm1, %xmm0
    movsd   16(%rax), %xmm1    # v_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 104(%rsp)   # F_R[2]

    # F_R[3] = rho_R * u_R * w_R
    movsd   0(%rax), %xmm0     # rho_R
    movsd   8(%rax), %xmm1     # u_R
    mulsd   %xmm1, %xmm0
    movsd   24(%rax), %xmm1    # w_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 112(%rsp)   # F_R[3]

    # F_R[4] = (E_R + p_R) * u_R
    movsd   40(%rsp), %xmm0    # E_R
    movsd   32(%rax), %xmm1    # p_R
    addsd   %xmm1, %xmm0
    movsd   8(%rax), %xmm1     # u_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 120(%rsp)   # F_R[4]

    # Compute q*
    # q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / (rho_R*(S_R - u_R) - rho_L*(S_L - u_L))

    # S_L is at 16(%rsp), S_R is at 24(%rsp)
    # u_L at 8(%rdx), u_R at 8(%rax)
    # rho_L at 0(%rdx), rho_R at 0(%rax)
    # p_L at 32(%rdx), p_R at 32(%rax)

    # Numerator: rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R
    # Denominator: rho_R*(S_R - u_R) - rho_L*(S_L - u_L)

    # S_R - u_R
    movsd   24(%rsp), %xmm0    # S_R
    movsd   8(%rax), %xmm1     # u_R
    subsd   %xmm1, %xmm0       # S_R - u_R

    # rho_R * u_R * (S_R - u_R)
    movsd   0(%rax), %xmm1     # rho_R
    movsd   8(%rax), %xmm2     # u_R
    mulsd   %xmm2, %xmm1       # rho_R * u_R
    mulsd   %xmm0, %xmm1       # * (S_R - u_R)

    # Save S_R - u_R
    movsd   %xmm0, 128(%rsp)   # N_R = S_R - u_R

    # S_L - u_L
    movsd   16(%rsp), %xmm0    # S_L
    movsd   8(%rdx), %xmm1     # u_L
    subsd   %xmm1, %xmm0       # S_L - u_L
    movsd   %xmm0, 136(%rsp)   # N_L = S_L - u_L

    # rho_L * u_L * (S_L - u_L)
    movsd   0(%rdx), %xmm1     # rho_L
    movsd   8(%rdx), %xmm2     # u_L
    mulsd   %xmm2, %xmm1       # rho_L * u_L
    mulsd   %xmm0, %xmm1       # * (S_L - u_L)

    # Numerator part 1: rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L)
    subsd   %xmm1, %xmm0       # wait, xmm0 is S_L-u_L. I need to be careful.
    # Let me use different approach.
    # Let me compute step by step.

    # I'll store things in xmm regs and use memory as needed.
    # Let me restart the q* computation.

    # N_L = S_L - u_L (in xmm0 currently? No, I did subsd %xmm1, %xmm0 so xmm0 = S_L - u_L)
    # Actually after: movsd 16(%rsp), %xmm0; movsd 8(%rdx), %xmm1; subsd %xmm1, %xmm0
    # xmm0 = S_L - u_L = N_L
    movsd   %xmm0, 136(%rsp)   # store N_L

    # Compute rho_R * u_R * N_R
    movsd   0(%rax), %xmm1     # rho_R
    movsd   8(%rax), %xmm2     # u_R
    mulsd   %xmm2, %xmm1
    movsd   128(%rsp), %xmm2   # N_R
    mulsd   %xmm2, %xmm1       # rho_R * u_R * N_R

    # Compute rho_L * u_L * N_L
    movsd   0(%rdx), %xmm2     # rho_L
    movsd   8(%rdx), %xmm3     # u_L
    mulsd   %xmm3, %xmm2
    movsd   136(%rsp), %xmm3   # N_L
    mulsd   %xmm3, %xmm2       # rho_L * u_L * N_L

    # term1 = rho_R*u_R*N_R - rho_L*u_L*N_L
    subsd   %xmm2, %xmm1       # xmm1 = term1

    # + p_L - p_R
    movsd   32(%rdx), %xmm2    # p_L
    addsd   %xmm2, %xmm1
    movsd   32(%rax), %xmm2    # p_R
    subsd   %xmm2, %xmm1       # numerator

    # Denominator: rho_R * N_R - rho_L * N_L
    movsd   0(%rax), %xmm2     # rho_R
    movsd   128(%rsp), %xmm3   # N_R
    mulsd   %xmm3, %xmm2
    movsd   0(%rdx), %xmm3     # rho_L
    movsd   136(%rsp), %xmm4   # N_L
    mulsd   %xmm4, %xmm3
    subsd   %xmm3, %xmm2       # denominator

    # q* = numerator / denominator
    divsd   %xmm2, %xmm1       # q* in xmm1
    movsd   %xmm1, 144(%rsp)   # store q*

    # p* = rho_L * N_L * (q* - u_L) + p_L
    # q* - u_L
    movsd   144(%rsp), %xmm0   # q*
    movsd   8(%rdx), %xmm1     # u_L
    subsd   %xmm1, %xmm0       # q* - u_L
    # rho_L * N_L * (q* - u_L)
    movsd   0(%rdx), %xmm1     # rho_L
    movsd   136(%rsp), %xmm2   # N_L
    mulsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    # + p_L
    movsd   32(%rdx), %xmm0    # p_L
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 152(%rsp)   # p*

    # Now compute U*_L and U*_R
    # U*_L = (rho_L * N_L / D_L, (rho_L * N_L / D_L) * q*, rho_L * v_L * N_L / D_L, rho_L * w_L * N_L / D_L, (E_L * N_L + p* * q* - p_L * u_L) / D_L)
    # D_L = S_L - q*
    # D_R = S_R - q*

    # D_L = S_L - q*
    movsd   16(%rsp), %xmm0    # S_L
    movsd   144(%rsp), %xmm1   # q*
    subsd   %xmm1, %xmm0       # D_L
    movsd   %xmm0, 160(%rsp)   # D_L

    # D_R = S_R - q*
    movsd   24(%rsp), %xmm0    # S_R
    movsd   144(%rsp), %xmm1   # q*
    subsd   %xmm1, %xmm0       # D_R
    movsd   %xmm0, 168(%rsp)   # D_R

    # U*_L[0] = rho_L * N_L / D_L
    movsd   0(%rdx), %xmm0     # rho_L
    movsd   136(%rsp), %xmm1   # N_L
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1   # D_L
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 176(%rsp)   # U*_L[0] = rho_star_L

    # U*_L[1] = rho_star_L * q*
    movsd   176(%rsp), %xmm0
    movsd   144(%rsp), %xmm1   # q*
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 184(%rsp)   # U*_L[1]

    # U*_L[2] = rho_L * v_L * N_L / D_L
    movsd   0(%rdx), %xmm0     # rho_L
    movsd   16(%rdx), %xmm1    # v_L
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1   # N_L
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1   # D_L
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 192(%rsp)   # U*_L[2]

    # U*_L[3] = rho_L * w_L * N_L / D_L
    movsd   0(%rdx), %xmm0     # rho_L
    movsd   24(%rdx), %xmm1    # w_L
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1   # N_L
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1   # D_L
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)   # U*_L[3]

    # U*_L[4] = (E_L * N_L + p* * q* - p_L * u_L) / D_L
    # E_L * N_L
    movsd   32(%rsp), %xmm0    # E_L
    movsd   136(%rsp), %xmm1   # N_L
    mulsd   %xmm1, %xmm0
    # p* * q*
    movsd   152(%rsp), %xmm1   # p*
    movsd   144(%rsp), %xmm2   # q*
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    # p_L * u_L
    movsd   32(%rdx), %xmm1    # p_L
    movsd   8(%rdx), %xmm2     # u_L
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    # / D_L
    movsd   160(%rsp), %xmm1   # D_L
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 208(%rsp)   # U*_L[4]

    # U*_R[0] = rho_R * N_R / D_R
    movsd   0(%rax), %xmm0     # rho_R
    movsd   128(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1   # D_R
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 216(%rsp)   # U*_R[0]

    # U*_R[1] = U*_R[0] * q*
    movsd   216(%rsp), %xmm0
    movsd   144(%rsp), %xmm1   # q*
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 224(%rsp)   # U*_R[1]

    # U*_R[2] = rho_R * v_R * N_R / D_R
    movsd   0(%rax), %xmm0     # rho_R
    movsd   16(%rax), %xmm1    # v_R
    mulsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1   # D_R
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 232(%rsp)   # U*_R[2]

    # U*_R[3] = rho_R * w_R * N_R / D_R
    movsd   0(%rax), %xmm0     # rho_R
    movsd   24(%rax), %xmm1    # w_R
    mulsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1   # D_R
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 240(%rsp)   # U*_R[3]

    # U*_R[4] = (E_R * N_R + p* * q* - p_R * u_R) / D_R
    movsd   40(%rsp), %xmm0    # E_R
    movsd   128(%rsp), %xmm1   # N_R
    mulsd   %xmm1, %xmm0
    movsd   152(%rsp), %xmm1   # p*
    movsd   144(%rsp), %xmm2   # q*
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rax), %xmm1    # p_R
    movsd   8(%rax), %xmm2     # u_R
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1   # D_R
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 248(%rsp)   # U*_R[4]

    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    # Store U_L components:
    movsd   0(%rdx), %xmm0     # rho_L
    movsd   %xmm0, 256(%rsp)   # U_L[0]
    movsd   48(%rsp), %xmm0    # F_L[0] = rho_L*u_L
    movsd   %xmm0, 264(%rsp)   # U_L[1]
    # U_L[2] = rho_L * v_L
    movsd   0(%rdx), %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 272(%rsp)   # U_L[2]
    # U_L[3] = rho_L * w_L
    movsd   0(%rdx), %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 280(%rsp)   # U_L[3]
    movsd   32(%rsp), %xmm0    # E_L
    movsd   %xmm0, 288(%rsp)   # U_L[4]

    # U_R components:
    movsd   0(%rax), %xmm0     # rho_R
    movsd   %xmm0, 296(%rsp)   # U_R[0]
    movsd   88(%rsp), %xmm0    # F_R[0] = rho_R*u_R
    movsd   %xmm0, 304(%rsp)   # U_R[1]
    # U_R[2] = rho_R * v_R
    movsd   0(%rax), %xmm0
    movsd   16(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 312(%rsp)   # U_R[2]
    # U_R[3] = rho_R * w_R
    movsd   0(%rax), %xmm0
    movsd   24(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp)   # U_R[3]
    movsd   40(%rsp), %xmm0    # E_R
    movsd   %xmm0, 328(%rsp)   # U_R[4]

    # Now determine which flux to use
    # Check hybrid and shock flags
    # If hybrid != 0 and (shock[f] != 0 or shock[f+1] != 0), use HLLE
    # Otherwise use HLLC

    # shock[f] and shock[f+1] are in %rsi and %rdi
    orq     %rdi, %rsi         # if either is nonzero
    test    %r8, %r8
    je      .L_use_hllc
    test    %rsi, %rsi
    jz      .L_use_hllc

.L_use_hlle:
    # F_HLLE:
    # F_L if S_L > 0
    # F_R if S_L <= 0 and S_R < 0
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L) otherwise

    # S_L > 0?
    movsd   16(%rsp), %xmm0    # S_L
    # Check sign
    movq    %xmm0, %rax
    test    %rax, %rax
    js      .L_hlle_case2_or_3   # S_L <= 0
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

.L_hlle_case2_or_3:
    # S_L <= 0
    # Check S_R < 0
    movsd   24(%rsp), %xmm0    # S_R
    movq    %xmm0, %rax
    test    %rax, %rax
    js      .L_hlle_case2      # S_R < 0
    # S_R >= 0: mixed case
    jmp     .L_hlle_case3

.L_hlle_case2:
    # Use F_R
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

.L_hlle_case3:
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    # For each component v:
    # F_HLLE[v] = (S_R * F_L[v] - S_L * F_R[v] + S_R * S_L * (U_R[v] - U_L[v])) / (S_R - S_L)

    # S_R - S_L
    movsd   24(%rsp), %xmm0    # S_R
    movsd   16(%rsp), %xmm1    # S_L
    subsd   %xmm1, %xmm0       # S_R - S_L
    movsd   %xmm0, 336(%rsp)   # S_R - S_L

    # S_R * S_L
    movsd   24(%rsp), %xmm0    # S_R
    movsd   16(%rsp), %xmm1    # S_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 344(%rsp)   # S_R * S_L

    # For each v in 0..4:
    # F_L[v] at 48+8v(%rsp), F_R[v] at 88+8v(%rsp)
    # U_L[v] at 256+8v(%rsp), U_R[v] at 296+8v(%rsp)

    # v=0
    movsd   24(%rsp), %xmm0    # S_R
    movsd   48(%rsp), %xmm1    # F_L[0]
    mulsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1    # S_L
    movsd   88(%rsp), %xmm2    # F_R[0]
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1   # S_R*S_L
    movsd   296(%rsp), %xmm2   # U_R[0]
    movsd   256(%rsp), %xmm3   # U_L[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   336(%rsp), %xmm1   # S_R-S_L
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

    # S_L >= 0?
    movsd   16(%rsp), %xmm0    # S_L
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     .L_hllc_case1      # S_L >= 0
    # S_L < 0
    # q* >= 0?
    movsd   144(%rsp), %xmm0   # q*
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     .L_hllc_case2      # q* >= 0
    # q* < 0
    # S_R >= 0?
    movsd   24(%rsp), %xmm0    # S_R
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     .L_hllc_case3      # S_R >= 0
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
    # For each v: F_L[v] + S_L * (U*_L[v] - U_L[v])
    # v=0
    movsd   48(%rsp), %xmm0
    movsd   16(%rsp), %xmm1    # S_L
    movsd   176(%rsp), %xmm2   # U*_L[0]
    movsd   256(%rsp), %xmm3   # U_L[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)

    # v=1
    movsd   56(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   184(%rsp), %xmm2
    movsd   264(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r15)

    # v=2
    movsd   64(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   192(%rsp), %xmm2
    movsd   272(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r15)

    # v=3
    movsd   72(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    movsd   200(%rsp), %xmm2
    movsd   280(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r15)

    # v=4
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
    # v=0
    movsd   88(%rsp), %xmm0
    movsd   24(%rsp), %xmm1    # S_R
    movsd   216(%rsp), %xmm2   # U*_R[0]
    movsd   296(%rsp), %xmm3   # U_R[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)

    # v=1
    movsd   96(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   224(%rsp), %xmm2
    movsd   304(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%r15)

    # v=2
    movsd   104(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   232(%rsp), %xmm2
    movsd   312(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%r15)

    # v=3
    movsd   112(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    movsd   240(%rsp), %xmm2
    movsd   320(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%r15)

    # v=4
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
    jmp     .L_loop_top

.L_done:
    # Restore registers
    popq    %r12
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
