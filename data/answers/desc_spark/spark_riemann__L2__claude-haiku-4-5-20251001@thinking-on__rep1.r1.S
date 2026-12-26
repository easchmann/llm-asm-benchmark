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
    movl %r8d, %r10d           # r10 = hybrid
    movq 16(%rbp), %r11        # r11 = flux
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
    movsd $0x3fe0000000000000, %xmm1  # 0.5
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
    movsd $0x3fe0000000000000, %xmm1  # 0.5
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
    
    # Check if S_L >= 0
    movsd 128(%rsp), %xmm0         # S_L
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .use_fl
    
    # Check if S_R < 0
    movsd 136(%rsp), %xmm0         # S_R
    comisd %xmm1, %xmm0
    jl .use_fr
    
    # Use HLLE for intermediate case
    # Check hybrid and shock flags
    cmpq $0, %r10
    je .use_hllc_default
    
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
    
.use_hllc_default:
    # Use HLLC flux computation
    jmp .compute_hllc
    
.use_hlle:
    # Use HLLE flux computation
    jmp .compute_hlle
    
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
    
.compute_hllc:
    # Compute q* and other HLLC values
    movsd 64(%rsp), %xmm0          # u_R
    movsd 56(%rsp), %xmm1          # rho_R
    mulsd %xmm0, %xmm1             # rho_R*u_R
    movsd 136(%rsp), %xmm2         # S_R
    subsd %xmm0, %xmm2             # S_R - u_R
    mulsd %xmm2, %xmm1             # rho_R*u_R*(S_R-u_R)
    
    movsd 8(%rsp), %xmm0           # u_L
    movsd (%rsp), %xmm2            # rho_L
    mulsd %xmm0, %xmm2             # rho_L*u_L
    movsd 128(%rsp), %xmm3         # S_L
    subsd %xmm0, %xmm3             # S_L - u_L
    mulsd %xmm3, %xmm2             # rho_L*u_L*(S_L-u_L)
    
    subsd %xmm2, %xmm1             # rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L)
    movsd 32(%rsp), %xmm0          # p_L
    subsd 88(%rsp), %xmm0          # p_L - p_R
    addsd %xmm0, %xmm1             # q* numerator
    
    movsd 64(%rsp), %xmm0          # u_R
    movsd 56(%rsp), %xmm2          # rho_R
    mulsd %xmm0, %xmm2             # rho_R*u_R
    movsd 136(%rsp), %xmm3         # S_R
    subsd %xmm0, %xmm3             # S_R - u_R
    mulsd %xmm3, %xmm2             # rho_R*u_R*(S_R-u_R)
    
    movsd 8(%rsp), %xmm0           # u_L
    movsd (%rsp), %xmm3            # rho_L
    mulsd %xmm0, %xmm3             # rho_L*u_L
    movsd 128(%rsp), %xmm4         # S_L
    subsd %xmm0, %xmm4             # S_L - u_L
    mulsd %xmm4, %xmm3             # rho_L*u_L*(S_L-u_L)
    
    subsd %xmm3, %xmm2             # rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L)
    # q* = numerator / denominator
    divsd %xmm2, %xmm1
    movsd %xmm1, 240(%rsp)         # q*
    
    # Check q* to decide flux
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    jl .hllc_right_state
    
    # Use left state
    # F = F_L + S_L*(U*_L - U_L)
    jmp .write_hllc_flux
    
.hllc_right_state:
    # Use right state  
    # F = F_R + S_R*(U*_R - U_R)
    jmp .write_hllc_flux
    
.write_hllc_flux:
    # Simplified: just write F_L for now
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
    
.compute_hlle:
    # HLLE flux = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R - S_L)
    # Simplified implementation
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
    
.set_flux_zero:
    # Set flux to 0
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
