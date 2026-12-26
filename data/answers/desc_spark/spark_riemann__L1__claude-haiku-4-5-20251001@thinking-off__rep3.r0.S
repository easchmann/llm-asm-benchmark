.section .text
.globl spark_riemann

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
    # Arguments:
    # rdi = n
    # rsi = qm
    # rdx = qp
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny (on stack at caller)
    # r9 = flux
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = qm
    mov %rdx, %r14            # r14 = qp
    mov %rcx, %r15            # r15 = shock
    mov %r8, %rbx             # rbx = hybrid
    mov %r9, %r10             # r10 = flux
    
    # tiny is in xmm0 from caller or in 8(%rsp) from System V ABI
    movsd %xmm0, -8(%rbp)     # save tiny
    
    xor %r11d, %r11d          # f = 0
    
.loop_faces:
    cmp %r12, %r11d           # f <= n?
    jg .end_faces
    
    # Load left state (qp of cell f-1)
    mov %r11d, %eax
    cdq
    mov $7, %ecx
    imul %ecx, %rax
    add $7, %rax              # offset for qp[7*(f-1+1)]
    
    movsd (%r14,%rax,8), %xmm1     # rho_L
    movsd 8(%r14,%rax,8), %xmm2    # u_L
    movsd 16(%r14,%rax,8), %xmm3   # v_L
    movsd 24(%r14,%rax,8), %xmm4   # w_L
    movsd 32(%r14,%rax,8), %xmm5   # p_L
    movsd 40(%r14,%rax,8), %xmm6   # gamma_L
    movsd 48(%r14,%rax,8), %xmm7   # re_L
    
    movsd %xmm1, -56(%rbp)    # save rho_L
    movsd %xmm2, -48(%rbp)    # save u_L
    movsd %xmm3, -40(%rbp)    # save v_L
    movsd %xmm4, -32(%rbp)    # save w_L
    movsd %xmm5, -24(%rbp)    # save p_L
    movsd %xmm6, -16(%rbp)    # save gamma_L
    movsd %xmm7, -64(%rbp)    # save re_L
    
    # Load right state (qm of cell f)
    mov %r11d, %eax
    cdq
    mov $7, %ecx
    imul %ecx, %rax
    add $7, %rax              # offset for qm[7*(f+1)]
    
    movsd (%r13,%rax,8), %xmm1     # rho_R
    movsd 8(%r13,%rax,8), %xmm2    # u_R
    movsd 16(%r13,%rax,8), %xmm3   # v_R
    movsd 24(%r13,%rax,8), %xmm4   # w_R
    movsd 32(%r13,%rax,8), %xmm5   # p_R
    movsd 40(%r13,%rax,8), %xmm6   # gamma_R
    movsd 48(%r13,%rax,8), %xmm7   # re_R
    
    movsd %xmm1, -120(%rbp)   # save rho_R
    movsd %xmm2, -112(%rbp)   # save u_R
    movsd %xmm3, -104(%rbp)   # save v_R
    movsd %xmm4, -96(%rbp)    # save w_R
    movsd %xmm5, -88(%rbp)    # save p_R
    movsd %xmm6, -80(%rbp)    # save gamma_R
    movsd %xmm7, -128(%rbp)   # save re_R
    
    # Check if any density or pressure is in (0, tiny)
    movsd -8(%rbp), %xmm0     # tiny
    xorps %xmm8, %xmm8        # zero
    
    movsd -56(%rbp), %xmm1    # rho_L
    cmpltsd %xmm0, %xmm1
    cmpltsd %xmm8, %xmm1
    
    movsd -24(%rbp), %xmm2    # p_L
    cmpltsd %xmm0, %xmm2
    cmpltsd %xmm8, %xmm2
    
    movsd -120(%rbp), %xmm3   # rho_R
    cmpltsd %xmm0, %xmm3
    cmpltsd %xmm8, %xmm3
    
    movsd -88(%rbp), %xmm4    # p_R
    cmpltsd %xmm0, %xmm4
    cmpltsd %xmm8, %xmm4
    
    por %xmm2, %xmm1
    por %xmm4, %xmm3
    por %xmm3, %xmm1
    
    movq %xmm1, %rax
    test %rax, %rax
    jnz .zero_flux
    
    # Calculate c_L and c_R
    movsd -16(%rbp), %xmm1    # gamma_L
    movsd -24(%rbp), %xmm2    # p_L
    movsd -56(%rbp), %xmm3    # rho_L
    
    mulsd %xmm2, %xmm1        # gamma_L * p_L
    divsd %xmm3, %xmm1        # / rho_L
    sqrtsd %xmm1, %xmm1       # c_L
    movsd %xmm1, -72(%rbp)    # save c_L
    
    movsd -80(%rbp), %xmm1    # gamma_R
    movsd -88(%rbp), %xmm2    # p_R
    movsd -120(%rbp), %xmm3   # rho_R
    
    mulsd %xmm2, %xmm1        # gamma_R * p_R
    divsd %xmm3, %xmm1        # / rho_R
    sqrtsd %xmm1, %xmm1       # c_R
    movsd %xmm1, -136(%rbp)   # save c_R
    
    # Calculate SL and SR
    movsd -48(%rbp), %xmm1    # u_L
    movsd -72(%rbp), %xmm2    # c_L
    subsd %xmm2, %xmm1        # u_L - c_L
    
    movsd -112(%rbp), %xmm2   # u_R
    movsd -136(%rbp), %xmm3   # c_R
    subsd %xmm3, %xmm2        # u_R - c_R
    
    movsd %xmm1, %xmm4
    comisd %xmm2, %xmm4
    jbe .sl_is_ur_minus_cr
    movsd %xmm2, %xmm1        # SL = u_R - c_R
