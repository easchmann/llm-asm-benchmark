.section .text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    # Save callee-saved registers
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)
    
    # Save parameters in callee-saved regs
    movq %rdi, %r12            # r12 = n
    movq %rsi, %r13            # r13 = qm
    movq %rdx, %r14            # r14 = qp
    movq %rcx, %r15            # r15 = shock
    movq %r8, %r10             # r10 = hybrid
    movq %r9, %r11             # r11 = flux (FIXED: was reading from wrong place)
    movsd %xmm0, -48(%rbp)     # tiny saved
    
    xorq %rbx, %rbx            # rbx = face counter f
    
.face_loop:
    cmpq %r12, %rbx
    jge .done
    
    # Calculate base offsets
    movq %rbx, %rax
    imulq $56, %rax            # 7 cells * 8 bytes
    
    # Load L state from qp[7*f + v]
    movsd (%r14, %rax), %xmm0      # rho_L
    movsd 8(%r14, %rax), %xmm1     # u_L
    movsd 16(%r14, %rax), %xmm2    # v_L
    movsd 24(%r14, %rax), %xmm3    # w_L
    movsd 32(%r14, %rax), %xmm4    # p_L
    movsd 40(%r14, %rax), %xmm5    # gamma_L
    movsd 48(%r14, %rax), %xmm6    # eps_L
    
    # Store L state to stack
    movsd %xmm0, (%rsp)            # rho_L
    movsd %xmm1, 8(%rsp)           # u_L
    movsd %xmm2, 16(%rsp)          # v_L
    movsd %xmm3, 24(%rsp)          # w_L
    movsd %xmm4, 32(%rsp)          # p_L
    movsd %xmm5, 40(%rsp)          # gamma_L
    movsd %xmm6, 48(%rsp)          # eps_L
    
    # Load R state from qm[7*(f+1) + v]
    movq %rbx, %rax
    incq %rax
    imulq $56, %rax
    
    movsd (%r13, %rax), %xmm7      # rho_R
    movsd 8(%r13, %rax), %xmm8     # u_R
    movsd 16(%r13, %rax), %xmm9    # v_R
    movsd 24(%r13, %rax), %xmm10   # w_R
    movsd 32(%r13, %rax), %xmm11   # p_R
    movsd 40(%r13, %rax), %xmm12   # gamma_R
    movsd 48(%r13, %rax), %xmm13   # eps_R
    
    # Store R state to stack
    movsd %xmm7, 56(%rsp)          # rho_R
    movsd %xmm8, 64(%rsp)          # u_R
    movsd %xmm9, 72(%rsp)          # v_R
    movsd %xmm10, 80(%rsp)         # w_R
    movsd %xmm11, 88(%rsp)         # p_R
    movsd %xmm12, 96(%rsp)         # gamma_R
    movsd %xmm13, 104(%rsp)        # eps_R
    
    # Check danger zone: 0 < rho < tiny or 0 < p < tiny
    xorpd %xmm14, %xmm14
    movsd -48(%rbp), %xmm15        # tiny
    
    # Check rho_L
    comisd %xmm14, %xmm0
    jbe .set_flux_zero
    comisd %xmm15, %xmm0
    jb .set_flux_zero
    
    # Check p_L
    comisd %xmm14, %xmm4
    jbe .set_flux_zero
    comisd %xmm15, %xmm4
    jb .set_flux_zero
    
    # Check rho_R
    comisd %xmm14, %xmm7
    jbe .set_flux_zero
    comisd %xmm15, %xmm7
    jb .set_flux_zero
    
    # Check p_R
    comisd %xmm14, %xmm11
    jbe .set_flux_zero
    comisd %xmm15, %xmm11
    jb .set_flux_zero
    
    # Calculate c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 40(%rsp), %xmm0          # gamma_L
    mulsd 32(%rsp), %xmm0          # * p_L
    divsd (%rsp), %xmm0            # / rho_L
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)         # c_L
    
    # Calculate c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 96(%rsp), %xmm1          # gamma_R
    mulsd 88(%rsp), %xmm1          # * p_R
    divsd 56(%rsp), %xmm1          # / rho_R
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 120(%rsp)         # c_R
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm2           # u_L
    subsd 112(%rsp), %xmm2         # - c_L
    movsd 64(%rsp), %xmm3          # u_R
    subsd 120(%rsp), %xmm3         # - c_R
    comisd %xmm3, %xmm2
    jle .sl_is_min
    movsd %xmm3, %xmm2
.sl_is_min:
    movsd %xmm2, 128(%rsp)         # S_L
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm2           # u_L
    addsd 112(%rsp), %xmm2         # + c_L
    movsd 64(%rsp), %xmm3          # u_R
    addsd 120(%rsp), %xmm3         # + c_R
    comisd %xmm2, %xmm3
    jle .sr_is_max
    movsd %xmm3, %xmm2
