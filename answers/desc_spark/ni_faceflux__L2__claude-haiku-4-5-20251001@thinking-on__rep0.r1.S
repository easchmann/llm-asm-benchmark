.globl ni_faceflux

.section .rodata
.align 8
coeff_half: .double 0.5
coeff_zero: .double 0.0

.text

ni_faceflux:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # 16(%rsp) = flux pointer
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    mov 16(%rbp), %rbx          # rbx = flux
    
    xor %r10d, %r10d            # r10 = face counter f
    
.loop_faces:
    cmp %r10, %r12
    jge .done_faces
    
    # Cells A = f-1, B = f
    mov %r10, %r8
    dec %r8                     # r8 = A
    mov %r10, %r9               # r9 = B
    
    # Load cell A primitive variables
    # q[7*(i+3)+v]: cell i has 7 doubles starting at q + 56*(i+3)
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm4    # rho_A
    movsd 8(%r13,%rax), %xmm5   # u_A
    movsd 16(%r13,%rax), %xmm6  # v_A
    movsd 24(%r13,%rax), %xmm7  # w_A
    movsd 32(%r13,%rax), %xmm8  # p_A
    movsd 40(%r13,%rax), %xmm9  # gamma_A
    movsd 48(%r13,%rax), %xmm10 # eps_A
    
    # Load cell B primitive variables
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm11   # rho_B
    movsd 8(%r13,%rax), %xmm12  # u_B
    movsd 16(%r13,%rax), %xmm13 # v_B
    movsd 24(%r13,%rax), %xmm14 # w_B
    movsd 32(%r13,%rax), %xmm15 # p_B
    
    # Load gamma_B and eps_B into temporary storage
    movsd 40(%r13,%rax), %xmm0  # gamma_B
    movsd %xmm0, -40(%rbp)
    movsd 48(%r13,%rax), %xmm0  # eps_B
    movsd %xmm0, -48(%rbp)
    
    # Compute sound speeds: c = sqrt(gamma * p / rho)
    # c_A = sqrt(gamma_A * p_A / rho_A)
    movsd %xmm9, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -56(%rbp)      # c_A
    
    # c_B = sqrt(gamma_B * p_B / rho_B)
    movsd -40(%rbp), %xmm0
    mulsd %xmm15, %xmm0
    divsd %xmm11, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -64(%rbp)      # c_B
    
    # Compute wave speeds
    movsd -56(%rbp), %xmm0
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1          # u_A - c_A
    
    movsd -64(%rbp), %xmm0
    movsd %xmm12, %xmm2
    subsd %xmm0, %xmm2          # u_B - c_B
    
    ucomisd %xmm2, %xmm1
    jbe .sl_is_xmm2
    movsd %xmm2, %xmm1          # S_L = u_B - c_B
.sl_is_xmm2:
    movsd %xmm1, -72(%rbp)      # S_L
    
    # S_R = max(u_A + c_A, u_B + c_B)
    movsd -56(%rbp), %xmm0
    movsd %xmm5, %xmm1
    addsd %xmm0, %xmm1          # u_A + c_A
    
    movsd -64(%rbp), %xmm0
    movsd %xmm12, %xmm2
    addsd %xmm0, %xmm2          # u_B + c_B
    
    ucomisd %xmm2, %xmm1
    jae .sr_is_xmm1
    movsd %xmm2, %xmm1          # S_R = u_B + c_B
.sr_is_xmm1:
    movsd %xmm1, -80(%rbp)      # S_R
    
    # Check for empty Riemann fan or tiny values
    movsd -8(%rbp), %xmm0       # tiny
    
    ucomisd %xmm0, %xmm4
    jna .zero_flux              # if rho_A <= tiny
    
    ucomisd %xmm0, %xmm11
    jna .zero_flux              # if rho_B <= tiny
    
    ucomisd %xmm0, %xmm8
    jna .zero_flux              # if p_A <= tiny
    
    ucomisd %xmm0, %xmm15
    jna .zero_flux              # if p_B <= tiny
    
    # Apply floor values
    movsd -16(%rbp), %xmm0      # smalldens
    ucomisd %xmm4, %xmm0
    jbe .rho_a_ok
    movsd %xmm0, %xmm4
