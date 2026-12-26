.rodata
.align 8
const_half: .double 0.5

.text
.globl spark_riemann
.align 16
spark_riemann:
    # Arguments:
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, xmm0 = tiny, [rsp+8] = flux
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $512, %rsp
    
    movq 16(%rbp), %r9       # flux pointer
    movsd %xmm0, (%rsp)      # tiny
    movq %r8, 8(%rsp)        # hybrid
    
    xorl %r10d, %r10d        # face counter
    
.face_loop:
    cmpl %edi, %r10d
    jge .faces_done
    
    movl %r10d, %eax
    imull $56, %eax          # offset = f * 56
    
    leaq (%rdx,%rax), %r11   # r11 = qp + offset
    leaq 56(%rsi,%rax), %r12 # r12 = qm + offset + 56
    
    # Load L state
    movsd (%r11), %xmm1      # rho_L
    movsd 8(%r11), %xmm2     # u_L
    movsd 16(%r11), %xmm3    # v_L
    movsd 24(%r11), %xmm4    # w_L
    movsd 32(%r11), %xmm5    # p_L
    movsd 40(%r11), %xmm6    # gamma_L
    movsd 48(%r11), %xmm7    # eps_L
    
    # Load R state
    movsd (%r12), %xmm8      # rho_R
    movsd 8(%r12), %xmm9     # u_R
    movsd 16(%r12), %xmm10   # v_R
    movsd 24(%r12), %xmm11   # w_R
    movsd 32(%r12), %xmm12   # p_R
    movsd 40(%r12), %xmm13   # gamma_R
    movsd 48(%r12), %xmm14   # eps_R
    
    # Save states
    movsd %xmm1, 16(%rsp)
    movsd %xmm2, 24(%rsp)
    movsd %xmm3, 32(%rsp)
    movsd %xmm4, 40(%rsp)
    movsd %xmm5, 48(%rsp)
    movsd %xmm6, 56(%rsp)
    movsd %xmm7, 64(%rsp)
    movsd %xmm8, 72(%rsp)
    movsd %xmm9, 80(%rsp)
    movsd %xmm10, 88(%rsp)
    movsd %xmm11, 96(%rsp)
    movsd %xmm12, 104(%rsp)
    movsd %xmm13, 112(%rsp)
    movsd %xmm14, 120(%rsp)
    
    # Check tiny condition
    movsd (%rsp), %xmm0      # tiny
    xorpd %xmm15, %xmm15     # zero
    movl $0, %r13d
    
    ucomisd %xmm15, %xmm1
    jle .check_pL
    ucomisd %xmm0, %xmm1
    jge .check_pL
    movl $1, %r13d
.check_pL:
    ucomisd %xmm15, %xmm5
    jle .check_rhoR
    ucomisd %xmm0, %xmm5
    jge .check_rhoR
    movl $1, %r13d
.check_rhoR:
    ucomisd %xmm15, %xmm8
    jle .check_pR
    ucomisd %xmm0, %xmm8
    jge .check_pR
    movl $1, %r13d
.check_pR:
    ucomisd %xmm15, %xmm12
    jle .tiny_check_done
    ucomisd %xmm0, %xmm12
    jge .tiny_check_done
    movl $1, %r13d