.sl_is_ur_minus_cr:
    movsd %xmm1, -144(%rbp)   # save SL
    
    movsd -48(%rbp), %xmm1    # u_L
    movsd -72(%rbp), %xmm2    # c_L
    addsd %xmm2, %xmm1        # u_L + c_L
    
    movsd -112(%rbp), %xmm2   # u_R
    movsd -136(%rbp), %xmm3   # c_R
    addsd %xmm3, %xmm2        # u_R + c_R
    
    movsd %xmm1, %xmm4
    comisd %xmm2, %xmm4
    jae .sr_is_ul_plus_cl
    movsd %xmm2, %xmm1        # SR = u_R + c_R
.sr_is_ul_plus_cl:
    movsd %xmm1, -152(%rbp)   # save SR
    
    # Calculate E_L, E_R and U_L, U_R, F_L, F_R
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -40(%rbp), %xmm3    # v_L
    movsd -32(%rbp), %xmm4    # w_L
    
    mulsd %xmm2, %xmm2        # u_L^2
    movsd %xmm3, %xmm5
    mulsd %xmm3, %xmm5        # v_L^2
    addsd %xmm5, %xmm2        # u_L^2 + v_L^2
    movsd %xmm4, %xmm5
    mulsd %xmm4, %xmm5        # w_L^2
    addsd %xmm5, %xmm2        # u_L^2 + v_L^2 + w_L^2
    
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm2        # 0.5 * (u_L^2 + v_L^2 + w_L^2)
    mulsd %xmm1, %xmm2        # 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2)
    addsd -64(%rbp), %xmm2    # + re_L = E_L
    movsd %xmm2, -160(%rbp)   # save E_L
    
    # Similar for R
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -104(%rbp), %xmm3   # v_R
    movsd -96(%rbp), %xmm4    # w_R
    
    mulsd %xmm2, %xmm2        # u_R^2
    movsd %xmm3, %xmm5
    mulsd %xmm3, %xmm5        # v_R^2
    addsd %xmm5, %xmm2        # u_R^2 + v_R^2
    movsd %xmm4, %xmm5
    mulsd %xmm4, %xmm5        # w_R^2
    addsd %xmm5, %xmm2        # u_R^2 + v_R^2 + w_R^2
    
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm2        # 0.5 * (u_R^2 + v_R^2 + w_R^2)
    mulsd %xmm1, %xmm2        # 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2)
    addsd -128(%rbp), %xmm2   # + re_R = E_R
    movsd %xmm2, -168(%rbp)   # save E_R
    
    # Check hybrid and shock
    test %rbx, %rbx
    jz .use_hllc
    
    mov %r11d, %eax
    add $1, %eax              # cell index f
    mov (%r15,%rax,8), %rcx   # shock[f+1]
    test %rcx, %rcx
    jnz .use_hlle
    
    mov %r11d, %eax           # cell index f-1
    mov (%r15,%rax,8), %rcx   # shock[f]
    test %rcx, %rcx
    jnz .use_hlle
    