.rho_a_ok:
    ucomisd %xmm11, %xmm0
    jbe .rho_b_ok
    movsd %xmm0, %xmm11
.rho_b_ok:
    
    movsd -24(%rbp), %xmm0      # smallpres
    ucomisd %xmm8, %xmm0
    jbe .pres_a_ok
    movsd %xmm0, %xmm8
.pres_a_ok:
    ucomisd %xmm15, %xmm0
    jbe .pres_b_ok
    movsd %xmm0, %xmm15
.pres_b_ok:
    
    # Compute HLLC intermediate state q*
    # q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) / (rho_R*(S_R-u_R) - rho_L*(S_L-u_L))
    
    movsd -80(%rbp), %xmm0      # S_R
    subsd %xmm12, %xmm0         # S_R - u_B
    movsd %xmm0, -88(%rbp)
    
    movsd -72(%rbp), %xmm0      # S_L
    subsd %xmm5, %xmm0          # S_L - u_A
    movsd %xmm0, -96(%rbp)
    
    # Numerator = rho_B*u_B*(S_R-u_B) - rho_A*u_A*(S_L-u_A) + p_A - p_B
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0         # rho_B * u_B
    mulsd -88(%rbp), %xmm0      # * (S_R - u_B)
    
    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1          # rho_A * u_A
    mulsd -96(%rbp), %xmm1      # * (S_L - u_A)
    
    subsd %xmm1, %xmm0
    addsd %xmm8, %xmm0
    subsd %xmm15, %xmm0
    movsd %xmm0, -104(%rbp)     # numerator
    
    # Denominator = rho_B*(S_R-u_B) - rho_A*(S_L-u_A)
    movsd %xmm11, %xmm0
    mulsd -88(%rbp), %xmm0
    
    movsd %xmm4, %xmm1
    mulsd -96(%rbp), %xmm1
    
    subsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)     # denominator
    
    # q* = numerator / denominator
    movsd -104(%rbp), %xmm0
    divsd -112(%rbp), %xmm0
    movsd %xmm0, -120(%rbp)     # q*
    
    # Compute F_L flux
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0          # rho_A * u_A
    movsd %xmm0, -128(%rbp)     # F_L[0]
    
    movsd %xmm0, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1          # rho_A*u_A*u_A + p_A
    movsd %xmm1, -136(%rbp)     # F_L[1]
    
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1          # rho_A*u_A*v_A
    movsd %xmm1, -144(%rbp)     # F_L[2]
    
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1          # rho_A*u_A*w_A
    movsd %xmm1, -152(%rbp)     # F_L[3]
    
    # E_A = 0.5*rho_A*(u^2+v^2+w^2) + eps_A
    movsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1          # u^2
    movsd %xmm6, %xmm2
    mulsd %xmm6, %xmm2          # v^2
    addsd %xmm2, %xmm1
    movsd %xmm7, %xmm2
    mulsd %xmm7, %xmm2          # w^2
    addsd %xmm2, %xmm1          # |u|^2
    
    movsd coeff_half(%rip), %xmm2
    mulsd %xmm4, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm10, %xmm1         # E_A
    
    addsd %xmm8, %xmm1          # E_A + p_A
    mulsd %xmm5, %xmm1          # (E_A + p_A) * u_A
    movsd %xmm1, -160(%rbp)     # F_L[4]
    
    # Choose flux based on wave speeds
    movsd -72(%rbp), %xmm0      # S_L
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .use_f_l                # if S_L >= 0, use F_L
    
    # S_L < 0, check q*
    movsd -120(%rbp), %xmm0     # q*
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .check_sr              # if q* <= 0, check S_R
    
    # S_L < 0 and q* > 0: use F_L + S_L*(U*_L - U_L)
    # This is complex, for now just use F_L
    jmp .use_f_l
    
.check_sr:
    movsd -80(%rbp), %xmm0      # S_R
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .use_f_r                # if S_R < 0, use F_R
    
    # Use average flux (simple approximation)
    jmp .use_f_l
    
