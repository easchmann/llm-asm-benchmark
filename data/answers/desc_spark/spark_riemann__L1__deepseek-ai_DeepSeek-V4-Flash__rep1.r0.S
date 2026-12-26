.text
.globl spark_riemann
spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $512, %rsp
    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)
    movq    %r8, -40(%rbp)
    movq    %r9, -48(%rbp)
    movsd   -48(%rbp), %xmm15    # tiny
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)

    movq    -8(%rbp), %rax
    xorl    %r10d, %r10d          # f = 0
.Lloop:
    cmpq    %rax, %r10
    jg      .Lend

    # indices
    leaq    -1(%r10), %r11        # f-1
    imulq   $7, %r11, %r11
    leaq    (%r11,%r11,2), %r11   # actually 7*index = index*8? we do *8 later
    # L = qp + 7*(f-1)*8
    movq    -24(%rbp), %rbx
    imulq   $7, %r10, %rcx
    leaq    (%rbx,%rcx,8), %rsi   # qm + 7*f*8
    # R = qm + 7*f*8
    movq    -16(%rbp), %rbx
    imulq   $7, %r10, %rcx
    leaq    (%rbx,%rcx,8), %rdi

    # Load L
    movsd   0(%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   32(%rsi), %xmm4
    movsd   40(%rsi), %xmm5
    movsd   48(%rsi), %xmm6
    # Load R
    movsd   0(%rdi), %xmm7
    movsd   8(%rdi), %xmm8
    movsd   16(%rdi), %xmm9
    movsd   24(%rdi), %xmm10
    movsd   32(%rdi), %xmm11
    movsd   40(%rdi), %xmm12
    movsd   48(%rdi), %xmm13

    # tiny check
    movsd   %xmm15, %xmm14
    # check rho_L
    ucomisd %xmm0, %xmm14
    ja      .Lzero_flux
    # check rho_R
    ucomisd %xmm7, %xmm14
    ja      .Lzero_flux
    # check p_L
    ucomisd %xmm4, %xmm14
    ja      .Lzero_flux
    # check p_R
    ucomisd %xmm11, %xmm14
    ja      .Lzero_flux

    # Store L/R on stack
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)
    movsd   %xmm5, 40(%rsp)
    movsd   %xmm6, 48(%rsp)
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm8, 64(%rsp)
    movsd   %xmm9, 72(%rsp)
    movsd   %xmm10, 80(%rsp)
    movsd   %xmm11, 88(%rsp)
    movsd   %xmm12, 96(%rsp)
    movsd   %xmm13, 104(%rsp)

    # c_L
    movsd   40(%rsp), %xmm1
    mulsd   32(%rsp), %xmm1
    divsd   0(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm1, 112(%rsp)
    # c_R
    movsd   96(%rsp), %xmm2
    mulsd   88(%rsp), %xmm2
    divsd   56(%rsp), %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, 120(%rsp)

    # SL
    movsd   8(%rsp), %xmm3
    subsd   112(%rsp), %xmm3
    movsd   64(%rsp), %xmm4
    subsd   120(%rsp), %xmm4
    minsd   %xmm4, %xmm3
    movsd   %xmm3, 128(%rsp)
    # SR
    movsd   8(%rsp), %xmm5
    addsd   112(%rsp), %xmm5
    movsd   64(%rsp), %xmm6
    addsd   120(%rsp), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, 136(%rsp)

    # E_L
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC1(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%rsp), %xmm1
    movsd   %xmm1, 144(%rsp)   # E_L

    # E_R
    movsd   56(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   72(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .LC1(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   104(%rsp), %xmm1
    movsd   %xmm1, 152(%rsp)   # E_R

    # Build U_L and F_L arrays (save on stack)
    # U_L
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    # F_L
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   16(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)
    movsd   0(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)
    movsd   144(%rsp), %xmm0
    addsd   32(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)

    # U_R
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)

    # F_R
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 280(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   72(%rsp), %xmm0
    movsd   %xmm0, 296(%rsp)
    movsd   56(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)
    movsd   152(%rsp), %xmm0
    addsd   88(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)

    # Check hybrid & shock
    cmpq    $0, -40(%rbp)   # hybrid
    je      .Lhllc
    # check shock[f-1] and shock[f]
    movq    -32(%rbp), %rbx
    movq    -1(%r10), %rax
    imulq   $8, %rax, %rax
    cmp     $0, (%rbx,%rax)
    jne     .Lhll
    movq    %r10, %rax
    imulq   $8, %rax, %rax
    cmp     $0, (%rbx,%rax)
    jne     .Lhll
    jmp     .Lhllc

.Lhll:
    # HLLE
    movsd   128(%rsp), %xmm0      # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Luse_FL
    movsd   136(%rsp), %xmm0      # SR
    ucomisd %xmm1, %xmm0
    jb      .Luse_FR
    # compute F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # for each of 5 components
    xorl    %r11d, %r11d
.Lhll_loop:
    movsd   200(%rsp,%r11,8), %xmm0   # F_L[i]
    mulsd   136(%rsp), %xmm0           # SR*F_L
    movsd   280(%rsp,%r11,8), %xmm1
    mulsd   128(%rsp), %xmm1           # SL*F_R
    subsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1           # SR*SL
    movsd   240(%rsp,%r11,8), %xmm2    # U_R
    subsd   160(%rsp,%r11,8), %xmm2    # - U_L
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   136(%rsp), %xmm1
    subsd   128(%rsp), %xmm1           # SR-SL
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lhll_loop
    jmp     .Lwrite_flux

.Luse_FL:
    # copy F_L to flux result
    xorl    %r11d, %r11d
.Lcopy_FL:
    movsd   200(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcopy_FL
    jmp     .Lwrite_flux

.Luse_FR:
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
    movsd   128(%rsp), %xmm0      # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Luse_FL_HLLC
    # compute qs
    movsd   56(%rsp), %xmm2       # rho_R
    mulsd   64(%rsp), %xmm2       # rho_R * u_R
    movsd   136(%rsp), %xmm3      # SR
    subsd   64(%rsp), %xmm3       # SR - u_R
    mulsd   %xmm2, %xmm3
    movsd   0(%rsp), %xmm2        # rho_L
    mulsd   8(%rsp), %xmm2        # rho_L*u_L
    movsd   128(%rsp), %xmm4      # SL
    subsd   8(%rsp), %xmm4        # SL - u_L
    mulsd   %xmm2, %xmm4
    subsd   %xmm4, %xmm3
    addsd   32(%rsp), %xmm3      # + p_L
    subsd   88(%rsp), %xmm3      # - p_R
    # denominator
    movsd   56(%rsp), %xmm2
    mulsd   136(%rsp), %xmm2     # rho_R * SR
    subsd   64(%rsp), %xmm2      # - rho_R*u_R
    movsd   0(%rsp), %xmm4
    mulsd   128(%rsp), %xmm4     # rho_L*SL
    subsd   8(%rsp), %xmm4       # - rho_L*u_L
    subsd   %xmm4, %xmm2
    divsd   %xmm2, %xmm3         # qs
    movsd   %xmm3, 400(%rsp)     # store qs

    # ps = rho_L*(SL-u_L)*(qs-u_L)+p_L
    movsd   0(%rsp), %xmm0
    mulsd   128(%rsp), %xmm0     # rho_L*SL
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm1         # u_L^2? no, we need rho_L*(SL-u_L)
    # Actually simpler:
    movsd   0(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    subsd   8(%rsp), %xmm1       # SL - u_L
    mulsd   %xmm1, %xmm0         # rho_L*(SL-u_L)
    movsd   400(%rsp), %xmm1
    subsd   8(%rsp), %xmm1       # qs - u_L
    mulsd   %xmm0, %xmm1         # rho_L*(SL-u_L)*(qs-u_L)
    addsd   32(%rsp), %xmm1      # + p_L
    movsd   %xmm1, 408(%rsp)     # ps

    # if qs >= 0: K=L, S=SL
    movsd   400(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Luse_LS
    # else if SR>=0: K=R, S=SR
    movsd   136(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Luse_RS
    # else F=F_R
    xorl    %r11d, %r11d
.Lcopy_FR2:
    movsd   280(%rsp,%r11,8), %xmm0
    movsd   %xmm0, 320(%rsp,%r11,8)
    incq    %r11
    cmpq    $5, %r11
    jl      .Lcopy_FR2
    jmp     .Lwrite_flux

.Luse_LS:
    movq    $0, %r12              # K=0 (L)
    movsd   128(%rsp), %xmm13     # S=SL
    jmp     .Lcompute_Us
.Luse_RS:
    movq    $1, %r12              # K=1 (R)
    movsd   136(%rsp), %xmm13     # S=SR
    jmp     .Lcompute_Us

.Lcompute_Us:
    # d = S - qs
    movapd  %xmm13, %xmm0
    subsd   400(%rsp), %xmm0      # d
    movsd   %xmm0, 416(%rsp)
    # if K==L use L data, else R
    cmpq    $0, %r12
    jne     .Luse_R_data
    # L data
    movsd   0(%rsp), %xmm1        # rho_L
    mulsd   %xmm13, %xmm1         # rho_L*S
    movsd   8(%rsp), %xmm2
    mulsd   %xmm1, %xmm2? Actually need (S-u_K)
    # compute factor = (S-u_K)/d
    movsd   %xmm13, %xmm3
    subsd   8(%rsp), %xmm3        # S-u_L
    divsd   416(%rsp), %xmm3      # /d
    # Us[0] = rho_L * (S-u_L)/d
    movsd   0(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 320(%rsp)
    # Us[1] = rho_L * (S-u_L)/d * qs
    movsd   %xmm4, %xmm5
    mulsd   400(%rsp), %xmm5
    movsd   %xmm5, 328(%rsp)
    # Us[2] = rho_L * v_L * (S-u_L)/d
    movsd   0(%rsp), %xmm5
    mulsd   16(%rsp), %xmm5       # rho_L*v_L
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 336(%rsp)
    # Us[3] = rho_L * w_L * (S-u_L)/d
    movsd   0(%rsp), %xmm5
    mulsd   24(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 344(%rsp)
    # Us[4] = E_L*(S-u_L)/d + (ps*qs - p_L*u_L)/d
    movsd   144(%rsp), %xmm5
    mulsd   %xmm3, %xmm5          # E_L*(S-u_L)/d
    movsd   408(%rsp), %xmm6
    mulsd   400(%rsp), %xmm6      # ps*qs
    movsd   32(%rsp), %xmm7
    mulsd   8(%rsp), %xmm7        # p_L*u_L
    subsd   %xmm7, %xmm6
    divsd   416(%rsp), %xmm6      # /d
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 352(%rsp)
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
    # R data
    movsd   56(%rsp), %xmm1       # rho_R
    movsd   64(%rsp), %xmm2       # u_R
    movsd   136(%rsp), %xmm3      # S
    subsd   %xmm2, %xmm3          # S-u_R
    divsd   416(%rsp), %xmm3      # /d
    # Us[0] = rho_R * (S-u_R)/d
    movsd   56(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 320(%rsp)
    # Us[1] = rho_R * (S-u_R)/d * qs
    movsd   %xmm4, %xmm5
    mulsd   400(%rsp), %xmm5
    movsd   %xmm5, 328(%rsp)
    # Us[2] = rho_R * v_R * (S-u_R)/d
    movsd   56(%rsp), %xmm5
    mulsd   72(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 336(%rsp)
    # Us[3] = rho_R * w_R * (S-u_R)/d
    movsd   56(%rsp), %xmm5
    mulsd   80(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 344(%rsp)
    # Us[4] = E_R*(S-u_R)/d + (ps*qs - p_R*u_R)/d
    movsd   152(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   408(%rsp), %xmm6
    mulsd   400(%rsp), %xmm6
    movsd   88(%rsp), %xmm7
    mulsd   64(%rsp), %xmm7
    subsd   %xmm7, %xmm6
    divsd   416(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 352(%rsp)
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
    # output flux[5*f + i] = F[i]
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
    # flux = 0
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
.LC0: .double 0.0
.LC1: .double 0.5