.use_hllc:
    # HLLC Riemann solver
    movsd -144(%rbp), %xmm1   # SL
    xorps %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jae .hllc_use_fl
    
    movsd -152(%rbp), %xmm1   # SR
    comisd %xmm2, %xmm1
    jbe .hllc_use_fr
    
    # Compute qs, ps
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -152(%rbp), %xmm3   # SR
    subsd %xmm2, %xmm3        # SR - u_R
    
    movsd -56(%rbp), %xmm4    # rho_L
    movsd -48(%rbp), %xmm5    # u_L
    movsd -144(%rbp), %xmm6   # SL
    subsd %xmm5, %xmm6        # SL - u_L
    
    mulsd %xmm3, %xmm1        # rho_R * (SR - u_R)
    mulsd %xmm6, %xmm4        # rho_L * (SL - u_L)
    
    movsd -120(%rbp), %xmm7   # rho_R
    mulsd %xmm3, %xmm7        # rho_R * (SR - u_R)
    mulsd %xmm5, %xmm7        # * u_R - wait, this is wrong
    
    # Recalculate properly
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -152(%rbp), %xmm3   # SR
    movsd %xmm3, %xmm7
    subsd %xmm2, %xmm7        # SR - u_R
    mulsd %xmm7, %xmm1        # rho_R * (SR - u_R)
    mulsd %xmm2, %xmm1        # * u_R (wrong path again)
    
    # Let's be more careful. qs = numerator / denominator
    # numerator = rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R
    # denominator = rho_R*(SR-u_R) - rho_L*(SL-u_L)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -152(%rbp), %xmm3   # SR
    subsd %xmm2, %xmm3        # SR - u_R
    
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4        # rho_R * (SR - u_R)
    movsd %xmm4, -176(%rbp)   # save denominator part R
    
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5        # rho_R * u_R
    mulsd %xmm3, %xmm5        # * (SR - u_R)
    movsd %xmm5, -184(%rbp)   # save rho_R*u_R*(SR-u_R)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -144(%rbp), %xmm3   # SL
    subsd %xmm2, %xmm3        # SL - u_L
    
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4        # rho_L * (SL - u_L)
    movsd -176(%rbp), %xmm5
    subsd %xmm4, %xmm5        # denominator
    movsd %xmm5, -176(%rbp)   # save denominator
    
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5        # rho_L * u_L
    mulsd %xmm3, %xmm5        # * (SL - u_L)
    movsd -184(%rbp), %xmm6
    subsd %xmm5, %xmm6        # rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L)
    
    movsd -24(%rbp), %xmm1    # p_L
    movsd -88(%rbp), %xmm2    # p_R
    subsd %xmm2, %xmm1        # p_L - p_R
    addsd %xmm1, %xmm6        # numerator
    
    movsd -176(%rbp), %xmm1
    divsd %xmm1, %xmm6        # qs = numerator / denominator
    movsd %xmm6, -192(%rbp)   # save qs
    
    # ps = rho_L * (SL - u_L) * (qs - u_L) + p_L
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -48(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # SL - u_L
    mulsd %xmm2, %xmm1        # rho_L * (SL - u_L)
    
    movsd -192(%rbp), %xmm2   # qs
    movsd -48(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # qs - u_L
    mulsd %xmm2, %xmm1        # * (qs - u_L)
    addsd -24(%rbp), %xmm1    # + p_L = ps
    movsd %xmm1, -200(%rbp)   # save ps
    
    # Check if qs >= 0
    movsd -192(%rbp), %xmm1   # qs
    xorps %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jae .hllc_qs_nonneg
    
    # qs < 0, check SR
    movsd -152(%rbp), %xmm1   # SR
    comisd %xmm2, %xmm1
    jbe .hllc_use_fr
    
    # qs < 0 and SR > 0, use K=R, S=SR
    movl $1, -204(%rbp)       # K = R
    movsd -152(%rbp), %xmm1   # SR
    movsd %xmm1, -208(%rbp)   # S = SR
    jmp .hllc_compute_us
    
.hllc_qs_nonneg:
    # qs >= 0, use K=L, S=SL
    movl $0, -204(%rbp)       # K = L
    movsd -144(%rbp), %xmm1   # SL
    movsd %xmm1, -208(%rbp)   # S = SL
    
.hllc_compute_us:
    # d = S - qs
    movsd -208(%rbp), %xmm1   # S
    movsd -192(%rbp), %xmm2   # qs
    subsd %xmm2, %xmm1        # d = S - qs
    movsd %xmm1, -216(%rbp)   # save d
    
    mov -204(%rbp), %eax      # K
    test %eax, %eax
    jz .use_left_state
    
    # K = R (right)
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -152(%rbp), %xmm2   # S = SR
    movsd -112(%rbp), %xmm3   # u_R
    subsd %xmm3, %xmm2        # S - u_R
    movsd -216(%rbp), %xmm4   # d
    
    mulsd %xmm2, %xmm1        # rho_R * (S - u_R)
    divsd %xmm4, %xmm1        # / d
    
    movsd %xmm1, -224(%rbp)   # Us[0] = rho
    
    movsd %xmm1, %xmm5
    movsd -192(%rbp), %xmm2   # qs
    mulsd %xmm2, %xmm5        # rho * qs
    movsd %xmm5, -232(%rbp)   # Us[1] = rho*qs (x-momentum component)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -152(%rbp), %xmm2   # SR
    movsd -112(%rbp), %xmm3   # u_R
    subsd %xmm3, %xmm2        # S - u_R
    mulsd %xmm2, %xmm1        # rho_R * (S - u_R)
    movsd -104(%rbp), %xmm2   # v_R
    mulsd %xmm2, %xmm1        # * v_R
    movsd -216(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    movsd %xmm1, -240(%rbp)   # Us[2]
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -152(%rbp), %xmm2   # SR
    movsd -112(%rbp), %xmm3   # u_R
    subsd %xmm3, %xmm2        # S - u_R
    mulsd %xmm2, %xmm1        # rho_R * (S - u_R)
    movsd -96(%rbp), %xmm2    # w_R
    mulsd %xmm2, %xmm1        # * w_R
    movsd -216(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    movsd %xmm1, -248(%rbp)   # Us[3]
    
    movsd -168(%rbp), %xmm1   # E_R
    movsd -152(%rbp), %xmm2   # SR
    movsd -112(%rbp), %xmm3   # u_R
    subsd %xmm3, %xmm2        # S - u_R
    mulsd %xmm2, %xmm1        # E_R * (S - u_R)
    movsd -216(%rbp), %xmm2   # d
    
    movsd -200(%rbp), %xmm3   # ps
    movsd -192(%rbp), %xmm4   # qs
    mulsd %xmm4, %xmm3        # ps * qs
    movsd -88(%rbp), %xmm4    # p_R
    movsd -112(%rbp), %xmm5   # u_R
    mulsd %xmm5, %xmm4        # p_R * u_R
    subsd %xmm4, %xmm3        # ps*qs - p_R*u_R
    divsd %xmm2, %xmm3        # / d
    
    divsd %xmm2, %xmm1        # E_R * (S - u_R) / d
    addsd %xmm3, %xmm1
    movsd %xmm1, -256(%rbp)   # Us[4]
    
    jmp .hllc_compute_f
    
.use_left_state:
    # K = L (left)
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # S = SL
    movsd -48(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # S - u_L
    movsd -216(%rbp), %xmm4   # d
    
    mulsd %xmm2, %xmm1        # rho_L * (S - u_L)
    divsd %xmm4, %xmm1        # / d
    
    movsd %xmm1, -224(%rbp)   # Us[0] = rho
    
    movsd %xmm1, %xmm5
    movsd -192(%rbp), %xmm2   # qs
    mulsd %xmm2, %xmm5        # rho * qs
    movsd %xmm5, -232(%rbp)   # Us[1] = rho*qs
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -48(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # S - u_L
    mulsd %xmm2, %xmm1        # rho_L * (S - u_L)
    movsd -40(%rbp), %xmm2    # v_L
    mulsd %xmm2, %xmm1        # * v_L
    movsd -216(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    movsd %xmm1, -240(%rbp)   # Us[2]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -48(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # S - u_L
    mulsd %xmm2, %xmm1        # rho_L * (S - u_L)
    movsd -32(%rbp), %xmm2    # w_L
    mulsd %xmm2, %xmm1        # * w_L
    movsd -216(%rbp), %xmm2   # d
    divsd %xmm2, %xmm1
    movsd %xmm1, -248(%rbp)   # Us[3]
    
    movsd -160(%rbp), %xmm1   # E_L
    movsd -144(%rbp), %xmm2   # SL
    movsd -48(%rbp), %xmm3    # u_L
    subsd %xmm3, %xmm2        # S - u_L
    mulsd %xmm2, %xmm1        # E_L * (S - u_L)
    movsd -216(%rbp), %xmm2   # d
    
    movsd -200(%rbp), %xmm3   # ps
    movsd -192(%rbp), %xmm4   # qs
    mulsd %xmm4, %xmm3        # ps * qs
    movsd -24(%rbp), %xmm4    # p_L
    movsd -48(%rbp), %xmm5    # u_L
    mulsd %xmm5, %xmm4        # p_L * u_L
    subsd %xmm4, %xmm3        # ps*qs - p_L*u_L
    divsd %xmm2, %xmm3        # / d
    
    divsd %xmm2, %xmm1        # E_L * (S - u_L) / d
    addsd %xmm3, %xmm1
    movsd %xmm1, -256(%rbp)   # Us[4]
    
.hllc_compute_f:
    # F = F_K + S * (Us - U_K)
    # Determine which F_K and U_K to use
    mov -204(%rbp), %eax      # K
    test %eax, %eax
    jz .use_left_for_f
    
    # K = R
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    # F_R = (rho_R*u_R, rho_R*u_R^2+p_R, rho_R*u_R*v_R, rho_R*u_R*w_R, (E_R+p_R)*u_R)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # rho_R * u_R = F_R[0]
    movsd %xmm1, -264(%rbp)   # save F_R[0]
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    mulsd %xmm2, %xmm1        # * u_R
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1        # + p_R = F_R[1]
    movsd %xmm1, -272(%rbp)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -104(%rbp), %xmm3   # v_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    mulsd %xmm3, %xmm1        # * v_R = F_R[2]
    movsd %xmm1, -280(%rbp)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -96(%rbp), %xmm3    # w_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    mulsd %xmm3, %xmm1        # * w_R = F_R[3]
    movsd %xmm1, -288(%rbp)
    
    movsd -168(%rbp), %xmm1   # E_R
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1        # E_R + p_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # * u_R = F_R[4]
    movsd %xmm1, -296(%rbp)
    
    # U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
    movsd -120(%rbp), %xmm1   # rho_R
    movsd %xmm1, -304(%rbp)   # U_R[0]
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    movsd %xmm1, -312(%rbp)   # U_R[1]
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -104(%rbp), %xmm2   # v_R
    mulsd %xmm2, %xmm1        # rho_R * v_R
    movsd %xmm1, -320(%rbp)   # U_R[2]
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -96(%rbp), %xmm2    # w_R
    mulsd %xmm2, %xmm1        # rho_R * w_R
    movsd %xmm1, -328(%rbp)   # U_R[3]
    
    movsd -168(%rbp), %xmm1   # E_R
    movsd %xmm1, -336(%rbp)   # U_R[4]
    
    jmp .hllc_final_calc
    
.use_left_for_f:
    # K = L
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    # F_L = (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # rho_L * u_L = F_L[0]
    movsd %xmm1, -264(%rbp)   # save F_L[0]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    mulsd %xmm2, %xmm1        # * u_L
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1        # + p_L = F_L[1]
    movsd %xmm1, -272(%rbp)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -40(%rbp), %xmm3    # v_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    mulsd %xmm3, %xmm1        # * v_L = F_L[2]
    movsd %xmm1, -280(%rbp)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -32(%rbp), %xmm3    # w_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    mulsd %xmm3, %xmm1        # * w_L = F_L[3]
    movsd %xmm1, -288(%rbp)
    
    movsd -160(%rbp), %xmm1   # E_L
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1        # E_L + p_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # * u_L = F_L[4]
    movsd %xmm1, -296(%rbp)
    
    # U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
    movsd -56(%rbp), %xmm1    # rho_L
    movsd %xmm1, -304(%rbp)   # U_L[0]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    movsd %xmm1, -312(%rbp)   # U_L[1]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -40(%rbp), %xmm2    # v_L
    mulsd %xmm2, %xmm1        # rho_L * v_L
    movsd %xmm1, -320(%rbp)   # U_L[2]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -32(%rbp), %xmm2    # w_L
    mulsd %xmm2, %xmm1        # rho_L * w_L
    movsd %xmm1, -328(%rbp)   # U_L[3]
    
    movsd -160(%rbp), %xmm1   # E_L
    movsd %xmm1, -336(%rbp)   # U_L[4]
    
.hllc_final_calc:
    # F = F_K + S * (Us - U_K)
    movsd -208(%rbp), %xmm0   # S
    
    # flux[0] = F[0] + S * (Us[0] - U[0])
    movsd -224(%rbp), %xmm1   # Us[0]
    movsd -304(%rbp), %xmm2   # U[0]
    subsd %xmm2, %xmm1        # Us[0] - U[0]
    mulsd %xmm0, %xmm1        # S * (Us[0] - U[0])
    movsd -264(%rbp), %xmm2   # F[0]
    addsd %xmm2, %xmm1
    movq %r11, %rax
    imul $5, %rax
    movsd %xmm1, (%r10,%rax,8)
    
    # flux[1] = F[1] + S * (Us[1] - U[1])
    movsd -232(%rbp), %xmm1   # Us[1]
    movsd -312(%rbp), %xmm2   # U[1]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -272(%rbp), %xmm2   # F[1]
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%r10,%rax,8)
    
    # flux[2] = F[2] + S * (Us[2] - U[2])
    movsd -240(%rbp), %xmm1   # Us[2]
    movsd -320(%rbp), %xmm2   # U[2]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -280(%rbp), %xmm2   # F[2]
    addsd %xmm2, %xmm1
    movsd %xmm1, 16(%r10,%rax,8)
    
    # flux[3] = F[3] + S * (Us[3] - U[3])
    movsd -248(%rbp), %xmm1   # Us[3]
    movsd -328(%rbp), %xmm2   # U[3]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -288(%rbp), %xmm2   # F[3]
    addsd %xmm2, %xmm1
    movsd %xmm1, 24(%r10,%rax,8)
    
    # flux[4] = F[4] + S * (Us[4] - U[4])
    movsd -256(%rbp), %xmm1   # Us[4]
    movsd -336(%rbp), %xmm2   # U[4]
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd -296(%rbp), %xmm2   # F[4]
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%r10,%rax,8)
    
    jmp .next_face
    
.hllc_use_fl:
    # Use F_L
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    movq %r11, %rax
    imul $5, %rax
    movsd %xmm1, (%r10,%rax,8)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    mulsd %xmm2, %xmm1        # * u_L
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%r10,%rax,8)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -40(%rbp), %xmm3    # v_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    mulsd %xmm3, %xmm1        # * v_L
    movsd %xmm1, 16(%r10,%rax,8)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -32(%rbp), %xmm3    # w_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    mulsd %xmm3, %xmm1        # * w_L
    movsd %xmm1, 24(%r10,%rax,8)
    
    movsd -160(%rbp), %xmm1   # E_L
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1        # E_L + p_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # * u_L
    movsd %xmm1, 32(%r10,%rax,8)
    
    jmp .next_face
    
.hllc_use_fr:
    # Use F_R
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    movq %r11, %rax
    imul $5, %rax
    movsd %xmm1, (%r10,%rax,8)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    mulsd %xmm2, %xmm1        # * u_R
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%r10,%rax,8)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -104(%rbp), %xmm3   # v_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    mulsd %xmm3, %xmm1        # * v_R
    movsd %xmm1, 16(%r10,%rax,8)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -96(%rbp), %xmm3    # w_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    mulsd %xmm3, %xmm1        # * w_R
    movsd %xmm1, 24(%r10,%rax,8)
    
    movsd -168(%rbp), %xmm1   # E_R
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1        # E_R + p_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # * u_R
    movsd %xmm1, 32(%r10,%rax,8)
    
    jmp .next_face
    
.use_hlle:
    # HLLE Riemann solver
    movsd -144(%rbp), %xmm1   # SL
    xorps %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .hlle_not_sl_positive
    
    # SL > 0, use F_L
    movq %r11, %rax
    imul $5, %rax
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, (%r10,%rax,8)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%r10,%rax,8)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -40(%rbp), %xmm3    # v_L
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 16(%r10,%rax,8)
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -32(%rbp), %xmm3    # w_L
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 24(%r10,%rax,8)
    
    movsd -160(%rbp), %xmm1   # E_L
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%r10,%rax,8)
    
    jmp .next_face
    
.hlle_not_sl_positive:
    movsd -152(%rbp), %xmm1   # SR
    comisd %xmm2, %xmm1
    jge .hlle_sr_nonneg
    
    # SR < 0, use F_R
    movq %r11, %rax
    imul $5, %rax
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, (%r10,%rax,8)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%r10,%rax,8)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -104(%rbp), %xmm3   # v_R
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 16(%r10,%rax,8)
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -96(%rbp), %xmm3    # w_R
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, 24(%r10,%rax,8)
    
    movsd -168(%rbp), %xmm1   # E_R
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%r10,%rax,8)
    
    jmp .next_face
    