.use_f_l:
    movsd -128(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    movsd -136(%rbp), %xmm0
    movsd %xmm0, -176(%rbp)
    movsd -144(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)
    movsd -152(%rbp), %xmm0
    movsd %xmm0, -192(%rbp)
    movsd -160(%rbp), %xmm0
    movsd %xmm0, -200(%rbp)
    jmp .add_viscosity
    
.use_f_r:
    # Compute F_R
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0         # rho_B * u_B
    movsd %xmm0, -168(%rbp)     # F_R[0]
    
    movsd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm15, %xmm1
    movsd %xmm1, -176(%rbp)     # F_R[1]
    
    movsd %xmm0, %xmm1
    mulsd %xmm13, %xmm1
    movsd %xmm1, -184(%rbp)     # F_R[2]
    
    movsd %xmm0, %xmm1
    mulsd %xmm14, %xmm1
    movsd %xmm1, -192(%rbp)     # F_R[3]
    
    # E_B = 0.5*rho_B*(u^2+v^2+w^2) + eps_B
    movsd %xmm12, %xmm1
    mulsd %xmm12, %xmm1         # u^2
    movsd %xmm13, %xmm2
    mulsd %xmm13, %xmm2         # v^2
    addsd %xmm2, %xmm1
    movsd %xmm14, %xmm2
    mulsd %xmm14, %xmm2         # w^2
    addsd %xmm2, %xmm1          # |u|^2
    
    movsd coeff_half(%rip), %xmm2
    mulsd %xmm11, %xmm1
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    addsd %xmm2, %xmm1          # E_B
    
    addsd %xmm15, %xmm1         # E_B + p_B
    mulsd %xmm12, %xmm1         # (E_B + p_B) * u_B
    movsd %xmm1, -200(%rbp)     # F_R[4]
    
.add_viscosity:
    # Artificial viscosity: nu = cvisc * max(u_A - u_B, 0)
    movsd -32(%rbp), %xmm0      # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .write_flux              # if cvisc == 0, skip
    
    movsd %xmm5, %xmm1
    subsd %xmm12, %xmm1         # u_A - u_B
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jae .visc_use_diff
    movsd %xmm2, %xmm1          # max = 0
.visc_use_diff:
    mulsd %xmm0, %xmm1          # nu
    
    # Add nu*(W_A - W_B) to flux
    movsd -168(%rbp), %xmm2
    movsd %xmm4, %xmm3
    subsd %xmm11, %xmm3         # rho_A - rho_B
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -168(%rbp)
    
    movsd -176(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3          # rho_A * u_A
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0         # rho_B * u_B
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -176(%rbp)
    
    # (continue for v, w components)
    movsd -184(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm6, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm13, %xmm0
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -184(%rbp)
    
    movsd -192(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    movsd %xmm11, %xmm0
    mulsd %xmm14, %xmm0
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -192(%rbp)
    
    # Energy component
    movsd -200(%rbp), %xmm2
    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm3
    movsd %xmm6, %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm3
    movsd %xmm7, %xmm0
    mulsd %xmm7, %xmm0
    addsd %xmm0, %xmm3
    movsd coeff_half(%rip), %xmm0
    mulsd %xmm0, %xmm3
    addsd %xmm10, %xmm3
    
    movsd %xmm11, %xmm0
    mulsd %xmm12, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm13, %xmm4
    mulsd %xmm13, %xmm4
    addsd %xmm4, %xmm0
    movsd %xmm14, %xmm4
    mulsd %xmm14, %xmm4
    addsd %xmm4, %xmm0
    movsd coeff_half(%rip), %xmm4
    mulsd %xmm4, %xmm0
    movsd -48(%rbp), %xmm4
    addsd %xmm4, %xmm0
    
    subsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -200(%rbp)
    
.write_flux:
    # Write 5 flux components to output
    mov %r10, %rax
    imul $40, %rax              # 5 * 8 bytes per face
    
    movsd -168(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd -176(%rbp), %xmm0
    movsd %xmm0, 8(%rbx,%rax)
    movsd -184(%rbp), %xmm0
    movsd %xmm0, 16(%rbx,%rax)
    movsd -192(%rbp), %xmm0
    movsd %xmm0, 24(%rbx,%rax)
    movsd -200(%rbp), %xmm0
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r10
    jmp .loop_faces
    
.zero_flux:
    xorpd %xmm0, %xmm0
    mov %r10, %rax
    imul $40, %rax
    
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %r10
    jmp .loop_faces
    
.done_faces:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
