.section .rodata
.align 16
half:   .quad 0x3fe0000000000000   # 0.5
zero:   .quad 0x0000000000000000   # 0.0

.section .text
.globl spark_riemann
.type spark_riemann, @function
spark_riemann:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # qm
    movq    %rdx, %r14          # qp
    movq    %rcx, %r15          # shock
    movq    %r9,  %rbx          # flux
    movq    %r8,  %rbp          # hybrid (0 or 1)

    # Store tiny on stack (16-byte aligned after 6 pushes = 48 bytes)
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)       # tiny at (%rsp)

    # Allocate face locals (320 bytes, 16-byte aligned)
    subq    $320, %rsp
    # Face locals layout (relative to %rsp):
    # 0..55:    L_state (7 doubles)
    # 56..111:  R_state (7 doubles)
    # 112..151: U_L (5 doubles)
    # 152..191: F_L (5 doubles)
    # 192..231: U_R (5 doubles)
    # 232..271: F_R (5 doubles)
    # 272:      SL
    # 280:      SR
    # 288:      denom (SR - SL) / d (S - qs)
    # 296:      SR_SL (SR * SL)
    # 304:      qs
    # 312:      ps

    # Initialize face index f = 0
    xorq    %rax, %rax

.Lface_loop:
    cmpq    %r12, %rax
    jg      .Lloop_end          # if f > n, exit loop

    # ---------------------------------------------------------
    # Load L state (qp of cell f-1) and R state (qm of cell f)
    # qp + 7*f*8 = qp + 56*f
    # qm + 7*(f+1)*8 = qm + 56*(f+1)
    # ---------------------------------------------------------
    imulq   $56, %rax, %rcx     # %rcx = 56*f
    leaq    (%r14,%rcx), %rdi   # %rdi = qp + 56*f
    leaq    56(%r13,%rcx), %rsi # %rsi = qm + 56*(f+1)

    # Load 7 doubles for L and R into stack
    movupd  (%rdi), %xmm0
    movupd  16(%rdi), %xmm1
    movupd  32(%rdi), %xmm2
    movsd   48(%rdi), %xmm3
    movupd  %xmm0, (%rsp)           # rho_L, u_L
    movupd  %xmm1, 16(%rsp)         # v_L, w_L
    movupd  %xmm2, 32(%rsp)         # p_L, gamma_L
    movsd   %xmm3, 48(%rsp)         # re_L

    movupd  (%rsi), %xmm0
    movupd  16(%rsi), %xmm1
    movupd  32(%rsi), %xmm2
    movsd   48(%rsi), %xmm3
    movupd  %xmm0, 56(%rsp)         # rho_R, u_R
    movupd  %xmm1, 72(%rsp)         # v_R, w_R
    movupd  %xmm2, 88(%rsp)         # p_R, gamma_R
    movsd   %xmm3, 104(%rsp)        # re_R

    # ---------------------------------------------------------
    # Tiny check: if any of rho_L, rho_R, p_L, p_R in (0, tiny) -> zero flux
    # ---------------------------------------------------------
    movsd   (%rsp), %xmm0           # rho_L
    movsd   56(%rsp), %xmm1         # rho_R
    movsd   32(%rsp), %xmm2         # p_L
    movsd   88(%rsp), %xmm3         # p_R
    movsd   320(%rsp), %xmm4        # tiny (stored at 320(%rsp) after face locals allocation)
    xorpd   %xmm5, %xmm5            # zero

    # Check rho_L
    ucomisd %xmm5, %xmm0
    jbe     .Lcheck_rho_R           # rho_L <= 0 -> not in (0, tiny)
    ucomisd %xmm4, %xmm0
    jae     .Lcheck_rho_R           # rho_L >= tiny
    jmp     .Lzero_flux

.Lcheck_rho_R:
    ucomisd %xmm5, %xmm1
    jbe     .Lcheck_p_L
    ucomisd %xmm4, %xmm1
    jae     .Lcheck_p_L
    jmp     .Lzero_flux

