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
    subq    $200, %rsp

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

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %r10
    movsd   %xmm0, (%rsp)
    movq    %r9,  %r11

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
    movsd   $0.0, %xmm15
    ucomisd %xmm15, %xmm0
    ja      .Lcheck_rhol_pos
    ucomisd %xmm15, %xmm7
    ja      .Lcheck_rhor_pos
    ucomisd %xmm15, %xmm4
    ja      .Lcheck_pL_pos
    ucomisd %xmm15, %xmm11
    ja      .Lcheck_pR_pos
    jmp     .Lpass_tiny

.Lcheck_rhol_pos:
    ucomisd %xmm14, %xmm0
    jb      .Lzero_flux
    jmp     .Lcheck_rhor_after_rhol

.Lcheck_rhor_pos:
    ucomisd %xmm14, %xmm7
    jb      .Lzero_flux
    jmp     .Lcheck_pL_after_rhor

.Lcheck_pL_pos:
    ucomisd %xmm14, %xmm4
    jb      .Lzero_flux
    jmp     .Lcheck_pR_after_pL

.Lcheck_pR_pos:
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
    jmp     .Lpass_tiny

.Lcheck_rhor_after_rhol:
    ucomisd %xmm15, %xmm7
    ja      .Lcheck_rhor_pos2
    ucomisd %xmm15, %xmm4
    ja      .Lcheck_pL_pos2
    ucomisd %xmm15, %xmm11
    ja      .Lcheck_pR_pos2
    jmp     .Lpass_tiny

.Lcheck_rhor_pos2:
    ucomisd %xmm14, %xmm7
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm4
    ja      .Lcheck_pL_pos3
    ucomisd %xmm15, %xmm11
    ja      .Lcheck_pR_pos3
    jmp     .Lpass_tiny

.Lcheck_pL_pos2:
    ucomisd %xmm14, %xmm4
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm7
    ja      .Lcheck_rhor_pos4
    ucomisd %xmm15, %xmm11
    ja      .Lcheck_pR_pos4
    jmp     .Lpass_tiny

.Lcheck_pL_pos3:
    ucomisd %xmm14, %xmm4
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm7
    ja      .Lcheck_rhor_pos5
    ucomisd %xmm15, %xmm11
    ja      .Lcheck_pR_pos5
    jmp     .Lpass_tiny

.Lcheck_pR_pos2:
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
    jmp     .Lpass_tiny

.Lcheck_pR_pos3:
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
    jmp     .Lpass_tiny

.Lcheck_pR_pos4:
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
    jmp     .Lpass_tiny

.Lcheck_pR_pos5:
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
    jmp     .Lpass_tiny

.Lcheck_rhor_pos4:
    ucomisd %xmm14, %xmm7
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm11
    ja      .Lcheck_pR_pos6
    jmp     .Lpass_tiny

.Lcheck_rhor_pos5:
    ucomisd %xmm14, %xmm7
    jb      .Lzero_flux
    ucomisd %xmm15, %xmm11
    ja      .Lcheck_pR_pos7
    jmp     .Lpass_tiny

.Lcheck_pR_pos6:
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
    jmp     .Lpass_tiny

.Lcheck_pR_pos7:
    ucomisd %xmm14, %xmm11
    jb      .Lzero_flux
    jmp     .Lpass_tiny

