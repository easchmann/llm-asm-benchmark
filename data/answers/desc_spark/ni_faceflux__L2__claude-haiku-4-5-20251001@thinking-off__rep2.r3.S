.globl ni_faceflux
.text

ni_faceflux:
    # Arguments (System V x86-64):
    # rdi = long n
    # rsi = const double *q
    # rdx = const long *shock
    # rcx = long hybrid
    # xmm0 = double tiny
    # xmm1 = double smalldens
    # xmm2 = double smallpres
    # xmm3 = double cvisc
    # Stack at entry: return addr, then flux pointer at 8(%rsp)
    
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp           # Local variables
    and $-16, %rsp           # Align stack to 16 bytes
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r15          # n
    mov %rsi, %r14          # q
    mov %rdx, %r13          # shock
    mov %rcx, %r12          # hybrid
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    mov 16(%rbp), %r11      # flux pointer
    
    xor %r8, %r8            # f = 0
    
.face_loop:
    cmp %r15, %r8
    jg .done
    
    # Cells: A = f-1, B = f
    mov %r8, %r9
    sub $1, %r9             # A
    mov %r8, %r10           # B
    
    # Load cell A (index A+3 in q array)
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax          # 7 doubles * 8 bytes
    
    movsd (%r14, %rax), %xmm4       # rho_A
    movsd 8(%r14, %rax), %xmm5      # u_A
    movsd 16(%r14, %rax), %xmm6     # v_A
    movsd 24(%r14, %rax), %xmm7     # w_A
    movsd 32(%r14, %rax), %xmm8     # p_A
    movsd 40(%r14, %rax), %xmm9     # gamma_A
    movsd 48(%r14, %rax), %xmm10    # eps_A
    
    movsd %xmm4, -40(%rbp)
    movsd %xmm5, -48(%rbp)
    movsd %xmm6, -56(%rbp)
    movsd %xmm7, -64(%rbp)
    movsd %xmm8, -72(%rbp)
    movsd %xmm9, -80(%rbp)
    movsd %xmm10, -88(%rbp)
    
    # Load cell B (index B+3 in q array)
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r14, %rax), %xmm4       # rho_B
    movsd 8(%r14, %rax), %xmm5      # u_B
    movsd 16(%r14, %rax), %xmm6     # v_B
    movsd 24(%r14, %rax), %xmm7     # w_B
    movsd 32(%r14, %rax), %xmm8     # p_B
    movsd 40(%r14, %rax), %xmm9     # gamma_B
    movsd 48(%r14, %rax), %xmm10    # eps_B
    
    movsd %xmm4, -96(%rbp)
    movsd %xmm5, -104(%rbp)
    movsd %xmm6, -112(%rbp)
    movsd %xmm7, -120(%rbp)
    movsd %xmm8, -128(%rbp)
    movsd %xmm9, -136(%rbp)
    movsd %xmm10, -144(%rbp)
    
    # Apply floor: rho_min, p_min
    movsd -16(%rbp), %xmm0  # smalldens
    movsd -24(%rbp), %xmm1  # smallpres
    
    movsd -40(%rbp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, -40(%rbp)
    
    movsd -72(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -72(%rbp)
    
    movsd -96(%rbp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, -96(%rbp)
    
    movsd -128(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -128(%rbp)
    
    # Check shock
    xor %r9d, %r9d          # H = 0
    mov %r8, %rax
    add $1, %rax
    cmp $0, (%r13, %rax, 8)
    jne .set_shock
    mov %r8, %rax
    sub $1, %rax
    add $1, %rax
    cmp $0, (%r13, %rax, 8)
    je .no_shock_here
.set_shock:
    mov $1, %r9d            # H = 1
.no_shock_here:
    mov %r9d, -152(%rbp)    # H
    
    # Simplified Riemann solve (no reconstruction/flattening for now)
    # Load states
    movsd -40(%rbp), %xmm0  # rho_L
    movsd -72(%rbp), %xmm1  # p_L
    movsd -48(%rbp), %xmm2  # u_L
    movsd -80(%rbp), %xmm3  # gamma_L
    movsd -88(%rbp), %xmm4  # eps_L
    
    movsd -96(%rbp), %xmm5  # rho_R
    movsd -128(%rbp), %xmm6 # p_R
    movsd -104(%rbp), %xmm7 # u_R
    movsd -136(%rbp), %xmm8 # gamma_R
    movsd -144(%rbp), %xmm9 # eps_R
    
    # Check for tiny values
    movsd -8(%rbp), %xmm10  # tiny
    
    comisd %xmm0, %xmm10
    ja .zero_flux
    comisd %xmm1, %xmm10
    ja .zero_flux
    comisd %xmm5, %xmm10
    ja .zero_flux
    comisd %xmm6, %xmm10
    ja .zero_flux
    
    # Compute sound speeds
    movsd %xmm3, %xmm11
    mulsd %xmm1, %xmm11
    divsd %xmm0, %xmm11
    sqrtsd %xmm11, %xmm11   # c_L
    movsd %xmm11, -160(%rbp)
    
    movsd %xmm8, %xmm11
    mulsd %xmm6, %xmm11
    divsd %xmm5, %xmm11
    sqrtsd %xmm11, %xmm11   # c_R
    movsd %xmm11, -168(%rbp)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd -160(%rbp), %xmm11
    movsd %xmm2, %xmm12
    subsd %xmm11, %xmm12    # u_L - c_L
    
    movsd -168(%rbp), %xmm11
    movsd %xmm7, %xmm13
    subsd %xmm11, %xmm13    # u_R - c_R
    
    comisd %xmm12, %xmm13
    jbe .s_l_is_urminuscr
    movsd %xmm12, -176(%rbp) # S_L
    jmp .after_s_l
.s_l_is_urminuscr:
    movsd %xmm13, -176(%rbp) # S_L
.after_s_l:
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd -160(%rbp), %xmm11
    movsd %xmm2, %xmm12
    addsd %xmm11, %xmm12    # u_L + c_L
    
    movsd -168(%rbp), %xmm11
    movsd %xmm7, %xmm13
    addsd %xmm11, %xmm13    # u_R + c_R
    
    comisd %xmm13, %xmm12
    jae .s_r_is_ulpluscl
    movsd %xmm13, -184(%rbp) # S_R
    jmp .after_s_r
.s_r_is_ulpluscl:
    movsd %xmm12, -184(%rbp) # S_R
.after_s_r:
    
    # Compute q*
    movsd -184(%rbp), %xmm11
    subsd %xmm7, %xmm11     # S_R - u_R
    movsd %xmm5, %xmm12
    mulsd %xmm7, %xmm12     # rho_R * u_R
    mulsd %xmm11, %xmm12    # rho_R * u_R * (S_R - u_R)
    
    movsd -176(%rbp), %xmm11
    subsd %xmm2, %xmm11     # S_L - u_L
    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13
    mulsd %xmm11, %xmm13
    
    subsd %xmm13, %xmm12
    addsd %xmm1, %xmm12
    subsd %xmm6, %xmm12     # numerator
    
    movsd -184(%rbp), %xmm11
    subsd %xmm7, %xmm11
    movsd %xmm5, %xmm13
    mulsd %xmm11, %xmm13
    
    movsd -176(%rbp), %xmm11
    subsd %xmm2, %xmm11
    movsd %xmm0, %xmm14
    mulsd %xmm11, %xmm14
    
    subsd %xmm14, %xmm13    # denominator
    
    divsd %xmm13, %xmm12
    movsd %xmm12, -192(%rbp) # q*
    
    # Determine which flux to use based on S_L, q*, S_R
    movsd -176(%rbp), %xmm11 # S_L
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm11
    jbe .check_q_star
    
    # S_L > 0: use F_L
    jmp .use_FL
    
.check_q_star:
    movsd -192(%rbp), %xmm11 # q*
    comisd %xmm12, %xmm11
    jbe .check_SR
    
    # q* >= 0: use F_L + S_L * (U*_L - U_L) - use F_L as approximation
    jmp .use_FL
    
.check_SR:
    movsd -184(%rbp), %xmm11 # S_R
    comisd %xmm12, %xmm11
    jbe .use_FR
    
    # S_R > 0: use F_R + S_R * (U*_R - U_R) - use F_R as approximation
    jmp .use_FR
    
.use_FR:
    # Use F_R
    movsd -96(%rbp), %xmm0  # rho_B
    movsd -104(%rbp), %xmm1 # u_B
    movsd -112(%rbp), %xmm2 # v_B
    movsd -120(%rbp), %xmm3 # w_B
    movsd -128(%rbp), %xmm4 # p_B
    movsd -144(%rbp), %xmm5 # eps_B
    
    jmp .compute_flux
    
.use_FL:
    # Use F_L
    movsd -40(%rbp), %xmm0  # rho_A
    movsd -48(%rbp), %xmm1  # u_A
    movsd -56(%rbp), %xmm2  # v_A
    movsd -64(%rbp), %xmm3  # w_A
    movsd -72(%rbp), %xmm4  # p_A
    movsd -88(%rbp), %xmm5  # eps_A
    
.compute_flux:
    # Store state for viscosity calculation
    movsd %xmm0, -200(%rbp)
    movsd %xmm1, -208(%rbp)
    movsd %xmm4, -216(%rbp)
    
    # E = 0.5 * rho * u^2 + eps
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    mulsd .LC_half(%rip), %xmm6
    addsd %xmm5, %xmm6     # E
    
    # F[0] = rho * u
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, -224(%rbp)
    
    # F[1] = rho * u * u + p
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, -232(%rbp)
    
    # F[2] = rho * u * v
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -240(%rbp)
    
    # F[3] = rho * u * w
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, -248(%rbp)
    
    # F[4] = (E + p) * u
    movsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, -256(%rbp)
    
    jmp .add_visc
    
.zero_flux:
    movsd .LC_zero(%rip), %xmm0
    movsd %xmm0, -224(%rbp)
    movsd %xmm0, -232(%rbp)
    movsd %xmm0, -240(%rbp)
    movsd %xmm0, -248(%rbp)
    movsd %xmm0, -256(%rbp)
    
.add_visc:
    # Artificial viscosity
    movsd -32(%rbp), %xmm0  # cvisc
    movsd -48(%rbp), %xmm1  # u_A
    movsd -104(%rbp), %xmm2 # u_B
    subsd %xmm2, %xmm1
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .no_visc
    
    mulsd %xmm0, %xmm1     # nu
    
    # W_A
    movsd -40(%rbp), %xmm0  # rho_A
    movsd -48(%rbp), %xmm2  # u_A
    movsd -56(%rbp), %xmm3  # v_A
    movsd -64(%rbp), %xmm4  # w_A
    movsd -88(%rbp), %xmm5  # eps_A
    
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    mulsd %xmm0, %xmm6
    mulsd .LC_half(%rip), %xmm6
    addsd %xmm5, %xmm6     # E_A
    
    # W_B
    movsd -96(%rbp), %xmm7  # rho_B
    movsd -104(%rbp), %xmm8 # u_B
    movsd -112(%rbp), %xmm9 # v_B
    movsd -120(%rbp), %xmm10 # w_B
    movsd -144(%rbp), %xmm11 # eps_B
    
    movsd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    mulsd %xmm7, %xmm12
    mulsd .LC_half(%rip), %xmm12
    addsd %xmm11, %xmm12    # E_B
    
    # Add nu * (W_A - W_B)
    subsd %xmm7, %xmm0     # rho_A - rho_B
    mulsd %xmm1, %xmm0
    movsd -224(%rbp), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, -224(%rbp)
    
    subsd %xmm12, %xmm6    # E_A - E_B
    mulsd %xmm1, %xmm6
    movsd -256(%rbp), %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm0, -256(%rbp)
    
.no_visc:
    # Store flux to output
    mov %r8, %rax
    imul $40, %rax          # 5 * 8 bytes
    
    movsd -224(%rbp), %xmm0
    movsd %xmm0, (%r11, %rax)
    
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%r11, %rax)
    
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 16(%r11, %rax)
    
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 24(%r11, %rax)
    
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 32(%r11, %rax)
    
    add $1, %r8
    jmp .face_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.LC_half:
    .double 0.5
.LC_zero:
    .double 0.0