.Lcheck_p_L:
    ucomisd %xmm5, %xmm2
    jbe     .Lcheck_p_R
    ucomisd %xmm4, %xmm2
    jae     .Lcheck_p_R
    jmp     .Lzero_flux

.Lcheck_p_R:
    ucomisd %xmm5, %xmm3
    jbe     .Lcompute_c
    ucomisd %xmm4, %xmm3
    jae     .Lcompute_c
    jmp     .Lzero_flux

.Lzero_flux:
    # Store 5 zeros to flux[5*f]
    imulq   $40, %rax, %rdi         # %rdi = 40*f
    addq    %rbx, %rdi              # %rdi = flux + 40*f
    xorpd   %xmm0, %xmm0
    movupd  %xmm0, (%rdi)
    movupd  %xmm0, 16(%rdi)
    movsd   %xmm0, 32(%rdi)
    jmp     .Lnext_face

.Lcompute_c:
    # ---------------------------------------------------------
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    # c_R = sqrt(gamma_R * p_R / rho_R)
    # ---------------------------------------------------------
    movsd   32(%rsp), %xmm0         # p_L
    movsd   40(%rsp), %xmm1         # gamma_L
    mulsd   %xmm0, %xmm1            # gamma_L * p_L
    movsd   (%rsp), %xmm0           # rho_L
    divsd   %xmm0, %xmm1
    sqrtsd  %xmm1, %xmm1            # c_L

    movsd   88(%rsp), %xmm0         # p_R
    movsd   96(%rsp), %xmm1         # gamma_R
    mulsd   %xmm0, %xmm1
    movsd   56(%rsp), %xmm0         # rho_R
    divsd   %xmm0, %xmm1
    sqrtsd  %xmm1, %xmm2            # c_R

    # ---------------------------------------------------------
    # SL = min(u_L - c_L, u_R - c_R)
    # SR = max(u_L + c_L, u_R + c_R)
    # ---------------------------------------------------------
    movsd   8(%rsp), %xmm0          # u_L
    subsd   %xmm1, %xmm0            # u_L - c_L
    movsd   64(%rsp), %xmm3         # u_R
    subsd   %xmm2, %xmm3            # u_R - c_R
    movapd  %xmm0, %xmm4
    minsd   %xmm3, %xmm4            # SL in %xmm4
    movsd   %xmm4, 272(%rsp)        # SL

    movsd   8(%rsp), %xmm0          # u_L
    addsd   %xmm1, %xmm0            # u_L + c_L
    movsd   64(%rsp), %xmm3         # u_R
    addsd   %xmm2, %xmm3            # u_R + c_R
    movapd  %xmm0, %xmm5
    maxsd   %xmm3, %xmm5            # SR in %xmm5
    movsd   %xmm5, 280(%rsp)        # SR

    # ---------------------------------------------------------
    # Compute U_L, F_L, U_R, F_R
    # U = (rho, rho*u, rho*v, rho*w, E)
    # F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    # E = 0.5*rho*(u^2+v^2+w^2) + re
    # ---------------------------------------------------------
    # ---- Left state ----
    movsd   (%rsp), %xmm0           # rho_L
    movsd   8(%rsp), %xmm1          # u_L
    movsd   16(%rsp), %xmm2         # v_L
    movsd   24(%rsp), %xmm3         # w_L
    movsd   32(%rsp), %xmm4         # p_L
    movsd   48(%rsp), %xmm6         # re_L

    # rho_u, rho_v, rho_w
    movapd  %xmm0, %xmm7            # rho
    mulsd   %xmm1, %xmm7            # rho*u
    movsd   %xmm7, 120(%rsp)        # U_L[1] = rho*u
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7            # rho*v
    movsd   %xmm7, 128(%rsp)        # U_L[2] = rho*v
    movapd  %xmm0, %xmm7
    mulsd   %xmm3, %xmm7            # rho*w
    movsd   %xmm7, 136(%rsp)        # U_L[3] = rho*w
    movsd   %xmm0, 112(%rsp)        # U_L[0] = rho

    # E = 0.5*rho*(u^2+v^2+w^2) + re
    mulsd   %xmm1, %xmm1            # u^2
    mulsd   %xmm2, %xmm2            # v^2
    mulsd   %xmm3, %xmm3            # w^2
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1            # u^2+v^2+w^2
    mulsd   %xmm0, %xmm1            # rho*(...)
    mulsd   half(%rip), %xmm1       # 0.5*rho*(...)
    addsd   %xmm6, %xmm1            # + re
    movsd   %xmm1, 144(%rsp)        # U_L[4] = E

    # F_L
    movsd   120(%rsp), %xmm7        # rho*u
    movsd   %xmm7, 152(%rsp)        # F_L[0]
    movsd   8(%rsp), %xmm0          # u_L
    mulsd   %xmm7, %xmm0            # rho*u^2
    addsd   32(%rsp), %xmm0         # + p_L
    movsd   %xmm0, 160(%rsp)        # F_L[1]
    movsd   16(%rsp), %xmm0         # v_L
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 168(%rsp)        # F_L[2]
    movsd   24(%rsp), %xmm0         # w_L
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 176(%rsp)        # F_L[3]
    movsd   144(%rsp), %xmm0        # E
    addsd   32(%rsp), %xmm0         # E + p
    mulsd   8(%rsp), %xmm0          # * u
    movsd   %xmm0, 184(%rsp)        # F_L[4]

    # ---- Right state ----
    movsd   56(%rsp), %xmm0         # rho_R
    movsd   64(%rsp), %xmm1         # u_R
    movsd   72(%rsp), %xmm2         # v_R
    movsd   80(%rsp), %xmm3         # w_R
    movsd   88(%rsp), %xmm4         # p_R
    movsd   104(%rsp), %xmm6        # re_R

    movapd  %xmm0, %xmm7
    mulsd   %xmm1, %xmm7            # rho*u
    movsd   %xmm7, 200(%rsp)        # U_R[1]
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7            # rho*v
    movsd   %xmm7, 208(%rsp)        # U_R[2]
    movapd  %xmm0, %xmm7
    mulsd   %xmm3, %xmm7            # rho*w
    movsd   %xmm7, 216(%rsp)        # U_R[3]
    movsd   %xmm0, 192(%rsp)        # U_R[0]

    mulsd   %xmm1, %xmm1            # u^2
    mulsd   %xmm2, %xmm2            # v^2
    mulsd   %xmm3, %xmm3            # w^2
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   half(%rip), %xmm1
    addsd   %xmm6, %xmm1
    movsd   %xmm1, 224(%rsp)        # U_R[4]

    # F_R
    movsd   200(%rsp), %xmm7        # rho*u
    movsd   %xmm7, 232(%rsp)        # F_R[0]
    movsd   64(%rsp), %xmm0         # u_R
    mulsd   %xmm7, %xmm0            # rho*u^2
    addsd   88(%rsp), %xmm0         # + p_R
    movsd   %xmm0, 240(%rsp)        # F_R[1]
    movsd   72(%rsp), %xmm0         # v_R
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 248(%rsp)        # F_R[2]
    movsd   80(%rsp), %xmm0         # w_R
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 256(%rsp)        # F_R[3]
    movsd   224(%rsp), %xmm0        # E_R
    addsd   88(%rsp), %xmm0         # E+p
    mulsd   64(%rsp), %xmm0         # * u_R
    movsd   %xmm0, 264(%rsp)        # F_R[4]

    # ---------------------------------------------------------
    # Decide HLLE vs HLLC
    # hybrid in %rbp, shock in %r15
    # shock[f] = shock[(f-1)+1] = shock[f] (cell f-1)
    # shock[f+1] = shock[f+1] (cell f)
    # ---------------------------------------------------------
    testq   %rbp, %rbp
    jz      .Ldo_HLLC
    # hybrid != 0
    imulq   $8, %rax, %rcx          # 8*f (shock is long*, so 8 bytes per element)
    movq    (%r15,%rcx), %rdx       # shock[f]
    movq    8(%r15,%rcx), %rcx      # shock[f+1]
    testq   %rdx, %rdx
    jnz     .Ldo_HLLE
    testq   %rcx, %rcx
    jnz     .Ldo_HLLE
    jmp     .Ldo_HLLC

