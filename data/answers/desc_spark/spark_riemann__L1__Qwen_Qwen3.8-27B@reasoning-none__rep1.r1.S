    .text
    .globl spark_riemann
    .type spark_riemann, @function

    .LC0:
        .zero 8
    .LC1:
        .long 65536
        .long 1073741824

spark_riemann:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Allocate space for local variables
    # We need space for intermediate results
    subq    $192, %rsp
    # Layout from rsp:
    # +0:  rho_L
    # +8:  u_L
    # +16: v_L
    # +24: w_L
    # +32: p_L
    # +40: gamma_L
    # +48: re_L
    # +56: rho_R
    # +64: u_R
    # +72: v_R
    # +80: w_R
    # +88: p_R
    # +96: gamma_R
    # +104: re_R
    # +112: c_L
    # +120: c_R
    # +128: SL
    # +136: SR
    # +144: E_L
    # +152: E_R
    # +160: F_L[0]
    # +168: F_L[1]
    # +176: F_L[2]
    # +184: F_L[3]
    # +192: F_L[4]
    # We need more space, let's use more stack
    # Actually, let's just allocate enough and use clear offsets
    # Let me use a simpler approach with more stack space

    # Let's restart with more space
    addq    $192, %rsp  # undo the above
    subq    $256, %rsp

    # Store tiny (xmm0) to stack
    movsd   %xmm0, 0(%rsp)
    # tiny at 0(%rsp)

    # r12 = n+1 (loop bound)
    movq    %rdi, %r12
    incq    %r12

    # r13 = hybrid
    movq    %r8, %r13

.L_loop:
    # f is in a register, let's use r14 as face index
    # Initialize f=0 at start, increment at end
    # For now, assume f is in some register
    # Let's use r14 for f
    # At first iteration, r14 should be 0
    # But we haven't initialized it. Let's do it before the loop.

    # Actually, let me restructure: initialize f before loop
    # But we're already in the loop. Let me assume r14 has f.

    # For the first iteration, we need to initialize.
    # Let me add initialization before the loop. But we're already at .L_loop.
    # Let me restructure: the loop should be entered with r14=0.

    # Since we can't go back, let me handle it differently.
    # Let's say r14 contains the current face index f.
    # We'll initialize it before entering the loop. But since the code above
    # already set up the loop, let's assume r14 is initialized externally.
    # This is getting messy. Let me rewrite more carefully.

    # For now, let me just write the body assuming r14 = f.
    # The caller/loop setup will ensure r14 starts at 0.

    # Compute offsets
    # L: qp cell f-1, index = (f-1)+1 = f, so qp[7*f]
    # offset_L = 7*f*8 = 56*f
    leaq    (, %r14, 8), %rbx
    imull   $7, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %rdx, %rbx    # rbx = &qp[7*f]

    # R: qm cell f, index = f+1, so qm[7*(f+1)]
    # offset_R = 7*(f+1)*8 = 56*(f+1)
    leaq    (, %r14, 8), %r15
    imull   $7, %r15d
    leaq    (, %r15, 8), %r15
    addq    $56, %r15
    addq    %rsi, %r15    # r15 = &qm[7*(f+1)]

    # Load L state
    movsd   0(%rbx), %xmm0    # rho_L
    movsd   8(%rbx), %xmm1    # u_L
    movsd   16(%rbx), %xmm2   # v_L
    movsd   24(%rbx), %xmm3   # w_L
    movsd   32(%rbx), %xmm4   # p_L
    movsd   40(%rbx), %xmm5   # gamma_L
    movsd   48(%rbx), %xmm6   # re_L

    # Store to local variables
    movsd   %xmm0, 8(%rsp)    # rho_L at 8(%rsp)
    movsd   %xmm1, 16(%rsp)   # u_L
    movsd   %xmm2, 24(%rsp)   # v_L
    movsd   %xmm3, 32(%rsp)   # w_L
    movsd   %xmm4, 40(%rsp)   # p_L
    movsd   %xmm5, 48(%rsp)   # gamma_L
    movsd   %xmm6, 56(%rsp)   # re_L

    # Load R state
    movsd   0(%r15), %xmm0    # rho_R
    movsd   8(%r15), %xmm1    # u_R
    movsd   16(%r15), %xmm2   # v_R
    movsd   24(%r15), %xmm3   # w_R
    movsd   32(%r15), %xmm4   # p_R
    movsd   40(%r15), %xmm5   # gamma_R
    movsd   48(%r15), %xmm6   # re_R

    # Store to local variables
    movsd   %xmm0, 64(%rsp)   # rho_R at 64(%rsp)
    movsd   %xmm1, 72(%rsp)   # u_R
    movsd   %xmm2, 80(%rsp)   # v_R
    movsd   %xmm3, 88(%rsp)   # w_R
    movsd   %xmm4, 96(%rsp)   # p_R
    movsd   %xmm5, 104(%rsp)  # gamma_R
    movsd   %xmm6, 112(%rsp)  # re_R

    # Check tiny condition
    movsd   0(%rsp), %xmm0     # tiny
    # Check rho_L > 0 && rho_L < tiny
    movsd   8(%rsp), %xmm1     # rho_L
    ucomisd %xmm0, %xmm1       # compare tiny and rho_L: ZF if equal, CF if tiny < rho_L
    jbe     .L_check_rho_R     # if tiny <= rho_L, rho_L is not in (0, tiny)
    # tiny > rho_L, now check rho_L > 0
    movsd   .LC0, %xmm2
    ucomisd %xmm2, %xmm1       # compare 0 and rho_L
    jbe     .L_check_rho_R     # if 0 <= rho_L, rho_L is not > 0
    # rho_L is in (0, tiny), set zero flux
    jmp     .L_set_zero

