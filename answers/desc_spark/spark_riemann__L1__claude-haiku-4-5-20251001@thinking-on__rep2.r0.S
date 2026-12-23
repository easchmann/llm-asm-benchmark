.section .text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12      # n
    mov %rsi, %r13      # qm
    mov %rdx, %r14      # qp
    mov %rcx, %r15      # shock
    mov %r8d, %r11d     # hybrid (32-bit)
    movsd %xmm0, -8(%rbp)  # tiny
    mov %r9, %r10       # flux
    
    xor %rbx, %rbx      # f = 0
    
.face_loop:
    cmp %rbx, %r12
    jl .done
    
    # Load L state from qp[7*f + v]
    mov %rbx, %rax
    imul $56, %rax      # offset = 7*f*8 = 56*f
    
    movsd (%r14,%rax), %xmm1    # rho_L
    movsd 8(%r14,%rax), %xmm2   # u_L
    movsd 16(%r14,%rax), %xmm3  # v_L
    movsd 24(%r14,%rax), %xmm4  # w_L
    movsd 32(%r14,%rax), %xmm5  # p_L
    movsd 40(%r14,%rax), %xmm6  # gamma_L
    movsd 48(%r14,%rax), %xmm7  # re_L
    
    # Load R state from qm[7*(f+1) + v]
    mov %rbx, %rcx
    inc %rcx
    imul $56, %rcx      # offset = 7*(f+1)*8
    
    movsd (%r13,%rcx), %xmm8    # rho_R
    movsd 8(%r13,%rcx), %xmm9   # u_R
    movsd 16(%r13,%rcx), %xmm10 # v_R
    movsd 24(%r13,%rcx), %xmm11 # w_R
    movsd 32(%r13,%rcx), %xmm12 # p_R
    movsd 40(%r13,%rcx), %xmm13 # gamma_R
    movsd 48(%r13,%rcx), %xmm14 # re_R
    
    # Save to stack
    movsd %xmm1, -16(%rbp)  # rho_L
    movsd %xmm2, -24(%rbp)  # u_L
    movsd %xmm3, -32(%rbp)  # v_L
    movsd %xmm4, -40(%rbp)  # w_L
    movsd %xmm5, -48(%rbp)  # p_L
    movsd %xmm6, -56(%rbp)  # gamma_L
    movsd %xmm7, -64(%rbp)  # re_L
    
    movsd %xmm8, -72(%rbp)   # rho_R
    movsd %xmm9, -80(%rbp)   # u_R
    movsd %xmm10, -88(%rbp)  # v_R
    movsd %xmm11, -96(%rbp)  # w_R
    movsd %xmm12, -104(%rbp) # p_R
    movsd %xmm13, -112(%rbp) # gamma_R
    movsd %xmm14, -120(%rbp) # re_R
    
    # Check tiny violations
    movsd -8(%rbp), %xmm0
    xorpd %xmm15, %xmm15
    
    xor %eax, %eax
    
    # Check 0 < rho_L < tiny
    comisd %xmm1, %xmm15
    jbe .tiny_ok_1
    comisd %xmm1, %xmm0
    jae .tiny_ok_1
    mov $1, %eax
.tiny_ok_1:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Check 0 < rho_R < tiny
    comisd %xmm8, %xmm15
    jbe .tiny_ok_2
    comisd %xmm8, %xmm0
    jae .tiny_ok_2
    mov $1, %eax
.tiny_ok_2:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Check 0 < p_L < tiny
    comisd %xmm5, %xmm15
    jbe .tiny_ok_3
    comisd %xmm5, %xmm0
    jae .tiny_ok_3
    mov $1, %eax
.tiny_ok_3:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Check 0 < p_R < tiny
    comisd %xmm12, %xmm15
    jbe .tiny_ok_4
    comisd %xmm12, %xmm0
    jae .tiny_ok_4
    mov $1, %eax
.tiny_ok_4:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Compute sound speeds
    movsd -56(%rbp), %xmm0  # gamma_L
    mulsd -48(%rbp), %xmm0  # gamma_L * p_L
    divsd -16(%rbp), %xmm0  # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -128(%rbp) # c_L
    
    movsd -112(%rbp), %xmm0 # gamma_R
    mulsd -104(%rbp), %xmm0 # gamma_R * p_R
    divsd -72(%rbp), %xmm0  # / rho_R
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -136(%rbp) # c_R
    
    # Compute wave speeds
    # SL = min(u_L - c_L, u_R - c_R)
    movsd -24(%rbp), %xmm0  # u_L
    subsd -128(%rbp), %xmm0 # u_L - c_L
    movsd -80(%rbp), %xmm1  # u_R
    subsd -136(%rbp), %xmm1 # u_R - c_R
    comisd %xmm0, %xmm1
    ja .SL_1
    movsd %xmm1, %xmm0