.Ldo_HLLE:
    # HLLE flux
    movsd   272(%rsp), %xmm0        # SL
    movsd   280(%rsp), %xmm1        # SR
    xorpd   %xmm2, %xmm2            # zero
    ucomisd %xmm2, %xmm0
    ja      .LHLLE_SL_gt_0          # SL > 0
    ucomisd %xmm1, %xmm2
    ja      .LHLLE_SR_lt_0          # SR < 0

    # Else: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movapd  %xmm0, %xmm3            # SL
    movapd  %xmm1, %xmm4            # SR
    subsd   %xmm3, %xmm4            # denom = SR - SL
    mulsd   %xmm3, %xmm1            # SR*SL (in %xmm1)
    movsd   %xmm4, 288(%rsp)        # denom
    movsd   %xmm1, 296(%rsp)        # SR_SL

    # Compute for 5 components
    xorq    %rcx, %rcx              # component index 0..4
.LHLLE_loop:
    # Load F_L, F_R, U_L, U_R
    movsd   152(%rsp,%rcx,8), %xmm5 # F_L[i]
    movsd   232(%rsp,%rcx,8), %xmm6 # F_R[i]
    movsd   112(%rsp,%rcx,8), %xmm7 # U_L[i]
    movsd   192(%rsp,%rcx,8), %xmm8 # U_R[i]

    movsd   280(%rsp), %xmm9        # SR
    mulsd   %xmm5, %xmm9            # SR * F_L
    movsd   272(%rsp), %xmm10       # SL
    mulsd   %xmm6, %xmm10           # SL * F_R
    subsd   %xmm7, %xmm8            # U_R - U_L
    mulsd   296(%rsp), %xmm8        # SR_SL * (U_R - U_L)
    subsd   %xmm10, %xmm9
    addsd   %xmm8, %xmm9
    divsd   288(%rsp), %xmm9        # / denom

    # Store to flux
    imulq   $40, %rax, %rdi         # 40*f
    addq    %rbx, %rdi              # flux + 40*f
    leaq    (%rdi,%rcx,8), %rdi     # + 8*component
    movsd   %xmm9, (%rdi)

    incq    %rcx
    cmpq    $5, %rcx
    jne     .LHLLE_loop
    jmp     .Lnext_face