.tiny_check_done:
    testl %r13d, %r13d
    jnz .zero_flux
    
    # Compute c_L = sqrt(gamma_L * p_L / rho_L)
    movsd 56(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    divsd 16(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)
    
    # Compute c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 112(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    divsd 72(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 136(%rsp)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd 24(%rsp), %xmm0
    subsd 128(%rsp), %xmm0
    movsd 80(%rsp), %xmm1
    subsd 136(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 144(%rsp)
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd 24(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    movsd 80(%rsp), %xmm1
    addsd 136(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)
    
    # Check HLLE vs HLLC
    movq 8(%rsp), %rax
    testq %rax, %rax
    jz .use_hllc
    
    movq %r10, %rax
    movl (%rcx,%rax,8), %eax
    movl 8(%rcx,%r10,8), %ebx
    orl %ebx, %eax
    testl %eax, %eax
    jz .use_hllc
    
    # Compute HLLE
    jmp .compute_hlle
    
.use_hllc:
    # Compute E_L and E_R
    movsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 16(%rsp), %xmm0
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd 64(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)   # E_L
    
    movsd 80(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 72(%rsp), %xmm0
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd 120(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)   # E_R
    
    # Compute F_L
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 16(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    movsd 160(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    # Compute F_R
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd 80(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 72(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    
    movsd 168(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    
    # Compute q*
    movsd 72(%rsp), %xmm0
    movsd 80(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    
    movsd 16(%rsp), %xmm1
    movsd 24(%rsp), %xmm2
    movsd 144(%rsp), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm1
    
    subsd %xmm1, %xmm0
    movsd 48(%rsp), %xmm1
    subsd 104(%rsp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd 72(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    subsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 16(%rsp), %xmm2
    movsd 144(%rsp), %xmm3
    subsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 256(%rsp)   # q*
    
    # Choose HLLC flux
    movsd 144(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jge .hllc_left
    
    movsd 256(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jge .hllc_mid_left
    
    movsd 152(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jge .hllc_mid_right
    
    # Use F_R
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    jmp .store_computed
    
.hllc_left:
    # Use F_L - already in place
    jmp .store_computed
    
.hllc_mid_left:
    # F_L + S_L(U*_L - U_L)
    # Compute N_L = S_L - u_L
    movsd 144(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    
    # Compute D_L = S_L - q*
    movsd 144(%rsp), %xmm0
    subsd 256(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    
    # Compute p*
    movsd 16(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    movsd 256(%rsp), %xmm1
    subsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    
    # Compute U*_L components
    # rho*
    movsd 16(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    
    # rho*q* (for momentum x)
    movsd 288(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    
    # rho*v*N/D
    movsd 16(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    
    # rho*w*N/D
    movsd 16(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    
    # E*
    movsd 160(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd 256(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 48(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    
    # Compute adjustment: S_L (U*_L - U_L)
    movsd 144(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 176(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 144(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 184(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 144(%rsp), %xmm0
    movsd 304(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 32(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 192(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 144(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 40(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 200(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    movsd 144(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    subsd 160(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 208(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    jmp .store_computed
    
.hllc_mid_right:
    # F_R + S_R(U*_R - U_R)
    # Compute N_R = S_R - u_R
    movsd 152(%rsp), %xmm0
    subsd 80(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    
    # Compute D_R = S_R - q*
    movsd 152(%rsp), %xmm0
    subsd 256(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    
    # Compute p*
    movsd 16(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    subsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 256(%rsp), %xmm1
    subsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    
    # Compute U*_R components
    # rho*
    movsd 72(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    
    # rho*q* (for momentum x)
    movsd 288(%rsp), %xmm0
    mulsd 256(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    
    # rho*v*N/D
    movsd 72(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    
    # rho*w*N/D
    movsd 72(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    
    # E*
    movsd 168(%rsp), %xmm0
    mulsd 264(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd 256(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 272(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    
    # Compute adjustment: S_R (U*_R - U_R)
    movsd 152(%rsp), %xmm0
    movsd 288(%rsp), %xmm1
    subsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 216(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 152(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 224(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 152(%rsp), %xmm0
    movsd 304(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 88(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 232(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 152(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 96(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 240(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    movsd 152(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    subsd 168(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 248(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    jmp .store_computed
    
.compute_hlle:
    # Compute E_L and E_R
    movsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 16(%rsp), %xmm0
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd 64(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    movsd 80(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 72(%rsp), %xmm0
    movsd const_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd 120(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    # Compute U_L and U_R
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)  # U_L[0] = rho_L
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)  # U_L[1] = rho_L*u_L
    movsd 16(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)  # U_L[2] = rho_L*v_L
    movsd 16(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)  # U_L[3] = rho_L*w_L
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)  # U_L[4] = E_L
    
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)  # U_R[0] = rho_R
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)  # U_R[1] = rho_R*u_R
    movsd 72(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)  # U_R[2] = rho_R*v_R
    movsd 72(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)  # U_R[3] = rho_R*w_R
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)  # U_R[4] = E_R
    
    # Compute F_L
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 16(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    movsd 160(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    # Compute F_R
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd 80(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    mulsd 72(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 72(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    
    movsd 168(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    
    # Check HLLE conditions
    movsd 144(%rsp), %xmm0  # S_L
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jg .hlle_use_left
    
    movsd 152(%rsp), %xmm0  # S_R
    ucomisd %xmm1, %xmm0
    jl .hlle_use_right
    
    # Middle case: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd 152(%rsp), %xmm0  # S_R
    movsd 144(%rsp), %xmm1  # S_L
    subsd %xmm1, %xmm0      # S_R - S_L
    movsd %xmm0, 264(%rsp)  # denominator
    
    # Component 0
    movsd 152(%rsp), %xmm0
    mulsd 176(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 216(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    movsd 368(%rsp), %xmm2
    subsd 328(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    # Component 1
    movsd 152(%rsp), %xmm0
    mulsd 184(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 224(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    movsd 376(%rsp), %xmm2
    subsd 336(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    # Component 2
    movsd 152(%rsp), %xmm0
    mulsd 192(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 232(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    movsd 384(%rsp), %xmm2
    subsd 344(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    # Component 3
    movsd 152(%rsp), %xmm0
    mulsd 200(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 240(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    movsd 392(%rsp), %xmm2
    subsd 352(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    # Component 4
    movsd 152(%rsp), %xmm0
    mulsd 208(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    mulsd 248(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    movsd 400(%rsp), %xmm2
    subsd 360(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    jmp .store_computed
    
.hlle_use_left:
    # Use F_L (already in place)
    jmp .store_computed
    
.hlle_use_right:
    # Use F_R
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    jmp .store_computed
    
.store_computed:
    movq %r9, %rax
    movl %r10d, %ebx
    imull $40, %ebx
    
    movsd 176(%rsp), %xmm0
    movsd %xmm0, (%rax,%rbx)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 8(%rax,%rbx)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 16(%rax,%rbx)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 24(%rax,%rbx)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 32(%rax,%rbx)
    
    jmp .next_face
    
.zero_flux:
    xorpd %xmm0, %xmm0
    movq %r9, %rax
    movl %r10d, %ebx
    imull $40, %ebx
    movsd %xmm0, (%rax,%rbx)
    movsd %xmm0, 8(%rax,%rbx)
    movsd %xmm0, 16(%rax,%rbx)
    movsd %xmm0, 24(%rax,%rbx)
    movsd %xmm0, 32(%rax,%rbx)
    
.next_face:
    addl $1, %r10d
    jmp .face_loop
    
.faces_done:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
