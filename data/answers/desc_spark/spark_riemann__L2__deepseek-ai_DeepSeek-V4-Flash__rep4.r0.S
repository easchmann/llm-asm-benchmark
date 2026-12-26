    .text
    .globl spark_riemann
    .type spark_riemann, @function

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $160, %rsp        # local storage

    # Argument mapping:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9 = tiny
    # stack: 16(%rbp) = flux

    mov     %rdi, %r12         # save n
    mov     %rsi, %r13         # qm
    mov     %rdx, %r14         # qp
    mov     %rcx, %r15         # shock

    # tiny is a double, we store it in local
    movsd   %xmm0, -160(%rbp)

    # hybrid is int in r8
    mov     %r8d, %r8d

    xor     %ebx, %ebx         # face index f = 0

    # Load flux pointer
    mov     16(%rbp), %rax
    mov     %rax, -152(%rbp)

.face_loop:
    cmp     %r12, %rbx
    jge     .done

    # compute left state index = 7*(f) for cell f-1 (using qp)
    # cell f-1 index = (f-1)+1 = f, so qp[7*f + v]
    mov     %rbx, %rax
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %r10   # r10 = &qp[7*f]

    # right state index = 7*(f+1) for cell f (using qm)
    mov     %rbx, %rax
    add     $1, %rax
    imul    $7, %rax, %rax
    lea     (%r13,%rax,8), %r11   # r11 = &qm[7*(f+1)]

    # load left state
    movsd   (%r10), %xmm0        # rho_L
    movsd   8(%r10), %xmm1       # u_L
    movsd   16(%r10), %xmm2      # v_L
    movsd   24(%r10), %xmm3      # w_L
    movsd   32(%r10), %xmm4      # p_L
    movsd   40(%r10), %xmm5      # gamma_L
    movsd   48(%r10), %xmm6      # eps_L

    # load right state
    movsd   (%r11), %xmm7        # rho_R
    movsd   8(%r11), %xmm8       # u_R
    movsd   16(%r11), %xmm9      # v_R
    movsd   24(%r11), %xmm10     # w_R
    movsd   32(%r11), %xmm11     # p_R
    movsd   40(%r11), %xmm12     # gamma_R
    movsd   48(%r11), %xmm13     # eps_R

    # check positivity: if (rho_L < tiny || p_L < tiny) -> zero flux
    movsd   -160(%rbp), %xmm14   # tiny
    ucomisd %xmm14, %xmm0
    jb      .zero_flux
    ucomisd %xmm14, %xmm4
    jb      .zero_flux

    # check rho_R < tiny || p_R < tiny
    ucomisd %xmm14, %xmm7
    jb      .zero_flux
    ucomisd %xmm14, %xmm11
    jb      .zero_flux

    # check rho > 0 (they are positive by spec, but zero check above handles it)

    # a_L^2 = gamma_L * p_L / rho_L
    mulsd   %xmm4, %xmm5         # gamma_L * p_L
    divsd   %xmm0, %xmm5         # a2_L
    sqrtsd  %xmm5, %xmm14        # c_L

    # a_R^2 = gamma_R * p_R / rho_R
    mulsd   %xmm11, %xmm12       # gamma_R * p_R
    divsd   %xmm7, %xmm12        # a2_R
    sqrtsd  %xmm12, %xmm15       # c_R

    # S_L = min(u_L - c_L, u_R - c_R)
    subsd   %xmm14, %xmm1        # u_L - c_L
    subsd   %xmm15, %xmm8        # u_R - c_R
    minsd   %xmm8, %xmm1         # S_L

    # S_R = max(u_L + c_L, u_R + c_R)
    addsd   %xmm14, %xmm0        # u_L + c_L  (note: rho_L was in xmm0, but we need u_L)
    # we clobbered xmm0, so recover u_L from stack or recompute
    movsd   %xmm0, -128(%rbp)  # save temp
    movsd   8(%r10), %xmm0      # u_L
    addsd   %xmm14, %xmm0       # u_L + c_L
    movsd   8(%r11), %xmm8      # u_R
    addsd   %xmm15, %xmm8       # u_R + c_R
    maxsd   %xmm8, %xmm0        # S_R

    # Save S_L, S_R
    movsd   %xmm1, -120(%rbp)
    movsd   %xmm0, -112(%rbp)

    # Compute E_L, E_R
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
    movsd   8(%r10), %xmm1      # u_L
    movsd   16(%r10), %xmm2     # v_L
    movsd   24(%r10), %xmm3     # w_L
    mulsd   %xmm1, %xmm1        # u_L^2
    mulsd   %xmm2, %xmm2
    addsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3        # rho_L * (sum squares)  -- careful, xmm0 currently S_R, so use original rho
    # we need rho_L, which we clobbered earlier, reload it
    movsd   (%r10), %xmm1       # rho_L
    mulsd   %xmm1, %xmm3        # rho_L * sum_sq
    movsd   $0.5, %xmm4
    mulsd   %xmm3, %xmm4        # 0.5 * rho_L * sum_sq
    addsd   48(%r10), %xmm4     # + eps_L
    movsd   %xmm4, -96(%rbp)    # E_L

    # similarly for E_R
    movsd   8(%r11), %xmm1      # u_R
    movsd   16(%r11), %xmm2     # v_R
    movsd   24(%r11), %xmm3     # w_R
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    addsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm3
    movsd   (%r11), %xmm1       # rho_R
    mulsd   %xmm1, %xmm3
    movsd   $0.5, %xmm4
    mulsd   %xmm3, %xmm4
    addsd   48(%r11), %xmm4
    movsd   %xmm4, -88(%rbp)    # E_R

    # Compute q* and p* for HLLC
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    movsd   -120(%rbp), %xmm0   # S_L
    movsd   -112(%rbp), %xmm1   # S_R

    movsd   8(%r11), %xmm2      # u_R
    movsd   8(%r10), %xmm3      # u_L

    subsd   %xmm2, %xmm1        # S_R - u_R
    movsd    (%r11), %xmm4      # rho_R
    mulsd   %xmm1, %xmm4        # rho_R*(S_R-u_R)
    subsd   %xmm3, %xmm0        # S_L - u_L
    movsd    (%r10), %xmm5      # rho_L
    mulsd   %xmm0, %xmm5        # rho_L*(S_L-u_L)
    movsd   %xmm4, -80(%rbp)    # rho_R*(S_R-u_R)
    movsd   %xmm5, -72(%rbp)    # rho_L*(S_L-u_L)

    subsd   %xmm5, %xmm4        # denom source = rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd   %xmm4, -64(%rbp)

    # numerator = rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R
    movsd   -80(%rbp), %xmm0    # rho_R*(S_R-u_R)
    mulsd   8(%r11), %xmm0      # * u_R
    movsd   -72(%rbp), %xmm1    # rho_L*(S_L-u_L)
    mulsd   8(%r10), %xmm1      # * u_L
    subsd   %xmm1, %xmm0
    addsd   32(%r10), %xmm0     # + p_L
    subsd   32(%r11), %xmm0     # - p_R
    divsd   -64(%rbp), %xmm0    # q*
    movsd   %xmm0, -56(%rbp)

    # p* = rho_L * (S_L-u_L) * (q* - u_L) + p_L
    movsd   -72(%rbp), %xmm1    # rho_L*(S_L-u_L)
    subsd   8(%r10), %xmm0      # q* - u_L
    mulsd   %xmm1, %xmm0
    addsd   32(%r10), %xmm0     # + p_L
    movsd   %xmm0, -48(%rbp)    # p*

    # Now check HLLC vs HLLE based on shock flags and hybrid
    # shock flag of cell f-1 = shock[f], cell f = shock[f+1]
    mov     %rbx, %rax
    mov     (%r15,%rax,8), %rcx   # shock[f]
    or      (%r15,%rax,8), %rdx   # shock[f+1] (but rdx clobbered)
    mov     %rbx, %rax
    inc     %rax
    mov     (%r15,%rax,8), %rdx
    or      %rcx, %rdx
    test    %edx, %edx
    jnz     .use_hlle
    test    %r8d, %r8d
    jz      .use_hlle

    # else fall through to HLLC