.LHLLE_SL_gt_0:
    # F = F_L
    imulq   $40, %rax, %rdi
    addq    %rbx, %rdi
    movupd  152(%rsp), %xmm0
    movupd  %xmm0, (%rdi)
    movupd  168(%rsp), %xmm0
    movupd  %xmm0, 16(%rdi)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lnext_face

.LHLLE_SR_lt_0:
    # F = F_R
    imulq   $40, %rax, %rdi
    addq    %rbx, %rdi
    movupd  232(%rsp), %xmm0
    movupd  %xmm0, (%rdi)
    movupd  248(%rsp), %xmm0
    movupd  %xmm0, 16(%rdi)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lnext_face

.Ldo_HLLC:
    # HLLC flux
    movsd   272(%rsp), %xmm0        # SL
    movsd   280(%rsp), %xmm1        # SR
    xorpd   %xmm2, %xmm2            # zero
    ucomisd %xmm2, %xmm0
    jae     .LHLLC_SL_ge_0          # SL >= 0

    # Else: compute qs, ps
    # qs = (rho_R*u_R*(SR - u_R) - rho_L*u_L*(SL - u_L) + p_L - p_R) /
    #       (rho_R*(SR - u_R) - rho_L*(SL - u_L))
    movsd   280(%rsp), %xmm3        # SR
    subsd   64(%rsp), %xmm3         # SR - u_R
    movsd   200(%rsp), %xmm4        # rho_R*u_R
    mulsd   %xmm3, %xmm4            # rho_R*u_R*(SR - u_R)

    movsd   272(%rsp), %xmm5        # SL
    subsd   8(%rsp), %xmm5          # SL - u_L
    movsd   120(%rsp), %xmm6        # rho_L*u_L
    mulsd   %xmm5, %xmm6            # rho_L*u_L*(SL - u_L)

    subsd   %xmm6, %xmm4            # numerator part1
    movsd   32(%rsp), %xmm6         # p_L
    subsd   88(%rsp), %xmm6         # p_L - p_R
    addsd   %xmm6, %xmm4            # numerator

    # denominator: rho_R*(SR - u_R) - rho_L*(SL - u_L)
    movsd   56(%rsp), %xmm6         # rho_R
    mulsd   %xmm3, %xmm6            # rho_R*(SR - u_R)
    movsd   (%rsp), %xmm7           # rho_L
    mulsd   %xmm5, %xmm7            # rho_L*(SL - u_L)
    subsd   %xmm7, %xmm6            # denominator

    divsd   %xmm6, %xmm4            # qs
    movsd   %xmm4, 304(%rsp)        # qs

    # ps = rho_L*(SL - u_L)*(qs - u_L) + p_L
    movsd   304(%rsp), %xmm4        # qs
    subsd   8(%rsp), %xmm4          # qs - u_L
    mulsd   %xmm5, %xmm4            # (SL - u_L)*(qs - u_L)
    mulsd   (%rsp), %xmm4           # rho_L * ...
    addsd   32(%rsp), %xmm4         # + p_L
    movsd   %xmm4, 312(%rsp)        # ps

    # Check qs >= 0
    ucomisd %xmm2, %xmm4
    jae     .LHLLC_K_L              # qs >= 0 -> K = L, S = SL

    # Else if SR >= 0
    ucomisd %xmm2, %xmm1
    jae     .LHLLC_K_R              # SR >= 0 -> K = R, S = SR

    # Else: F = F_R
    jmp     .LHLLC_F_R

