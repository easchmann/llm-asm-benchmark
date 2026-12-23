    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux

    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $416, %rsp

    # Save tiny (xmm0) to stack at 0(%rsp)
    movsd   %xmm0, 0(%rsp)

    # r12 = n+1 (loop bound: f goes from 0 to n inclusive)
    movq    %rdi, %r12
    incq    %r12

    # r13 = hybrid
    movq    %r8, %r13

    # r14 = f (face index), start at 0
    xorl    %r14d, %r14d

    # Stack layout (offsets from rsp):
    # 0:   tiny
    # 8:   rho_L
    # 16:  u_L
    # 24:  v_L
    # 32:  w_L
    # 40:  p_L
    # 48:  gamma_L
    # 56:  re_L
    # 64:  rho_R
    # 72:  u_R
    # 80:  v_R
    # 88:  w_R
    # 96:  p_R
    # 104: gamma_R
    # 112: re_R
    # 120: c_L
    # 128: c_R
    # 136: SL
    # 144: SR
    # 152: E_L
    # 160: E_R
    # 168: F_L[0]
    # 176: F_L[1]
    # 184: F_L[2]
    # 192: F_L[3]
    # 200: F_L[4]
    # 208: F_R[0]
    # 216: F_R[1]
    # 224: F_R[2]
    # 232: F_R[3]
    # 240: F_R[4]
    # 248: U_L[2] (rho_L*v_L)
    # 256: U_L[3] (rho_L*w_L)
    # 264: U_R[2] (rho_R*v_R)
    # 272: U_R[3] (rho_R*w_R)
    # 280: SR-SL (denominator for HLLE)
    # 288-328: F result (5 doubles)
    # 328: SR - u_R
    # 336: SL - u_L
    # 344: qs numerator
    # 352: qs denominator
    # 360: qs
    # 368: qs - u_K
    # 376: ps
    # 384: S
    # 392: d = S - qs
    # 400: S - u_K
    # 408-448: Us[0..4]
    # 448-488: F result for HLLC (5 doubles)

.L_loop:
    # Compute offset for L state: qp[7*f]
    # f is in r14
    # qp base is in rdx
    leaq    (, %r14, 8), %rbx
    imull   $7, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %rdx, %rbx        # rbx = &qp[7*f] = &qp cell f (which is cell index f-1 in 0-based, but stored at index f in qp[7*(i+1)] where i=f-1 => i+1=f)

    # Compute offset for R state: qm[7*(f+1)]
    leaq    (, %r14, 8), %r15
    imull   $7, %r15d
    leaq    (, %r15, 8), %r15
    addq    $56, %r15
    addq    %rsi, %r15        # r15 = &qm[7*(f+1)]

    # Load L state
    movsd   0(%rbx), %xmm0    # rho_L
    movsd   %xmm0, 8(%rsp)
    movsd   8(%rbx), %xmm0    # u_L
    movsd   %xmm0, 16(%rsp)
    movsd   16(%rbx), %xmm0   # v_L
    movsd   %xmm0, 24(%rsp)
    movsd   24(%rbx), %xmm0   # w_L
    movsd   %xmm0, 32(%rsp)
    movsd   32(%rbx), %xmm0   # p_L
    movsd   %xmm0, 40(%rsp)
    movsd   40(%rbx), %xmm0   # gamma_L
    movsd   %xmm0, 48(%rsp)
    movsd   48(%rbx), %xmm0   # re_L
    movsd   %xmm0, 56(%rsp)

    # Load R state
    movsd   0(%r15), %xmm0    # rho_R
    movsd   %xmm0, 64(%rsp)
    movsd   8(%r15), %xmm0    # u_R
    movsd   %xmm0, 72(%rsp)
    movsd   16(%r15), %xmm0   # v_R
    movsd   %xmm0, 80(%rsp)
    movsd   24(%r15), %xmm0   # w_R
    movsd   %xmm0, 88(%rsp)
    movsd   32(%r15), %xmm0   # p_R
    movsd   %xmm0, 96(%rsp)
    movsd   40(%r15), %xmm0   # gamma_R
    movsd   %xmm0, 104(%rsp)
    movsd   48(%r15), %xmm0   # re_R
    movsd   %xmm0, 112(%rsp)

    # Check tiny condition: if any of rho_L, rho_R, p_L, p_R is in (0, tiny)
    # rho_L
    movsd   8(%rsp), %xmm0
    movsd   0(%rsp), %xmm1     # tiny
    ucomisd %xmm1, %xmm0       # CF=1 if rho_L < tiny
    jbe     .L_check_tiny_2    # if rho_L >= tiny, not in (0,tiny)
    # rho_L < tiny, check rho_L > 0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0       # CF=1 if 0 < rho_L (i.e., rho_L > 0)
    jb      .L_zero_flux       # if rho_L > 0 and rho_L < tiny, zero flux