.SL_1:
    movsd %xmm0, -144(%rbp) # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd -24(%rbp), %xmm0  # u_L
    addsd -128(%rbp), %xmm0 # u_L + c_L
    movsd -80(%rbp), %xmm1  # u_R
    addsd -136(%rbp), %xmm1 # u_R + c_R
    comisd %xmm0, %xmm1
    jbe .SR_1
    movsd %xmm1, %xmm0
.SR_1:
    movsd %xmm0, -152(%rbp) # SR
    
    # Compute total energies
    # E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd -32(%rbp), %xmm2
    fldl -32(%rbp)
    fldl -24(%rbp)
    fmul %st(0), %st(0)
    fldl -32(%rbp)
    fmul %st(0), %st(0)
    faddp
    fldl -40(%rbp)
    fmul %st(0), %st(0)
    faddp
    fmul %st(1)
    fldl $0.5
    fmulp
    faddl -64(%rbp)
    fstpl -160(%rbp)
    
    # E_R similar
    fldl -72(%rbp)
    fldl -80(%rbp)
    fmul %st(0), %st(0)
    fldl -88(%rbp)
    fmul %st(0), %st(0)
    faddp
    fldl -96(%rbp)
    fmul %st(0), %st(0)
    faddp
    fmul %st(1)
    fldl $0.5
    fmulp
    faddl -120(%rbp)
    fstpl -168(%rbp)
    
    # Compute U_L, U_R, F_L, F_R
    movsd -16(%rbp), %xmm0      # U_L[0] = rho_L
    movsd %xmm0, -176(%rbp)
    
    movsd -16(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0      # U_L[1] = rho_L * u_L
    movsd %xmm0, -184(%rbp)
    
    movsd -16(%rbp), %xmm0
    mulsd -32(%rbp), %xmm0      # U_L[2]
    movsd %xmm0, -192(%rbp)
    
    movsd -16(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0      # U_L[3]
    movsd %xmm0, -200(%rbp)
    
    movsd -160(%rbp), %xmm0     # U_L[4] = E_L
    movsd %xmm0, -208(%rbp)
    
    # U_R similar
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -216(%rbp)
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -224(%rbp)
    movsd -72(%rbp), %xmm0
    mulsd -88(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)
    movsd -72(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)
    movsd -168(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)
    
    # F_L[0] = rho_L * u_L
    movsd -16(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)
    
    # F_L[1] = rho_L * u_L * u_L + p_L
    movsd -16(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    addsd -48(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)
    
    # F_L[2] = rho_L * u_L * v_L
    movsd -16(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    mulsd -32(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)
    
    # F_L[3] = rho_L * u_L * w_L
    movsd -16(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    mulsd -40(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)
    
    # F_L[4] = (E_L + p_L) * u_L
    movsd -160(%rbp), %xmm0
    addsd -48(%rbp), %xmm0
    mulsd -24(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)
    
    # F_R similar
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)
    
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    addsd -104(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)
    
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    mulsd -88(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    
    movsd -168(%rbp), %xmm0
    addsd -104(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    
    # Check hybrid and shock for HLLE vs HLLC
    test %r11d, %r11d
    jz .use_hllc
    
    # Check shock values
    mov %rbx, %rax
    cmpq $0, (%r15,%rax,8)
    jne .use_hlle
    
    mov %rbx, %rax
    inc %rax
    cmpq $0, (%r15,%rax,8)
    jne .use_hlle
    
.use_hllc:
    # HLLC solver
    movsd -144(%rbp), %xmm0     # SL
    xorpd %xmm15, %xmm15
    comisd %xmm0, %xmm15
    jle .hllc_else
    
    # SL >= 0: F = F_L
    mov %rbx, %rax
    imul $40, %rax
    movsd -256(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 8(%r10,%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 16(%r10,%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 24(%r10,%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.hllc_else:
    movsd -152(%rbp), %xmm0     # SR
    comisd %xmm0, %xmm15
    jge .hllc_use_r
    
    # Compute qs
    movsd -72(%rbp), %xmm0      # rho_R
    movsd -152(%rbp), %xmm1     # SR
    movsd -80(%rbp), %xmm2      # u_R
    subsd %xmm2, %xmm1          # SR - u_R
    mulsd %xmm1, %xmm0          # rho_R * (SR - u_R)
    
    movsd -16(%rbp), %xmm1      # rho_L
    movsd -144(%rbp), %xmm2     # SL
    movsd -24(%rbp), %xmm3      # u_L
    subsd %xmm3, %xmm2          # SL - u_L
    mulsd %xmm2, %xmm1          # rho_L * (SL - u_L)
    
    subsd %xmm1, %xmm0          # rho_R*(SR-u_R) - rho_L*(SL-u_L)
    
    movsd -48(%rbp), %xmm1      # p_L
    subsd -104(%rbp), %xmm1     # p_L - p_R
    addsd %xmm1, %xmm0          # + (p_L - p_R)
    
    movsd -72(%rbp), %xmm1      # rho_R
    movsd -152(%rbp), %xmm2     # SR
    movsd -80(%rbp), %xmm3      # u_R
    subsd %xmm3, %xmm2          # SR - u_R
    mulsd %xmm2, %xmm1          # rho_R * (SR - u_R)
    
    movsd -16(%rbp), %xmm2      # rho_L
    movsd -144(%rbp), %xmm3     # SL
    movsd -24(%rbp), %xmm4      # u_L
    subsd %xmm4, %xmm3          # SL - u_L
    mulsd %xmm3, %xmm2          # rho_L * (SL - u_L)
    
    subsd %xmm2, %xmm1          # rho_R*(SR-u_R) - rho_L*(SL-u_L)
    
    divsd %xmm1, %xmm0          # qs = numerator / denominator
    movsd %xmm0, -336(%rbp)     # Save qs
    
    # Compute ps
    movsd -16(%rbp), %xmm0      # rho_L
    movsd -144(%rbp), %xmm1     # SL
    movsd -24(%rbp), %xmm2      # u_L
    subsd %xmm2, %xmm1          # SL - u_L
    mulsd %xmm1, %xmm0          # rho_L * (SL - u_L)
    movsd -336(%rbp), %xmm1     # qs
    movsd -24(%rbp), %xmm2      # u_L
    subsd %xmm2, %xmm1          # qs - u_L
    mulsd %xmm1, %xmm0          # rho_L * (SL - u_L) * (qs - u_L)
    addsd -48(%rbp), %xmm0      # + p_L
    movsd %xmm0, -344(%rbp)     # ps
    
    # Check if qs >= 0
    xorpd %xmm15, %xmm15
    comisd -336(%rbp), %xmm15
    jbe .hllc_qs_neg
    
    # qs >= 0: K = L
    mov %rbx, %r8
    mov $0, %r9d                # K_idx = 0 (left)
    movsd -144(%rbp), %xmm0     # S = SL
    jmp .hllc_compute_us
    
.hllc_qs_neg:
    movsd -152(%rbp), %xmm0
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jl .hllc_use_r
    
    # qs < 0 and SR >= 0: K = R
    mov $1, %r9d                # K_idx = 1 (right)
    movsd -152(%rbp), %xmm0     # S = SR
    
.hllc_compute_us:
    movsd %xmm0, -352(%rbp)     # S
    
    # Based on K_idx, select states
    cmp $0, %r9d
    je .hllc_use_left_states
    
    # Use right states
    movsd -72(%rbp), %xmm0      # rho_R
    movsd -80(%rbp), %xmm1      # u_R
    jmp .hllc_cont_states
    
.hllc_use_left_states:
    movsd -16(%rbp), %xmm0      # rho_L
    movsd -24(%rbp), %xmm1      # u_L
    
.hllc_cont_states:
    # xmm0 = rho_K, xmm1 = u_K
    movsd -352(%rbp), %xmm2     # S
    subsd %xmm1, %xmm2          # S - u_K
    
    # d = S - qs
    movsd -352(%rbp), %xmm3
    subsd -336(%rbp), %xmm3
    movsd %xmm3, -360(%rbp)     # d
    
    # Us[0] = rho_K * (S - u_K) / d
    movsd %xmm0, %xmm4
    movsd -352(%rbp), %xmm5
    movsd -336(%rbp), %xmm6
    subsd %xmm6, %xmm5
    # Get u_K from original data
    cmp $0, %r9d
    je .hllc_ul_comp
    movsd -80(%rbp), %xmm6
    jmp .hllc_cont_ul
.hllc_ul_comp:
    movsd -24(%rbp), %xmm6
.hllc_cont_ul:
    subsd %xmm6, %xmm5          # S - u_K, now have S - qs - (S - u_K) = u_K - qs
    
    # Let me recalculate more carefully
    # Us[0] = rho_K * (S - u_K) / d where d = S - qs
    cmp $0, %r9d
    je .hllc_get_l_state
    
    # Right state
    movsd -72(%rbp), %xmm0      # rho_R
    movsd -80(%rbp), %xmm2      # u_R
    jmp .hllc_compute_us_cont
    
.hllc_get_l_state:
    movsd -16(%rbp), %xmm0      # rho_L
    movsd -24(%rbp), %xmm2      # u_L
    
.hllc_compute_us_cont:
    movsd -352(%rbp), %xmm3     # S
    subsd %xmm2, %xmm3          # S - u_K
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    divsd -360(%rbp), %xmm4
    movsd %xmm4, -368(%rbp)     # Us[0]
    
    # Us[1] = Us[0] * qs
    movsd -368(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)     # Us[1]
    
    # Us[2] = rho_K * v_K * (S - u_K) / d
    cmp $0, %r9d
    je .hllc_get_l_v
    movsd -88(%rbp), %xmm0      # v_R
    jmp .hllc_cont_v
.hllc_get_l_v:
    movsd -32(%rbp), %xmm0      # v_L
.hllc_cont_v:
    movsd -368(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)     # Us[2]
    
    # Us[3] = rho_K * w_K * (S - u_K) / d
    cmp $0, %r9d
    je .hllc_get_l_w
    movsd -96(%rbp), %xmm0      # w_R
    jmp .hllc_cont_w
.hllc_get_l_w:
    movsd -40(%rbp), %xmm0      # w_L
.hllc_cont_w:
    movsd -368(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -392(%rbp)     # Us[3]
    
    # Us[4] = (E_K * (S - u_K) + (ps*qs - p_K*u_K)) / d
    cmp $0, %r9d
    je .hllc_get_l_e
    movsd -168(%rbp), %xmm0     # E_R
    movsd -80(%rbp), %xmm2      # u_R
    movsd -104(%rbp), %xmm3     # p_R
    jmp .hllc_cont_e
.hllc_get_l_e:
    movsd -160(%rbp), %xmm0     # E_L
    movsd -24(%rbp), %xmm2      # u_L
    movsd -48(%rbp), %xmm3      # p_L
.hllc_cont_e:
    movsd -352(%rbp), %xmm4
    subsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4          # E_K * (S - u_K)
    
    movsd -344(%rbp), %xmm5     # ps
    movsd -336(%rbp), %xmm6     # qs
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm5          # ps*qs - p_K*u_K
    
    addsd %xmm5, %xmm4
    divsd -360(%rbp), %xmm4
    movsd %xmm4, -400(%rbp)     # Us[4]
    
    # F = F_K + S * (Us - U_K)
    # First select F_K
    cmp $0, %r9d
    je .hllc_use_f_left
    
    # F_R
    movsd -296(%rbp), %xmm0
    movsd -304(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    movsd -320(%rbp), %xmm3
    movsd -328(%rbp), %xmm4
    jmp .hllc_have_fk
    
.hllc_use_f_left:
    movsd -256(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    movsd -272(%rbp), %xmm2
    movsd -280(%rbp), %xmm3
    movsd -288(%rbp), %xmm4
    
.hllc_have_fk:
    # F_K components in xmm0-4, save them
    movsd %xmm0, -408(%rbp)
    movsd %xmm1, -416(%rbp)
    movsd %xmm2, -424(%rbp)
    movsd %xmm3, -432(%rbp)
    movsd %xmm4, -440(%rbp)
    
    # Now compute F = F_K + S * (Us - U_K)
    # Select U_K
    cmp $0, %r9d
    je .hllc_use_u_left
    
    # U_R
    movsd -216(%rbp), %xmm0
    movsd -224(%rbp), %xmm1
    movsd -232(%rbp), %xmm2
    movsd -240(%rbp), %xmm3
    movsd -248(%rbp), %xmm4
    jmp .hllc_have_uk
    
.hllc_use_u_left:
    movsd -176(%rbp), %xmm0
    movsd -184(%rbp), %xmm1
    movsd -192(%rbp), %xmm2
    movsd -200(%rbp), %xmm3
    movsd -208(%rbp), %xmm4
    
.hllc_have_uk:
    # U_K in xmm0-4, Us in stack at -368 to -400
    # F[0] = F_K[0] + S * (Us[0] - U_K[0])
    movsd -352(%rbp), %xmm5     # S
    movsd -368(%rbp), %xmm6     # Us[0]
    subsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    addsd -408(%rbp), %xmm6
    movsd %xmm6, -448(%rbp)
    
    movsd -352(%rbp), %xmm5
    movsd -376(%rbp), %xmm6
    subsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    addsd -416(%rbp), %xmm6
    movsd %xmm6, -456(%rbp)
    
    movsd -352(%rbp), %xmm5
    movsd -384(%rbp), %xmm6
    subsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    addsd -424(%rbp), %xmm6
    movsd %xmm6, -464(%rbp)
    
    movsd -352(%rbp), %xmm5
    movsd -392(%rbp), %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm5, %xmm6
    addsd -432(%rbp), %xmm6
    movsd %xmm6, -472(%rbp)
    
    movsd -352(%rbp), %xmm5
    movsd -400(%rbp), %xmm6
    subsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    addsd -440(%rbp), %xmm6
    movsd %xmm6, -480(%rbp)
    
    # Output flux
    mov %rbx, %rax
    imul $40, %rax
    movsd -448(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd -456(%rbp), %xmm0
    movsd %xmm0, 8(%r10,%rax)
    movsd -464(%rbp), %xmm0
    movsd %xmm0, 16(%r10,%rax)
    movsd -472(%rbp), %xmm0
    movsd %xmm0, 24(%r10,%rax)
    movsd -480(%rbp), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.hllc_use_r:
    # SR < 0: F = F_R
    mov %rbx, %rax
    imul $40, %rax
    movsd -296(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 8(%r10,%rax)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 16(%r10,%rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 24(%r10,%rax)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.use_hlle:
    # HLLE solver
    movsd -144(%rbp), %xmm0     # SL
    xorpd %xmm15, %xmm15
    comisd %xmm0, %xmm15
    ja .hlle_check_sr
    
    # SL > 0: F = F_L
    mov %rbx, %rax
    imul $40, %rax
    movsd -256(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 8(%r10,%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 16(%r10,%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 24(%r10,%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.hlle_check_sr:
    movsd -152(%rbp), %xmm0     # SR
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm0
    jae .hlle_compute
    
    # SR < 0: F = F_R
    mov %rbx, %rax
    imul $40, %rax
    movsd -296(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 8(%r10,%rax)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 16(%r10,%rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 24(%r10,%rax)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.hlle_compute:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd -152(%rbp), %xmm0     # SR
    movsd -256(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -488(%rbp)     # SR*F_L[0]
    
    movsd -144(%rbp), %xmm0     # SL
    movsd -296(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -496(%rbp)     # SL*F_R[0]
    
    movsd -152(%rbp), %xmm0     # SR
    movsd -144(%rbp), %xmm1     # SL
    mulsd %xmm1, %xmm0          # SR*SL
    movsd -216(%rbp), %xmm1     # U_R[0]
    movsd -176(%rbp), %xmm2     # U_L[0]
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -504(%rbp)     # SR*SL*(U_R - U_L)[0]
    
    movsd -488(%rbp), %xmm0
    subsd -496(%rbp), %xmm0
    addsd -504(%rbp), %xmm0
    
    movsd -152(%rbp), %xmm1
    subsd -144(%rbp), %xmm1
    divsd %xmm1, %xmm0
    
    mov %rbx, %rax
    imul $40, %rax
    movsd %xmm0, (%r10,%rax)
    
    # Repeat for other components... (similar pattern)
    movsd -152(%rbp), %xmm0
    movsd -264(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1
    movsd -304(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -224(%rbp), %xmm2
    movsd -184(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    subsd -144(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%r10,%rax)
    
    movsd -152(%rbp), %xmm0
    movsd -272(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1
    movsd -312(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -232(%rbp), %xmm2
    movsd -192(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    subsd -144(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%r10,%rax)
    
    movsd -152(%rbp), %xmm0
    movsd -280(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1
    movsd -320(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -240(%rbp), %xmm2
    movsd -200(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    subsd -144(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 24(%r10,%rax)
    
    movsd -152(%rbp), %xmm0
    movsd -288(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -144(%rbp), %xmm1
    movsd -328(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -248(%rbp), %xmm2
    movsd -208(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd -152(%rbp), %xmm1
    subsd -144(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.output_zero_flux:
    mov %rbx, %rax
    imul $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd %xmm0, 8(%r10,%rax)
    movsd %xmm0, 16(%r10,%rax)
    movsd %xmm0, 24(%r10,%rax)
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $512, %rsp
    pop %rbp
    ret