.use_hlle:
    # ----- HLLE flux -----
    # F_L if S_L > 0
    movsd   -120(%rbp), %xmm0   # S_L
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .flux_left

    # F_R if S_L <=0 and S_R < 0
    movsd   -112(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .flux_right

    # otherwise F_HLLE = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L)

    # compute F_L components
    # F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    movsd   (%r10), %xmm0        # rho_L
    movsd   8(%r10), %xmm1       # u_L
    movsd   16(%r10), %xmm2      # v_L
    movsd   24(%r10), %xmm3      # w_L
    movsd   32(%r10), %xmm4      # p_L
    movsd   -96(%rbp), %xmm5     # E_L

    # F_L_mass
    mulsd   %xmm1, %xmm0         # rho*u
    movsd   %xmm0, -32(%rbp)

    # F_L_mx = rho*u^2 + p
    movsd   (%r10), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm0, -24(%rbp)

    # F_L_my = rho*u*v
    movsd   (%r10), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, -16(%rbp)

    # F_L_mz = rho*u*w
    movsd   (%r10), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, -8(%rbp)

    # F_L_E = (E_L+p_L)*u_L
    addsd   %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 0(%rsp)

    # same for F_R
    movsd   (%r11), %xmm0
    movsd   8(%r11), %xmm1
    movsd   16(%r11), %xmm2
    movsd   24(%r11), %xmm3
    movsd   32(%r11), %xmm4
    movsd   -88(%rbp), %xmm5

    # F_R_mass
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rsp)

    movsd   (%r11), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm0, 16(%rsp)

    movsd   (%r11), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 24(%rsp)

    movsd   (%r11), %xmm0
    mulsd   %xmm1, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 32(%rsp)

    addsd   %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 40(%rsp)

    # also compute U_R and U_L for HLLE formula
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd   (%r10), %xmm0
    movsd   %xmm0, 48(%rsp)    # rho_L
    movsd   (%r10), %xmm0
    mulsd   8(%r10), %xmm0
    movsd   %xmm0, 56(%rsp)    # rho*u
    movsd   (%r10), %xmm0
    mulsd   16(%r10), %xmm0
    movsd   %xmm0, 64(%rsp)    # rho*v
    movsd   (%r10), %xmm0
    mulsd   24(%r10), %xmm0
    movsd   %xmm0, 72(%rsp)    # rho*w
    movsd   -96(%rbp), %xmm0
    movsd   %xmm0, 80(%rsp)    # E_L

    # U_R
    movsd   (%r11), %xmm0
    movsd   %xmm0, 88(%rsp)    # rho_R
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, 96(%rsp)    # rho*u
    movsd   (%r11), %xmm0
    mulsd   16(%r11), %xmm0
    movsd   %xmm0, 104(%rsp)   # rho*v
    movsd   (%r11), %xmm0
    mulsd   24(%r11), %xmm0
    movsd   %xmm0, 112(%rsp)   # rho*w
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, 120(%rsp)   # E_R

    # compute flux components
    movsd   -120(%rbp), %xmm0   # S_L
    movsd   -112(%rbp), %xmm1   # S_R

    # loop over 5 components
    xor     %ecx, %ecx
