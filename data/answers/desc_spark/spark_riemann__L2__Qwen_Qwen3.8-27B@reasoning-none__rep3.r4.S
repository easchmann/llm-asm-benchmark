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

    # Save registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp

    # Allocate local space for temporary doubles
    # We need space for: S_L, S_R, E_L, E_R, q_star, p_star, D_L, D_R,
    # F_L[5], F_R[5], U_L[5], U_R[5], U_star_L[5], U_star_R[5]
    # That's 8 + 10 + 10 + 10 + 10 = 48 doubles = 384 bytes
    # Plus some extra for working values
    subq    $512, %rsp        # 512 bytes of local space, aligned to 32

    # Load tiny into a memory location for easy access
    movsd   %xmm0, 0(%rsp)       # [rsp] = tiny

    # Save n
    movq    %rdi, %r15        # r15 = n
    # Save hybrid flag
    test    %r8, %r8
    setne   %dil               # dil = (hybrid != 0)

    # f = 0
    xorl    %esi, %esi        # esi = f (as 64-bit in rsi)

.Lloop:
    # For face f (0-indexed):
    # Left state L = qp of cell f-1 => qp index base = 7*f (since cells are -1 to n, face f is between f-1 and f)
    # Right state R = qm of cell f => qm index base = 7*(f+1)
    #
    # Actually let me re-read the problem:
    # "qm and qp hold the left-face and right-face states of the n+2 cells numbered -1 to n"
    # "variable v of cell i is qm[7*(i+1)+v] at the left face of the cell and qp[7*(i+1)+v] at its right face"
    # "The left state L is qp of cell f-1 and the right state R is qm of cell f"
    #
    # So for face f:
    # L = qp of cell (f-1): qp[7*(f-1+1)+v] = qp[7*f+v]
    # R = qm of cell f: qm[7*(f+1)+v]

    # Compute pointers
    movq    %rsi, %rax
    imulq   $7, %rax           # rax = 7*f
    leaq    (%rdx,%rax), %r13  # r13 = &qp[7*f]  (left state L)
    leaq    7(%rax), %r14      # r14 = 7*f + 7 = 7*(f+1)
    leaq    (%rsi,%r14), %r12  # r12 = &qm[7*(f+1)] (right state R)

    # flux pointer: flux + 5*f
    movq    %rsi, %rax
    imulq   $5, %rax           # rax = 5*f
    leaq    (%r9,%rax,8), %r14  # r14 = &flux[5*f]

    # shock flags: shock[f] and shock[f+1] correspond to cells f-1 and f
    # shock[i+1] is for cell i, so cell f-1 -> shock[f], cell f -> shock[f+1]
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
    movsd   %xmm2, 8(%rsp)       # save S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    movsd   8(%r13), %xmm15      # u_L
    addsd   %xmm6, %xmm15        # u_L + c_L
    movsd   8(%r12), %xmm14      # u_R
    addsd   %xmm13, %xmm14       # u_R + c_R
    maxsd   %xmm15, %xmm14       # S_R in xmm14
    movsd   %xmm14, 16(%rsp)     # save S_R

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
    # Multiply by 0.5: use a constant
    movq    $0x3FE0000000000000, %rax  # 0.5 in double
    movq    %rax, 24(%rsp)
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm2        # 0.5 * rho_L * (...)
    addsd   %xmm7, %xmm2         # E_L in xmm2
    movsd   %xmm2, 24(%rsp)      # save E_L (overwrite 0.5, that's fine)

    # E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R
    mulsd   %xmm9, %xmm9         # u_R^2
    movsd   %xmm10, %xmm15
    mulsd   %xmm15, %xmm15       # v_R^2
    addsd   %xmm15, %xmm9        # u_R^2 + v_R^2
    movsd   %xmm11, %xmm15
    mulsd   %xmm15, %xmm15       # w_R^2
    addsd   %xmm15, %xmm9        # u_R^2 + v_R^2 + w_R^2
    mulsd   %xmm8, %xmm9         # rho_R * (...)
    movsd   24(%rsp), %xmm15     # 0.5 (reloaded... wait, we overwrote it)
    # Actually, let me just recompute 0.5
    movq    $0x3FE0000000000000, %rax
    movq    %rax, 24(%rsp)
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm9        # 0.5 * rho_R * (...)
    addsd   %xmm14, %xmm9        # E_R in xmm9
    movsd   %xmm9, 32(%rsp)      # save E_R

    # F_L = (rho_L*u_L, rho_L*u_L^2 + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L + p_L)*u_L)
    # F_R = (rho_R*u_R, rho_R*u_R^2 + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R + p_R)*u_R)
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)

    # F_L
    movsd   %xmm1, %xmm15
    mulsd   %xmm2, %xmm15        # rho_L*u_L
    movsd   %xmm15, 40(%rsp)    # F_L[0]

    movsd   %xmm15, %xmm14
    mulsd   %xmm2, %xmm14        # rho_L*u_L^2
    addsd   %xmm5, %xmm14        # + p_L
    movsd   %xmm14, 48(%rsp)    # F_L[1]

    movsd   %xmm15, %xmm14
    mulsd   %xmm3, %xmm14        # rho_L*u_L*v_L
    movsd   %xmm14, 56(%rsp)    # F_L[2]

    movsd   %xmm15, %xmm14
    mulsd   %xmm4, %xmm14        # rho_L*u_L*w_L
    movsd   %xmm14, 64(%rsp)    # F_L[3]

    movsd   24(%rsp), %xmm14    # E_L
    addsd   %xmm5, %xmm14        # E_L + p_L
    mulsd   %xmm2, %xmm14        # (E_L+p_L)*u_L
    movsd   %xmm14, 72(%rsp)    # F_L[4]

    # U_L
    movsd   %xmm1, 80(%rsp)     # U_L[0] = rho_L
    movsd   %xmm15, 88(%rsp)    # U_L[1] = rho_L*u_L
    movsd   %xmm1, %xmm14
    mulsd   %xmm3, %xmm14        # rho_L*v_L
    movsd   %xmm14, 96(%rsp)    # U_L[2]
    movsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14        # rho_L*w_L
    movsd   %xmm14, 104(%rsp)   # U_L[3]
    movsd   24(%rsp), %xmm14    # E_L
    movsd   %xmm14, 112(%rsp)   # U_L[4]

    # F_R
    movsd   %xmm8, %xmm15
    mulsd   %xmm9, %xmm15        # rho_R*u_R
    movsd   %xmm15, 120(%rsp)   # F_R[0]

    movsd   %xmm15, %xmm14
    mulsd   %xmm9, %xmm14        # rho_R*u_R^2
    addsd   %xmm12, %xmm14       # + p_R
    movsd   %xmm14, 128(%rsp)   # F_R[1]

    movsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14       # rho_R*u_R*v_R
    movsd   %xmm14, 136(%rsp)   # F_R[2]

    movsd   %xmm15, %xmm14
    mulsd   %xmm11, %xmm14       # rho_R*u_R*w_R
    movsd   %xmm14, 144(%rsp)   # F_R[3]

    movsd   32(%rsp), %xmm14    # E_R
    addsd   %xmm12, %xmm14       # E_R + p_R
    mulsd   %xmm9, %xmm14        # (E_R+p_R)*u_R
    movsd   %xmm14, 152(%rsp)   # F_R[4]

    # U_R
    movsd   %xmm8, 160(%rsp)    # U_R[0] = rho_R
    movsd   %xmm15, 168(%rsp)   # U_R[1] = rho_R*u_R
    movsd   %xmm8, %xmm14
    mulsd   %xmm10, %xmm14       # rho_R*v_R
    movsd   %xmm14, 176(%rsp)   # U_R[2]
    movsd   %xmm8, %xmm14
    mulsd   %xmm11, %xmm14       # rho_R*w_R
    movsd   %xmm14, 184(%rsp)   # U_R[3]
    movsd   32(%rsp), %xmm14    # E_R
    movsd   %xmm14, 192(%rsp)   # U_R[4]

    # N_L = S_L - u_L
    movsd   8(%rsp), %xmm6     # S_L
    subsd   %xmm2, %xmm6         # N_L in xmm6

    # N_R = S_R - u_R
    movsd   16(%rsp), %xmm13    # S_R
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
    movsd   %xmm14, 200(%rsp)    # save q*

    # p* = rho_L*N_L*(q* - u_L) + p_L
    movsd   %xmm14, %xmm15
    subsd   %xmm2, %xmm15        # q* - u_L
    movsd   %xmm1, %xmm14
    mulsd   %xmm6, %xmm14        # rho_L*N_L
    mulsd   %xmm15, %xmm14       # rho_L*N_L*(q* - u_L)
    addsd   %xmm5, %xmm14        # p* in xmm14
    movsd   %xmm14, 208(%rsp)    # save p*

    # D_L = S_L - q*
    movsd   8(%rsp), %xmm15    # S_L
    movsd   200(%rsp), %xmm14   # q*
    subsd   %xmm14, %xmm15       # D_L in xmm15
    movsd   %xmm15, 216(%rsp)    # save D_L

    # D_R = S_R - q*
    movsd   16(%rsp), %xmm14    # S_R
    movsd   200(%rsp), %xmm15   # q*
    subsd   %xmm15, %xmm14       # D_R in xmm14
    movsd   %xmm14, 224(%rsp)    # save D_R

    # U*_L = (rho_L*N_L/D_L, (rho_L*N_L/D_L)*q*, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p**q* - p_L*u_L)/D_L)
    movsd   %xmm1, %xmm15        # rho_L
    mulsd   %xmm6, %xmm15        # rho_L*N_L
    movsd   216(%rsp), %xmm14   # D_L
    divsd   %xmm14, %xmm15       # rho_L*N_L/D_L in xmm15
    movsd   %xmm15, 232(%rsp)    # save for reuse

    # U*_L[0] = rho_L*N_L/D_L
    movsd   %xmm15, 240(%rsp)    # U*_L[0]

    # U*_L[1] = (rho_L*N_L/D_L)*q*
    movsd   200(%rsp), %xmm14   # q*
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 248(%rsp)   # U*_L[1]

    # U*_L[2] = rho_L*v_L*N_L/D_L
    movsd   16(%r13), %xmm14     # v_L
    movsd   %xmm1, %xmm15
    mulsd   %xmm14, %xmm15       # rho_L*v_L
    mulsd   %xmm6, %xmm15        # rho_L*v_L*N_L
    movsd   216(%rsp), %xmm14   # D_L
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 256(%rsp)   # U*_L[2]

    # U*_L[3] = rho_L*w_L*N_L/D_L
    movsd   24(%r13), %xmm14     # w_L
    movsd   %xmm1, %xmm15
    mulsd   %xmm14, %xmm15       # rho_L*w_L
    mulsd   %xmm6, %xmm15        # rho_L*w_L*N_L
    movsd   216(%rsp), %xmm14   # D_L
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 264(%rsp)   # U*_L[3]

    # U*_L[4] = (E_L*N_L + p**q* - p_L*u_L)/D_L
    movsd   24(%rsp), %xmm15    # E_L
    mulsd   %xmm6, %xmm15        # E_L*N_L
    movsd   208(%rsp), %xmm14   # p*
    movsd   200(%rsp), %xmm6    # q*
    mulsd   %xmm6, %xmm14        # p**q*
    addsd   %xmm14, %xmm15       # E_L*N_L + p**q*
    movsd   8(%r13), %xmm14      # u_L
    movsd   32(%r13), %xmm6      # p_L
    mulsd   %xmm14, %xmm6        # p_L*u_L
    subsd   %xmm6, %xmm15        # E_L*N_L + p**q* - p_L*u_L
    movsd   216(%rsp), %xmm14   # D_L
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 272(%rsp)   # U*_L[4]

    # U*_R = (rho_R*N_R/D_R, (rho_R*N_R/D_R)*q*, rho_R*v_R*N_R/D_R, rho_R*w_R*N_R/D_R, (E_R*N_R + p**q* - p_R*u_R)/D_R)
    movsd   %xmm8, %xmm15        # rho_R
    mulsd   %xmm13, %xmm15       # rho_R*N_R
    movsd   224(%rsp), %xmm14   # D_R
    divsd   %xmm14, %xmm15       # rho_R*N_R/D_R in xmm15
    movsd   %xmm15, 280(%rsp)    # save for reuse

    # U*_R[0] = rho_R*N_R/D_R
    movsd   %xmm15, 288(%rsp)   # U*_R[0]

    # U*_R[1] = (rho_R*N_R/D_R)*q*
    movsd   200(%rsp), %xmm14   # q*
    mulsd   %xmm15, %xmm14
    movsd   %xmm14, 296(%rsp)   # U*_R[1]

    # U*_R[2] = rho_R*v_R*N_R/D_R
    movsd   16(%r12), %xmm14     # v_R
    movsd   %xmm8, %xmm15
    mulsd   %xmm14, %xmm15       # rho_R*v_R
    mulsd   %xmm13, %xmm15       # rho_R*v_R*N_R
    movsd   224(%rsp), %xmm14   # D_R
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 304(%rsp)   # U*_R[2]

    # U*_R[3] = rho_R*w_R*N_R/D_R
    movsd   24(%r12), %xmm14     # w_R
    movsd   %xmm8, %xmm15
    mulsd   %xmm14, %xmm15       # rho_R*w_R
    mulsd   %xmm13, %xmm15       # rho_R*w_R*N_R
    movsd   224(%rsp), %xmm14   # D_R
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 312(%rsp)   # U*_R[3]

    # U*_R[4] = (E_R*N_R + p**q* - p_R*u_R)/D_R
    movsd   32(%rsp), %xmm15    # E_R
    mulsd   %xmm13, %xmm15       # E_R*N_R
    movsd   208(%rsp), %xmm14   # p*
    movsd   200(%rsp), %xmm6    # q*
    mulsd   %xmm6, %xmm14        # p**q*
    addsd   %xmm14, %xmm15       # E_R*N_R + p**q*
    movsd   8(%r12), %xmm14      # u_R
    movsd   32(%r12), %xmm6      # p_R
    mulsd   %xmm14, %xmm6        # p_R*u_R
    subsd   %xmm6, %xmm15        # E_R*N_R + p**q* - p_R*u_R
    movsd   224(%rsp), %xmm14   # D_R
    divsd   %xmm14, %xmm15
    movsd   %xmm15, 320(%rsp)   # U*_R[4]

    # Now decide which flux to use
    test    %sil, %sil
    jz      .Luse_hllc

