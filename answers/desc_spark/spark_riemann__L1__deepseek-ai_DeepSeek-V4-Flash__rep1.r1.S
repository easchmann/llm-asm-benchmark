.text
.globl spark_riemann
spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $512, %rsp
    
    # Save arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # qm
    movq    %rdx, -24(%rbp)     # qp
    movq    %rcx, -32(%rbp)     # shock
    movq    %r8, -40(%rbp)      # hybrid
    movsd   %xmm0, -48(%rbp)    # tiny
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)     # flux
    
    movq    -8(%rbp), %rax      # n
    xorl    %r10d, %r10d        # f = 0
    
.Lloop:
    cmpq    %rax, %r10
    jg      .Lend
    
    # Compute pointers
    # L = qp + 7*(f-1)*8
    movq    -24(%rbp), %rbx     # qp
    movq    %r10, %rcx
    decq    %rcx                # f-1
    imulq   $56, %rcx, %rcx     # * 7*8
    leaq    (%rbx,%rcx), %rsi   # L pointer
    
    # R = qm + 7*f*8
    movq    -16(%rbp), %rbx     # qm
    movq    %r10, %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%rbx,%rcx), %rdi   # R pointer
    
    # Load L state
    movsd   0(%rsi), %xmm0      # rho_L
    movsd   8(%rsi), %xmm1      # u_L
    movsd   16(%rsi), %xmm2     # v_L
    movsd   24(%rsi), %xmm3     # w_L
    movsd   32(%rsi), %xmm4     # p_L
    movsd   40(%rsi), %xmm5     # gamma_L
    movsd   48(%rsi), %xmm6     # re_L
    
    # Load R state
    movsd   0(%rdi), %xmm7      # rho_R
    movsd   8(%rdi), %xmm8      # u_R
    movsd   16(%rdi), %xmm9     # v_R
    movsd   24(%rdi), %xmm10    # w_R
    movsd   32(%rdi), %xmm11    # p_R
    movsd   40(%rdi), %xmm12    # gamma_R
    movsd   48(%rdi), %xmm13    # re_R
    
    # Tiny check
    movsd   -48(%rbp), %xmm14   # tiny
    xorpd   %xmm15, %xmm15
    
    # Check if any of rho_L, rho_R, p_L, p_R is > 0 and < tiny
    # rho_L
    ucomisd %xmm15, %xmm0
    jbe     .Ltiny_ok1
    ucomisd %xmm14, %xmm0
    jb      .Lzero_flux
.Ltiny_ok1:
    # rho_R
    ucomisd %xmm15, %xmm7
    jbe     .Ltiny_ok2
    ucomisd %xmm14, %xmm7
    jb      .Lzero_flux
.Ltiny_ok2:
    # p_L
    ucomisd %xmm15, %xmm4
    jbe     .Ltiny_ok3
    ucomisd %xmm14, %xmm4
    jb      .Lzero_flux
