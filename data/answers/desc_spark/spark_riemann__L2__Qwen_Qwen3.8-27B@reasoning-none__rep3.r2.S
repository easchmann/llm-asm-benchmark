    .file   "spark_riemann.S"
    .globl  spark_riemann
    .text
    .p2align 4
    .type   spark_riemann, @function
spark_riemann:
    # System V calling convention:
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8  = hybrid
    # xmm0 = tiny
    # r9  = flux

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save tiny to stack
    subq    $8, %rsp
    movsd   %xmm0, 0(%rsp)      # save tiny

    movq    %rdi, %r15        # n
    test    %r8, %r8
    setne   %dil               # dil = (hybrid != 0)

    # f = 0
    xorl    %esi, %esi        # f = 0
    leaq    0(%rsi), %r11     # r11 will be used for pointers; start at qm

    # We'll use rsi as the face index counter
    # r11 = pointer to flux[5*f]
    # r13 = pointer to left state (qp[7*f])
    # r14 = pointer to right state (qm[7*(f+1)])

.Lloop:
    # For face f:
    # Left state L = qp of cell f-1 => qp index base = 7*f
    # Right state R = qm of cell f => qm index base = 7*(f+1)

    movq    %rsi, %rax
    imulq   $7, %rax           # rax = 7*f
    leaq    (%rdx,%rax), %r13  # r13 = &qp[7*f]  (left state)
    leaq    7(%rax), %r14      # r14 = 7*f + 7 = 7*(f+1)
    leaq    (%rsi,%r14), %r12  # r12 = &qm[7*(f+1)] (right state)

    # flux pointer: flux[5*f]
    movq    %rsi, %rax
    imulq   $5, %rax           # rax = 5*f
    leaq    (%r9,%rax,8), %r14  # r14 = &flux[5*f]

    # shock flags: shock[f] and shock[f+1]
    leaq    (%rcx,%rsi,8), %r11  # r11 = &shock[f]
    movq    (%r11), %rax          # rax = shock[f]
    orq     8(%r11), %rax         # rax |= shock[f+1]
    test    %dil, %dil
    jz      .Lno_hybrid_check
    test    %rax, %rax
    jz      .Lno_hybrid_check
    # hybrid && (shock flag nonzero) => use HLLE
    setne   %sil                # sil = 1 for HLLE
    jmp     .Lcheck_tau
.Lno_hybrid_check:
    xor     %sil, %sil           # sil = 0 for HLLC

.Lcheck_tau:
    # Load tiny
    movsd   0(%rsp), %xmm0    # tiny

    # Check if (0 < rho_s < tau) or (0 < p_s < tau) for either side
    # rho_L = qp[7*f + 0], p_L = qp[7*f + 4]
    # rho_R = qm[7*(f+1) + 0], p_R = qm[7*(f+1) + 4]
    movsd   (%r13), %xmm1        # rho_L
    movsd   32(%r13), %xmm2      # p_L (offset 4*8=32)
    movsd   (%r12), %xmm3        # rho_R
    movsd   32(%r12), %xmm4      # p_R (offset 4*8=32)

    # Check 0 < rho_L < tau
    xorpd   %xmm5, %xmm5
    ucomisd %xmm5, %xmm1
    jbe     .Lcheck_p_L          # rho_L <= 0, skip
    ucomisd %xmm1, %xmm0
    jae     .Lcheck_p_L          # rho_L >= tau, skip
    jmp     .Lflux_zero          # 0 < rho_L < tau

.Lcheck_p_L:
    # Check 0 < p_L < tau
    ucomisd %xmm5, %xmm2
    jbe     .Lcheck_rho_R        # p_L <= 0, skip
    ucomisd %xmm2, %xmm0
    jae     .Lcheck_rho_R        # p_L >= tau, skip
    jmp     .Lflux_zero          # 0 < p_L < tau

.Lcheck_rho_R:
    # Check 0 < rho_R < tau
    ucomisd %xmm5, %xmm3
    jbe     .Lcheck_p_R          # rho_R <= 0, skip
    ucomisd %xmm3, %xmm0
    jae     .Lcheck_p_R          # rho_R >= tau, skip
    jmp     .Lflux_zero          # 0 < rho_R < tau

