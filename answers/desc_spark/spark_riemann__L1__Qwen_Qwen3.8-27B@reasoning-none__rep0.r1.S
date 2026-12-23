    .file   "spark_riemann.S"
    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    subq    $400, %rsp

    # Save arguments
    # %rdi = n
    # %rsi = qm
    # %rdx = qp
    # %rcx = shock
    # %r8 = hybrid
    # %xmm0 = tiny
    # %r9 = flux

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # qm
    movq    %rdx, %r14      # qp
    movq    %rcx, %r15      # shock
    movq    %r8,  %r10      # hybrid
    movq    %r9,  %r11      # flux
    movsd   %xmm0, (%rsp)   # tiny

    cmpq    $1, %r12
    jl      .Ldone

    xorq    %r8, %r8        # f = 0

.Lface_loop:
    # r8 = f
    # L base = qp + 56*f
    # R base = qm + 56*(f+1)
    movq    %r8, %rax
    leaq    (%r14, %rax, 56), %rax    # rax = &qp[7*f]
    leaq    56(%r13, %rax), %rcx      # rcx = &qm[7*(f+1)]

    # Load L state
    movsd   (%rax),       %xmm0   # rho_L
    movsd   8(%rax),      %xmm1   # u_L
    movsd   16(%rax),     %xmm2   # v_L
    movsd   24(%rax),     %xmm3   # w_L
    movsd   32(%rax),     %xmm4   # p_L
    movsd   40(%rax),     %xmm5   # gamma_L
    movsd   48(%rax),     %xmm6   # re_L

    # Load R state
    movsd   (%rcx),       %xmm7   # rho_R
    movsd   8(%rcx),      %xmm8   # u_R
    movsd   16(%rcx),     %xmm9   # v_R
    movsd   24(%rcx),     %xmm10  # w_R
    movsd   32(%rcx),     %xmm11  # p_R
    movsd   40(%rcx),     %xmm12  # gamma_R
    movsd   48(%rcx),     %xmm13  # re_R

    movsd   (%rsp), %xmm14         # tiny

    # Check tiny: any of rho_L, rho_R, p_L, p_R in (0, tiny)
    # We need to check if any is > 0 AND < tiny
    movsd   $0.0, %xmm15
    ucomisd %xmm15, %xmm0
    jae     .Lcheck_rhor_tiny
    # rho_L > 0, check if rho_L < tiny
    ucomisd %xmm14, %xmm0
    jae     .Lcheck_rhor_tiny
    # rho_L is in (0, tiny)
    jmp     .Lzero_flux

.Lcheck_rhor_tiny:
    ucomisd %xmm15, %xmm7
    jae     .Lcheck_pL_tiny
    ucomisd %xmm14, %xmm7
    jae     .Lcheck_pL_tiny
    jmp     .Lzero_flux

.Lcheck_pL_tiny:
    ucomisd %xmm15, %xmm4
    jae     .Lcheck_pR_tiny
    ucomisd %xmm14, %xmm4
    jae     .Lcheck_pR_tiny
    jmp     .Lzero_flux

.Lcheck_pR_tiny:
    ucomisd %xmm15, %xmm11
    jae     .Lpass_tiny
    ucomisd %xmm14, %xmm11
    jae     .Lpass_tiny
    jmp     .Lzero_flux