.Luse_hlle:
    # F_HLLE = F_L if S_L > 0
    #         F_R if S_L <= 0 and S_R < 0
    #         (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L) otherwise
    movsd   8(%rsp), %xmm6     # S_L
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm6
    ja      .Lhlle_FL

    # S_L <= 0, check S_R
    movsd   16(%rsp), %xmm14    # S_R
    ucomisd %xmm15, %xmm14
    jb      .Lhlle_FR

    # S_L <= 0 and S_R >= 0: use formula
    movsd   40(%rsp), %xmm2     # F_L[0]
    movsd   48(%rsp), %xmm3     # F_L[1]
    movsd   56(%rsp), %xmm4     # F_L[2]
    movsd   64(%rsp), %xmm5     # F_L[3]
    movsd   72(%rsp), %xmm7    # F_L[4]

    movsd   120(%rsp), %xmm15   # F_R[0]
    movsd   128(%rsp), %xmm10   # F_R[1]
    movsd   136(%rsp), %xmm11   # F_R[2]
    movsd   144(%rsp), %xmm13   # F_R[3]
    movsd   152(%rsp), %xmm14   # F_R[4]

    # S_R*F_L
    movsd   16(%rsp), %xmm6     # S_R
    mulsd   %xmm2, %xmm6         # S_R*F_L[0]
    movsd   %xmm6, 328(%rsp)

    movsd   16(%rsp), %xmm6
    mulsd   %xmm3, %xmm6         # S_R*F_L[1]
    movsd   %xmm6, 336(%rsp)

    movsd   16(%rsp), %xmm6
    mulsd   %xmm4, %xmm6         # S_R*F_L[2]
    movsd   %xmm6, 344(%rsp)

    movsd   16(%rsp), %xmm6
    mulsd   %xmm5, %xmm6         # S_R*F_L[3]
    movsd   %xmm6, 352(%rsp)

    movsd   16(%rsp), %xmm6
    mulsd   %xmm7, %xmm6         # S_R*F_L[4]
    movsd   %xmm6, 360(%rsp)

    # S_L*F_R
    movsd   8(%rsp), %xmm6     # S_L
    movsd   120(%rsp), %xmm15   # F_R[0]
    mulsd   %xmm15, %xmm6        # S_L*F_R[0]
    movsd   %xmm6, 368(%rsp)

    movsd   8(%rsp), %xmm6
    movsd   128(%rsp), %xmm15   # F_R[1]
    mulsd   %xmm15, %xmm6        # S_L*F_R[1]
    movsd   %xmm6, 376(%rsp)

    movsd   8(%rsp), %xmm6
    movsd   136(%rsp), %xmm15   # F_R[2]
    mulsd   %xmm15, %xmm6        # S_L*F_R[2]
    movsd   %xmm6, 384(%rsp)

    movsd   8(%rsp), %xmm6
    movsd   144(%rsp), %xmm15   # F_R[3]
    mulsd   %xmm15, %xmm6        # S_L*F_R[3]
    movsd   %xmm6, 392(%rsp)

    movsd   8(%rsp), %xmm6
    movsd   152(%rsp), %xmm15   # F_R[4]
    mulsd   %xmm15, %xmm6        # S_L*F_R[4]
    movsd   %xmm6, 400(%rsp)

    # S_R*S_L
    movsd   16(%rsp), %xmm6     # S_R
    movsd   8(%rsp), %xmm15    # S_L
    mulsd   %xmm15, %xmm6        # S_R*S_L
    movsd   %xmm6, 408(%rsp)

    # U_R - U_L
    movsd   80(%rsp), %xmm2    # U_L[0]
    movsd   160(%rsp), %xmm3    # U_R[0]
    subsd   %xmm2, %xmm3         # U_R[0]-U_L[0]
    movsd   %xmm3, 416(%rsp)

    movsd   88(%rsp), %xmm2    # U_L[1]
    movsd   168(%rsp), %xmm3    # U_R[1]
    subsd   %xmm2, %xmm3         # U_R[1]-U_L[1]
    movsd   %xmm3, 424(%rsp)

    movsd   96(%rsp), %xmm2    # U_L[2]
    movsd   176(%rsp), %xmm3    # U_R[2]
    subsd   %xmm2, %xmm3         # U_R[2]-U_L[2]
    movsd   %xmm3, 432(%rsp)

    movsd   104(%rsp), %xmm2    # U_L[3]
    movsd   184(%rsp), %xmm3    # U_R[3]
    subsd   %xmm2, %xmm3         # U_R[3]-U_L[3]
    movsd   %xmm3, 440(%rsp)

    movsd   112(%rsp), %xmm2    # U_L[4]
    movsd   192(%rsp), %xmm3    # U_R[4]
    subsd   %xmm2, %xmm3         # U_R[4]-U_L[4]
    movsd   %xmm3, 448(%rsp)

    # S_R*S_L*(U_R-U_L)
    movsd   408(%rsp), %xmm6    # S_R*S_L
    movsd   416(%rsp), %xmm15   # U_R[0]-U_L[0]
    mulsd   %xmm15, %xmm6        # S_R*S_L*(U_R-U_L)[0]
    movsd   %xmm6, 456(%rsp)

    movsd   408(%rsp), %xmm6
    movsd   424(%rsp), %xmm15   # U_R[1]-U_L[1]
    mulsd   %xmm15, %xmm6
    movsd   %xmm6, 464(%rsp)

    movsd   408(%rsp), %xmm6
    movsd   432(%rsp), %xmm15   # U_R[2]-U_L[2]
    mulsd   %xmm15, %xmm6
    movsd   %xmm6, 472(%rsp)

    movsd   408(%rsp), %xmm6
    movsd   440(%rsp), %xmm15   # U_R[3]-U_L[3]
    mulsd   %xmm15, %xmm6
    movsd   %xmm6, 480(%rsp)

    movsd   408(%rsp), %xmm6
    movsd   448(%rsp), %xmm15   # U_R[4]-U_L[4]
    mulsd   %xmm15, %xmm6
    movsd   %xmm6, 488(%rsp)

    # S_R - S_L
    movsd   16(%rsp), %xmm6     # S_R
    movsd   8(%rsp), %xmm15    # S_L
    subsd   %xmm15, %xmm6        # S_R - S_L
    movsd   %xmm6, 496(%rsp)

    # F_HLLE[0]
    movsd   328(%rsp), %xmm2
    movsd   368(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   456(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   496(%rsp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 0(%r14)

    # F_HLLE[1]
    movsd   336(%rsp), %xmm2
    movsd   376(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   464(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   496(%rsp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 8(%r14)

    # F_HLLE[2]
    movsd   344(%rsp), %xmm2
    movsd   384(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   472(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   496(%rsp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 16(%r14)

    # F_HLLE[3]
    movsd   352(%rsp), %xmm2
    movsd   392(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   480(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   496(%rsp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 24(%r14)

    # F_HLLE[4]
    movsd   360(%rsp), %xmm2
    movsd   400(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    movsd   488(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   496(%rsp), %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, 32(%r14)

    jmp     .Lnext_face

.Lhlle_FL:
    movsd   40(%rsp), %xmm2
    movsd   %xmm2, 0(%r14)
    movsd   48(%rsp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   56(%rsp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   64(%rsp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   72(%rsp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Lhlle_FR:
    movsd   120(%rsp), %xmm2
    movsd   %xmm2, 0(%r14)
    movsd   128(%rsp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   136(%rsp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   144(%rsp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   152(%rsp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Luse_hllc:
    movsd   8(%rsp), %xmm6     # S_L
    xorpd   %xmm15, %xmm15
    ucomisd %xmm6, %xmm15
    jae     .Lhllc_FL

    # S_L < 0, check q*
    movsd   200(%rsp), %xmm14   # q*
    ucomisd %xmm15, %xmm14
    jae     .Lhllc_FL_SL

    # q* < 0, check S_R
    movsd   16(%rsp), %xmm15    # S_R
    ucomisd %xmm6, %xmm15
    jae     .Lhllc_FR_SR

    # S_R < 0: use F_R
    jmp     .Lhllc_FR

.Lhllc_FL:
    movsd   40(%rsp), %xmm2
    movsd   %xmm2, 0(%r14)
    movsd   48(%rsp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   56(%rsp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   64(%rsp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   72(%rsp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Lhllc_FL_SL:
    movsd   8(%rsp), %xmm6     # S_L
    movsd   240(%rsp), %xmm2
    movsd   80(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   40(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 0(%r14)

    movsd   248(%rsp), %xmm2
    movsd   88(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   48(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 8(%r14)

    movsd   256(%rsp), %xmm2
    movsd   96(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   56(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 16(%r14)

    movsd   264(%rsp), %xmm2
    movsd   104(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   64(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 24(%r14)

    movsd   272(%rsp), %xmm2
    movsd   112(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   72(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 32(%r14)
    jmp     .Lnext_face

.Lhllc_FR_SR:
    movsd   16(%rsp), %xmm6     # S_R
    movsd   288(%rsp), %xmm2
    movsd   160(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   120(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 0(%r14)

    movsd   296(%rsp), %xmm2
    movsd   168(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   128(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 8(%r14)

    movsd   304(%rsp), %xmm2
    movsd   176(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   136(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 16(%r14)

    movsd   312(%rsp), %xmm2
    movsd   184(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   144(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 24(%r14)

    movsd   320(%rsp), %xmm2
    movsd   192(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm6, %xmm2
    movsd   152(%rsp), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, 32(%r14)
    jmp     .Lnext_face

.Lhllc_FR:
    movsd   120(%rsp), %xmm2
    movsd   %xmm2, 0(%r14)
    movsd   128(%rsp), %xmm2
    movsd   %xmm2, 8(%r14)
    movsd   136(%rsp), %xmm2
    movsd   %xmm2, 16(%r14)
    movsd   144(%rsp), %xmm2
    movsd   %xmm2, 24(%r14)
    movsd   152(%rsp), %xmm2
    movsd   %xmm2, 32(%r14)
    jmp     .Lnext_face

.Lnext_face:
    incq    %rsi
    cmpq    %r15, %rsi
    jle     .Lloop

.Ldone:
    addq    $512, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