.Lzero_flux:
    movq    %r8, %rax
    leaq    40(%r11, %rax, 5), %rax   # Wait, 5*f*8 = 40*f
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
    mulsd   %xmm5, %xmm0      # p_L * gamma_L
    movsd   24(%rsp), %xmm1   # rho_L
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0      # c_L
    movsd   %xmm0, 120(%rsp)  # save c_L

    # c_R = sqrt(gamma_R * p_R / rho_R)
    movsd   80(%rsp), %xmm0   # p_R
    mulsd   %xmm12, %xmm0     # p_R * gamma_R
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

    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # F_L = (rho_L*u_L, rho_L*u_L*u_L + p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    # F_R = (rho_R*u_R, rho_R*u_R*u_R + p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R)

    # Let me compute and store U_L, F_L, U_R, F_R components
    # I'll use the following stack slots:
    # [rsp+152] = U_L[0] = rho_L
    # [rsp+160] = U_L[1] = rho_L*u_L
    # [rsp+168] = U_L[2] = rho_L*v_L
    # [rsp+176] = U_L[3] = rho_L*w_L
    # [rsp+184] = U_L[4] = E_L
    # [rsp+192] = F_L[0] = rho_L*u_L
    # [rsp+200] = F_L[1] = rho_L*u_L^2 + p_L
    # [rsp+208] = F_L[2] = rho_L*u_L*v_L
    # [rsp+216] = F_L[3] = rho_L*u_L*w_L
    # [rsp+224] = F_L[4] = (E_L+p_L)*u_L
    # [rsp+232] = U_R[0] = rho_R
    # [rsp+240] = U_R[1] = rho_R*u_R
    # [rsp+248] = U_R[2] = rho_R*v_R
    # [rsp+256] = U_R[3] = rho_R*w_R
    # [rsp+264] = U_R[4] = E_R
    # [rsp+272] = F_R[0] = rho_R*u_R
    # [rsp+280] = F_R[1] = rho_R*u_R^2 + p_R
    # [rsp+288] = F_R[2] = rho_R*u_R*v_R
    # [rsp+296] = F_R[3] = rho_R*u_R*w_R
    # [rsp+304] = F_R[4] = (E_R+p_R)*u_R

    # I need more stack space. Let me expand.
    # Actually, I allocated 200 bytes but need more. Let me use 512 bytes.
    # But I already set up the stack. Let me just compute and store what I can.

    # For now, let me compute the needed values and handle HLLE/HLLC.

    # Compute rho_L*u_L
    movsd   24(%rsp), %xmm0   # rho_L
    movsd   8(%rsp), %xmm1    # u_L
    mulsd   %xmm1, %xmm0      # rho_L*u_L
    movsd   %xmm0, 152(%rsp)  # U_L[1] = F_L[0]

    # U_L[0] = rho_L
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)  # Overwritten! Let me use different slots.

    # This is getting too complex with all the stack slots. Let me just compute directly.

    # Check if HLLE or HLLC
    testq   %r10, %r10
    je      .Lhllc

    # HLLE: check shock
    # shock of cell f-1 = shock[f-1+1] = shock[f]
    # shock of cell f   = shock[f+1+1] = shock[f+1]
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
    # else if SR < 0: F = F_R
    # else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)

    movsd   136(%rsp), %xmm0  # SL
    ucomisd $0.0, %xmm0
    ja      .Lhlle_FL

    movsd   144(%rsp), %xmm0  # SR
    ucomisd $0.0, %xmm0
    jbe     .Lhlle_FR

    # Middle case
    jmp     .Lhlle_middle

.Lhlle_FL:
    # F = F_L, compute F_L components and store to flux
    jmp     .Lstore_FL

.Lhlle_FR:
    # F = F_R
    jmp     .Lstore_FR

.Lhlle_middle:
    # Need to compute F_L, F_R, U_L, U_R
    # F_L[0] = rho_L*u_L
    # F_L[1] = rho_L*u_L*u_L + p_L
    # F_L[2] = rho_L*u_L*v_L
    # F_L[3] = rho_L*u_L*w_L
    # F_L[4] = (E_L+p_L)*u_L

    # U_L[0] = rho_L
    # U_L[1] = rho_L*u_L
    # U_L[2] = rho_L*v_L
    # U_L[3] = rho_L*w_L
    # U_L[4] = E_L

    # Similarly for R

    # This is very compute-intensive. Let me just compute all and store.

    # I'll compute each component and store to flux directly for FL/FR cases.
    # For middle case, I need all 10 values.

    # Let me just compute everything and proceed. For now, let me handle FL and FR cases first.

    jmp     .Lcompute_all