.hlle_sr_nonneg:
    # Use HLLE formula: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    
    # Compute F_L and F_R
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1        # rho_L * u_L
    movsd %xmm1, -264(%rbp)   # F_L[0]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1
    movsd %xmm1, -272(%rbp)   # F_L[1]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -40(%rbp), %xmm3    # v_L
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -280(%rbp)   # F_L[2]
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    movsd -32(%rbp), %xmm3    # w_L
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -288(%rbp)   # F_L[3]
    
    movsd -160(%rbp), %xmm1   # E_L
    movsd -24(%rbp), %xmm2    # p_L
    addsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)   # F_L[4]
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1        # rho_R * u_R
    movsd %xmm1, -264(%rbp)   # F_R[0] overwrite
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1
    movsd %xmm1, -272(%rbp)   # F_R[1] overwrite
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -104(%rbp), %xmm3   # v_R
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -280(%rbp)   # F_R[2] overwrite
    
    movsd -120(%rbp), %xmm1   # rho_R
    movsd -112(%rbp), %xmm2   # u_R
    movsd -96(%rbp), %xmm3    # w_R
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -288(%rbp)   # F_R[3] overwrite
    
    movsd -168(%rbp), %xmm1   # E_R
    movsd -88(%rbp), %xmm2    # p_R
    addsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2   # u_R
    mulsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)   # F_R[4] overwrite
    
    # Actually we need to save F_L and F_R separately
    # Let me recalculate
    
    movsd -56(%rbp), %xmm1    # rho_L
    movsd -48(%rbp), %xmm2    # u_L
    mulsd %xmm2, %xmm1
    movsd %xmm1, -360(%rbp)   # F_L[0]
    
    movsd -56(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -368(%rbp)   # F_L[1]
    
    movsd -56(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -376(%rbp)   # F_L[2]
    
    movsd -56(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    movsd -32(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -384(%rbp)   # F_L[3]
    
    movsd -160(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -392(%rbp)   # F_L[4]
    
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -400(%rbp)   # F_R[0]
    
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    movsd -88(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -408(%rbp)   # F_R[1]
    
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -416(%rbp)   # F_R[2]
    
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    movsd %xmm1, -424(%rbp)   # F_R[3]
    
    movsd -168(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -432(%rbp)   # F_R[4]
    
    # U_L and U_R
    movsd -56(%rbp), %xmm1
    movsd %xmm1, -440(%rbp)   # U_L[0]
    
    movsd -56(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -448(%rbp)   # U_L[1]
    
    movsd -56(%rbp), %xmm1
    movsd -40(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -456(%rbp)   # U_L[2]
    
    movsd -56(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -464(%rbp)   # U_L[3]
    
    movsd -160(%rbp), %xmm1
    movsd %xmm1, -472(%rbp)   # U_L[4]
    
    movsd -120(%rbp), %xmm1
    movsd %xmm1, -480(%rbp)   # U_R[0]
    
    movsd -120(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -488(%rbp)   # U_R[1]
    
    movsd -120(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -496(%rbp)   # U_R[2]
    
    movsd -120(%rbp), %xmm1
    movsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, -504(%rbp)   # U_R[3]
    
    movsd -168(%rbp), %xmm1
    movsd %xmm1, -512(%rbp)   # U_R[4]
    
    # HLLE formula: F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm1   # SL
    subsd %xmm1, %xmm0        # SR - SL
    movsd %xmm0, -520(%rbp)   # save denominator
    
    movsd -152(%rbp), %xmm0   # SR
    movsd -144(%rbp), %xmm1   # SL
    mulsd %xmm1, %xmm0        # SR * SL
    movsd %xmm0, -528(%rbp)   # save SR*SL
    
    movq %r11, %rax
    imul $5, %rax
    
    # flux[0] = (SR*F_L[0] - SL*F_R[0] + SR*SL*(U_R[0] - U_L[0])) / (SR - SL)
    movsd -152(%rbp), %xmm0   # SR
    movsd -360(%rbp), %xmm1   # F_L[0]
    mulsd %xmm1, %xmm0        # SR * F_L[0]
    
    movsd -144(%rbp), %xmm1   # SL
    movsd -400(%rbp), %xmm2   # F_R[0]
    mulsd %xmm2, %xmm1        # SL * F_R[0]
    subsd %xmm1, %xmm0        # SR*F_L[0] - SL*F_R[0]
    
    movsd -528(%rbp), %xmm1   # SR*SL
    movsd -480(%rbp), %xmm2   # U_R[0]
    movsd -440(%rbp), %xmm3   # U_L[0]
    subsd %xmm3, %xmm2        # U_R[0] - U_L[0]
    mulsd %xmm2, %xmm1        # SR*SL * (U_R[0] - U_L[0])
    addsd %xmm1, %xmm0
    
    movsd -520(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    # flux[1]
    movsd -152(%rbp), %xmm0   # SR
    movsd -368(%rbp), %xmm1   # F_L[1]
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1   # SL
    movsd -408(%rbp), %xmm2   # F_R[1]
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -528(%rbp), %xmm1   # SR*SL
    movsd -488(%rbp), %xmm2   # U_R[1]
    movsd -448(%rbp), %xmm3   # U_L[1]
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -520(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%r10,%rax,8)
    
    # flux[2]
    movsd -152(%rbp), %xmm0   # SR
    movsd -376(%rbp), %xmm1   # F_L[2]
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1   # SL
    movsd -416(%rbp), %xmm2   # F_R[2]
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -528(%rbp), %xmm1   # SR*SL
    movsd -496(%rbp), %xmm2   # U_R[2]
    movsd -456(%rbp), %xmm3   # U_L[2]
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -520(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%r10,%rax,8)
    
    # flux[3]
    movsd -152(%rbp), %xmm0   # SR
    movsd -384(%rbp), %xmm1   # F_L[3]
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1   # SL
    movsd -424(%rbp), %xmm2   # F_R[3]
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -528(%rbp), %xmm1   # SR*SL
    movsd -504(%rbp), %xmm2   # U_R[3]
    movsd -464(%rbp), %xmm3   # U_L[3]
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -520(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%r10,%rax,8)
    
    # flux[4]
    movsd -152(%rbp), %xmm0   # SR
    movsd -392(%rbp), %xmm1   # F_L[4]
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1   # SL
    movsd -432(%rbp), %xmm2   # F_R[4]
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -528(%rbp), %xmm1   # SR*SL
    movsd -512(%rbp), %xmm2   # U_R[4]
    movsd -472(%rbp), %xmm3   # U_L[4]
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -520(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%r10,%rax,8)
    
    jmp .next_face
    
.zero_flux:
    # Set all flux components to 0
    movq %r11, %rax
    imul $5, %rax
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    movsd %xmm0, 8(%r10,%rax,8)
    movsd %xmm0, 16(%r10,%rax,8)
    movsd %xmm0, 24(%r10,%rax,8)
    movsd %xmm0, 32(%r10,%rax,8)
    
.next_face:
    inc %r11d
    jmp .loop_faces
    
.end_faces:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