.LHLLC_K_L:
    movq    %rax, %r8               # save face index in %r8
    leaq    0(%rsp), %rsi           # prim_L base
    leaq    112(%rsp), %rdi         # U_L base
    leaq    152(%rsp), %rcx         # F_L base
    movsd   272(%rsp), %xmm0        # S = SL
    movsd   304(%rsp), %xmm4        # qs
    movsd   312(%rsp), %xmm5        # ps
    jmp     .LHLLC_compute

.LHLLC_K_R:
    movq    %rax, %r8               # save face index in %r8
    leaq    56(%rsp), %rsi          # prim_R base
    leaq    192(%rsp), %rdi         # U_R base
    leaq    232(%rsp), %rcx         # F_R base
    movsd   280(%rsp), %xmm0        # S = SR
    movsd   304(%rsp), %xmm4        # qs
    movsd   312(%rsp), %xmm5        # ps
    jmp     .LHLLC_compute

.LHLLC_compute:
    # %rsi = prim_K base (7 doubles)
    # %rdi = U_K base (5 doubles)
    # %rcx = F_K base (5 doubles)
    # %xmm0 = S
    # %xmm4 = qs
    # %xmm5 = ps
    # %r8  = face index f
    # Compute d = S - qs
    movapd  %xmm0, %xmm3            # S
    subsd   %xmm4, %xmm3            # d = S - qs
    movsd   %xmm3, 288(%rsp)        # store d

    # Compute (S - u_K)
    movsd   8(%rsi), %xmm6          # u_K
    movapd  %xmm0, %xmm7            # S
    subsd   %xmm6, %xmm7            # S - u_K

    # factor = rho_K * (S - u_K) / d
    movsd   (%rsi), %xmm8           # rho_K
    mulsd   %xmm7, %xmm8            # rho_K * (S - u_K)
    divsd   %xmm3, %xmm8            # factor

    # Us[0] = factor
    # Us[1] = factor * qs
    # Us[2] = factor * v_K
    # Us[3] = factor * w_K
    # Us[4] = E_K * (S - u_K)/d + (ps*qs - p_K*u_K)/d

    movapd  %xmm8, %xmm9            # factor for Us[1]
    mulsd   %xmm4, %xmm9            # factor * qs

    movsd   16(%rsi), %xmm10        # v_K
    movapd  %xmm8, %xmm11
    mulsd   %xmm10, %xmm11          # factor * v_K

    movsd   24(%rsi), %xmm10        # w_K
    movapd  %xmm8, %xmm12
    mulsd   %xmm10, %xmm12          # factor * w_K

    # Us[4]
    movapd  %xmm5, %xmm13           # ps
    mulsd   %xmm4, %xmm13           # ps * qs
    movsd   32(%rsi), %xmm14        # p_K
    movsd   8(%rsi), %xmm15         # u_K
    mulsd   %xmm15, %xmm14          # p_K * u_K
    subsd   %xmm14, %xmm13          # ps*qs - p_K*u_K
    divsd   %xmm3, %xmm13           # / d

    movsd   32(%rdi), %xmm14        # E_K (U_K[4])
    mulsd   %xmm7, %xmm14           # E_K * (S - u_K)
    divsd   %xmm3, %xmm14           # / d
    addsd   %xmm13, %xmm14          # Us[4]

    # Now compute F = F_K + S*(Us - U_K) for i=0..4
    xorq    %rax, %rax              # component index
