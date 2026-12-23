.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = n
    # rsi = qm
    # rdx = qp  
    # rcx = shock
    # r8 = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    movsd %xmm0, -8(%rbp)
    
    xorl %r10d, %r10d
    
.L_face_loop:
    cmpq %rdi, %r10
    jg .L_done
    
    # Load left state from qp[7*f]
    movq %r10, %r11
    imulq $56, %r11
    leaq (%rdx, %r11), %rax
    
    movsd (%rax), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 8(%rax), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 16(%rax), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 24(%rax), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 32(%rax), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 40(%rax), %xmm0
    movsd %xmm0, 104(%rsp)
    movsd 48(%rax), %xmm0
    movsd %xmm0, 112(%rsp)
    
    # Load right state from qm[7*(f+1)]
    movq %r10, %r11
    addq $1, %r11
    imulq $56, %r11
    leaq (%rsi, %r11), %rax
    
    movsd (%rax), %xmm0
    movsd %xmm0, 120(%rsp)
    movsd 8(%rax), %xmm0
    movsd %xmm0, 128(%rsp)
    movsd 16(%rax), %xmm0
    movsd %xmm0, 136(%rsp)
    movsd 24(%rax), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 32(%rax), %xmm0
    movsd %xmm0, 152(%rsp)
    movsd 40(%rax), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 48(%rax), %xmm0
    movsd %xmm0, 168(%rsp)
    
    # Check tiny
    movsd -8(%rbp), %xmm7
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
    
    # Sound speeds
    movsd 104(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 160(%rsp), %xmm0
    movsd 152(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 184(%rsp)
    
    # Wave speeds
    movsd 72(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    subsd %xmm2, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .L_sl_ok
    movsd %xmm1, %xmm0
.L_sl_ok:
    movsd %xmm0, 192(%rsp)
    
    movsd 72(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    addsd %xmm2, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .L_sr_ok
    movsd %xmm1, %xmm0
.L_sr_ok:
    movsd %xmm0, 200(%rsp)
    
    # Energy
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
    movsd %xmm0, 208(%rsp)
    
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
    movsd %xmm0, 216(%rsp)
    
    # Physical fluxes
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 272(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 288(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 296(%rsp)
    
    movsd 208(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 304(%rsp)
    
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 312(%rsp)
    
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    addsd 152(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 328(%rsp)
    
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 336(%rsp)
    
    movsd 216(%rsp), %xmm0
    addsd 152(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 344(%rsp)
    
    # Check SL >= 0
    xorpd %xmm0, %xmm0
    movsd 192(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jge .L_use_left
    
    movsd 200(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jl .L_use_right
    
    # SL < 0 and SR >= 0
    xorl %r14d, %r14d
    cmpq $0, %r8
    je .L_no_shock_check
    
    movl (%rcx, %r10, 8), %r11d
    testl %r11d, %r11d
    jnz .L_set_hlle
    
    movl 8(%rcx, %r10, 8), %r11d
    testl %r11d, %r11d
    jz .L_no_shock_check
    
.L_set_hlle:
    movl $1, %r14d
    
.L_no_shock_check:
    cmpq $0, %r14
    jne .L_compute_hlle
    
    # HLLC
    movsd 120(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    movsd 200(%rsp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 192(%rsp), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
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
    movsd %xmm0, 352(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd 352(%rsp), %xmm1
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    
    movsd 352(%rsp), %xmm0
    ucomisd %xmm0, %xmm0
    jp .L_hllc_left_branch
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jg .L_hllc_right_branch
    
.L_hllc_left_branch:
    movsd 192(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 192(%rsp), %xmm1
    movsd 352(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 368(%rsp)
    
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 272(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    movsd 368(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd 64(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %r11)
    
    movsd 280(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd 368(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd 312(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 8(%r9, %r11)
    
    movsd 288(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd 368(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd 232(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 16(%r9, %r11)
    
    movsd 296(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    movsd 88(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd 368(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd 240(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 24(%r9, %r11)
    
    movsd 304(%rsp), %xmm0
    movsd 192(%rsp), %xmm1
    movsd 208(%rsp), %xmm2
    movsd 368(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd 360(%rsp), %xmm3
    movsd 352(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    
    movsd 96(%rsp), %xmm4
    movsd 72(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    
    subsd %xmm4, %xmm3
    
    movsd 192(%rsp), %xmm4
    movsd 352(%rsp), %xmm5
    subsd %xmm5, %xmm4
    
    divsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    subsd 208(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_hllc_right_branch:
    movsd 200(%rsp), %xmm1
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jl .L_use_right
    
    movsd 200(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm1
    movsd 352(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 368(%rsp)
    
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 312(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    movsd 120(%rsp), %xmm2
    movsd 368(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd 120(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9, %r11)
    
    movsd 320(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    movsd 120(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd 368(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd 248(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 8(%r9, %r11)
    
    movsd 328(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    movsd 120(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd 368(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd 256(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 16(%r9, %r11)
    
    movsd 336(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    movsd 120(%rsp), %xmm2
    movsd 144(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd 368(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd 264(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, 24(%r9, %r11)
    
    movsd 344(%rsp), %xmm0
    movsd 200(%rsp), %xmm1
    movsd 216(%rsp), %xmm2
    movsd 368(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd 360(%rsp), %xmm3
    movsd 352(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    
    movsd 152(%rsp), %xmm4
    movsd 128(%rsp), %xmm5
    mulsd %xmm5, %xmm4
    
    subsd %xmm4, %xmm3
    
    movsd 200(%rsp), %xmm4
    movsd 352(%rsp), %xmm5
    subsd %xmm5, %xmm4
    
    divsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    subsd 216(%rsp), %xmm2
    mulsd %xmm1, %xmm2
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
    
    movsd %xmm13, %xmm0
    movsd 272(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm14, %xmm2
    movsd 312(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm14, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm3, %xmm2
    movsd 120(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (%r9, %r11)
    
    movsd %xmm13, %xmm0
    movsd 280(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm14, %xmm2
    movsd 320(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm14, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm3, %xmm2
    movsd 248(%rsp), %xmm3
    movsd 224(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 8(%r9, %r11)
    
    movsd %xmm13, %xmm0
    movsd 288(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm14, %xmm2
    movsd 328(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm14, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm3, %xmm2
    movsd 256(%rsp), %xmm3
    movsd 232(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 16(%r9, %r11)
    
    movsd %xmm13, %xmm0
    movsd 296(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm14, %xmm2
    movsd 336(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm14, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm3, %xmm2
    movsd 264(%rsp), %xmm3
    movsd 240(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 24(%r9, %r11)
    
    movsd %xmm13, %xmm0
    movsd 304(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm14, %xmm2
    movsd 344(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm14, %xmm2
    movsd %xmm13, %xmm3
    mulsd %xmm3, %xmm2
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
    
    movsd 272(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_use_right:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 312(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 328(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 344(%rsp), %xmm0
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
    popq %r15
    popq %r14
    addq $512, %rsp
    popq %rbp
    ret