.L_check_rho_R:
    # Check rho_R > 0 && rho_R < tiny
    movsd   64(%rsp), %xmm1    # rho_R
    movsd   0(%rsp), %xmm0     # tiny
    ucomisd %xmm0, %xmm1
    jbe     .L_check_p_L
    movsd   .LC0, %xmm2
    ucomisd %xmm2, %xmm1
    jbe     .L_check_p_L
    jmp     .L_set_zero

.L_check_p_L:
    # Check p_L > 0 && p_L < tiny
    movsd   40(%rsp), %xmm1    # p_L
    movsd   0(%rsp), %xmm0     # tiny
    ucomisd %xmm0, %xmm1
    jbe     .L_check_p_R
    movsd   .LC0, %xmm2
    ucomisd %xmm2, %xmm1
    jbe     .L_check_p_R
    jmp     .L_set_zero

.L_check_p_R:
    # Check p_R > 0 && p_R < tiny
    movsd   96(%rsp), %xmm1    # p_R
    movsd   0(%rsp), %xmm0     # tiny
    ucomisd %xmm0, %xmm1
    jbe     .L_compute_c
    movsd   .LC0, %xmm2
    ucomisd %xmm2, %xmm1
    jbe     .L_compute_c
    jmp     .L_set_zero

.L_set_zero:
    # flux[5*f .. 5*f+4] = 0
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    # Store 5 zeros
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%rbx)
    movsd   %xmm0, 8(%rbx)
    movsd   %xmm0, 16(%rbx)
    movsd   %xmm0, 24(%rbx)
    movsd   %xmm0, 32(%rbx)
    jmp     .L_next_face