.L_check_tiny_2:
    # rho_R
    movsd   64(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .L_check_tiny_3
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .L_zero_flux

.L_check_tiny_3:
    # p_L
    movsd   40(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .L_check_tiny_4
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .L_zero_flux

.L_check_tiny_4:
    # p_R
    movsd   96(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .L_compute_c
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .L_zero_flux

    # None triggered, continue
.L_compute_c:
    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   48(%rsp), %xmm0    # gamma_L
    mulsd   40(%rsp), %xmm0    # * p_L
    divsd   8(%rsp), %xmm0     # / rho_L
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   104(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   64(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 128(%rsp)

    # SL = min(u_L - c_L, u_R - c_R)
    movsd   16(%rsp), %xmm0    # u_L
    subsd   120(%rsp), %xmm0   # - c_L
    movsd   72(%rsp), %xmm1    # u_R
    subsd   128(%rsp), %xmm1   # - c_R
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)

    # SR = max(u_L + c_L, u_R + c_R)
    movsd   16(%rsp), %xmm0
    addsd   120(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    addsd   128(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)

    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0       # u_L^2
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1       # v_L^2
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    mulsd   %xmm1, %xmm1       # w_L^2
    addsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0       # rho_L * (...)
    # multiply by 0.5: use a constant
    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   56(%rsp), %xmm0    # + re_L
    movsd   %xmm0, 152(%rsp)

    # E_R
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .LC0(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)

    # F_L[0] = rho_L * u_L
    movsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)

    # F_L[1] = rho_L * u_L^2 + p_L
    movsd   16(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   40(%rsp), %xmm1
    movsd   %xmm1, 176(%rsp)

    # F_L[2] = rho_L * u_L * v_L
    movsd   16(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 184(%rsp)

    # F_L[3] = rho_L * u_L * w_L
    movsd   16(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 192(%rsp)

    # F_L[4] = (E_L + p_L) * u_L
    movsd   152(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)

    # F_R[0] = rho_R * u_R
    movsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)

    # F_R[1] = rho_R * u_R^2 + p_R
    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   96(%rsp), %xmm1
    movsd   %xmm1, 216(%rsp)

    # F_R[2] = rho_R * u_R * v_R
    movsd   72(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 224(%rsp)

    # F_R[3] = rho_R * u_R * w_R
    movsd   72(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 232(%rsp)

    # F_R[4] = (E_R + p_R) * u_R
    movsd   160(%rsp), %xmm0
    addsd   96(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)

    # U_L[2] = rho_L * v_L
    movsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)

    # U_L[3] = rho_L * w_L
    movsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)

    # U_R[2] = rho_R * v_R
    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)

    # U_R[3] = rho_R * w_R
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)

    # Check HLLE condition: hybrid != 0 and (shock[f-1] != 0 or shock[f] != 0)
    # shock[f-1]: cell f-1 is index (f-1)+1 = f in shock array
    # shock[f]: cell f is index f+1 in shock array
    testq   %r13, %r13
    je      .L_hllc

    movq    (%rcx, %r14, 8), %rbx    # shock[f]
    testq   %rbx, %rbx
    jne     .L_hlle
    movq    8(%rcx, %r14, 8), %rbx   # shock[f+1]
    testq   %rbx, %rbx
    je      .L_hllc

.L_hlle:
    # SL > 0?
    movsd   136(%rsp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .L_hlle_SL_pos

    # SL <= 0, check SR < 0?
    movsd   144(%rsp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jb      .L_hlle_SR_neg

    # SL <= 0 and SR >= 0: HLLE mixing
.L_hlle_mix:
    # Denominator: SR - SL
    movsd   144(%rsp), %xmm0
    subsd   136(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)

    # Component 0
    movsd   144(%rsp), %xmm0
    mulsd   168(%rsp), %xmm0    # SR * F_L[0]
    movsd   136(%rsp), %xmm1
    mulsd   208(%rsp), %xmm1    # SL * F_R[0]
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1    # SR*SL
    movsd   64(%rsp), %xmm2
    subsd   8(%rsp), %xmm2      # U_R[0]-U_L[0]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)

    # Component 1
    movsd   144(%rsp), %xmm0
    mulsd   176(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   216(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   208(%rsp), %xmm2
    subsd   168(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)

    # Component 2
    movsd   144(%rsp), %xmm0
    mulsd   184(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   224(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   264(%rsp), %xmm2
    subsd   248(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)

    # Component 3
    movsd   144(%rsp), %xmm0
    mulsd   192(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   232(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   272(%rsp), %xmm2
    subsd   256(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)

    # Component 4
    movsd   144(%rsp), %xmm0
    mulsd   200(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   240(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   160(%rsp), %xmm2
    subsd   152(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   280(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)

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
    jmp     .L_next

.L_hlle_SL_pos:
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
    jmp     .L_next

.L_hlle_SR_neg:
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
    jmp     .L_next

.L_hllc:
    # SL >= 0?
    movsd   136(%rsp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L_hllc_SL_nonneg

    # SL < 0
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) / (rho_R*(SR - u_R) - rho_L*(SL - u_L))

    # SR - u_R
    movsd   144(%rsp), %xmm0
    subsd   72(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)

    # SL - u_L
    movsd   136(%rsp), %xmm0
    subsd   16(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)

    # Numerator: rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R
    movsd   208(%rsp), %xmm0    # rho_R*u_R
    movsd   328(%rsp), %xmm1
    mulsd   %xmm1, %xmm0        # A
    movsd   168(%rsp), %xmm1    # rho_L*u_L
    movsd   336(%rsp), %xmm2
    mulsd   %xmm2, %xmm1        # B
    subsd   %xmm1, %xmm0        # A - B
    addsd   40(%rsp), %xmm0     # + p_L
    subsd   96(%rsp), %xmm0     # - p_R
    movsd   %xmm0, 344(%rsp)

    # Denominator: rho_R*(SR-u_R) - rho_L*(SL-u_L)
    movsd   64(%rsp), %xmm0
    movsd   328(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm1
    movsd   336(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 352(%rsp)

    # qs
    movsd   344(%rsp), %xmm0
    divsd   352(%rsp), %xmm0
    movsd   %xmm0, 360(%rsp)

    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd   360(%rsp), %xmm0
    subsd   16(%rsp), %xmm0     # qs - u_L
    movsd   %xmm0, 368(%rsp)
    movsd   8(%rsp), %xmm1
    movsd   336(%rsp), %xmm2
    mulsd   %xmm2, %xmm1        # rho_L*(SL-u_L)
    movsd   368(%rsp), %xmm0
    mulsd   %xmm0, %xmm1
    addsd   40(%rsp), %xmm1     # + p_L
    movsd   %xmm1, 376(%rsp)

    # Check qs >= 0
    movsd   360(%rsp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L_hllc_KL

    # qs < 0, check SR >= 0
    movsd   144(%rsp), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .L_hllc_KR

    # SR < 0: F = F_R
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    movsd   208(%rsp), 0(%rbx)
    movsd   216(%rsp), 8(%rbx)
    movsd   224(%rsp), 16(%rbx)
    movsd   232(%rsp), 24(%rbx)
    movsd   240(%rsp), 32(%rbx)
    jmp     .L_next

.L_hllc_KL:
    # K = L, S = SL
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)

    # d = S - qs
    movsd   384(%rsp), %xmm0
    movsd   360(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 392(%rsp)

    # S - u_K (u_L)
    movsd   384(%rsp), %xmm0
    subsd   16(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)

    # Us[0] = rho_L*(S-u_L)/d
    movsd   8(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)

    # Us[1] = Us[0] * qs
    movsd   408(%rsp), %xmm0
    movsd   360(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 416(%rsp)

    # Us[2] = rho_L*v_L*(S-u_L)/d
    movsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)

    # Us[3] = rho_L*w_L*(S-u_L)/d
    movsd   8(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)

    # Us[4] = E_L*(S-u_L)/d + (ps*qs - p_L*u_L)/d
    movsd   152(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   376(%rsp), %xmm1
    movsd   360(%rsp), %xmm2
    mulsd   %xmm2, %xmm1      # ps*qs
    movsd   40(%rsp), %xmm2
    movsd   16(%rsp), %xmm3
    mulsd   %xmm3, %xmm2      # p_L*u_L
    subsd   %xmm2, %xmm1      # ps*qs - p_L*u_L
    divsd   392(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)

    # F = F_L + S*(Us - U_L)
    # F[0] = F_L[0] + S*(Us[0] - rho_L)
    movsd   168(%rsp), %xmm0
    movsd   408(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 448(%rsp)

    # F[1]
    movsd   176(%rsp), %xmm0
    movsd   416(%rsp), %xmm1
    movsd   168(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 456(%rsp)

    # F[2]
    movsd   184(%rsp), %xmm0
    movsd   424(%rsp), %xmm1
    movsd   248(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 464(%rsp)

    # F[3]
    movsd   192(%rsp), %xmm0
    movsd   432(%rsp), %xmm1
    movsd   256(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 472(%rsp)

    # F[4]
    movsd   200(%rsp), %xmm0
    movsd   440(%rsp), %xmm1
    movsd   152(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 480(%rsp)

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
    jmp     .L_next

.L_hllc_KR:
    # K = R, S = SR
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 384(%rsp)

    # d = S - qs
    movsd   384(%rsp), %xmm0
    movsd   360(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 392(%rsp)

    # S - u_K (u_R)
    movsd   384(%rsp), %xmm0
    subsd   72(%rsp), %xmm0
    movsd   %xmm0, 400(%rsp)

    # Us[0] = rho_R*(S-u_R)/d
    movsd   64(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 408(%rsp)

    # Us[1] = Us[0] * qs
    movsd   408(%rsp), %xmm0
    movsd   360(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 416(%rsp)

    # Us[2] = rho_R*v_R*(S-u_R)/d
    movsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)

    # Us[3] = rho_R*w_R*(S-u_R)/d
    movsd   64(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   %xmm0, 432(%rsp)

    # Us[4] = E_R*(S-u_R)/d + (ps*qs - p_R*u_R)/d
    movsd   160(%rsp), %xmm0
    movsd   400(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    divsd   392(%rsp), %xmm0
    movsd   376(%rsp), %xmm1
    movsd   360(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   96(%rsp), %xmm2
    movsd   72(%rsp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    divsd   392(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)

    # F = F_R + S*(Us - U_R)
    # F[0]
    movsd   208(%rsp), %xmm0
    movsd   408(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 448(%rsp)

    # F[1]
    movsd   216(%rsp), %xmm0
    movsd   416(%rsp), %xmm1
    movsd   208(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 456(%rsp)

    # F[2]
    movsd   224(%rsp), %xmm0
    movsd   424(%rsp), %xmm1
    movsd   264(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 464(%rsp)

    # F[3]
    movsd   232(%rsp), %xmm0
    movsd   432(%rsp), %xmm1
    movsd   272(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 472(%rsp)

    # F[4]
    movsd   240(%rsp), %xmm0
    movsd   440(%rsp), %xmm1
    movsd   160(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 480(%rsp)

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
    jmp     .L_next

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
    jmp     .L_next

.L_zero_flux:
    leaq    (, %r14, 8), %rbx
    imull   $5, %ebx
    leaq    (, %ebx, 8), %rbx
    addq    %r9, %rbx
    xorps   %xmm0, %xmm0
    movsd   %xmm0, 0(%rbx)
    movsd   %xmm0, 8(%rbx)
    movsd   %xmm0, 16(%rbx)
    movsd   %xmm0, 24(%rbx)
    movsd   %xmm0, 32(%rbx)
    jmp     .L_next

.L_next:
    incq    %r14
    cmpq    %r12, %r14
    jl      .L_loop

    # Epilogue
    addq    $416, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
.LC0:
    .value 0x3fe0000000000000    # 0.5
    .section .text