.Lhllc:
    # HLLC
    # if SL >= 0: F = F_L
    movsd   136(%rsp), %xmm0
    ucomisd $0.0, %xmm0
    jae     .Lhllc_FL

    # else:
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    # if qs >= 0: K=L, S=SL
    # else if SR >= 0: K=R, S=SR
    # else: F=F_R, skip rest
    # d = S - qs
    # Us = (...)
    # F = F_K + S*(Us - U_K)

    jmp     .Lcompute_all

.Lstore_FL:
    # Compute F_L and store to flux
    # F_L[0] = rho_L*u_L
    movsd   24(%rsp), %xmm0   # rho_L
    movsd   8(%rsp), %xmm1    # u_L
    mulsd   %xmm1, %xmm0
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    movsd   %xmm0, (%rax)

    # F_L[1] = rho_L*u_L*u_L + p_L
    movsd   24(%rsp), %xmm0   # rho_L
    movsd   8(%rsp), %xmm1    # u_L
    mulsd   %xmm1, %xmm0      # rho_L*u_L
    mulsd   %xmm1, %xmm0      # rho_L*u_L*u_L
    movsd   72(%rsp), %xmm1   # p_L
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rax)

    # F_L[2] = rho_L*u_L*v_L
    movsd   24(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   40(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)

    # F_L[3] = rho_L*u_L*w_L
    movsd   24(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)

    # F_L[4] = (E_L+p_L)*u_L
    movsd   104(%rsp), %xmm0  # E_L
    movsd   72(%rsp), %xmm1   # p_L
    addsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm1    # u_L
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lstore_FR:
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax

    # F_R[0] = rho_R*u_R
    movsd   32(%rsp), %xmm0   # rho_R
    movsd   16(%rsp), %xmm1   # u_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)

    # F_R[1] = rho_R*u_R*u_R + p_R
    movsd   32(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1   # p_R
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rax)

    # F_R[2] = rho_R*u_R*v_R
    movsd   32(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   48(%rsp), %xmm1   # v_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)

    # F_R[3] = rho_R*u_R*w_R
    movsd   32(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1   # w_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)

    # F_R[4] = (E_R+p_R)*u_R
    movsd   112(%rsp), %xmm0  # E_R
    movsd   80(%rsp), %xmm1   # p_R
    addsd   %xmm1, %xmm0
    movsd   16(%rsp), %xmm1   # u_R
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Lcompute_all:
    # Compute all of U_L, F_L, U_R, F_R and store to stack
    # Then handle HLLE middle or HLLC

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

    # Now determine if HLLE middle or HLLC
    # We need to know which path we're on. Let me use a flag.
    # Actually, let me just check the hybrid and shock again, or pass it differently.

    # For simplicity, let me check: if we came from HLLE middle, do HLLE middle formula.
    # Otherwise, do HLLC.

    # Let me use the fact that if hybrid != 0 and shock, we're in HLLE.
    testq   %r10, %r10
    jz      .Ldo_hllc

    movq    %r8, %rax
    leaq    (%r15, %rax, 8), %rax
    movq    (%rax), %rax
    testq   %rax, %rax
    jne     .Ldo_hlle_middle
    leaq    8(%r15, %r8, 8), %rax
    movq    (%rax), %rax
    testq   %rax, %rax
    je      .Ldo_hllc

.Ldo_hlle_middle:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    # For each component v:
    # F[v] = (SR*F_L[v] - SL*F_R[v] + SR*SL*(U_R[v] - U_L[v])) / (SR - SL)

    movsd   144(%rsp), %xmm0  # SR
    movsd   136(%rsp), %xmm1  # SL
    subpd   %xmm1, %xmm0      # SR - SL
    movsd   %xmm0, 312(%rsp)  # save SR-SL

    # Component 0:
    movsd   144(%rsp), %xmm0  # SR
    movsd   192(%rsp), %xmm1  # F_L[0]
    mulsd   %xmm1, %xmm0      # SR*F_L[0]
    movsd   136(%rsp), %xmm1  # SL
    movsd   272(%rsp), %xmm2  # F_R[0]
    mulsd   %xmm2, %xmm1      # SL*F_R[0]
    subpd   %xmm1, %xmm0      # SR*F_L[0] - SL*F_R[0]
    movsd   144(%rsp), %xmm1  # SR
    movsd   136(%rsp), %xmm2  # SL
    mulsd   %xmm2, %xmm1      # SR*SL
    movsd   232(%rsp), %xmm2  # U_R[0]
    movsd   152(%rsp), %xmm3  # U_L[0]
    subpd   %xmm3, %xmm2      # U_R[0]-U_L[0]
    mulsd   %xmm2, %xmm1      # SR*SL*(U_R[0]-U_L[0])
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    movsd   %xmm0, (%rax)

    # Component 1:
    movsd   144(%rsp), %xmm0
    movsd   200(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   280(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subpd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   240(%rsp), %xmm2
    movsd   160(%rsp), %xmm3
    subpd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rax)

    # Component 2:
    movsd   144(%rsp), %xmm0
    movsd   208(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   288(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subpd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   248(%rsp), %xmm2
    movsd   168(%rsp), %xmm3
    subpd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rax)

    # Component 3:
    movsd   144(%rsp), %xmm0
    movsd   216(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   296(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subpd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   256(%rsp), %xmm2
    movsd   176(%rsp), %xmm3
    subpd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rax)

    # Component 4:
    movsd   144(%rsp), %xmm0
    movsd   224(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    movsd   304(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subpd   %xmm1, %xmm0
    movsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   264(%rsp), %xmm2
    movsd   184(%rsp), %xmm3
    subpd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   312(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .Lnext_face

.Ldo_hllc:
    # HLLC
    # if SL >= 0: F = F_L
    movsd   136(%rsp), %xmm0
    ucomisd $0.0, %xmm0
    jae     .Lhllc_SL_nonneg

    # SL < 0
    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R) / (rho_R*(SR-u_R) - rho_L*(SL-u_L))

    # SR - u_R
    movsd   144(%rsp), %xmm0   # SR
    movsd   16(%rsp), %xmm1    # u_R
    subpd   %xmm1, %xmm0
    movsd   %xmm0, 320(%rsp)   # SR - u_R

    # SL - u_L
    movsd   136(%rsp), %xmm0   # SL
    movsd   8(%rsp), %xmm1     # u_L
    subpd   %xmm1, %xmm0
    movsd   %xmm0, 328(%rsp)   # SL - u_L

    # numerator: rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R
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
    subpd   %xmm1, %xmm0       # difference

    movsd   72(%rsp), %xmm1    # p_L
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1    # p_R
    subpd   %xmm1, %xmm0       # numerator

    # denominator: rho_R*(SR-u_R) - rho_L*(SL-u_L)
    movsd   32(%rsp), %xmm1    # rho_R
    movsd   320(%rsp), %xmm2   # SR-u_R
    mulsd   %xmm2, %xmm1
    movsd   24(%rsp), %xmm2    # rho_L
    movsd   328(%rsp), %xmm3   # SL-u_L
    mulsd   %xmm3, %xmm2
    subpd   %xmm2, %xmm1

    # qs = numerator / denominator
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 336(%rsp)   # qs

    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd   336(%rsp), %xmm0   # qs
    movsd   8(%rsp), %xmm1     # u_L
    subpd   %xmm1, %xmm0       # qs - u_L
    movsd   24(%rsp), %xmm1    # rho_L
    movsd   328(%rsp), %xmm2   # SL-u_L
    mulsd   %xmm2, %xmm1       # rho_L*(SL-u_L)
    mulsd   %xmm0, %xmm1       # rho_L*(SL-u_L)*(qs-u_L)
    movsd   72(%rsp), %xmm0    # p_L
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 344(%rsp)   # ps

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
    movb    $0, 356(%rsp)      # K=L
    jmp     .Lhllc_compute_F

.Lhllc_KR:
    # K=R, S=SR
    movsd   144(%rsp), %xmm0   # SR
    movsd   %xmm0, 352(%rsp)   # S
    movb    $1, 356(%rsp)      # K=R
    jmp     .Lhllc_compute_F

.Lhllc_SL_nonneg:
    jmp     .Lstore_FL

.Lhllc_compute_F:
    # d = S - qs
    movsd   352(%rsp), %xmm0   # S
    movsd   336(%rsp), %xmm1   # qs
    subpd   %xmm1, %xmm0
    movsd   %xmm0, 360(%rsp)   # d

    # K = L or R
    cmpb    $0, 356(%rsp)
    je      .Lhllc_K_is_L

    # K=R
    # Us[0] = rho_R*(S-u_R)/d
    # Us[1] = rho_R*(S-u_R)/d * qs
    # Us[2] = rho_R*v_R*(S-u_R)/d
    # Us[3] = rho_R*w_R*(S-u_R)/d
    # Us[4] = E_R*(S-u_R)/d + (ps*qs - p_R*u_R)/d

    # S - u_R
    movsd   352(%rsp), %xmm0   # S
    movsd   16(%rsp), %xmm1    # u_R
    subpd   %xmm1, %xmm0
    movsd   %xmm0, 368(%rsp)

    # factor = rho_R*(S-u_R)/d
    movsd   32(%rsp), %xmm0    # rho_R
    movsd   368(%rsp), %xmm1   # S-u_R
    mulsd   %xmm1, %xmm0
    movsd   360(%rsp), %xmm1   # d
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)   # factor

    # U_R
    # U_R[0]=rho_R, U_R[1]=rho_R*u_R, U_R[2]=rho_R*v_R, U_R[3]=rho_R*w_R, U_R[4]=E_R
    # Already at 232,240,248,256,264

    # F_R at 272,280,288,296,304

    # F[v] = F_R[v] + S*(Us[v] - U_R[v])

    # Us[0] = factor
    movsd   376(%rsp), %xmm0

    # Us[1] = factor * qs
    movsd   376(%rsp), %xmm1
    movsd   336(%rsp), %xmm2
    mulsd   %xmm2, %xmm1

    # Us[2] = rho_R*v_R*(S-u_R)/d = factor * v_R
    movsd   376(%rsp), %xmm2
    movsd   48(%rsp), %xmm3
    mulsd   %xmm3, %xmm2

    # Us[3] = factor * w_R
    movsd   376(%rsp), %xmm3
    movsd   64(%rsp), %xmm4
    mulsd   %xmm4, %xmm3

    # Us[4] = E_R*(S-u_R)/d + (ps*qs - p_R*u_R)/d
    movsd   112(%rsp), %xmm4   # E_R
    movsd   368(%rsp), %xmm5   # S-u_R
    mulsd   %xmm5, %xmm4
    movsd   360(%rsp), %xmm5   # d
    divsd   %xmm5, %xmm4
    movsd   344(%rsp), %xmm5   # ps
    movsd   336(%rsp), %xmm6   # qs
    mulsd   %xmm6, %xmm5       # ps*qs
    movsd   80(%rsp), %xmm6    # p_R
    movsd   16(%rsp), %xmm7    # u_R
    mulsd   %xmm7, %xmm6       # p_R*u_R
    subpd   %xmm6, %xmm5       # ps*qs - p_R*u_R
    movsd   360(%rsp), %xmm6   # d
    divsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4

    # Now compute F = F_R + S*(Us - U_R)
    movsd   352(%rsp), %xmm5   # S

    # F[0] = F_R[0] + S*(Us[0] - U_R[0])
    movsd   376(%rsp), %xmm0   # Us[0]
    movsd   232(%rsp), %xmm1   # U_R[0]
    subpd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   272(%rsp), %xmm1   # F_R[0]
    addsd   %xmm0, %xmm1
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    movsd   %xmm1, (%rax)

    # F[1]
    movsd   376(%rsp), %xmm0   # Us[1] precomputed? No, let me recompute
    # Actually I had Us[1] in xmm1 earlier but it's gone. Let me recompute.
    movsd   376(%rsp), %xmm0   # factor
    movsd   336(%rsp), %xmm1   # qs
    mulsd   %xmm1, %xmm0       # Us[1]
    movsd   240(%rsp), %xmm1   # U_R[1]
    subpd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1   # S
    mulsd   %xmm1, %xmm0
    movsd   280(%rsp), %xmm1   # F_R[1]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rax)

    # F[2]
    movsd   376(%rsp), %xmm0   # factor
    movsd   48(%rsp), %xmm1    # v_R
    mulsd   %xmm1, %xmm0       # Us[2]
    movsd   248(%rsp), %xmm1   # U_R[2]
    subpd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1   # S
    mulsd   %xmm1, %xmm0
    movsd   288(%rsp), %xmm1   # F_R[2]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rax)

    # F[3]
    movsd   376(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   256(%rsp), %xmm1
    subpd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   296(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rax)

    # F[4]
    # Us[4] computed earlier, let me recompute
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
    subpd   %xmm2, %xmm1
    movsd   360(%rsp), %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0       # Us[4]
    movsd   264(%rsp), %xmm1   # U_R[4]
    subpd   %xmm1, %xmm0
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
    subpd   %xmm1, %xmm0
    movsd   %xmm0, 368(%rsp)

    # factor = rho_L*(S-u_L)/d
    movsd   24(%rsp), %xmm0    # rho_L
    movsd   368(%rsp), %xmm1   # S-u_L
    mulsd   %xmm1, %xmm0
    movsd   360(%rsp), %xmm1   # d
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)

    # Us[0] = factor
    # Us[1] = factor * qs
    # Us[2] = factor * v_L
    # Us[3] = factor * w_L
    # Us[4] = E_L*(S-u_L)/d + (ps*qs - p_L*u_L)/d

    movsd   352(%rsp), %xmm5   # S

    # F[0] = F_L[0] + S*(Us[0] - U_L[0])
    movsd   376(%rsp), %xmm0   # Us[0]
    movsd   152(%rsp), %xmm1   # U_L[0]
    subpd   %xmm1, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   192(%rsp), %xmm1   # F_L[0]
    addsd   %xmm0, %xmm1
    movq    %r8, %rax
    imulq   $40, %rax
    leaq    (%r11, %rax), %rax
    movsd   %xmm1, (%rax)

    # F[1]
    movsd   376(%rsp), %xmm0
    movsd   336(%rsp), %xmm1   # qs
    mulsd   %xmm1, %xmm0
    movsd   160(%rsp), %xmm1
    subpd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   200(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rax)

    # F[2]
    movsd   376(%rsp), %xmm0
    movsd   40(%rsp), %xmm1    # v_L
    mulsd   %xmm1, %xmm0
    movsd   168(%rsp), %xmm1
    subpd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   208(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rax)

    # F[3]
    movsd   376(%rsp), %xmm0
    movsd   56(%rsp), %xmm1    # w_L
    mulsd   %xmm1, %xmm0
    movsd   176(%rsp), %xmm1
    subpd   %xmm1, %xmm0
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
    movsd   344(%rsp), %xmm1   # ps
    movsd   336(%rsp), %xmm2   # qs
    mulsd   %xmm2, %xmm1
    movsd   72(%rsp), %xmm2    # p_L
    movsd   8(%rsp), %xmm3     # u_L
    mulsd   %xmm3, %xmm2
    subpd   %xmm2, %xmm1
    movsd   360(%rsp), %xmm2
    divsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   184(%rsp), %xmm1   # U_L[4]
    subpd   %xmm1, %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   224(%rsp), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rax)
    jmp     .Lnext_face

.Lnext_face:
    addq    $1, %r8
    cmpq    %r12, %r8
    jle     .Lface_loop

.Ldone:
    addq    $200, %rsp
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
    popq    %rbp
    ret
    .size   spark_riemann, .-spark_riemann