.sr_is_max:
    movsd %xmm2, 136(%rsp)         # S_R
    
    # Calculate E_L = 0.5*rho_L*|u_L|^2 + eps_L
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0             # u_L^2
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1             # v_L^2
    addsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0             # w_L^2
    addsd %xmm1, %xmm0             # u_L^2+v_L^2+w_L^2
    mulsd (%rsp), %xmm0            # rho_L * (...)
    movabsq $0x3fe0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0             # 0.5 * rho_L * (...)
    addsd 48(%rsp), %xmm0          # + eps_L
    movsd %xmm0, 144(%rsp)         # E_L
    
    # Calculate E_R = 0.5*rho_R*|u_R|^2 + eps_R
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0             # u_R^2
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1             # v_R^2
    addsd %xmm0, %xmm1
    movsd 80(%rsp), %xmm0
    mulsd %xmm0, %xmm0             # w_R^2
    addsd %xmm1, %xmm0             # u_R^2+v_R^2+w_R^2
    mulsd 56(%rsp), %xmm0          # rho_R * (...)
    movabsq $0x3fe0000000000000, %rax
    movq %rax, %xmm1
    mulsd %xmm1, %xmm0             # 0.5 * rho_R * (...)
    addsd 104(%rsp), %xmm0         # + eps_R
    movsd %xmm0, 152(%rsp)         # E_R
    
    # Calculate F_L[0] = rho_L*u_L
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    # Calculate F_L[1] = rho_L*u_L*u_L + p_L
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    # Calculate F_L[2] = rho_L*u_L*v_L
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    # Calculate F_L[3] = rho_L*u_L*w_L
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    # Calculate F_L[4] = (E_L + p_L)*u_L
    movsd 144(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    # Calculate F_R[0] = rho_R*u_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    # Calculate F_R[1] = rho_R*u_R*u_R + p_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    # Calculate F_R[2] = rho_R*u_R*v_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    # Calculate F_R[3] = rho_R*u_R*w_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    
    # Calculate F_R[4] = (E_R + p_R)*u_R
    movsd 152(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    # Check if S_L > 0
    movsd 128(%rsp), %xmm0         # S_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .use_fl
    
    # Check if S_R < 0
    movsd 136(%rsp), %xmm0         # S_R
    comisd %xmm1, %xmm0
    jl .use_fr
    
    # Intermediate case: S_L <= 0 and S_R >= 0
    cmpq $0, %r10
    je .use_hllc
    
    # Check shock flags
    movq %rbx, %rax
    movq (%r15, %rax, 8), %rax
    cmpq $0, %rax
    jne .use_hlle
    
    movq %rbx, %rax
    incq %rax
    movq (%r15, %rax, 8), %rax
    cmpq $0, %rax
    jne .use_hlle
    
    jmp .use_hllc
    
.use_fl:
    # F_L is the flux
    movq %rbx, %rax
    imulq $40, %rax
    movsd 160(%rsp), %xmm0
    movsd %xmm0, (%r11, %rax)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 8(%r11, %rax)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 16(%r11, %rax)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%r11, %rax)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%r11, %rax)
    jmp .next_face
    
.use_fr:
    # F_R is the flux
    movq %rbx, %rax
    imulq $40, %rax
    movsd 200(%rsp), %xmm0
    movsd %xmm0, (%r11, %rax)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r11, %rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r11, %rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r11, %rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r11, %rax)
    jmp .next_face
    
.use_hllc:
    # Compute HLLC flux
    # q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    
    movsd 64(%rsp), %xmm0          # u_R
    movsd 56(%rsp), %xmm1          # rho_R
    movsd 136(%rsp), %xmm2         # S_R
    subsd %xmm0, %xmm2             # S_R - u_R
    movsd %xmm2, 248(%rsp)         # N_R
    
    movsd 8(%rsp), %xmm0           # u_L
    movsd (%rsp), %xmm1            # rho_L
    movsd 128(%rsp), %xmm2         # S_L
    subsd %xmm0, %xmm2             # S_L - u_L
    movsd %xmm2, 256(%rsp)         # N_L
    
    # Numerator = rho_R u_R N_R - rho_L u_L N_L + p_L - p_R
    movsd 56(%rsp), %xmm0          # rho_R
    mulsd 64(%rsp), %xmm0          # rho_R * u_R
    mulsd 248(%rsp), %xmm0         # rho_R * u_R * N_R
    
    movsd (%rsp), %xmm1            # rho_L
    mulsd 8(%rsp), %xmm1           # rho_L * u_L
    mulsd 256(%rsp), %xmm1         # rho_L * u_L * N_L
    
    subsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1          # p_L
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1          # p_R
    subsd %xmm1, %xmm0
    movsd %xmm0, 264(%rsp)
    
    # Denominator = rho_R N_R - rho_L N_L
    movsd 56(%rsp), %xmm0          # rho_R
    mulsd 248(%rsp), %xmm0         # rho_R * N_R
    
    movsd (%rsp), %xmm1            # rho_L
    mulsd 256(%rsp), %xmm1         # rho_L * N_L
    
    subsd %xmm1, %xmm0
    movsd %xmm0, 272(%rsp)
    
    # q* = numerator / denominator
    movsd 264(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)         # q*
    
    # Check q* to decide which state
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_right_state
    