.Lcheck_p_R:
    # Check 0 < p_R < tau
    ucomisd %xmm5, %xmm4
    jbe     .Lcompute            # p_R <= 0, OK
    ucomisd %xmm4, %xmm0
    jae     .Lcompute            # p_R >= tau, OK
    jmp     .Lflux_zero          # 0 < p_R < tau

.Lflux_zero:
    # Set flux[5*f .. 5*f+4] = 0
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, 0(%r14)
    movsd   %xmm1, 8(%r14)
    movsd   %xmm1, 16(%r14)
    movsd   %xmm1, 24(%r14)
    movsd   %xmm1, 32(%r14)
    jmp     .Lnext_face

.Lcompute:
    # Load all values
    # Left state (qp[7*f]):
    # [0]=rho_L, [1]=u_L, [2]=v_L, [3]=w_L, [4]=p_L, [5]=gamma_L, [6]=eps_L
    movsd   (%r13), %xmm1        # rho_L
    movsd   8(%r13), %xmm2       # u_L
    movsd   16(%r13), %xmm3      # v_L
    movsd   24(%r13), %xmm4      # w_L
    movsd   32(%r13), %xmm5      # p_L
    movsd   40(%r13), %xmm6      # gamma_L
    movsd   48(%r13), %xmm7      # eps_L

    # Right state (qm[7*(f+1)]):
    movsd   (%r12), %xmm8        # rho_R
    movsd   8(%r12), %xmm9       # u_R
    movsd   16(%r12), %xmm10     # v_R
    movsd   24(%r12), %xmm11     # w_R
    movsd   32(%r12), %xmm12     # p_R
    movsd   40(%r12), %xmm13     # gamma_R
    movsd   48(%r12), %xmm14     # eps_R

    # a_L^2 = gamma_L * p_L / rho_L
    mulsd   %xmm5, %xmm6         # gamma_L * p_L
    divsd   %xmm1, %xmm6         # a_L^2
    sqrtsd  %xmm6, %xmm6         # c_L

    # a_R^2 = gamma_R * p_R / rho_R
    mulsd   %xmm12, %xmm13       # gamma_R * p_R
    divsd   %xmm8, %xmm13        # a_R^2
    sqrtsd  %xmm13, %xmm13       # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    subsd   %xmm6, %xmm2         # u_L - c_L
    movsd   %xmm9, %xmm15        # u_R
    subsd   %xmm13, %xmm15       # u_R - c_R
    minsd   %xmm15, %xmm2        # S_L in xmm2
    movsd   %xmm2, -32(%rbp)     # save S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   8(%r13), %xmm15      # u_L
    addsd   %xmm6, %xmm15        # u_L + c_L
    movsd   8(%r12), %xmm14      # u_R
    addsd   %xmm13, %xmm14       # u_R + c_R
    maxsd   %xmm15, %xmm14       # S_R in xmm14
    movsd   %xmm14, -40(%rbp)    # save S_R

    # Reload u_L, u_R
    movsd   8(%r13), %xmm2       # u_L
    movsd   8(%r12), %xmm9       # u_R

    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    mulsd   %xmm2, %xmm2         # u_L^2
    movsd   %xmm3, %xmm15
    mulsd   %xmm15, %xmm15       # v_L^2
    addsd   %xmm15, %xmm2        # u_L^2 + v_L^2
    movsd   %xmm4, %xmm15
    mulsd   %xmm15, %xmm15       # w_L^2
    addsd   %xmm15, %xmm2        # u_L^2 + v_L^2 + w_L^2
    mulsd   %xmm1, %xmm2         # rho_L * (...)
    movsd   $0.5, %xmm15
    mulsd   %xmm15, %xmm2        # 0.5 * rho_L * (...)
    addsd   %xmm7, %xmm2         # E_L in xmm2
    movsd   %xmm2, -56(%rbp)     # save E_L

    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R
    mulsd   %xmm9, %xmm9         # u_R^2
    movsd   %xmm10, %xmm15
    mulsd   %xmm15, %xmm15       # v_R^2
    addsd   %xmm15, %xmm9        # u_R^2 + v_R^2
    movsd   %xmm11, %xmm15
    mulsd   %xmm15, %xmm15       # w_R^2
    addsd   %xmm15, %xmm9        # u_R^2 + v_R^2 + w_R^2
    mulsd   %xmm8, %xmm9         # rho_R * (...)
    movsd   $0.5, %xmm15
    mulsd   %xmm15, %xmm9        # 0.5 * rho_R * (...)
    addsd   %xmm14, %xmm9        # E_R in xmm9
    movsd   %xmm9, -64(%rbp)     # save E_R

    # F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    # F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R)
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)

    # Let me compute these and save to memory
    # F_L
    movsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15        # rho_L*u_L
    movsd   %xmm15, -72(%rbp)    # F_L[0]

    movsd   %xmm15, %xmm14
    mulsd   %xmm2, %xmm14        # rho_L*u_L^2
    addsd   %xmm5, %xmm14        # + p_L
    movsd   %xmm14, -80(%rbp)    # F_L[1]

    movsd   %xmm15, %xmm14
    mulsd   %xmm3, %xmm14        # rho_L*u_L*v_L
    movsd   %xmm14, -88(%rbp)    # F_L[2]

    movsd   %xmm15, %xmm14
    mulsd   %xmm4, %xmm14        # rho_L*u_L*w_L
    movsd   %xmm14, -96(%rbp)    # F_L[3]

    movsd   -56(%rbp), %xmm14    # E_L
    addsd   %xmm5, %xmm14        # E_L + p_L
    mulsd   %xmm2, %xmm14        # (E_L+p_L)*u_L
    movsd   %xmm14, -104(%rbp)   # F_L[4]

    # U_L
    movsd   %xmm1, -112(%rbp)    # U_L[0] = rho_L
    movsd   %xmm15, -120(%rbp)   # U_L[1] = rho_L*u_L
    movsd   %xmm1, %xmm14
    mulsd   %xmm3, %xmm14        # rho_L*v_L
    movsd   %xmm14, -128(%rbp)   # U_L[2]
    movsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14        # rho_L*w_L
    movsd   %xmm14, -136(%rbp)   # U_L[3]
    movsd   -56(%rbp), %xmm14    # E_L
    movsd   %xmm14, -144(%rbp)   # U_L[4]

    # F_R
    movsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15        # rho_R*u_R
    movsd   %xmm15, -152(%rbp)   # F_R[0]

    movsd   %xmm15, %xmm14
    mulsd   %xmm9, %xmm14        # rho_R*u_R^2
    addsd   %xmm12, %xmm14       # + p_R
    movsd   %xmm14, -160(%rbp)   # F_R[1]

    movsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14       # rho_R*u_R*v_R
    movsd   %xmm14, -168(%rbp)   # F_R[2]

    movsd   %xmm15, %xmm14
    mulsd   %xmm11, %xmm14       # rho_R*u_R*w_R
    movsd   %xmm14, -176(%rbp)   # F_R[3]

    movsd   -64(%rbp), %xmm14    # E_R
    addsd   %xmm12, %xmm14       # E_R + p_R
    mulsd   %xmm9, %xmm14        # (E_R+p_R)*u_R
    movsd   %xmm14, -184(%rbp)   # F_R[4]

    # U_R
    movsd   %xmm8, -192(%rbp)    # U_R[0] = rho_R
    movsd   %xmm15, -200(%rbp)   # U_R[1] = rho_R*u_R
    movsd   %xmm8, %xmm14
    mulsd   %xmm10, %xmm14       # rho_R*v_R
    movsd   %xmm14, -208(%rbp)   # U_R[2]
    movsd   %xmm8, %xmm14
    mulsd   %xmm11, %xmm14       # rho_R*w_R
    movsd   %xmm14, -216(%rbp)   # U_R[3]
    movsd   -64(%rbp), %xmm14    # E_R
    movsd   %xmm14, -224(%rbp)   # U_R[4]

    # N_L = S_L - u_L
    movsd   -32(%rbp), %xmm6     # S_L
    subsd   %xmm2, %xmm6         # N_L in xmm6

    # N_R = S_R - u_R
    movsd   -40(%rbp), %xmm13    # S_R
    subsd   %xmm9, %xmm13        # N_R in xmm13

    # denom = rho_R*N_R - rho_L*N_L
    movsd   %xmm8, %xmm15
    mulsd   %xmm13, %xmm15       # rho_R*N_R
    movsd   %xmm1, %xmm14
    mulsd   %xmm6, %xmm14        # rho_L*N_L
    subsd   %xmm14, %xmm15       # denom in xmm15

    # num = rho_R*u_R*N_R - rho_L*u_L*N_L + p_L - p_R
    movsd   %xmm8, %xmm14
    mulsd   %xmm9, %xmm14        # rho_R*u_R
    mulsd   %xmm13, %xmm14       # rho_R*u_R*N_R
    movsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15        # rho_L*u_L
    mulsd   %xmm6, %xmm15        # rho_L*u_L*N_L
    subsd   %xmm15, %xmm14       # rho_R*u_R*N_R - rho_L*u_L*N_L
    addsd   %xmm5, %xmm14        # + p_L
    subsd   %xmm12, %xmm14       # - p_R

    # q* = num/denom
    divsd   %xmm15, %xmm14       # q* in xmm14
    movsd   %xmm14, -232(%rbp)   # save q*

    # p* = rho_L*N_L*(q* - u_L) + p_L
    movsd   %xmm14, %xmm15
    subsd   %xmm2, %xmm15        # q* - u_L
    movsd   %xmm1, %xmm14
    mulsd   %xmm6, %xmm14        # rho_L*N_L
    mulsd   %xmm15, %xmm14       # rho_L*N_L*(q* - u_L)
    addsd   %xmm5, %xmm14        # p* in xmm14
    movsd   %xmm14, -240(%rbp)   # save p*

    # D_L = S_L - q*
    movsd   -32(%rbp), %xmm15    # S_L
    movsd   -232(%rbp), %xmm14   # q*
    subsd   %xmm14, %xmm15       # D_L in xmm15
    movsd   %xmm15, -248(%rbp)   # save D_L

    # D_R = S_R - q*
    movsd   -40(%rbp), %xmm14    # S_R
    movsd   -232(%rbp), %xmm15   # q*
    subsd   %xmm15, %xmm14       # D_R in xmm14
    movsd   %xmm14, -256(%rbp)   # save D_R

    # U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p**q* - p_L*u_L)/D_L)
    # Let me compute rho_L*N_L/D_L first
    movsd   %xmm1, %xmm15        # rho_L
    mulsd   %xmm6, %xmm15        # rho_L*N_L
    movsd   -248(%rbp), %xmm14   # D_L
    divsd   %xmm14, %xmm15       # rho_L*N_L/D_L in xmm15
    movsd   %xmm15, -264(%rbp)   # save for reuse

    # U*_L[0] = rho_L*N_L/D_L
    movsd   %xmm15, 0(%r14)      # U*_L[0]

    # U*_L[1] = (rho_L*N_L/D_L)*q*
    movsd   -232(%rbp), %xmm14   # q*
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 8(%r14)     # U*_L[1]

    # U*_L[2] = rho_L*v_L*N_L/D_L
    movsd   16(%r13), %xmm14     # v_L
    movsd   %xmm1, %xmm15
    mulsd   %xmm14, %xmm15       # rho_L*v_L
    mulsd   %xmm6, %xmm15        # rho_L*v_L*N_L
    movsd   -248(%rbp), %xmm14   # D_L
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 16(%r14)    # U*_L[2]

    # U*_L[3] = rho_L*w_L*N_L/D_L
    movsd   24(%r13), %xmm14     # w_L
    movsd   %xmm1, %xmm15
    mulsd   %xmm14, %xmm15       # rho_L*w_L
    mulsd   %xmm6, %xmm15        # rho_L*w_L*N_L
    movsd   -248(%rbp), %xmm14   # D_L
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 24(%r14)    # U*_L[3]

    # U*_L[4] = (E_L*N_L + p**q* - p_L*u_L)/D_L
    movsd   -56(%rbp), %xmm15    # E_L
    mulsd   %xmm6, %xmm15        # E_L*N_L
    movsd   -240(%rbp), %xmm14   # p*
    movsd   -232(%rbp), %xmm6    # q*
    mulsd   %xmm6, %xmm14        # p**q*
    addsd   %xmm14, %xmm15       # E_L*N_L + p**q*
    movsd   8(%r13), %xmm14      # u_L
    movsd   32(%r13), %xmm6      # p_L
    mulsd   %xmm14, %xmm6        # p_L*u_L
    subsd   %xmm6, %xmm15        # E_L*N_L + p**q* - p_L*u_L
    movsd   -248(%rbp), %xmm14   # D_L
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 32(%r14)    # U*_L[4]

    # U*_R = (rho_R*N_R/D_R, (rho_R*N_R/D_R)*q*, rho_R*v_R*N_R/D_R, rho_R*w_R*N_R/D_R, (E_R*N_R + p**q* - p_R*u_R)/D_R)
    # Let me compute rho_R*N_R/D_R first
    movsd   %xmm8, %xmm15        # rho_R
    mulsd   %xmm13, %xmm15       # rho_R*N_R
    movsd   -256(%rbp), %xmm14   # D_R
    divsd   %xmm14, %xmm15       # rho_R*N_R/D_R in xmm15
    movsd   %xmm15, -272(%rbp)   # save for reuse

    # U*_R[0] = rho_R*N_R/D_R
    movsd   %xmm15, 40(%r14)    # U*_R[0]

    # U*_R[1] = (rho_R*N_R/D_R)*q*
    movsd   -232(%rbp), %xmm14   # q*
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 48(%r14)    # U*_R[1]

    # U*_R[2] = rho_R*v_R*N_R/D_R
    movsd   16(%r12), %xmm14     # v_R
    movsd   %xmm8, %xmm15
    mulsd   %xmm14, %xmm15       # rho_R*v_R
    mulsd   %xmm13, %xmm15       # rho_R*v_R*N_R
    movsd   -256(%rbp), %xmm14   # D_R
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 56(%r14)    # U*_R[2]

    # U*_R[3] = rho_R*w_R*N_R/D_R
    movsd   24(%r12), %xmm14     # w_R
    movsd   %xmm8, %xmm15
    mulsd   %xmm14, %xmm15       # rho_R*w_R
    mulsd   %xmm13, %xmm15       # rho_R*w_R*N_R
    movsd   -256(%rbp), %xmm14   # D_R
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 64(%r14)    # U*_R[3]

    # U*_R[4] = (E_R*N_R + p**q* - p_R*u_R)/D_R
    movsd   -64(%rbp), %xmm15    # E_R
    mulsd   %xmm13, %xmm15       # E_R*N_R
    movsd   -240(%rbp), %xmm14   # p*
    movsd   -232(%rbp), %xmm6    # q*
    mulsd   %xmm6, %xmm14        # p**q*
    addsd   %xmm14, %xmm15       # E_R*N_R + p**q*
    movsd   8(%r12), %xmm14      # u_R
    movsd   32(%r12), %xmm6      # p_R
    mulsd   %xmm14, %xmm6        # p_R*u_R
    subsd   %xmm6, %xmm15        # E_R*N_R + p**q* - p_R*u_R
    movsd   -256(%rbp), %xmm14   # D_R
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 72(%r14)    # U*_R[4]

    # Now decide which flux to use
    # If hybrid && (shock flag nonzero), use HLLE
    # Otherwise, use HLLC

    test    %sil, %sil
    jz      .Luse_hllc