.LHLLC_loop:
    # Load U_K[i]
    movsd   (%rdi,%rax,8), %xmm15
    # Get Us[i]
    cmpq    $0, %rax
    je      .LUs0
    cmpq    $1, %rax
    je      .LUs1
    cmpq    $2, %rax
    je      .LUs2
    cmpq    $3, %rax
    je      .LUs3
    # i=4
    movapd  %xmm14, %xmm13
    jmp     .LUs_done
.LUs0:
    movapd  %xmm8, %xmm13
    jmp     .LUs_done
.LUs1:
    movapd  %xmm9, %xmm13
    jmp     .LUs_done
.LUs2:
    movapd  %xmm11, %xmm13
    jmp     .LUs_done
.LUs3:
    movapd  %xmm12, %xmm13
.LUs_done:
    subsd   %xmm15, %xmm13          # Us - U_K
    mulsd   %xmm0, %xmm13           # S*(Us - U_K)
    movsd   (%rcx,%rax,8), %xmm15   # F_K[i]
    addsd   %xmm13, %xmm15          # F

    # Store to flux using face index in %r8
    imulq   $40, %r8, %rdx          # 40*f
    addq    %rbx, %rdx              # flux + 40*f
    leaq    (%rdx,%rax,8), %rdx     # + 8*component
    movsd   %xmm15, (%rdx)

    incq    %rax
    cmpq    $5, %rax
    jne     .LHLLC_loop
    movq    %r8, %rax               # restore face index
    jmp     .Lnext_face

.LHLLC_F_R:
    # F = F_R
    imulq   $40, %rax, %rdx
    addq    %rbx, %rdx
    movupd  232(%rsp), %xmm0
    movupd  %xmm0, (%rdx)
    movupd  248(%rsp), %xmm0
    movupd  %xmm0, 16(%rdx)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.LHLLC_SL_ge_0:
    # F = F_L
    imulq   $40, %rax, %rdx
    addq    %rbx, %rdx
    movupd  152(%rsp), %xmm0
    movupd  %xmm0, (%rdx)
    movupd  168(%rsp), %xmm0
    movupd  %xmm0, 16(%rdx)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lnext_face

.Lnext_face:
    incq    %rax
    jmp     .Lface_loop

.Lloop_end:
    # Epilogue
    addq    $320, %rsp
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_riemann, .-spark_riemann