.Ltiny_ok3:
    # p_R
    ucomisd %xmm15, %xmm11
    jbe     .Ltiny_ok4
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
.Ltiny_ok4:
    
    # Store states on stack for later use
    movsd   %xmm0, 0(%rsp)      # rho_L
    movsd   %xmm1, 8(%rsp)      # u_L
    movsd   %xmm2, 16(%rsp)     # v_L
    movsd   %xmm3, 24(%rsp)     # w_L
    movsd   %xmm4, 32(%rsp)     # p_L
    movsd   %xmm5, 40(%rsp)     # gamma_L
    movsd   %xmm6, 48(%rsp)     # re_L
    movsd   %xmm7, 56(%rsp)     # rho_R
    movsd   %xmm8, 64(%rsp)     # u_R
    movsd   %xmm9, 72(%rsp)     # v_R
    movsd   %xmm10, 80(%rsp)    # w_R
    movsd   %xmm11, 88(%rsp)    # p_R
    movsd   %xmm12, 96(%rsp)    # gamma_R
    movsd   %xmm13, 104(%rsp)   # re_R
    
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   40(%rsp), %xmm0     # gamma_L
    mulsd   32(%rsp), %xmm0     # gamma_L * p_L
    divsd   0(%rsp), %xmm0      # / rho_L
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 112(%rsp)    # c_L
    
    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   96(%rsp), %xmm0     # gamma_R
    mulsd   88(%rsp), %xmm0     # gamma_R * p_R
    divsd   56(%rsp), %xmm0     # / rho_R
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)    # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd   8(%rsp), %xmm0
    subsd   112(%rsp), %xmm0    # u_L - c_L
    movsd   64(%rsp), %xmm1
    subsd   120(%rsp), %xmm1    # u_R - c_R
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)    # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd   8(%rsp), %xmm0
    addsd   112(%rsp), %xmm0    # u_L + c_L
    movsd   64(%rsp), %xmm1
    addsd   120(%rsp), %xmm1    # u_R + c_R
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)    # SR
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0        # u_L^2
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1        # v_L^2
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1        # w_L^2
    addsd   %xmm1, %xmm0
    mulsd   .LC1(%rip), %xmm0   # 0.5 *
    mulsd   0(%rsp), %xmm0      # * rho_L
    addsd   48(%rsp), %xmm0     # + re_L
    movsd   %xmm0, 144(%rsp)    # E_L
    
    # Compute E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + re_R
    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0        # u_R^2
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm1        # v_R^2
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1        # w_R^2
    addsd   %xmm1, %xmm0
    mulsd   .LC1(%rip), %xmm0   # 0.5 *
    mulsd   56(%rsp), %xmm0     # * rho_R
    addsd   104(%rsp), %xmm0    # + re_R
    movsd   %xmm0, 152(%rsp)    # E_R
    
    # Build U_L array at 160(%rsp)
    movsd   0(%rsp), %xmm0      # rho_L
    movsd   %xmm0, 160(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0      # rho_L * u_L
    movsd   %xmm0, 168(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0     # rho_L * v_L
    movsd   %xmm0, 176(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0     # rho_L * w_L
    movsd   %xmm0, 184(%rsp)
    movsd   144(%rsp), %xmm0    # E_L
    movsd   %xmm0, 192(%rsp)
    
    # Build F_L array at 200(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0      # rho_L * u_L
    movsd   %xmm0, 200(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0      # rho_L * u_L^2
    addsd   32(%rsp), %xmm0     # + p_L
    movsd   %xmm0, 208(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0     # rho_L * u_L * v_L
    movsd   %xmm0, 216(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0     # rho_L * u_L * w_L
    movsd   %xmm0, 224(%rsp)
    movsd   144(%rsp), %xmm0    # E_L
    addsd   32(%rsp), %xmm0     # + p_L
    mulsd   8(%rsp), %xmm0      # * u_L
    movsd   %xmm0, 232(%rsp)
    
    # Build U_R array at 240(%rsp)
    movsd   56(%rsp), %xmm0     # rho_R
    movsd   %xmm0, 240(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0     # rho_R * u_R
    movsd   %xmm0, 248(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0     # rho_R * v_R
    movsd   %xmm0, 256(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0     # rho_R * w_R
    movsd   %xmm0, 264(%rsp)
    movsd   152(%rsp), %xmm0    # E_R
    movsd   %xmm0, 272(%rsp)
    
    # Build F_R array at 280(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0     # rho_R * u_R
    movsd   %xmm0, 280(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0     # rho_R * u_R^2
    addsd   88(%rsp), %xmm0     # + p_R
    movsd   %xmm0, 288(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0     # rho_R * u_R * v_R
    movsd   %xmm0, 296(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0     # rho_R * u_R * w_R
    movsd   %xmm0, 304(%rsp)
    movsd   152(%rsp), %xmm0    # E_R
    addsd   88(%rsp), %xmm0     # + p_R
    mulsd   64(%rsp), %xmm0     # * u_R
    movsd   %xmm0, 312(%rsp)
    
    # Check hybrid & shock
    cmpq    $0, -40(%rbp)       # hybrid
    je      .Lhllc
    
    # Check shock[f-1] and shock[f]
    movq    -32(%rbp), %rbx     # shock
    movq    %r10, %rax
    decq    %rax                    # f-1
    imulq   $8, %rax, %rax
    cmpq    $0, (%rbx,%rax)
    jne     .Lhll
    movq    %r10, %rax
    imulq   $8, %rax, %rax
    cmpq    $0, (%rbx,%rax)
    jne     .Lhll
    jmp     .Lhllc
    
.Lhll:
    # HLLE
    movsd   128(%rsp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Luse_FL
    movsd   136(%rsp), %xmm0    # SR
    ucomisd %xmm1, %xmm0
    jb      .Luse_FR
    
    # Compute F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    xorl    %r11d, %r11d
.Lhll_loop:
    movsd   200(%rsp,%r11,8), %xmm0    # F_L[i]
    mulsd   136(%rsp), %xmm0            # SR*F_L
    movsd   280(%rsp,%r11,8), %xmm1     # F_R[i]
    mulsd   128(%rsp), %xmm1            # SL*F_R
    subsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1            # SR*SL
    movsd   240(%rsp,%r11,8), %xmm2     # U_R[i]
    subsd   160(%rsp,%r11,8), %xmm2     # - U_L[i]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   136(%rsp), %xmm1
    subsd   128(%rsp), %xmm1            # SR-SL
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lhll_loop
    jmp     .Lwrite_flux
    
.Luse_FL:
    # Copy F_L to result array
    xorl    %r11d, %r11d
.Lcopy_FL:
    movsd   200(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcopy_FL
    jmp     .Lwrite_flux
    
.Luse_FR:
    # Copy F_R to result array
    xorl    %r11d, %r11d
.Lcopy_FR:
    movsd   280(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcopy_FR
    jmp     .Lwrite_flux
    
.Lhllc:
    # HLLC
    movsd   128(%rsp), %xmm0    # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Luse_FL_HLLC
    
    # Compute qs
    movsd   56(%rsp), %xmm2     # rho_R
    mulsd   64(%rsp), %xmm2     # rho_R * u_R
    movsd   136(%rsp), %xmm3    # SR
    subsd   64(%rsp), %xmm3     # SR - u_R
    mulsd   %xmm2, %xmm3        # rho_R * u_R * (SR-u_R)
    
    movsd   0(%rsp), %xmm2      # rho_L
    mulsd   8(%rsp), %xmm2      # rho_L * u_L
    movsd   128(%rsp), %xmm4    # SL
    subsd   8(%rsp), %xmm4      # SL - u_L
    mulsd   %xmm2, %xmm4        # rho_L * u_L * (SL-u_L)
    
    subsd   %xmm4, %xmm3        # numerator part 1
    addsd   32(%rsp), %xmm3     # + p_L
    subsd   88(%rsp), %xmm3     # - p_R
    
    # Denominator
    movsd   56(%rsp), %xmm2     # rho_R
    mulsd   136(%rsp), %xmm2    # rho_R * SR
    subsd   64(%rsp), %xmm2     # - rho_R*u_R (but need to multiply properly)
    
    # Actually recalculate denominator: rho_R*(SR-u_R) - rho_L*(SL-u_L)
    movsd   56(%rsp), %xmm2
    movsd   136(%rsp), %xmm4
    subsd   64(%rsp), %xmm4    # SR - u_R
    mulsd   %xmm2, %xmm4        # rho_R*(SR-u_R)
    
    movsd   0(%rsp), %xmm2
    movsd   128(%rsp), %xmm5
    subsd   8(%rsp), %xmm5     # SL - u_L
    mulsd   %xmm2, %xmm5        # rho_L*(SL-u_L)
    
    subsd   %xmm5, %xmm4        # denominator
    divsd   %xmm4, %xmm3
    movsd   %xmm3, 400(%rsp)    # qs
    
    # Compute ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd   0(%rsp), %xmm0      # rho_L
    movsd   128(%rsp), %xmm1
    subsd   8(%rsp), %xmm1     # SL-u_L
    mulsd   %xmm0, %xmm1        # rho_L*(SL-u_L)
    
    movsd   400(%rsp), %xmm0
    subsd   8(%rsp), %xmm0     # qs-u_L
    mulsd   %xmm1, %xmm0        # rho_L*(SL-u_L)*(qs-u_L)
    addsd   32(%rsp), %xmm0    # + p_L
    movsd   %xmm0, 408(%rsp)    # ps
    
    # if qs >= 0: use L with S=SL
    movsd   400(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Luse_LS
    
    # else if SR >= 0: use R with S=SR
    movsd   136(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Luse_RS
    
    # else F = F_R
    xorl    %r11d, %r11d
.Lcopy_FR2:
    movsd   280(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcopy_FR2
    jmp     .Lwrite_flux
    
.Luse_LS:
    movq    $0, %r12            # K=0 (left)
    movsd   128(%rsp), %xmm13   # S = SL
    jmp     .Lcompute_Us
    
.Luse_RS:
    movq    $1, %r12            # K=1 (right)
    movsd   136(%rsp), %xmm13   # S = SR
    jmp     .Lcompute_Us
    
.Lcompute_Us:
    # d = S - qs
    movsd   %xmm13, %xmm0
    subsd   400(%rsp), %xmm0    # d
    movsd   %xmm0, 416(%rsp)
    
    cmpq    $0, %r12
    jne     .Luse_R_data
    
    # Left side
    movsd   0(%rsp), %xmm1      # rho_L
    movsd   %xmm13, %xmm2
    subsd   8(%rsp), %xmm2     # S-u_L
    divsd   416(%rsp), %xmm2    # (S-u_L)/d
    mulsd   %xmm1, %xmm2        # rho_L*(S-u_L)/d
    
    movsd   %xmm2, 320(%rsp)    # Us[0]
    
    movsd   %xmm2, %xmm3
    mulsd   400(%rsp), %xmm3    # * qs
    movsd   %xmm3, 328(%rsp)    # Us[1]
    
    movsd   0(%rsp), %xmm3
    mulsd   16(%rsp), %xmm3    # rho_L*v_L
    mulsd   %xmm2, %xmm3        # * (S-u_L)/d
    # wait, need to be careful - xmm2 was overwritten?
    # recalculate
    movsd   %xmm13, %xmm4
    subsd   8(%rsp), %xmm4     # S-u_L
    divsd   416(%rsp), %xmm4    # (S-u_L)/d
    mulsd   0(%rsp), %xmm4      # rho_L*(S-u_L)/d
    mulsd   16(%rsp), %xmm4    # * v_L
    movsd   %xmm4, 336(%rsp)    # Us[2]
    
    movsd   %xmm13, %xmm4
    subsd   8(%rsp), %xmm4     # S-u_L
    divsd   416(%rsp), %xmm4
    mulsd   0(%rsp), %xmm4
    mulsd   24(%rsp), %xmm4    # * w_L
    movsd   %xmm4, 344(%rsp)    # Us[3]
    
    movsd   %xmm13, %xmm4
    subsd   8(%rsp), %xmm4     # S-u_L
    divsd   416(%rsp), %xmm4
    mulsd   144(%rsp), %xmm4   # E_L * (S-u_L)/d
    movsd   408(%rsp), %xmm5   # ps
    mulsd   400(%rsp), %xmm5   # ps*qs
    movsd   32(%rsp), %xmm6
    mulsd   8(%rsp), %xmm6     # p_L*u_L
    subsd   %xmm6, %xmm5
    divsd   416(%rsp), %xmm5   # /d
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 352(%rsp)    # Us[4]
    
    # F = F_L + S*(Us - U_L)
    xorl    %r11d, %r11d
.Lcomp_L:
    movsd   320(%rsp,%r11,8), %xmm0
    subsd   160(%rsp,%r11,8), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   200(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcomp_L
    jmp     .Lwrite_flux
    
.Luse_R_data:
    # Right side
    movsd   56(%rsp), %xmm1     # rho_R
    movsd   %xmm13, %xmm2
    subsd   64(%rsp), %xmm2    # S-u_R
    divsd   416(%rsp), %xmm2    # (S-u_R)/d
    mulsd   %xmm1, %xmm2        # rho_R*(S-u_R)/d
    
    movsd   %xmm2, 320(%rsp)    # Us[0]
    
    movsd   %xmm2, %xmm3
    mulsd   400(%rsp), %xmm3    # * qs
    movsd   %xmm3, 328(%rsp)    # Us[1]
    
    movsd   %xmm13, %xmm4
    subsd   64(%rsp), %xmm4    # S-u_R
    divsd   416(%rsp), %xmm4
    mulsd   56(%rsp), %xmm4
    mulsd   72(%rsp), %xmm4    # * v_R
    movsd   %xmm4, 336(%rsp)    # Us[2]
    
    movsd   %xmm13, %xmm4
    subsd   64(%rsp), %xmm4
    divsd   416(%rsp), %xmm4
    mulsd   56(%rsp), %xmm4
    mulsd   80(%rsp), %xmm4    # * w_R
    movsd   %xmm4, 344(%rsp)    # Us[3]
    
    movsd   %xmm13, %xmm4
    subsd   64(%rsp), %xmm4
    divsd   416(%rsp), %xmm4
    mulsd   152(%rsp), %xmm4   # E_R * (S-u_R)/d
    movsd   408(%rsp), %xmm5   # ps
    mulsd   400(%rsp), %xmm5   # ps*qs
    movsd   88(%rsp), %xmm6
    mulsd   64(%rsp), %xmm6    # p_R*u_R
    subsd   %xmm6, %xmm5
    divsd   416(%rsp), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 352(%rsp)    # Us[4]
    
    # F = F_R + S*(Us - U_R)
    xorl    %r11d, %r11d
.Lcomp_R:
    movsd   320(%rsp,%r11,8), %xmm0
    subsd   240(%rsp,%r11,8), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   280(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcomp_R
    jmp     .Lwrite_flux
    
.Luse_FL_HLLC:
    # F = F_L
    xorl    %r11d, %r11d
.Lcopy_FLH:
    movsd   200(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcopy_FLH
    jmp     .Lwrite_flux
    
.Lwrite_flux:
    # Write 5 doubles to flux[5*f + i]
    movq    -56(%rbp), %rax
    imulq   $5, %r10, %rcx
    leaq    (%rax,%rcx,8), %rdx
    
    xorl    %r11d, %r11d
.Lstore:
    movsd   320(%rsp,%r11,8), %xmm0
    movsd   %xmm0, (%rdx,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lstore
    jmp     .Lnext
    
.Lzero_flux:
    # Zero out flux[5*f .. 5*f+4]
    movq    -56(%rbp), %rax
    imulq   $5, %r10, %rcx
    leaq    (%rax,%rcx,8), %rdx
    
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%rdx)
    movsd   %xmm0, 8(%rdx)
    movsd   %xmm0, 16(%rdx)
    movsd   %xmm0, 24(%rdx)
    movsd   %xmm0, 32(%rdx)
    
.Lnext:
    incq    %r10
    jmp     .Lloop
    
.Lend:
    leave
    ret

.section .rodata
.LC1: .double 0.5