.Luse_hlle:
    # F_HLLE = F_L if S_L > 0
    #         F_R if S_L <= 0 and S_R < 0
    #         (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L) otherwise
    movsd   -32(%rbp), %xmm6     # S_L
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm6
    ja      .Lhlle_FL

    # S_L <= 0, check S_R
    movsd   -40(%rbp), %xmm14    # S_R
    ucomisd %xmm15, %xmm14
    jb      .Lhlle_FR

    # S_L <= 0 and S_R >= 0: use formula
    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    # Load F_L and F_R from memory
    movsd   -72(%rbp), %xmm2     # F_L[0]
    movsd   -80(%rbp), %xmm3     # F_L[1]
    movsd   -88(%rbp), %xmm4     # F_L[2]
    movsd   -96(%rbp), %xmm5     # F_L[3]
    movsd   -104(%rbp), %xmm7    # F_L[4]

    movsd   -152(%rbp), %xmm15   # F_R[0]
    movsd   -160(%rbp), %xmm10   # F_R[1]
    movsd   -168(%rbp), %xmm11   # F_R[2]
    movsd   -176(%rbp), %xmm13   # F_R[3]
    movsd   -184(%rbp), %xmm14   # F_R[4]

    # S_R*F_L
    movsd   -40(%rbp), %xmm6     # S_R
    mulsd   %xmm2, %xmm6         # S_R*F_L[0]
    movsd   %xmm6, -280(%rbp)

    movsd   -40(%rbp), %xmm6
    mulsd   %xmm3, %xmm6         # S_R*F_L[1]
    movsd   %xmm6, -288(%rbp)

    movsd   -40(%rbp), %xmm6
    mulsd   %xmm4, %xmm6         # S_R*F_L[2]
    movsd   %xmm6, -296(%rbp)

    movsd   -40(%rbp), %xmm6
    mulsd   %xmm5, %xmm6         # S_R*F_L[3]
    movsd   %xmm6, -304(%rbp)

    movsd   -40(%rbp), %xmm6
    mulsd   %xmm7, %xmm6         # S_R*F_L[4]
    movsd   %xmm6, -312(%rbp)

    # S_L*F_R
    movsd   -32(%rbp), %xmm6     # S_L
    movsd   -152(%rbp), %xmm15   # F_R[0]
    mulsd   %xmm15, %xmm6        # S_L*F_R[0]
    movsd   %xmm6, -320(%rbp)

    movsd   -32(%rbp), %xmm6
    movsd   -160(%rbp), %xmm15   # F_R[1]
    mulsd   %xmm15, %xmm6        # S_L*F_R[1]
    movsd   %xmm6, -328(%rbp)

    movsd   -32(%rbp), %xmm6
    movsd   -168(%rbp), %xmm15   # F_R[2]
    mulsd   %xmm15, %xmm6        # S_L*F_R[2]
    movsd   %xmm6, -336(%rbp)

    movsd   -32(%rbp), %xmm6
    movsd   -176(%rbp), %xmm15   # F_R[3]
    mulsd   %xmm15, %xmm6        # S_L*F_R[3]
    movsd   %xmm6, -344(%rbp)

    movsd   -32(%rbp), %xmm6
    movsd   -184(%rbp), %xmm15   # F_R[4]
    mulsd   %xmm15, %xmm6        # S_L*F_R[4]
    movsd   %xmm6, -352(%rbp)

    # S_R*S_L
    movsd   -40(%rbp), %xmm6     # S_R
    movsd   -32(%rbp), %xmm15    # S_L
    mulsd   %xmm15, %xmm6        # S_R*S_L
    movsd   %xmm6, -360(%rbp)

    # U_R - U_L
    movsd   -112(%rbp), %xmm2    # U_L[0]
    movsd   -192(%rbp), %xmm3    # U_R[0]
    subsd   %xmm2, %xmm3         # U_R[0]-U_L[0]
    movsd   %xmm3, -368(%rbp)

    movsd   -120(%rbp), %xmm2    # U_L[1]
    movsd   -200(%rbp), %xmm3    # U_R[1]
    subsd   %xmm2, %xmm3         # U_R[1]-U_L[1]
    movsd   %xmm3, -376(%rbp)

    movsd   -128(%rbp), %xmm2    # U_L[2]
    movsd   -208(%rbp), %xmm3    # U_R[2]
    subsd   %xmm2, %xmm3         # U_R[2]-U_L[2]
    movsd   %xmm3, -384(%rbp)

    movsd   -136(%rbp), %xmm2    # U_L[3]
    movsd   -216(%rbp), %xmm3    # U_R[3]
    subsd   %xmm2, %xmm3         # U_R[3]-U_L[3]
    movsd   %xmm3, -392(%rbp)

    movsd   -144(%rbp), %xmm2    # U_L[4]
    movsd   -224(%rbp), %xmm3    # U_R[4]
    subsd   %xmm2, %xmm3         # U_R[4]-U_L[4]
    movsd   %xmm3, -400(%rbp)

    # S_R*S_L*(U_R-U_L)
    movsd   -360(%rbp), %xmm6    # S_R*S_L
    movsd   -368(%rbp), %xmm15   # U_R[0]-U_L[0]
    mulsd   %xmm15, %xmm6        # S_R*S_L*(U_R-U_L)[0]
    movsd   %xmm6, -408(%rbp)

    movsd   -360(%rbp), %xmm6
    movsd   -376(%rbp), %xmm15   # U_R[1]-U_L[1]
    mulsd   %xmm15, %xmm6        # S_R*S_L*(U_R-U_L)[1]
    movsd   %xmm6, -416(%rbp)

    movsd   -360(%rbp), %xmm6
    movsd   -384(%rbp), %xmm15   # U_R[2]-U_L[2]
    mulsd   %xmm15, %xmm6        # S_R*S_L*(U_R-U_L)[2]
    movsd   %xmm6, -424(%rbp)

    movsd   -360(%rbp), %xmm6
    movsd   -392(%rbp), %xmm15   # U_R[3]-U_L[3]
    mulsd   %xmm15, %xmm6        # S_R*S_L*(U_R-U_L)[3]
    movsd   %xmm6, -432(%rbp)

    movsd   -360(%rbp), %xmm6
    movsd   -400(%rbp), %xmm15   # U_R[4]-U_L[4]
    mulsd   %xmm15, %xmm6        # S_R*S_L*(U_R-U_L)[4]
    movsd   %xmm6, -440(%rbp)

    # S_R - S_L
    movsd   -40(%rbp), %xmm6     # S_R
    movsd   -32(%rbp), %xmm15    # S_L
    subsd   %xmm15, %xmm6        # S_R - S_L
    movsd   %xmm6, -448(%rbp)

    # F_HLLE[0] = (S_R*F_L[0] - S_L*F_R[0] + S_R*S_L*(U_R-U_L)[0]) / (S_R-S_L)
    movsd   -280(%rbp), %xmm2    # S_R*F_L[0]
    movsd   -320(%rbp), %xmm3    # S_L*F_R[0]
    subsd   %xmm3, %xmm2         # S_R*F_L[0] - S_L*F_R[0]
    movsd   -408(%rbp), %xmm3    # S_R*S_L*(U_R-U_L)[0]
    addsd   %xmm3, %xmm2         # numerator
    movsd   -448(%rbp), %xmm3    # S_R-S_L
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 0(%r14)      # F_HLLE[0]

    # F_HLLE[1]
    movsd   -288(%rbp), %xmm2    # S_R*F_L[1]
    movsd   -328(%rbp), %xmm3    # S_L*F_R[1]
    subsd   %xmm3, %xmm2
    movsd   -416(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   -448(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 8(%r14)      # F_HLLE[1]

    # F_HLLE[2]
    movsd   -296(%rbp), %xmm2    # S_R*F_L[2]
    movsd   -336(%rbp), %xmm3    # S_L*F_R[2]
    subsd   %xmm3, %xmm2
    movsd   -424(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   -448(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 16(%r14)     # F_HLLE[2]

    # F_HLLE[3]
    movsd   -304(%rbp), %xmm2    # S_R*F_L[3]
    movsd   -344(%rbp), %xmm3    # S_L*F_R[3]
    subsd   %xmm3, %xmm2
    movsd   -432(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   -448(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 24(%r14)     # F_HLLE[3]

    # F_HLLE[4]
    movsd   -312(%rbp), %xmm2    # S_R*F_L[4]
    movsd   -352(%rbp), %xmm3    # S_L*F_R[4]
    subsd   %xmm3, %xmm2
    movsd   -440(%rbp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   -448(%rbp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 32(%r14)     # F_HLLE[4]

    jmp     .Lnext_face

.Lhlle_FL:
    # F_HLLE = F_L
    movsd   -72(%rbp), %xmm2     # F_L[0]
    movsd   %xmm2, 0(%r14)
    movsd   -80(%rbp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   -88(%rbp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   -96(%rbp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   -104(%rbp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Lhlle_FR:
    # F_HLLE = F_R
    movsd   -152(%rbp), %xmm2    # F_R[0]
    movsd   %xmm2, 0(%r14)
    movsd   -160(%rbp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   -168(%rbp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   -176(%rbp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   -184(%rbp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Luse_hllc:
    # F_HLLC = F_L if S_L >= 0
    #         F_L + S_L*(U*_L - U_L) if S_L < 0 and q* >= 0
    #         F_R + S_R*(U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
    #         F_R otherwise
    movsd   -32(%rbp), %xmm6     # S_L
    xorpd   %xmm15, %xmm15
    ucomisd %xmm6, %xmm15
    jae     .Lhllc_FL

    # S_L < 0, check q*
    movsd   -232(%rbp), %xmm14   # q*
    ucomisd %xmm15, %xmm14
    jae     .Lhllc_FL_SL

    # q* < 0, check S_R
    movsd   -40(%rbp), %xmm15    # S_R
    ucomisd %xmm6, %xmm15
    jae     .Lhllc_FR_SR

    # S_R < 0: use F_R
    jmp     .Lhllc_FR

.Lhllc_FL:
    # F_HLLC = F_L
    movsd   -72(%rbp), %xmm2     # F_L[0]
    movsd   %xmm2, 0(%r14)
    movsd   -80(%rbp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   -88(%rbp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   -96(%rbp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   -104(%rbp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Lhllc_FL_SL:
    # F_HLLC = F_L + S_L*(U*_L - U_L)
    # U*_L is in r14+0..32, U_L is in memory
    # F_L is in memory
    movsd   -32(%rbp), %xmm6     # S_L
    # U*_L[0] - U_L[0]
    movsd   0(%r14), %xmm2
    movsd   -112(%rbp), %xmm3    # U_L[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2         # S_L*(U*_L[0]-U_L[0])
    movsd   -72(%rbp), %xmm3     # F_L[0]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 0(%r14)

    # U*_L[1] - U_L[1]
    movsd   8(%r14), %xmm2
    movsd   -120(%rbp), %xmm3    # U_L[1]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -80(%rbp), %xmm3     # F_L[1]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 8(%r14)

    # U*_L[2] - U_L[2]
    movsd   16(%r14), %xmm2
    movsd   -128(%rbp), %xmm3    # U_L[2]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -88(%rbp), %xmm3     # F_L[2]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 16(%r14)

    # U*_L[3] - U_L[3]
    movsd   24(%r14), %xmm2
    movsd   -136(%rbp), %xmm3    # U_L[3]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -96(%rbp), %xmm3     # F_L[3]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 24(%r14)

    # U*_L[4] - U_L[4]
    movsd   32(%r14), %xmm2
    movsd   -144(%rbp), %xmm3    # U_L[4]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -104(%rbp), %xmm3    # F_L[4]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 32(%r14)
    jmp     .Lnext_face

.Lhllc_FR_SR:
    # F_HLLC = F_R + S_R*(U*_R - U_R)
    # U*_R is in r14+40..72, U_R is in memory
    # F_R is in memory
    movsd   -40(%rbp), %xmm6     # S_R
    # U*_R[0] - U_R[0]
    movsd   40(%r14), %xmm2
    movsd   -192(%rbp), %xmm3    # U_R[0]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2         # S_R*(U*_R[0]-U_R[0])
    movsd   -152(%rbp), %xmm3    # F_R[0]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 0(%r14)

    # U*_R[1] - U_R[1]
    movsd   48(%r14), %xmm2
    movsd   -200(%rbp), %xmm3    # U_R[1]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -160(%rbp), %xmm3    # F_R[1]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 8(%r14)

    # U*_R[2] - U_R[2]
    movsd   56(%r14), %xmm2
    movsd   -208(%rbp), %xmm3    # U_R[2]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -168(%rbp), %xmm3    # F_R[2]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 16(%r14)

    # U*_R[3] - U_R[3]
    movsd   64(%r14), %xmm2
    movsd   -216(%rbp), %xmm3    # U_R[3]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -176(%rbp), %xmm3    # F_R[3]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 24(%r14)

    # U*_R[4] - U_R[4]
    movsd   72(%r14), %xmm2
    movsd   -224(%rbp), %xmm3    # U_R[4]
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   -184(%rbp), %xmm3    # F_R[4]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 32(%r14)
    jmp     .Lnext_face

.Lhllc_FR:
    # F_HLLC = F_R
    movsd   -152(%rbp), %xmm2    # F_R[0]
    movsd   %xmm2, 0(%r14)
    movsd   -160(%rbp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   -168(%rbp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   -176(%rbp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   -184(%rbp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Lnext_face:
    incq    %rsi
    cmpq    %r15, %rsi
    jle     .Lloop

.Ldone:
    addq    $8, %rsp
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