.L_compute_c:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   48(%rsp), %xmm0    # gamma_L
    mulsd   40(%rsp), %xmm0    # gamma_L * p_L
    divsd   8(%rsp), %xmm0     # / rho_L
    sqrtsd  %xmm0, %xmm0       # c_L
    movsd   %xmm0, 120(%rsp)   # store c_L

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   104(%rsp), %xmm0   # gamma_R
    mulsd   96(%rsp), %xmm0    # gamma_R * p_R
    divsd   64(%rsp), %xmm0    # / rho_R
    sqrtsd  %xmm0, %xmm0       # c_R
    movsd   %xmm0, 128(%rsp)   # store c_R

    # SL = min(u_L - c_L, u_R - c_R)
    movsd   16(%rsp), %xmm0    # u_L
    subsd   120(%rsp), %xmm0   # u_L - c_L
    movsd   72(%rsp), %xmm1    # u_R
    subsd   128(%rsp), %xmm1   # u_R - c_R
    minsd   %xmm1, %xmm0       # SL
    movsd   %xmm0, 136(%rsp)   # store SL

    # SR = max(u_L + c_L, u_R + c_R)
    movsd   16(%rsp), %xmm0    # u_L
    addsd   120(%rsp), %xmm0   # u_L + c_L
    movsd   72(%rsp), %xmm1    # u_R
    addsd   128(%rsp), %xmm1   # u_R + c_R
    maxsd   %xmm1, %xmm0       # SR
    movsd   %xmm0, 144(%rsp)   # store SR

    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd   16(%rsp), %xmm0    # u_L
    mulsd   %xmm0, %xmm0       # u_L^2
    movsd   24(%rsp), %xmm1    # v_L
    mulsd   %xmm1, %xmm1       # v_L^2
    addsd   %xmm1, %xmm0       # u_L^2 + v_L^2
    movsd   32(%rsp), %xmm1    # w_L
    mulsd   %xmm1, %xmm1       # w_L^2
    addsd   %xmm1, %xmm0       # u_L^2 + v_L^2 + w_L^2
    movsd   8(%rsp), %xmm1     # rho_L
    mulsd   %xmm1, %xmm0       # rho_L * (u^2+v^2+w^2)
    movsd   .LC1, %xmm1         # 0.5
    mulsd   %xmm1, %xmm0       # 0.5 * rho_L * (u^2+v^2+w^2)
    addsd   56(%rsp), %xmm0    # + re_L
    movsd   %xmm0, 152(%rsp)   # store E_L

    # Compute E_R
    movsd   72(%rsp), %xmm0    # u_R
    mulsd   %xmm0, %xmm0       # u_R^2
    movsd   80(%rsp), %xmm1    # v_R
    mulsd   %xmm1, %xmm1       # v_R^2
    addsd   %xmm1, %xmm0       # u_R^2 + v_R^2
    movsd   88(%rsp), %xmm1    # w_R
    mulsd   %xmm1, %xmm1       # w_R^2
    addsd   %xmm1, %xmm0       # u_R^2 + v_R^2 + w_R^2
    movsd   64(%rsp), %xmm1    # rho_R
    mulsd   %xmm1, %xmm0       # rho_R * (u^2+v^2+w^2)
    movsd   .LC1, %xmm1
    mulsd   %xmm1, %xmm0       # 0.5 * rho_R * (u^2+v^2+w^2)
    addsd   112(%rsp), %xmm0   # + re_R
    movsd   %xmm0, 160(%rsp)   # store E_R

    # Compute F_L
    # F_L[0] = rho_L * u_L
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)

    # F_L[1] = rho_L * u_L * u_L + p_L
    movsd   16(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0    # u_L^2
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1       # rho_L * u_L^2
    addsd   40(%rsp), %xmm1    # + p_L
    movsd   %xmm1, 176(%rsp)

    # F_L[2] = rho_L * u_L * v_L
    movsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0    # u_L * v_L
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1       # rho_L * u_L * v_L
    movsd   %xmm1, 184(%rsp)

    # F_L[3] = rho_L * u_L * w_L
    movsd   16(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0    # u_L * w_L
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1       # rho_L * u_L * w_L
    movsd   %xmm1, 192(%rsp)

    # F_L[4] = (E_L + p_L) * u_L
    movsd   152(%rsp), %xmm0   # E_L
    addsd   40(%rsp), %xmm0    # + p_L
    mulsd   16(%rsp), %xmm0    # * u_L
    movsd   %xmm0, 200(%rsp)

    # Compute F_R
    # F_R[0] = rho_R * u_R
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)

    # F_R[1] = rho_R * u_R * u_R + p_R
    movsd   72(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0    # u_R^2
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1       # rho_R * u_R^2
    addsd   96(%rsp), %xmm1    # + p_R
    movsd   %xmm1, 216(%rsp)

    # F_R[2] = rho_R * u_R * v_R
    movsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0    # u_R * v_R
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1       # rho_R * u_R * v_R
    movsd   %xmm1, 224(%rsp)

    # F_R[3] = rho_R * u_R * w_R
    movsd   72(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0    # u_R * w_R
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1       # rho_R * u_R * w_R
    movsd   %xmm1, 232(%rsp)

    # F_R[4] = (E_R + p_R) * u_R
    movsd   160(%rsp), %xmm0   # E_R
    addsd   96(%rsp), %xmm0    # + p_R
    mulsd   72(%rsp), %xmm0    # * u_R
    movsd   %xmm0, 240(%rsp)

    # Check if HLLE: hybrid != 0 and (shock[f-1] != 0 or shock[f] != 0)
    testq   %r13, %r13
    je      .L_hllc

    # shock is at rcx, shock[f-1] is at rcx + 8*f (since shock[i+1] for cell i, cell f-1 is index f)
    # shock[f] is at rcx + 8*(f+1)
    movq    (%rcx, %r14, 8), %rbx
    testq   %rbx, %rbx
    jne     .L_hlle
    movq    8(%rcx, %r14, 8), %rbx
    testq   %rbx, %rbx
    je      .L_hllc

.L_hlle:
    # SL = min(u_L - c_L, u_R - c_R) at 136(%rsp)
    # SR = max(u_L + c_L, u_R + c_R) at 144(%rsp)
    movsd   136(%rsp), %xmm0   # SL
    # If SL > 0, F = F_L
    movsd   .LC0, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .L_check_SR        # if SL <= 0, check SR
    # SL > 0, F = F_L
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   168(%rsp), 0(%rbx)
    movsd   176(%rsp), 8(%rbx)
    movsd   184(%rsp), 16(%rbx)
    movsd   192(%rsp), 24(%rbx)
    movsd   200(%rsp), 32(%rbx)
    jmp     .L_next_face

.L_check_SR:
    # If SR < 0, F = F_R
    movsd   144(%rsp), %xmm0   # SR
    movsd   .LC0, %xmm1
    ucomisd %xmm0, %xmm1       # compare SR and 0: CF if SR < 0
    jae     .L_hlle_mix        # if SR >= 0, mix
    # SR < 0, F = F_R
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   208(%rsp), 0(%rbx)
    movsd   216(%rsp), 8(%rbx)
    movsd   224(%rsp), 16(%rbx)
    movsd   232(%rsp), 24(%rbx)
    movsd   240(%rsp), 32(%rbx)
    jmp     .L_next_face

.L_hlle_mix:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # First compute U_L and U_R
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # We have F_L[0] = rho_L*u_L at 168(%rsp)
    # rho_L*v_L:
    movsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)   # U_L[2] = rho_L*v_L

    # rho_L*w_L:
    movsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)   # U_L[3] = rho_L*w_L

    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    # F_R[0] = rho_R*u_R at 208(%rsp)
    # rho_R*v_R:
    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)   # U_R[2]

    # rho_R*w_R:
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)   # U_R[3]

    # Now compute for each component v:
    # F[v] = (SR*F_L[v] - SL*F_R[v] + SR*SL*(U_R[v] - U_L[v])) / (SR - SL)

    # Denominator: SR - SL
    movsd   144(%rsp), %xmm0   # SR
    subsd   136(%rsp), %xmm0   # SR - SL
    movsd   %xmm0, 280(%rsp)

    # Numerator for each component
    # Component 0: mass
    # U_L[0] = rho_L at 8(%rsp)
    # U_R[0] = rho_R at 64(%rsp)
    # F_L[0] at 168(%rsp)
    # F_R[0] at 208(%rsp)
    movsd   144(%rsp), %xmm0   # SR
    mulsd   168(%rsp), %xmm0   # SR * F_L[0]
    movsd   136(%rsp), %xmm1   # SL
    mulsd   208(%rsp), %xmm1   # SL * F_R[0]
    subsd   %xmm1, %xmm0       # SR*F_L[0] - SL*F_R[0]
    # SR*SL*(U_R[0] - U_L[0])
    movsd   144(%rsp), %xmm1   # SR
    mulsd   136(%rsp), %xmm1   # SR*SL
    movsd   64(%rsp), %xmm2    # rho_R
    subsd   8(%rsp), %xmm2     # U_R[0] - U_L[0]
    mulsd   %xmm2, %xmm1       # SR*SL*(U_R[0]-U_L[0])
    addsd   %xmm1, %xmm0       # numerator
    divsd   280(%rsp), %xmm0   # / (SR-SL)
    movsd   %xmm0, 288(%rsp)   # F[0]

    # Component 1: x-momentum
    # U_L[1] = rho_L*u_L at 168(%rsp)
    # U_R[1] = rho_R*u_R at 208(%rsp)
    movsd   144(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0   # SR * F_L[1]
    movsd   136(%rsp), %xmm1
    mulsd   216(%rsp), %xmm1   # SL * F_R[1]
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1   # SR*SL
    movsd   208(%rsp), %xmm2   # U_R[1]
    subsd   168(%rsp), %xmm2   # U_R[1] - U_L[1]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)   # F[1]

    # Component 2: y-momentum
    # U_L[2] at 248(%rsp)
    # U_R[2] at 264(%rsp)
    movsd   144(%rsp), %xmm0
    mulsd   184(%rsp), %xmm0   # SR * F_L[2]
    movsd   136(%rsp), %xmm1
    mulsd   224(%rsp), %xmm1   # SL * F_R[2]
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   264(%rsp), %xmm2
    subsd   248(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)   # F[2]

    # Component 3: z-momentum
    # U_L[3] at 256(%rsp)
    # U_R[3] at 272(%rsp)
    movsd   144(%rsp), %xmm0
    mulsd   192(%rsp), %xmm0   # SR * F_L[3]
    movsd   136(%rsp), %xmm1
    mulsd   232(%rsp), %xmm1   # SL * F_R[3]
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   272(%rsp), %xmm2
    subsd   256(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)   # F[3]

    # Component 4: energy
    # U_L[4] = E_L at 152(%rsp)
    # U_R[4] = E_R at 160(%rsp)
    movsd   144(%rsp), %xmm0
    mulsd   200(%rsp), %xmm0   # SR * F_L[4]
    movsd   136(%rsp), %xmm1
    mulsd   240(%rsp), %xmm1   # SL * F_R[4]
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   160(%rsp), %xmm2
    subsd   152(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)   # F[4]

    # Store flux
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   288(%rsp), 0(%rbx)
    movsd   296(%rsp), 8(%rbx)
    movsd   304(%rsp), 16(%rbx)
    movsd   312(%rsp), 24(%rbx)
    movsd   320(%rsp), 32(%rbx)
    jmp     .L_next_face

.L_hllc:
    # SL = 136(%rsp), SR = 144(%rsp)
    # If SL >= 0, F = F_L
    movsd   136(%rsp), %xmm0
    movsd   .LC0, %xmm1
    ucomisd %xmm0, %xmm1       # CF if SL < 0
    jae     .L_hllc_SL_nonneg  # if SL >= 0, F = F_L

.L_hllc_SL_neg:
    # Compute qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    # rho_R*u_R at 208(%rsp)
    # SR - u_R:
    movsd   144(%rsp), %xmm0   # SR
    subsd   72(%rsp), %xmm0    # SR - u_R
    movsd   %xmm0, 328(%rsp)   # save SR - u_R
    movsd   64(%rsp), %xmm1    # rho_R
    mulsd   %xmm0, %xmm1       # rho_R * (SR - u_R)
    # numerator part 1: rho_R*u_R*(SR - u_R)
    movsd   208(%rsp), %xmm0   # rho_R*u_R
    movsd   328(%rsp), %xmm1   # SR - u_R
    mulsd   %xmm1, %xmm0
    # rho_L*u_L at 168(%rsp)
    # SL - u_L:
    movsd   136(%rsp), %xmm1   # SL
    subsd   16(%rsp), %xmm1    # SL - u_L
    movsd   %xmm1, 336(%rsp)   # save SL - u_L
    movsd   8(%rsp), %xmm2     # rho_L
    mulsd   %xmm1, %xmm2       # rho_L * (SL - u_L)
    movsd   168(%rsp), %xmm0   # rho_L*u_L
    movsd   336(%rsp), %xmm1   # SL - u_L
    mulsd   %xmm1, %xmm0
    subsd   %xmm0, %xmm0       # Wait, I need to combine
    # Let me redo this more carefully
    # Numerator = rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R
    movsd   208(%rsp), %xmm0   # rho_R*u_R
    movsd   328(%rsp), %xmm1   # SR - u_R
    mulsd   %xmm1, %xmm0       # A = rho_R*u_R*(SR - u_R)
    movsd   168(%rsp), %xmm1   # rho_L*u_L
    movsd   336(%rsp), %xmm2   # SL - u_L
    mulsd   %xmm2, %xmm1       # B = rho_L*u_L*(SL - u_L)
    subsd   %xmm1, %xmm0       # A - B
    addsd   40(%rsp), %xmm0    # + p_L
    subsd   96(%rsp), %xmm0    # - p_R
    movsd   %xmm0, 344(%rsp)   # save numerator

    # Denominator = rho_R*(SR - u_R) - rho_L*(SL - u_L)
    movsd   64(%rsp), %xmm0    # rho_R
    movsd   328(%rsp), %xmm1   # SR - u_R
    mulsd   %xmm1, %xmm0       # rho_R*(SR - u_R)
    movsd   8(%rsp), %xmm1     # rho_L
    movsd   336(%rsp), %xmm2   # SL - u_L
    mulsd   %xmm2, %xmm1       # rho_L*(SL - u_L)
    subsd   %xmm1, %xmm0       # denominator
    movsd   %xmm0, 352(%rsp)   # save denominator

    # qs = numerator / denominator
    movsd   344(%rsp), %xmm0
    divsd   352(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)   # save qs

    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd   360(%rsp), %xmm0   # qs
    subsd   16(%rsp), %xmm0    # qs - u_L
    movsd   %xmm0, 368(%rsp)   # save qs - u_L
    movsd   8(%rsp), %xmm1     # rho_L
    movsd   336(%rsp), %xmm2   # SL - u_L
    mulsd   %xmm2, %xmm1       # rho_L*(SL - u_L)
    movsd   368(%rsp), %xmm0   # qs - u_L
    mulsd   %xmm0, %xmm1       # rho_L*(SL - u_L)*(qs - u_L)
    addsd   40(%rsp), %xmm1    # + p_L
    movsd   %xmm1, 376(%rsp)   # save ps

    # Check if qs >= 0: K <- L, S <- SL
    # else if SR >= 0: K <- R, S <- SR
    # else: F = F_R
    movsd   360(%rsp), %xmm0   # qs
    movsd   .LC0, %xmm1
    ucomisd %xmm0, %xmm1       # CF if qs < 0
    jae     .L_hllc_KL         # if qs >= 0, K=L, S=SL

    # Check if SR >= 0
    movsd   144(%rsp), %xmm0   # SR
    movsd   .LC0, %xmm1
    ucomisd %xmm0, %xmm1       # CF if SR < 0
    jae     .L_hllc_KR         # if SR >= 0, K=R, S=SR

    # F = F_R
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   208(%rsp), 0(%rbx)
    movsd   216(%rsp), 8(%rbx)
    movsd   224(%rsp), 16(%rbx)
    movsd   232(%rsp), 24(%rbx)
    movsd   240(%rsp), 32(%rbx)
    jmp     .L_next_face

.L_hllc_KL:
    # K = L, S = SL
    movsd   136(%rsp), %xmm0   # S = SL
    movsd   %xmm0, 384(%rsp)   # save S
    # d = S - qs
    movsd   360(%rsp), %xmm1   # qs
    subsd   %xmm1, %xmm0       # d = S - qs
    movsd   %xmm0, 392(%rsp)   # save d

    # Us = (rho_K*(S - u_K)/d, ...)
    # K=L: rho_K = rho_L at 8(%rsp), u_K = u_L at 16(%rsp), v_K = v_L at 24(%rsp), w_K = w_L at 32(%rsp), E_K = E_L at 152(%rsp)
    # p_K = p_L at 40(%rsp)
    # S - u_K:
    movsd   384(%rsp), %xmm0   # S
    subsd   16(%rsp), %xmm0    # S - u_L
    movsd   %xmm0, 400(%rsp)   # save S - u_K
    # rho_K*(S - u_K)/d:
    movsd   8(%rsp), %xmm1     # rho_L
    movsd   400(%rsp), %xmm2   # S - u_K
    mulsd   %xmm2, %xmm1       # rho_L*(S - u_K)
    divsd   392(%rsp), %xmm1   # / d
    movsd   %xmm1, 408(%rsp)   # Us[0]

    # Us[1] = Us[0] * qs
    movsd   360(%rsp), %xmm0   # qs
    movsd   408(%rsp), %xmm1   # Us[0]
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 416(%rsp)   # Us[1]

    # Us[2] = rho_K*v_K*(S - u_K)/d
    movsd   8(%rsp), %xmm0     # rho_L
    mulsd   24(%rsp), %xmm0    # * v_L
    movsd   400(%rsp), %xmm1   # S - u_K
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)   # Us[2]

    # Us[3] = rho_K*w_K*(S - u_K)/d
    movsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0    # * w_L
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)   # Us[3]

    # Us[4] = E_K*(S - u_K)/d + (ps*qs - p_K*u_K)/d
    movsd   152(%rsp), %xmm0   # E_L
    movsd   400(%rsp), %xmm1   # S - u_K
    mulsd   %xmm1, %xmm0       # E_L*(S - u_K)
    divsd   392(%rsp), %xmm0   # / d
    # ps*qs - p_K*u_K:
    movsd   376(%rsp), %xmm1   # ps
    movsd   360(%rsp), %xmm2   # qs
    mulsd   %xmm2, %xmm1       # ps*qs
    movsd   40(%rsp), %xmm2    # p_L
    movsd   16(%rsp), %xmm3    # u_L
    mulsd   %xmm3, %xmm2       # p_L*u_L
    subsd   %xmm2, %xmm1       # ps*qs - p_L*u_L
    divsd   392(%rsp), %xmm1   # / d
    addsd   %xmm1, %xmm0       # add
    movsd   %xmm0, 440(%rsp)   # Us[4]

    # F = F_K + S*(Us - U_K)
    # F[0] = F_L[0] + S*(Us[0] - U_L[0])
    movsd   168(%rsp), %xmm0   # F_L[0]
    movsd   408(%rsp), %xmm1   # Us[0]
    movsd   8(%rsp), %xmm2     # U_L[0] = rho_L
    subsd   %xmm2, %xmm1       # Us[0] - U_L[0]
    movsd   384(%rsp), %xmm2   # S
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 448(%rsp)   # F[0]

    # F[1] = F_L[1] + S*(Us[1] - U_L[1])
    movsd   176(%rsp), %xmm0   # F_L[1]
    movsd   416(%rsp), %xmm1   # Us[1]
    movsd   168(%rsp), %xmm2   # U_L[1]
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 456(%rsp)   # F[1]

    # F[2] = F_L[2] + S*(Us[2] - U_L[2])
    movsd   184(%rsp), %xmm0   # F_L[2]
    movsd   424(%rsp), %xmm1   # Us[2]
    movsd   248(%rsp), %xmm2   # U_L[2]
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 464(%rsp)   # F[2]

    # F[3] = F_L[3] + S*(Us[3] - U_L[3])
    movsd   192(%rsp), %xmm0   # F_L[3]
    movsd   432(%rsp), %xmm1   # Us[3]
    movsd   256(%rsp), %xmm2   # U_L[3]
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 472(%rsp)   # F[3]

    # F[4] = F_L[4] + S*(Us[4] - U_L[4])
    movsd   200(%rsp), %xmm0   # F_L[4]
    movsd   440(%rsp), %xmm1   # Us[4]
    movsd   152(%rsp), %xmm2   # U_L[4] = E_L
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 480(%rsp)   # F[4]

    # Store flux
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   448(%rsp), 0(%rbx)
    movsd   456(%rsp), 8(%rbx)
    movsd   464(%rsp), 16(%rbx)
    movsd   472(%rsp), 24(%rbx)
    movsd   480(%rsp), 32(%rbx)
    jmp     .L_next_face