.hlle_loop:
    # num = S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)
    movsd   %xmm1, %xmm2
    mulsd   -32(%rbp,%rcx,8), %xmm2   # S_R*F_L
    movsd   %xmm0, %xmm3
    mulsd   8(%rsp,%rcx,8), %xmm3     # S_L*F_R
    subsd   %xmm3, %xmm2
    # S_R*S_L*(U_R-U_L)
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3               # S_R*S_L
    movsd   88(%rsp,%rcx,8), %xmm4     # U_R
    subsd   48(%rsp,%rcx,8), %xmm4     # U_R-U_L
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2               # numerator
    # denominator = S_R - S_L
    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, %xmm9               # save result
    # store to flux
    mov     -152(%rbp), %rax
    mov     %rbx, %rdx
    imul    $5, %rdx, %rdx
    add     %rcx, %rdx
    movsd   %xmm9, (%rax,%rdx,8)
    inc     %ecx
    cmp     $5, %ecx
    jl      .hlle_loop
    jmp     .face_done

.flux_left:
    # F_L
    movsd   (%r10), %xmm0
    mulsd   8(%r10), %xmm0
    mov     -152(%rbp), %rax
    mov     %rbx, %rdx
    imul    $5, %rdx, %rdx
    movsd   %xmm0, (%rax,%rdx,8)

    movsd   (%r10), %xmm0
    mulsd   8(%r10), %xmm0
    mulsd   8(%r10), %xmm0
    addsd   32(%r10), %xmm0
    movsd   %xmm0, 8(%rax,%rdx,8)

    movsd   (%r10), %xmm0
    mulsd   8(%r10), %xmm0
    mulsd   16(%r10), %xmm0
    movsd   %xmm0, 16(%rax,%rdx,8)

    movsd   (%r10), %xmm0
    mulsd   8(%r10), %xmm0
    mulsd   24(%r10), %xmm0
    movsd   %xmm0, 24(%rax,%rdx,8)

    movsd   -96(%rbp), %xmm0
    addsd   32(%r10), %xmm0
    mulsd   8(%r10), %xmm0
    movsd   %xmm0, 32(%rax,%rdx,8)
    jmp     .face_done

.flux_right:
    # F_R
    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mov     -152(%rbp), %rax
    mov     %rbx, %rdx
    imul    $5, %rdx, %rdx
    movsd   %xmm0, (%rax,%rdx,8)

    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mulsd   8(%r11), %xmm0
    addsd   32(%r11), %xmm0
    movsd   %xmm0, 8(%rax,%rdx,8)

    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mulsd   16(%r11), %xmm0
    movsd   %xmm0, 16(%rax,%rdx,8)

    movsd   (%r11), %xmm0
    mulsd   8(%r11), %xmm0
    mulsd   24(%r11), %xmm0
    movsd   %xmm0, 24(%rax,%rdx,8)

    movsd   -88(%rbp), %xmm0
    addsd   32(%r11), %xmm0
    mulsd   8(%r11), %xmm0
    movsd   %xmm0, 32(%rax,%rdx,8)
    jmp     .face_done

.zero_flux:
    mov     -152(%rbp), %rax
    mov     %rbx, %rdx
    imul    $5, %rdx, %rdx
    xor     %ecx, %ecx
.zero_loop:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rdx,8)
    inc     %ecx
    add     $8, %rdx
    cmp     $5, %ecx
    jl      .zero_loop
    jmp     .face_done

.use_hlle_fallback:

.face_done:
    inc     %rbx
    jmp     .face_loop

.done:
    add     $160, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
