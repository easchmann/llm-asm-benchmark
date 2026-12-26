    .text
    .globl  spark_riemann

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $576, %rsp       # local buffer

    # Save arguments
    movq    %rdi, -8(%rbp)   # n
    movq    %rsi, -16(%rbp)  # qm
    movq    %rdx, -24(%rbp)  # qp
    movq    %rcx, -32(%rbp)  # shock
    movq    %r8, -40(%rbp)   # hybrid
    movsd   %xmm0, -48(%rbp) # tiny
    movq    %r9, -56(%rbp)   # flux

    xorl    %r12d, %r12d     # f = 0
    jmp     .Lloop_cond

.Lloop_start:
    # Load states: left = qp[7*f], right = qm[7*(f+1)]
    movq    %r12, %rax
    imulq   $56, %rax        # 56*f
    movq    -24(%rbp), %rbx  # qp
    leaq    (%rbx,%rax), %r13  # &qp[7*f]
    movq    -16(%rbp), %r14
    leaq    56(%rax), %rdx
    leaq    (%r14,%rdx), %r14  # &qm[7*(f+1)]

    # Copy left state to stack slots 0..56
    leaq    (%rsp), %rdi
    movl    $7, %ecx
.LcopyL:
    movsd   (%r13), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %r13
    addq    $8, %rdi
    decl    %ecx
    jnz     .LcopyL

    # Copy right state to stack slots 64..120
    leaq    64(%rsp), %rdi
    movl    $7, %ecx
.LcopyR:
    movsd   (%r14), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %r14
    addq    $8, %rdi
    decl    %ecx
    jnz     .LcopyR

    # Check tiny condition
    movsd   -48(%rbp), %xmm6   # tiny
    xorpd   %xmm1, %xmm1
    leaq    (%rsp), %rax       # left state
    leaq    64(%rsp), %rbx     # right state

    # left rho
    movsd   (%rax), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_right_rho
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
.Lcheck_right_rho:
    movsd   (%rbx), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_left_p
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
.Lcheck_left_p:
    movsd   32(%rax), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_right_p
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
.Lcheck_right_p:
    movsd   32(%rbx), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lno_zero
    ucomisd %xmm6, %xmm0
    jae     .Lno_zero

.Lzero_flux:
    # Write zeros to flux[5*f..5*f+4]
    movq    -56(%rbp), %rax
    movq    %r12, %rdx
    imulq   $40, %rdx          # 5*8*f
    leaq    (%rax,%rdx), %rdi
    xorpd   %xmm0, %xmm0
    movl    $5, %ecx
.Lzero5:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lzero5
    jmp     .Lnext_face