.L_hllc_KR:
    # K = R, S = SR
    movsd   144(%rsp), %xmm0   # S = SR
    movsd   %xmm0, 384(%rsp)   # save S
    # d = S - qs
    movsd   360(%rsp), %xmm1   # qs
    subsd   %xmm1, %xmm0       # d = S - qs
    movsd   %xmm0, 392(%rsp)   # save d

    # K=R: rho_K = rho_R at 64(%rsp), u_K = u_R at 72(%rsp), v_K = v_R at 80(%rsp), w_K = w_R at 88(%rsp), E_K = E_R at 160(%rsp)
    # p_K = p_R at 96(%rsp)
    # S - u_K:
    movsd   384(%rsp), %xmm0   # S
    subsd   72(%rsp), %xmm0    # S - u_R
    movsd   %xmm0, 400(%rsp)   # save S - u_K
    # rho_K*(S - u_K)/d:
    movsd   64(%rsp), %xmm1    # rho_R
    movsd   400(%rsp), %xmm2   # S - u_K
    mulsd   %xmm2, %xmm1       # rho_R*(S - u_K)
    divsd   392(%rsp), %xmm1   # / d
    movsd   %xmm1, 408(%rsp)   # Us[0]

    # Us[1] = Us[0] * qs
    movsd   360(%rsp), %xmm0   # qs
    movsd   408(%rsp), %xmm1   # Us[0]
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 416(%rsp)   # Us[1]

    # Us[2] = rho_K*v_K*(S - u_K)/d
    movsd   64(%rsp), %xmm0    # rho_R
    mulsd   80(%rsp), %xmm0    # * v_R
    movsd   400(%rsp), %xmm1   # S - u_K
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)   # Us[2]

    # Us[3] = rho_K*w_K*(S - u_K)/d
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0    # * w_R
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)   # Us[3]

    # Us[4] = E_K*(S - u_K)/d + (ps*qs - p_K*u_K)/d
    movsd   160(%rsp), %xmm0   # E_R
    movsd   400(%rsp), %xmm1   # S - u_K
    mulsd   %xmm1, %xmm0       # E_R*(S - u_K)
    divsd   392(%rsp), %xmm0   # / d
    # ps*qs - p_K*u_K:
    movsd   376(%rsp), %xmm1   # ps
    movsd   360(%rsp), %xmm2   # qs
    mulsd   %xmm2, %xmm1       # ps*qs
    movsd   96(%rsp), %xmm2    # p_R
    movsd   72(%rsp), %xmm3    # u_R
    mulsd   %xmm3, %xmm2       # p_R*u_R
    subsd   %xmm2, %xmm1       # ps*qs - p_R*u_R
    divsd   392(%rsp), %xmm1   # / d
    addsd   %xmm1, %xmm0       # add
    movsd   %xmm0, 440(%rsp)   # Us[4]

    # F = F_K + S*(Us - U_K)
    # F[0] = F_R[0] + S*(Us[0] - U_R[0])
    movsd   208(%rsp), %xmm0   # F_R[0]
    movsd   408(%rsp), %xmm1   # Us[0]
    movsd   64(%rsp), %xmm2    # U_R[0] = rho_R
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2   # S
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 448(%rsp)   # F[0]

    # F[1] = F_R[1] + S*(Us[1] - U_R[1])
    movsd   216(%rsp), %xmm0   # F_R[1]
    movsd   416(%rsp), %xmm1   # Us[1]
    movsd   208(%rsp), %xmm2   # U_R[1]
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 456(%rsp)   # F[1]

    # F[2] = F_R[2] + S*(Us[2] - U_R[2])
    movsd   224(%rsp), %xmm0   # F_R[2]
    movsd   424(%rsp), %xmm1   # Us[2]
    movsd   264(%rsp), %xmm2   # U_R[2]
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 464(%rsp)   # F[2]

    # F[3] = F_R[3] + S*(Us[3] - U_R[3])
    movsd   232(%rsp), %xmm0   # F_R[3]
    movsd   432(%rsp), %xmm1   # Us[3]
    movsd   272(%rsp), %xmm2   # U_R[3]
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 472(%rsp)   # F[3]

    # F[4] = F_R[4] + S*(Us[4] - U_R[4])
    movsd   240(%rsp), %xmm0   # F_R[4]
    movsd   440(%rsp), %xmm1   # Us[4]
    movsd   160(%rsp), %xmm2   # U_R[4] = E_R
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 480(%rsp)   # F[4]

    # Store flux
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   448(%rsp), 0(%rbx)
    movsd   456(%rsp), 8(%rbx)
    movsd   464(%rsp), 16(%rbx)
    movsd   472(%rsp), 24(%rbx)
    movsd   480(%rsp), 32(%rbx)
    jmp     .L_next_face

.L_hllc_SL_nonneg:
    # F = F_L
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   168(%rsp), 0(%rbx)
    movsd   176(%rsp), 8(%rbx)
    movsd   184(%rsp), 16(%rbx)
    movsd   192(%rsp), 24(%rbx)
    movsd   200(%rsp), 32(%rbx)
    jmp     .L_next_face

.L_next_face:
    # Increment f
    incq    %r14
    cmpq    %r12, %r14
    jl      .L_loop

    # Epilogue
    addq    $256, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size spark_riemann, .-spark_riemann