.hllc_left_state:
    # Use left state: F = F_L + S_L (U*_L - U_L)
    # p* = rho_L N_L (q* - u_L) + p_L
    movsd (%rsp), %xmm0            # rho_L
    mulsd 256(%rsp), %xmm0         # rho_L * N_L
    movsd 280(%rsp), %xmm1         # q*
    subsd 8(%rsp), %xmm1           # q* - u_L
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)         # p*
    
    # D_L = S_L - q*
    movsd 128(%rsp), %xmm0         # S_L
    subsd 280(%rsp), %xmm0         # S_L - q*
    movsd %xmm0, 296(%rsp)         # D_L
    
    # U*_L[0] = rho_L * N_L / D_L
    movsd (%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    
    # U*_L[1] = U*_L[0] * q*
    movsd %xmm0, %xmm1
    mulsd 280(%rsp), %xmm1
    movsd %xmm1, 312(%rsp)
    
    # U*_L[2] = rho_L * v_L * N_L / D_L
    movsd (%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    
    # U*_L[3] = rho_L * w_L * N_L / D_L
    movsd (%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    
    # U*_L[4] = (E_L * N_L + p* * q* - p_L * u_L) / D_L
    movsd 144(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    mulsd 280(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    
    # Write flux = F_L + S_L * (U*_L - U_L)
    movq %rbx, %rax
    imulq $40, %rax
    
    movsd 160(%rsp), %xmm0
    movsd 304(%rsp), %xmm1
    subsd (%rsp), %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11, %rax)
    
    movsd 168(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r11, %rax)
    
    movsd 176(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r11, %rax)
    
    movsd 184(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r11, %rax)
    
    movsd 192(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r11, %rax)
    
    jmp .next_face
    
.hllc_right_state:
    # Use right state: F = F_R + S_R (U*_R - U_R)
    # p* = rho_L N_L (q* - u_L) + p_L
    movsd (%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)         # p*
    
    # D_R = S_R - q*
    movsd 136(%rsp), %xmm0
    subsd 280(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)         # D_R
    
    # U*_R[0] = rho_R * N_R / D_R
    movsd 56(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    
    # U*_R[1] = U*_R[0] * q*
    movsd %xmm0, %xmm1
    mulsd 280(%rsp), %xmm1
    movsd %xmm1, 312(%rsp)
    
    # U*_R[2] = rho_R * v_R * N_R / D_R
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    
    # U*_R[3] = rho_R * w_R * N_R / D_R
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    
    # U*_R[4] = (E_R * N_R + p* * q* - p_R * u_R) / D_R
    movsd 152(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    mulsd 280(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 296(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    
    # Write flux = F_R + S_R * (U*_R - U_R)
    movq %rbx, %rax
    imulq $40, %rax
    
    movsd 200(%rsp), %xmm0
    movsd 304(%rsp), %xmm1
    subsd 56(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11, %rax)
    
    movsd 208(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r11, %rax)
    
    movsd 216(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r11, %rax)
    
    movsd 224(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r11, %rax)
    
    movsd 232(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r11, %rax)
    
    jmp .next_face
    
.use_hlle:
    # F_HLLE = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R - S_L)
    movq %rbx, %rax
    imulq $40, %rax
    
    # S_R - S_L
    movsd 136(%rsp), %xmm0
    subsd 128(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    
    # S_R * S_L
    movsd 136(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    
    # Component 0:
    movsd 136(%rsp), %xmm0
    mulsd 160(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 200(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    subsd (%rsp), %xmm1
    mulsd 296(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, (%r11, %rax)
    
    # Component 1:
    movsd 136(%rsp), %xmm0
    mulsd 168(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 208(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 296(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 8(%r11, %rax)
    
    # Component 2:
    movsd 136(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 216(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 296(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 16(%r11, %rax)
    
    # Component 3:
    movsd 136(%rsp), %xmm0
    mulsd 184(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 224(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 296(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 24(%r11, %rax)
    
    # Component 4:
    movsd 136(%rsp), %xmm0
    mulsd 192(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 232(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    subsd 144(%rsp), %xmm1
    mulsd 296(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 32(%r11, %rax)
    
    jmp .next_face
    
.set_flux_zero:
    movq %rbx, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11, %rax)
    movsd %xmm0, 8(%r11, %rax)
    movsd %xmm0, 16(%r11, %rax)
    movsd %xmm0, 24(%r11, %rax)
    movsd %xmm0, 32(%r11, %rax)
    
.next_face:
    incq %rbx
    jmp .face_loop
    
.done:
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15
    movq %rbp, %rsp
    popq %rbp
    ret