.Lzero_flux:
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    movsd   %xmm0, 8(%rax)
    movsd   %xmm0, 16(%rax)
    movsd   %xmm0, 24(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lpass_tiny:
    # Stack layout (from rsp):
    # [rsp+0]   = tiny
    # [rsp+8]   = u_L
    # [rsp+16]  = u_R
    # [rsp+24]  = rho_L
    # [rsp+32]  = rho_R
    # [rsp+40]  = v_L
    # [rsp+48]  = v_R
    # [rsp+56]  = w_L
    # [rsp+64]  = w_R
    # [rsp+72]  = p_L
    # [rsp+80]  = p_R
    # [rsp+88]  = re_L
    # [rsp+96]  = re_R
    # [rsp+104] = E_L
    # [rsp+112] = E_R
    # [rsp+120] = c_L
    # [rsp+128] = c_R
    # [rsp+136] = SL
    # [rsp+144] = SR
    # [rsp+152] = U_L[0]
    # [rsp+160] = U_L[1]
    # [rsp+168] = U_L[2]
    # [rsp+176] = U_L[3]
    # [rsp+184] = U_L[4]
    # [rsp+192] = F_L[0]
    # [rsp+200] = F_L[1]
    # [rsp+208] = F_L[2]
    # [rsp+216] = F_L[3]
    # [rsp+224] = F_L[4]
    # [rsp+232] = U_R[0]
    # [rsp+240] = U_R[1]
    # [rsp+248] = U_R[2]
    # [rsp+256] = U_R[3]
    # [rsp+264] = U_R[4]
    # [rsp+272] = F_R[0]
    # [rsp+280] = F_R[1]
    # [rsp+288] = F_R[2]
    # [rsp+296] = F_R[3]
    # [rsp+304] = F_R[4]
    # [rsp+312] = SR-SL
    # [rsp+320] = SR-u_R
    # [rsp+328] = SL-u_L
    # [rsp+336] = qs
    # [rsp+344] = ps
    # [rsp+352] = S
    # [rsp+360] = d
    # [rsp+368] = S-u_K
    # [rsp+376] = factor

    # Save values to stack
    movsd   %xmm1,  8(%rsp)   # u_L
    movsd   %xmm8,  16(%rsp)  # u_R
    movsd   %xmm0,  24(%rsp)  # rho_L
    movsd   %xmm7,  32(%rsp)  # rho_R
    movsd   %xmm2,  40(%rsp)  # v_L
    movsd   %xmm9,  48(%rsp)  # v_R
    movsd   %xmm3,  56(%rsp)  # w_L
    movsd   %xmm10, 64(%rsp)  # w_R
    movsd   %xmm4,  72(%rsp)  # p_L
    movsd   %xmm11, 80(%rsp)  # p_R
    movsd   %xmm6,  88(%rsp)  # re_L
    movsd   %xmm13, 96(%rsp)  # re_R

    # c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   72(%rsp), %xmm0   # p_L
    movsd   40(%rax), %xmm1   # gamma_L
    mulsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1   # rho_L
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0      # c_L
    movsd   %xmm0, 120(%rsp)  # save c_L

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   80(%rsp), %xmm0   # p_R
    movsd   40(%rcx), %xmm1   # gamma_R
    mulsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1   # rho_R
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0      # c_R
    movsd   %xmm0, 128(%rsp)  # save c_R

    # SL = min(u_L - c_L, u_R - c_R)
    movsd   8(%rsp), %xmm0    # u_L
    movsd   120(%rsp), %xmm1  # c_L
    subsd   %xmm1, %xmm0      # u_L - c_L
    movsd   16(%rsp), %xmm1   # u_R
    movsd   128(%rsp), %xmm2  # c_R
    subsd   %xmm2, %xmm1      # u_R - c_R
    ucomisd %xmm1, %xmm0
    jbe     .Lsl_from_L
    movsd   %xmm1, %xmm0
.Lsl_from_L:
    movsd   %xmm0, 136(%rsp)  # SL

    # SR = max(u_L + c_L, u_R + c_R)
    movsd   8(%rsp), %xmm0    # u_L
    movsd   120(%rsp), %xmm1  # c_L
    addsd   %xmm1, %xmm0      # u_L + c_L
    movsd   16(%rsp), %xmm1   # u_R
    movsd   128(%rsp), %xmm2  # c_R
    addsd   %xmm2, %xmm1      # u_R + c_R
    ucomisd %xmm1, %xmm0
    jae     .Lsr_from_L
    movsd   %xmm1, %xmm0
.Lsr_from_L:
    movsd   %xmm0, 144(%rsp)  # SR

    # E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + re_L
    movsd   8(%rsp), %xmm0    # u_L
    mulsd   %xmm0, %xmm0      # u_L^2
    movsd   40(%rsp), %xmm1   # v_L
    mulsd   %xmm1, %xmm1      # v_L^2
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1   # w_L
    mulsd   %xmm1, %xmm1      # w_L^2
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1   # rho_L
    mulsd   %xmm1, %xmm0
    movsd   $0.5, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1   # re_L
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 104(%rsp)  # E_L

    # E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + re_R
    movsd   16(%rsp), %xmm0   # u_R
    mulsd   %xmm0, %xmm0
    movsd   48(%rsp), %xmm1   # v_R
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1   # w_R
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1   # rho_R
    mulsd   %xmm1, %xmm0
    movsd   $0.5, %xmm1
    mulsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1   # re_R
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 112(%rsp)  # E_R

    # U_L[0] = rho_L
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)

    # U_L[1] = rho_L*u_L
    movsd   24(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 160(%rsp)

    # U_L[2] = rho_L*v_L
    movsd   24(%rsp), %xmm0
    movsd   40(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 168(%rsp)

    # U_L[3] = rho_L*w_L
    movsd   24(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 176(%rsp)

    # U_L[4] = E_L
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)

    # F_L[0] = rho_L*u_L
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    # F_L[1] = rho_L*u_L*u_L + p_L
    movsd   160(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)

    # F_L[2] = rho_L*u_L*v_L
    movsd   160(%rsp), %xmm0
    movsd   40(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 208(%rsp)

    # F_L[3] = rho_L*u_L*w_L
    movsd   160(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 216(%rsp)

    # F_L[4] = (E_L+p_L)*u_L
    movsd   104(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 224(%rsp)

    # U_R[0] = rho_R
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)

    # U_R[1] = rho_R*u_R
    movsd   32(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 240(%rsp)

    # U_R[2] = rho_R*v_R
    movsd   32(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 248(%rsp)

    # U_R[3] = rho_R*w_R
    movsd   32(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 256(%rsp)

    # U_R[4] = E_R
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)

    # F_R[0] = rho_R*u_R
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)

    # F_R[1] = rho_R*u_R*u_R + p_R
    movsd   240(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 280(%rsp)

    # F_R[2] = rho_R*u_R*v_R
    movsd   240(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 288(%rsp)

    # F_R[3] = rho_R*u_R*w_R
    movsd   240(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 296(%rsp)

    # F_R[4] = (E_R+p_R)*u_R
    movsd   112(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 304(%rsp)

    # Check if HLLE or HLLC
    testq   %r10, %r10
    je      .Lhllc

    # HLLE: check shock
    # shock of cell f-1 = shock[f]
    # shock of cell f   = shock[f+1]
    movq    %r8, %rax
    leaq    (%r15, %rax, 8), %rax      # &shock[f]
    movq    (%rax), %rax
    testq   %rax, %rax
    jne     .Lhlle
    leaq    8(%r15, %r8, 8), %rax      # &shock[f+1]
    movq    (%rax), %rax
    testq   %rax, %rax
    je      .Lhllc

.Lhlle:
    # HLLE
    # if SL > 0: F = F_L
    movsd   136(%rsp), %xmm0  # SL
    ucomisd $0.0, %xmm0
    ja      .Lstore_FL

    # else if SR < 0: F = F_R
    movsd   144(%rsp), %xmm0  # SR
    ucomisd $0.0, %xmm0
    jbe     .Lstore_FR

    # else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd   144(%rsp), %xmm0  # SR
    movsd   136(%rsp), %xmm1  # SL
    subsd   %xmm1, %xmm0      # SR - SL
    movsd   %xmm0, 312(%rsp)  # save SR-SL

    # Component 0
    movsd   144(%rsp), %xmm0  # SR
    movsd   192(%rsp), %xmm1  # F_L[0]
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1  # SL
    movsd   272(%rsp), %xmm2  # F_R[0]
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1  # SR
    movsd   136(%rsp), %xmm2  # SL
    mulsd   %xmm2, %xmm1      # SR*SL
    movsd   232(%rsp), %xmm2  # U_R[0]
    movsd   152(%rsp), %xmm3  # U_L[0]
    subsd   %xmm3, %xmm2      # U_R[0]-U_L[0]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    movsd   %xmm0, (%rax)

    # Component 1
    movsd   144(%rsp), %xmm0
    movsd   200(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   280(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   240(%rsp), %xmm2
    movsd   160(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rax)

    # Component 2
    movsd   144(%rsp), %xmm0
    movsd   208(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   288(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   248(%rsp), %xmm2
    movsd   168(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)

    # Component 3
    movsd   144(%rsp), %xmm0
    movsd   216(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   296(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   256(%rsp), %xmm2
    movsd   176(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)

    # Component 4
    movsd   144(%rsp), %xmm0
    movsd   224(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   304(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   264(%rsp), %xmm2
    movsd   184(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lhllc:
    # HLLC
    # if SL >= 0: F = F_L
    movsd   136(%rsp), %xmm0
    ucomisd $0.0, %xmm0
    jae     .Lstore_FL

    # SL < 0
    # SR - u_R
    movsd   144(%rsp), %xmm0   # SR
    movsd   16(%rsp), %xmm1    # u_R
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp)

    # SL - u_L
    movsd   136(%rsp), %xmm0   # SL
    movsd   8(%rsp), %xmm1     # u_L
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 328(%rsp)

    # numerator for qs
    movsd   32(%rsp), %xmm0    # rho_R
    movsd   16(%rsp), %xmm1    # u_R
    mulsd   %xmm1, %xmm0       # rho_R*u_R
    movsd   320(%rsp), %xmm1   # SR-u_R
    mulsd   %xmm1, %xmm0       # rho_R*u_R*(SR-u_R)
    movsd   24(%rsp), %xmm1    # rho_L
    movsd   8(%rsp), %xmm2     # u_L
    mulsd   %xmm2, %xmm1       # rho_L*u_L
    movsd   328(%rsp), %xmm2   # SL-u_L
    mulsd   %xmm2, %xmm1       # rho_L*u_L*(SL-u_L)
    subsd   %xmm1, %xmm0       # difference
    movsd   72(%rsp), %xmm1    # p_L
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1    # p_R
    subsd   %xmm1, %xmm0       # numerator

    # denominator for qs
    movsd   32(%rsp), %xmm1    # rho_R
    movsd   320(%rsp), %xmm2   # SR-u_R
    mulsd   %xmm2, %xmm1
    movsd   24(%rsp), %xmm2    # rho_L
    movsd   328(%rsp), %xmm3   # SL-u_L
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1

    # qs = numerator / denominator
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 336(%rsp)

    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd   336(%rsp), %xmm0   # qs
    movsd   8(%rsp), %xmm1     # u_L
    subsd   %xmm1, %xmm0       # qs - u_L
    movsd   24(%rsp), %xmm1    # rho_L
    movsd   328(%rsp), %xmm2   # SL-u_L
    mulsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   72(%rsp), %xmm0    # p_L
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 344(%rsp)

    # if qs >= 0: K=L, S=SL
    movsd   336(%rsp), %xmm0
    ucomisd $0.0, %xmm0
    jae     .Lhllc_KL

    # if SR >= 0: K=R, S=SR
    movsd   144(%rsp), %xmm0
    ucomisd $0.0, %xmm0
    jae     .Lhllc_KR

    # else: F = F_R
    jmp     .Lstore_FR

.Lhllc_KL:
    # K=L, S=SL
    movsd   136(%rsp), %xmm0   # SL
    movsd   %xmm0, 352(%rsp)   # S
    jmp     .Lhllc_compute_F

.Lhllc_KR:
    # K=R, S=SR
    movsd   144(%rsp), %xmm0   # SR
    movsd   %xmm0, 352(%rsp)   # S
    jmp     .Lhllc_compute_F

.Lhllc_compute_F:
    # d = S - qs
    movsd   352(%rsp), %xmm0   # S
    movsd   336(%rsp), %xmm1   # qs
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 360(%rsp)

    # Determine if K=L or K=R by checking if S equals SL or SR
    # We can check: if S == SL, K=L, else K=R
    # But due to floating point, let's use a different approach.
    # Actually, we know from the flow: if qs>=0, K=L,S=SL; else if SR>=0, K=R,S=SR
    # So we can check: compare S with SL
    movsd   352(%rsp), %xmm0   # S
    movsd   136(%rsp), %xmm1   # SL
    ucomisd %xmm1, %xmm0
    jne     .Lhllc_K_is_R
    # S == SL, so K=L
    jmp     .Lhllc_K_is_L

.Lhllc_K_is_R:
    # K=R
    # S - u_R
    movsd   352(%rsp), %xmm0   # S
    movsd   16(%rsp), %xmm1    # u_R
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 368(%rsp)

    # factor = rho_R*(S-u_R)/d
    movsd   32(%rsp), %xmm0    # rho_R
    movsd   368(%rsp), %xmm1   # S-u_R
    mulsd   %xmm1, %xmm0
    movsd   360(%rsp), %xmm1   # d
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)

    # F[0] = F_R[0] + S*(Us[0] - U_R[0])
    movsd   376(%rsp), %xmm0   # Us[0]
    movsd   232(%rsp), %xmm1   # U_R[0]
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1   # S
    mulsd   %xmm1, %xmm0
    movsd   272(%rsp), %xmm1   # F_R[0]
    addsd   %xmm0, %xmm1
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    movsd   %xmm1, (%rax)

    # F[1]
    movsd   376(%rsp), %xmm0
    movsd   336(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   240(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   280(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rax)

    # F[2]
    movsd   376(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   248(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   288(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rax)

    # F[3]
    movsd   376(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   256(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   296(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rax)

    # F[4]
    movsd   112(%rsp), %xmm0   # E_R
    movsd   368(%rsp), %xmm1   # S-u_R
    mulsd   %xmm1, %xmm0
    movsd   360(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    movsd   336(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   80(%rsp), %xmm2
    movsd   16(%rsp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   360(%rsp), %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   264(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   304(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rax)
    jmp     .Lnext_face

.Lhllc_K_is_L:
    # K=L, S=SL
    # S - u_L
    movsd   352(%rsp), %xmm0   # S
    movsd   8(%rsp), %xmm1     # u_L
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 368(%rsp)

    # factor = rho_L*(S-u_L)/d
    movsd   24(%rsp), %xmm0    # rho_L
    movsd   368(%rsp), %xmm1   # S-u_L
    mulsd   %xmm1, %xmm0
    movsd   360(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)

    # F[0] = F_L[0] + S*(Us[0] - U_L[0])
    movsd   376(%rsp), %xmm0   # Us[0]
    movsd   152(%rsp), %xmm1   # U_L[0]
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1   # S
    mulsd   %xmm1, %xmm0
    movsd   192(%rsp), %xmm1   # F_L[0]
    addsd   %xmm0, %xmm1
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    movsd   %xmm1, (%rax)

    # F[1]
    movsd   376(%rsp), %xmm0
    movsd   336(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   200(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rax)

    # F[2]
    movsd   376(%rsp), %xmm0
    movsd   40(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   208(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rax)

    # F[3]
    movsd   376(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   176(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   216(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rax)

    # F[4]
    movsd   104(%rsp), %xmm0   # E_L
    movsd   368(%rsp), %xmm1   # S-u_L
    mulsd   %xmm1, %xmm0
    movsd   360(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    movsd   336(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   72(%rsp), %xmm2
    movsd   8(%rsp), %xmm3
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   360(%rsp), %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   224(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rax)
    jmp     .Lnext_face

.Lstore_FL:
    # Compute F_L and store to flux
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax

    # F_L[0] = rho_L*u_L
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, (%rax)

    # F_L[1]
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)

    # F_L[2]
    movsd   208(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)

    # F_L[3]
    movsd   216(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)

    # F_L[4]
    movsd   224(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lstore_FR:
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax

    # F_R[0]
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, (%rax)

    # F_R[1]
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 8(%rax)

    # F_R[2]
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 16(%rax)

    # F_R[3]
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 24(%rax)

    # F_R[4]
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lnext_face:
    addq    $1, %r8
    cmpq    %r12, %r8
    jle     .Lface_loop

.Ldone:
    addq    $400, %rsp
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rsi
    popq    %rbp
    ret
    .size   spark_riemann, .-spark_riemann
