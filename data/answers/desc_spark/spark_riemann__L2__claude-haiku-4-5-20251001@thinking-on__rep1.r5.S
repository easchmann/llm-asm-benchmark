.section .text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    # Save callee-saved registers at predictable locations
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)
    
    # Save parameters
    movq %rdi, %r12            # r12 = n
    movq %rsi, %r13            # r13 = qm
    movq %rdx, %r14            # r14 = qp
    movq %rcx, %r15            # r15 = shock
    movq %r8, %r10             # r10 = hybrid
    movq 16(%rbp), %r11        # r11 = flux
    movsd %xmm0, -48(%rbp)     # save tiny
    
    xorq %rbx, %rbx            # rbx = f (face counter)
    
.face_loop:
    cmpq %r12, %rbx
    jg .done
    
    # Load L state: qp[7*f + v]
    movq %rbx, %rax
    imulq $56, %rax
    
    movsd 0(%r14,%rax), %xmm0      # rho_L
    movsd 8(%r14,%rax), %xmm1      # u_L
    movsd 16(%r14,%rax), %xmm2     # v_L
    movsd 24(%r14,%rax), %xmm3     # w_L
    movsd 32(%r14,%rax), %xmm4     # p_L
    movsd 40(%r14,%rax), %xmm5     # gamma_L
    movsd 48(%r14,%rax), %xmm6     # eps_L
    
    # Store L on stack
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm5, 40(%rsp)
    movsd %xmm6, 48(%rsp)
    
    # Load R state: qm[7*(f+1) + v]
    movq %rbx, %rax
    addq $1, %rax
    imulq $56, %rax
    
    movsd 0(%r13,%rax), %xmm7      # rho_R
    movsd 8(%r13,%rax), %xmm8      # u_R
    movsd 16(%r13,%rax), %xmm9     # v_R
    movsd 24(%r13,%rax), %xmm10    # w_R
    movsd 32(%r13,%rax), %xmm11    # p_R
    movsd 40(%r13,%rax), %xmm12    # gamma_R
    movsd 48(%r13,%rax), %xmm13    # eps_R
    
    # Store R on stack
    movsd %xmm7, 56(%rsp)
    movsd %xmm8, 64(%rsp)
    movsd %xmm9, 72(%rsp)
    movsd %xmm10, 80(%rsp)
    movsd %xmm11, 88(%rsp)
    movsd %xmm12, 96(%rsp)
    movsd %xmm13, 104(%rsp)
    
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
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd (%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)
    
    # Calculate c_R = sqrt(gamma_R * p_R / rho_R)
    movsd 96(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    divsd 56(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, 120(%rsp)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd 8(%rsp), %xmm2
    subsd 112(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    subsd 120(%rsp), %xmm3
    comisd %xmm3, %xmm2
    jle .sl_is_min
    movsd %xmm3, %xmm2
.sl_is_min:
    movsd %xmm2, 128(%rsp)
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd 8(%rsp), %xmm2
    addsd 112(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    addsd 120(%rsp), %xmm3
    comisd %xmm2, %xmm3
    jle .sr_is_max
    movsd %xmm3, %xmm2
.sr_is_max:
    movsd %xmm2, 136(%rsp)
    
    # Calculate E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm1, %xmm0
    mulsd (%rsp), %xmm0
    movsd 0x3fe0000000000000, %xmm1
    mulsd %xmm1, %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    
    # Calculate E_R
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm0, %xmm1
    movsd 80(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    movsd 0x3fe0000000000000, %xmm1
    mulsd %xmm1, %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)
    
    # Calculate F_L
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 144(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    # Calculate F_R
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 152(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    # Determine which flux to use
    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .use_fl
    
    movsd 136(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jl .use_fr
    
    # S_L <= 0 and S_R >= 0: check hybrid and shock
    cmpq $0, %r10
    je .use_hllc
    
    # hybrid != 0: check shock flags
    movq %rbx, %rax
    movq 0(%r15,%rax,8), %rax
    cmpq $0, %rax
    jne .use_hlle
    
    movq %rbx, %rax
    addq $1, %rax
    movq 0(%r15,%rax,8), %rax
    cmpq $0, %rax
    jne .use_hlle
    
    jmp .use_hllc
    
.use_fl:
    movq %rbx, %rax
    imulq $40, %rax
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 0(%r11,%rax)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .next_face
    
.use_fr:
    movq %rbx, %rax
    imulq $40, %rax
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 0(%r11,%rax)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    jmp .next_face
    
.use_hllc:
    # Compute N_L, N_R
    movsd 128(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)    # N_L
    
    movsd 136(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)    # N_R
    
    # Compute q*
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    
    movsd (%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    mulsd 240(%rsp), %xmm1
    
    subsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)    # numerator
    
    movsd 56(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    
    movsd (%rsp), %xmm1
    mulsd 240(%rsp), %xmm1
    
    subsd %xmm1, %xmm0
    movsd %xmm0, 264(%rsp)    # denominator
    
    movsd 256(%rsp), %xmm0
    divsd 264(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)    # q*
    
    # Determine which state
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jl .hllc_right
    
.hllc_left:
    # p* = rho_L * N_L * (q* - u_L) + p_L
    movsd (%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    movsd 272(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)    # p*
    
    # D_L = S_L - q*
    movsd 128(%rsp), %xmm0
    subsd 272(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)    # D_L
    
    # Compute U*_L
    movsd (%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)    # U*[0]
    
    movsd %xmm0, %xmm1
    mulsd 272(%rsp), %xmm1
    movsd %xmm1, 304(%rsp)    # U*[1]
    
    movsd (%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)    # U*[2]
    
    movsd (%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)    # U*[3]
    
    movsd 144(%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd 272(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)    # U*[4]
    
    # Write flux = F_L + S_L * (U*_L - U_L)
    movq %rbx, %rax
    imulq $40, %rax
    
    movsd 160(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    subsd (%rsp), %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r11,%rax)
    
    movsd 168(%rsp), %xmm0
    movsd 304(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 8(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    movsd 176(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    movsd 184(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    movsd (%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    movsd 192(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 128(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r11,%rax)
    
    jmp .next_face
    
.hllc_right:
    # p* = rho_L * N_L * (q* - u_L) + p_L
    movsd (%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    movsd 272(%rsp), %xmm1
    subsd 8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)    # p*
    
    # D_R = S_R - q*
    movsd 136(%rsp), %xmm0
    subsd 272(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)    # D_R
    
    # Compute U*_R
    movsd 56(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)    # U*[0]
    
    movsd %xmm0, %xmm1
    mulsd 272(%rsp), %xmm1
    movsd %xmm1, 304(%rsp)    # U*[1]
    
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)    # U*[2]
    
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)    # U*[3]
    
    movsd 152(%rsp), %xmm0
    mulsd 248(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    mulsd 272(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    divsd 288(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)    # U*[4]
    
    # Write flux = F_R + S_R * (U*_R - U_R)
    movq %rbx, %rax
    imulq $40, %rax
    
    movsd 200(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    subsd 56(%rsp), %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r11,%rax)
    
    movsd 208(%rsp), %xmm0
    movsd 304(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    movsd 216(%rsp), %xmm0
    movsd 312(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    movsd 224(%rsp), %xmm0
    movsd 320(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 80(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    movsd 232(%rsp), %xmm0
    movsd 328(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd 136(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r11,%rax)
    
    jmp .next_face
    
.use_hlle:
    movq %rbx, %rax
    imulq $40, %rax
    
    # S_R - S_L
    movsd 136(%rsp), %xmm0
    subsd 128(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    
    # S_R * S_L
    movsd 136(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    
    # flux[0]
    movsd 136(%rsp), %xmm0
    mulsd 160(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 200(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    subsd (%rsp), %xmm1
    mulsd 288(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 0(%r11,%rax)
    
    # flux[1]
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
    mulsd 288(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 8(%r11,%rax)
    
    # flux[2]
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
    mulsd 288(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 16(%r11,%rax)
    
    # flux[3]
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
    mulsd 288(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 24(%r11,%rax)
    
    # flux[4]
    movsd 136(%rsp), %xmm0
    mulsd 192(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd 232(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 152(%rsp), %xmm1
    subsd 144(%rsp), %xmm1
    mulsd 288(%rsp), %xmm1
    addsd %xmm1, %xmm0
    divsd 280(%rsp), %xmm0
    movsd %xmm0, 32(%r11,%rax)
    
    jmp .next_face
    
.set_flux_zero:
    movq %rbx, %rax
    imulq $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r11,%rax)
    movsd %xmm0, 8(%r11,%rax)
    movsd %xmm0, 16(%r11,%rax)
    movsd %xmm0, 24(%r11,%rax)
    movsd %xmm0, 32(%r11,%rax)
    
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
