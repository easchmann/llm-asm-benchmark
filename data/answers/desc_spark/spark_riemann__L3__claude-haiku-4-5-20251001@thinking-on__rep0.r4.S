.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    # Arguments (System V ABI):
    # rdi = n
    # rsi = qm
    # rdx = qp  
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    movsd %xmm0, -8(%rbp)  # Save tiny
    
    xorl %r10d, %r10d  # f = 0
    
.L_face_loop:
    cmpq %rdi, %r10
    jg .L_done
    
    # Load left state from qp[7*f] (right face of cell f-1)
    movq %r10, %r11
    imulq $56, %r11
    leaq (%rdx, %r11), %rax
    
    movsd (%rax), %xmm0
    movsd %xmm0, 64(%rsp)     # rho_L
    movsd 8(%rax), %xmm0
    movsd %xmm0, 72(%rsp)     # u_L
    movsd 16(%rax), %xmm0
    movsd %xmm0, 80(%rsp)     # v_L
    movsd 24(%rax), %xmm0
    movsd %xmm0, 88(%rsp)     # w_L
    movsd 32(%rax), %xmm0
    movsd %xmm0, 96(%rsp)     # p_L
    movsd 40(%rax), %xmm0
    movsd %xmm0, 104(%rsp)    # gamma_L
    movsd 48(%rax), %xmm0
    movsd %xmm0, 112(%rsp)    # e_L
    
    # Load right state from qm[7*(f+1)] (left face of cell f)
    movq %r10, %r11
    addq $1, %r11
    imulq $56, %r11
    leaq (%rsi, %r11), %rax
    
    movsd (%rax), %xmm0
    movsd %xmm0, 120(%rsp)    # rho_R
    movsd 8(%rax), %xmm0
    movsd %xmm0, 128(%rsp)    # u_R
    movsd 16(%rax), %xmm0
    movsd %xmm0, 136(%rsp)    # v_R
    movsd 24(%rax), %xmm0
    movsd %xmm0, 144(%rsp)    # w_R
    movsd 32(%rax), %xmm0
    movsd %xmm0, 152(%rsp)    # p_R
    movsd 40(%rax), %xmm0
    movsd %xmm0, 160(%rsp)    # gamma_R
    movsd 48(%rax), %xmm0
    movsd %xmm0, 168(%rsp)    # e_R
    
    # Check for tiny densities and pressures
    movsd -8(%rbp), %xmm7     # tiny
    xorpd %xmm8, %xmm8
    
    movsd 64(%rsp), %xmm0
    ucomisd %xmm8, %xmm0
    jbe .L_flux_zero
    ucomisd %xmm7, %xmm0
    jb .L_flux_zero
    
    movsd 96(%rsp), %xmm0
    ucomisd %xmm8, %xmm0
    jbe .L_flux_zero
    ucomisd %xmm7, %xmm0
    jb .L_flux_zero
    
    movsd 120(%rsp), %xmm0
    ucomisd %xmm8, %xmm0
    jbe .L_flux_zero
    ucomisd %xmm7, %xmm0
    jb .L_flux_zero
    
    movsd 152(%rsp), %xmm0
    ucomisd %xmm8, %xmm0
    jbe .L_flux_zero
    ucomisd %xmm7, %xmm0
    jb .L_flux_zero
    
    # Compute sound speeds
    movsd 104(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 176(%rsp)    # c_L
    
    movsd 160(%rsp), %xmm0
    movsd 152(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 184(%rsp)    # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 72(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    subsd %xmm2, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_sl_keep_xmm0
    movsd %xmm1, %xmm0
.L_sl_keep_xmm0:
    movsd %xmm0, 192(%rsp)    # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 72(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    addsd %xmm2, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .L_sr_keep_xmm0
    movsd %xmm1, %xmm0
.L_sr_keep_xmm0:
    movsd %xmm0, 200(%rsp)    # SR
    
    # Compute E_L and E_R
    movabsq $0x3FE0000000000000, %rax
    movq %rax, %xmm15
    
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)    # E_L
    
    movsd 128(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 120(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)    # E_R
    
    # Compute physical fluxes
    # Left flux
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 232(%rsp)    # flux_L[0]
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)    # flux_L[1]
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 248(%rsp)    # flux_L[2]
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 256(%rsp)    # flux_L[3]
    
    movsd 208(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 264(%rsp)    # flux_L[4]
    
    # Right flux
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 280(%rsp)    # flux_R[0]
    
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 152(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)    # flux_R[1]
    
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 296(%rsp)    # flux_R[2]
    
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 304(%rsp)    # flux_R[3]
    
    movsd 216(%rsp), %xmm0
    addsd 152(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 312(%rsp)    # flux_R[4]
    
    # Check hybrid and shock flags
    xorl %r14d, %r14d         # hlle_flag
    cmpq $0, %r8
    je .L_check_hlle_done
    
    movl (%rcx, %r10, 8), %r11d
    testl %r11d, %r11d
    jnz .L_set_hlle
    
    movl 8(%rcx, %r10, 8), %r11d
    testl %r11d, %r11d
    jz .L_check_hlle_done
    
.L_set_hlle:
    movl $1, %r14d
    
.L_check_hlle_done:
    # Compute flux based on wave speeds
    xorpd %xmm13, %xmm13
    movsd 192(%rsp), %xmm0     # SL
    ucomisd %xmm13, %xmm0
    jge .L_use_left
    
    movsd 200(%rsp), %xmm0     # SR
    ucomisd %xmm13, %xmm0
    jle .L_use_right
    
    # SL < 0 and SR >= 0, check HLLE vs HLLC
    cmpq $0, %r14
    jne .L_compute_hlle
    
    # HLLC: compute qs and ps
    movsd 120(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    movsd 128(%rsp), %xmm2
    movsd %xmm2, %xmm3
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    
    movsd 64(%rsp), %xmm1
    movsd 192(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    movsd %xmm3, %xmm4
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    
    subsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1
    movsd 152(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 120(%rsp), %xmm1
    movsd 200(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 64(%rsp), %xmm2
    movsd 192(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 320(%rsp)    # qs
    
    movsd 64(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd 320(%rsp), %xmm1
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)    # ps
    
    movsd 320(%rsp), %xmm0
    ucomisd %xmm13, %xmm0
    jge .L_hllc_left
    
    jmp .L_hllc_right
    
.L_hllc_left:
    # Use left star state
    movsd 192(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 192(%rsp), %xmm1
    movsd 320(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp)    # r
    
    movsd 64(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 344(%rsp)    # star[0]
    
    movsd 64(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 352(%rsp)    # star[1]
    
    movsd 64(%rsp), %xmm0
    movsd 80(%rsp), %xmm1
    movsd 336(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 360(%rsp)    # star[2]
    
    movsd 64(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    movsd 336(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 368(%rsp)    # star[3]
    
    movsd 208(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 328(%rsp), %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 96(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd 192(%rsp), %xmm2
    movsd 320(%rsp), %xmm3
    subsd %xmm3, %xmm2
    
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 376(%rsp)    # star[4]
    
    jmp .L_compute_hllc_flux
    
.L_hllc_right:
    # Use right star state
    movsd 200(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm1
    movsd 320(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp)    # r
    
    movsd 120(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 344(%rsp)    # star[0]
    
    movsd 120(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 352(%rsp)    # star[1]
    
    movsd 120(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    movsd 336(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 360(%rsp)    # star[2]
    
    movsd 120(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    movsd 336(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 368(%rsp)    # star[3]
    
    movsd 216(%rsp), %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 328(%rsp), %xmm1
    movsd 320(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 152(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd 200(%rsp), %xmm2
    movsd 320(%rsp), %xmm3
    subsd %xmm3, %xmm2
    
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 376(%rsp)    # star[4]
    
    movl $1, %r15d            # right_side flag
    jmp .L_compute_hllc_flux
    
.L_compute_hllc_flux:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    cmpq $0, %r14
    je .L_hllc_left_compute
    
    # For right star state with SR
    movsd 200(%rsp), %xmm15   # SR
    movsd 280(%rsp), %xmm0    # flux_R[0]
    movsd 120(%rsp), %xmm1    # rho_R
    movsd 352(%rsp), %xmm2    # star[1]
    movsd 128(%rsp), %xmm3    # u_R
    movsd %xmm3, %xmm4
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %r11)
    
    movsd 288(%rsp), %xmm0
    movsd 352(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    movsd %xmm3, %xmm1
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%r9, %r11)
    
    movsd 296(%rsp), %xmm0
    movsd 360(%rsp), %xmm2
    movsd 120(%rsp), %xmm3
    movsd 136(%rsp), %xmm1
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%r9, %r11)
    
    movsd 304(%rsp), %xmm0
    movsd 368(%rsp), %xmm2
    movsd 120(%rsp), %xmm3
    movsd 144(%rsp), %xmm1
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%r9, %r11)
    
    movsd 312(%rsp), %xmm0
    movsd 376(%rsp), %xmm2
    movsd 216(%rsp), %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_hllc_left_compute:
    movsd 192(%rsp), %xmm15   # SL
    movsd 232(%rsp), %xmm0
    movsd 344(%rsp), %xmm2
    movsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %r11)
    
    movsd 240(%rsp), %xmm0
    movsd 352(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 72(%rsp), %xmm1
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%r9, %r11)
    
    movsd 248(%rsp), %xmm0
    movsd 360(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 80(%rsp), %xmm1
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 16(%r9, %r11)
    
    movsd 256(%rsp), %xmm0
    movsd 368(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 88(%rsp), %xmm1
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 24(%r9, %r11)
    
    movsd 264(%rsp), %xmm0
    movsd 376(%rsp), %xmm2
    movsd 208(%rsp), %xmm1
    subsd %xmm1, %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_compute_hlle:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 192(%rsp), %xmm14
    movsd 200(%rsp), %xmm13
    
    subsd %xmm14, %xmm13
    
    movsd %xmm14, %xmm0
    movsd %xmm13, %xmm1
    mulsd %xmm0, %xmm1
    
    # Component 0
    movsd %xmm13, %xmm0
    movsd 232(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm14, %xmm2
    movsd 280(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm0
    
    movsd %xmm1, %xmm2
    movsd 120(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (%r9, %r11)
    
    # Component 1
    movsd %xmm13, %xmm0
    movsd 240(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm14, %xmm2
    movsd 288(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm0
    
    movsd %xmm1, %xmm2
    movsd 120(%rsp), %xmm3
    movsd 128(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    movsd 72(%rsp), %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm4
    subsd %xmm6, %xmm4
    mulsd %xmm4, %xmm2
    
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 8(%r9, %r11)
    
    # Component 2
    movsd %xmm13, %xmm0
    movsd 248(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm14, %xmm2
    movsd 296(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm0
    
    movsd %xmm1, %xmm2
    movsd 120(%rsp), %xmm3
    movsd 136(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    movsd 80(%rsp), %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm4
    subsd %xmm6, %xmm4
    mulsd %xmm4, %xmm2
    
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 16(%r9, %r11)
    
    # Component 3
    movsd %xmm13, %xmm0
    movsd 256(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm14, %xmm2
    movsd 304(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm0
    
    movsd %xmm1, %xmm2
    movsd 120(%rsp), %xmm3
    movsd 144(%rsp), %xmm4
    movsd 64(%rsp), %xmm5
    movsd 88(%rsp), %xmm6
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm6
    mulsd %xmm3, %xmm4
    subsd %xmm6, %xmm4
    mulsd %xmm4, %xmm2
    
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 24(%r9, %r11)
    
    # Component 4
    movsd %xmm13, %xmm0
    movsd 264(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd %xmm14, %xmm2
    movsd 312(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm0
    
    movsd %xmm1, %xmm2
    movsd 216(%rsp), %xmm3
    movsd 208(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_use_left:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 232(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_use_right:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 280(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_flux_zero:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd %xmm0, 8(%r9, %r11)
    movsd %xmm0, 16(%r9, %r11)
    movsd %xmm0, 24(%r9, %r11)
    movsd %xmm0, 32(%r9, %r11)
    
.L_next_face:
    incq %r10
    jmp .L_face_loop
    
.L_done:
    addq $512, %rsp
    popq %rbp
    ret