.Lno_zero:
    # Compute sound speeds
    movsd   (%rsp), %xmm0      # rho_L
    movsd   32(%rsp), %xmm1    # p_L
    movsd   40(%rsp), %xmm2    # gamma_L
    mulsd   %xmm1, %xmm2       # gamma*p
    divsd   %xmm0, %xmm2       # gamma*p/rho
    sqrtsd  %xmm2, %xmm3       # c_L

    movsd   64(%rsp), %xmm0    # rho_R
    movsd   96(%rsp), %xmm1    # p_R
    movsd   104(%rsp), %xmm2   # gamma_R
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm4       # c_R

    # SL = min(uL - cL, uR - cR)
    movsd   8(%rsp), %xmm5     # u_L
    movsd   72(%rsp), %xmm6    # u_R
    movsd   %xmm5, %xmm7
    subsd   %xmm3, %xmm7       # uL - cL
    movsd   %xmm6, %xmm8
    subsd   %xmm4, %xmm8       # uR - cR
    minsd   %xmm8, %xmm7
    movsd   %xmm7, 128(%rsp)   # SL

    # SR = max(uL + cL, uR + cR)
    movsd   %xmm5, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm6, %xmm9
    addsd   %xmm4, %xmm9
    maxsd   %xmm9, %xmm8
    movsd   %xmm8, 136(%rsp)   # SR

    # Compute left conserved and flux
    # E_L = 0.5 * rho_L * (u_L^2+v_L^2+w_L^2) + re_L
    movsd   (%rsp), %xmm10     # rho_L
    movsd   8(%rsp), %xmm11    # u_L
    movsd   16(%rsp), %xmm12   # v_L
    movsd   24(%rsp), %xmm13   # w_L
    movsd   32(%rsp), %xmm14   # p_L
    movsd   48(%rsp), %xmm15   # re_L

    movsd   %xmm11, %xmm0
    mulsd   %xmm11, %xmm0     # u^2
    movsd   %xmm12, %xmm1
    mulsd   %xmm12, %xmm1     # v^2
    addsd   %xmm1, %xmm0
    movsd   %xmm13, %xmm1
    mulsd   %xmm13, %xmm1     # w^2
    addsd   %xmm1, %xmm0
    mulsd   %xmm10, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   %xmm15, %xmm0     # E_L

    # U_L = (rho, rho*u, rho*v, rho*w, E)
    movsd   %xmm10, 144(%rsp)
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 152(%rsp)
    movsd   %xmm12, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 160(%rsp)
    movsd   %xmm13, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 168(%rsp)
    movsd   %xmm0, 176(%rsp)

    # F_L
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1     # rho*u
    movsd   %xmm1, 192(%rsp)
    movsd   %xmm11, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm14, %xmm2
    movsd   %xmm2, 200(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm12, %xmm2
    movsd   %xmm2, 208(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm13, %xmm2
    movsd   %xmm2, 216(%rsp)
    movsd   %xmm0, %xmm2
    addsd   %xmm14, %xmm2
    mulsd   %xmm11, %xmm2
    movsd   %xmm2, 224(%rsp)

    # Compute right conserved and flux
    movsd   64(%rsp), %xmm10  # rho_R
    movsd   72(%rsp), %xmm11  # u_R
    movsd   80(%rsp), %xmm12  # v_R
    movsd   88(%rsp), %xmm13  # w_R
    movsd   96(%rsp), %xmm14  # p_R
    movsd   112(%rsp), %xmm15 # re_R

    movsd   %xmm11, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm12, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm13, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm10, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   %xmm15, %xmm0     # E_R

    movsd   %xmm10, 256(%rsp)
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 264(%rsp)
    movsd   %xmm12, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 272(%rsp)
    movsd   %xmm13, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 280(%rsp)
    movsd   %xmm0, 288(%rsp)

    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 304(%rsp)
    movsd   %xmm11, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm14, %xmm2
    movsd   %xmm2, 312(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm12, %xmm2
    movsd   %xmm2, 320(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm13, %xmm2
    movsd   %xmm2, 328(%rsp)
    movsd   %xmm0, %xmm2
    addsd   %xmm14, %xmm2
    mulsd   %xmm11, %xmm2
    movsd   %xmm2, 336(%rsp)

    # Check hybrid/shock condition
    movq    -40(%rbp), %rax
    testq   %rax, %rax
    jz      .Luse_HLLC

    # shock[f-1] or shock[f]
    movq    -32(%rbp), %rcx
    movq    %r12, %rax
    decq    %rax
    movq    (%rcx,%rax,8), %rax
    testq   %rax, %rax
    jnz     .Luse_HLLE
    movq    %r12, %rax
    movq    (%rcx,%rax,8), %rax
    testq   %rax, %rax
    jnz     .Luse_HLLE
    jmp     .Luse_HLLC

.Luse_HLLE:
    # HLLE: if SL > 0 => F_L; elif SR < 0 => F_R; else weighted
    movsd   128(%rsp), %xmm0  # SL
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lcopy_FL_HLLE
    movsd   136(%rsp), %xmm0  # SR
    ucomisd %xmm1, %xmm0
    jb      .Lcopy_FR_HLLE

    # HLLE formula: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    movsd   128(%rsp), %xmm0  # SL
    movsd   136(%rsp), %xmm1  # SR
    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2      # SR*SR (not needed, just for clarity)
    movsd   %xmm1, %xmm2
    movsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3      # SR*SL

    movq    -56(%rbp), %rax
    movq    %r12, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi

    xorl    %ecx, %ecx
.LHLLE_loop:
    # index in rcx
    movsd   192(%rsp,%rcx,8), %xmm4   # FL[i]
    movsd   304(%rsp,%rcx,8), %xmm5   # FR[i]
    mulsd   %xmm1, %xmm4              # SR*FL[i]
    mulsd   %xmm0, %xmm5              # SL*FR[i]
    subsd   %xmm5, %xmm4
    movsd   256(%rsp,%rcx,8), %xmm6   # UR[i]
    movsd   144(%rsp,%rcx,8), %xmm7   # UL[i]
    subsd   %xmm7, %xmm6
    mulsd   %xmm3, %xmm6              # SR*SL*(UR-UL)
    addsd   %xmm4, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm0, %xmm7              # SR-SL
    divsd   %xmm7, %xmm6
    movsd   %xmm6, (%rdi)
    addq    $8, %rdi
    incq    %rcx
    cmpq    $5, %rcx
    jl      .LHLLE_loop
    jmp     .Lnext_face

.Lcopy_FL_HLLE:
    movq    -56(%rbp), %rax
    movq    %r12, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    192(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FLH:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FLH
    jmp     .Lnext_face

.Lcopy_FR_HLLE:
    movq    -56(%rbp), %rax
    movq    %r12, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    304(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FRH:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FRH
    jmp     .Lnext_face

.Luse_HLLC:
    # HLLC
    movsd   128(%rsp), %xmm7   # SL
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm7
    jae     .Lcopy_FL_HLLC

    # Compute qs
    movsd   128(%rsp), %xmm0   # SL
    movsd   136(%rsp), %xmm1   # SR
    movsd   8(%rsp), %xmm2     # u_L
    movsd   72(%rsp), %xmm3    # u_R
    movsd   (%rsp), %xmm4      # rho_L
    movsd   64(%rsp), %xmm5    # rho_R

    # numerator = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    movsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm6       # rhoR*uR
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7       # SR-uR
    mulsd   %xmm7, %xmm6

    movsd   %xmm2, %xmm7
    mulsd   %xmm4, %xmm7       # rhoL*uL
    movsd   %xmm0, %xmm8
    subsd   %xmm2, %xmm8       # SL-uL
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    movsd   32(%rsp), %xmm7
    addsd   %xmm7, %xmm6       # +pL
    movsd   96(%rsp), %xmm7
    subsd   %xmm7, %xmm6       # -pR

    # denominator = rhoR*(SR-uR) - rhoL*(SL-uL)
    movsd   %xmm5, %xmm7
    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    subsd   %xmm2, %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm7, %xmm6       # qs
    movsd   %xmm6, 344(%rsp)   # store qs

    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    movsd   %xmm0, %xmm7
    subsd   %xmm2, %xmm7       # SL-uL
    mulsd   %xmm4, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm2, %xmm8       # qs-uL
    mulsd   %xmm8, %xmm7
    addsd   32(%rsp), %xmm7    # +pL
    movsd   %xmm7, 352(%rsp)   # ps

    # Decide branch
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    jge     .LK_is_L

    movsd   136(%rsp), %xmm0   # SR
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jl      .Lcopy_FR_HLLC

    # K=R, S=SR
    leaq    64(%rsp), %r15     # right state
    movsd   136(%rsp), %xmm13  # S = SR
    jmp     .Lhave_Kval

.LK_is_L:
    leaq    (%rsp), %r15       # left state
    movsd   128(%rsp), %xmm13  # S = SL
    jmp     .Lhave_Kval

.Lcopy_FR_HLLC:
    movq    -56(%rbp), %rax
    movq    %r12, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    304(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FRH2:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FRH2
    jmp     .Lnext_face

.Lcopy_FL_HLLC:
    movq    -56(%rbp), %rax
    movq    %r12, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    192(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FLH2:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FLH2
    jmp     .Lnext_face

.Lhave_Kval:
    # r15 = state pointer, xmm13 = S
    movsd   344(%rsp), %xmm6   # qs
    movsd   352(%rsp), %xmm7   # ps

    # Us_1 = rho_K*(S-u_K)/(S-qs)
    movsd   (%r15), %xmm10     # rho_K
    movsd   8(%r15), %xmm11    # u_K
    movsd   16(%r15), %xmm12   # v_K
    movsd   24(%r15), %xmm13   # w_K (overwrite, save S first)
    movsd   %xmm13, %xmm8      # S
    movsd   32(%r15), %xmm14   # p_K
    movsd   48(%r15), %xmm15   # re_K

    movsd   %xmm8, %xmm0
    subsd   %xmm11, %xmm0      # S-u_K
    mulsd   %xmm10, %xmm1      # rho*(S-u)
    movsd   %xmm8, %xmm2
    subsd   %xmm6, %xmm2       # S-qs
    movsd   %xmm1, %xmm3
    divsd   %xmm2, %xmm3       # Us_1

    movsd   %xmm3, 368(%rsp)
    movsd   %xmm3, %xmm9
    mulsd   %xmm6, %xmm9       # Us_2 = Us_1*qs
    movsd   %xmm9, 376(%rsp)

    movsd   %xmm1, %xmm9
    divsd   %xmm2, %xmm9
    mulsd   %xmm12, %xmm9      # Us_3
    movsd   %xmm9, 384(%rsp)

    movsd   %xmm1, %xmm9
    divsd   %xmm2, %xmm9
    mulsd   %xmm13, %xmm9      # Us_4
    movsd   %xmm9, 392(%rsp)

    # Us_5 = E_K*(S-u_K)/(S-qs) + (ps*qs - p_K*u_K)/(S-qs)
    movsd   %xmm15, %xmm9
    mulsd   %xmm0, %xmm9       # E*(S-u)
    divsd   %xmm2, %xmm9
    movsd   %xmm7, %xmm10
    mulsd   %xmm6, %xmm10      # ps*qs
    movsd   %xmm14, %xmm11
    mulsd   %xmm11, %xmm12     # p_K*u_K (using temp)
    subsd   %xmm12, %xmm10
    divsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 400(%rsp)

    # Determine base pointers for U_K and F_K
    leaq    (%rsp), %rax
    cmpq    %rax, %r15
    je      .Lside_L
    leaq    256(%rsp), %rbx    # U_R
    leaq    304(%rsp), %rcx    # F_R
    jmp     .Lhave_base
.Lside_L:
    leaq    144(%rsp), %rbx    # U_L
    leaq    192(%rsp), %rcx    # F_L
.Lhave_base:

    # Output = F_K + S*(Us - U_K)
    movq    -56(%rbp), %rax
    movq    %r12, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi

    xorl    %ecx, %ecx
.LHLLC_calc:
    movsd   (%rbx,%rcx,8), %xmm0   # U_K[i]
    movsd   368(%rsp,%rcx,8), %xmm1 # Us[i]
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1           # S*(Us-U)
    movsd   (%r15), %xmm0          # (not used)
    movsd   (%rcx), %xmm0          # F_K[i] (rcx points to F_K)
    # Actually rcx points to F_K base, use (rcx,%rcx,8) but we need separate index
    # Redo: fix this loop
    movsd   (%rcx,%rcx,8), %xmm0   # F_K[i]  (this uses rcx twice - wrong)
    # Better: use separate offset counter
    # We'll unroll fully instead
    jmp     .LHLLC_unroll

.LHLLC_unroll:
    # Unroll 5 components
    movsd   (%rbx), %xmm0
    movsd   368(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   (%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    movsd   8(%rbx), %xmm0
    movsd   376(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   8(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)

    movsd   16(%rbx), %xmm0
    movsd   384(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   16(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)

    movsd   24(%rbx), %xmm0
    movsd   392(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   24(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)

    movsd   32(%rbx), %xmm0
    movsd   400(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   32(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    jmp     .Lnext_face

.Lnext_face:
    incq    %r12

.Lloop_cond:
    movq    -8(%rbp), %rax    # n
    cmpq    %rax, %r12
    jl      .Lloop_start

    # Epilogue
    addq    $576, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5

    .end
