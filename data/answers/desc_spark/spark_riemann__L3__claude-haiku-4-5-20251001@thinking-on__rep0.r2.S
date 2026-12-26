.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments (System V ABI):
    # rdi = n, rsi = qm, rdx = qp, rcx = shock
    # r8 = hybrid, xmm0 = tiny, r9 = flux
    
    subq $320, %rsp
    movsd %xmm0, (%rsp)
    
    xorl %r10d, %r10d
    
.L_face_loop:
    cmpq %rdi, %r10
    jg .L_done
    
    # Load left state from qp[7*f+v]
    movq %r10, %r11
    imulq $56, %r11
    leaq (%rdx, %r11), %rax
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    movsd 40(%rax), %xmm5
    movsd 48(%rax), %xmm6
    
    movsd %xmm0, 8(%rsp)
    movsd %xmm1, 16(%rsp)
    movsd %xmm2, 24(%rsp)
    movsd %xmm3, 32(%rsp)
    movsd %xmm4, 40(%rsp)
    movsd %xmm5, 48(%rsp)
    movsd %xmm6, 56(%rsp)
    
    # Load right state from qm[7*(f+1)+v]
    movq %r10, %r11
    addq $1, %r11
    imulq $56, %r11
    leaq (%rsi, %r11), %rax
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 32(%rax), %xmm4
    movsd 40(%rax), %xmm5
    movsd 48(%rax), %xmm6
    
    movsd %xmm0, 64(%rsp)
    movsd %xmm1, 72(%rsp)
    movsd %xmm2, 80(%rsp)
    movsd %xmm3, 88(%rsp)
    movsd %xmm4, 96(%rsp)
    movsd %xmm5, 104(%rsp)
    movsd %xmm6, 112(%rsp)
    
    # Check for tiny densities/pressures
    movsd (%rsp), %xmm7
    xorpd %xmm8, %xmm8
    
    movsd 8(%rsp), %xmm0
    ucomisd %xmm8, %xmm0
    jbe .L_flux_zero
    ucomisd %xmm7, %xmm0
    jb .L_flux_zero
    
    movsd 40(%rsp), %xmm0
    ucomisd %xmm8, %xmm0
    jbe .L_flux_zero
    ucomisd %xmm7, %xmm0
    jb .L_flux_zero
    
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
    
    # Compute sound speed c_L
    movsd 48(%rsp), %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 8(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)
    
    # Compute sound speed c_R
    movsd 104(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 128(%rsp)
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd 16(%rsp), %xmm0
    movsd 120(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    subsd %xmm3, %xmm2
    comisd %xmm2, %xmm0
    jbe .L_sl_use_left
    movsd %xmm2, %xmm0
.L_sl_use_left:
    movsd %xmm0, 136(%rsp)
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd 16(%rsp), %xmm0
    movsd 120(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm2
    movsd 128(%rsp), %xmm3
    addsd %xmm3, %xmm2
    comisd %xmm2, %xmm0
    jae .L_sr_use_left
    movsd %xmm2, %xmm0
.L_sr_use_left:
    movsd %xmm0, 144(%rsp)
    
    # Compute E_L
    movq $0x3FE0000000000000, %rax
    movq %rax, %xmm15
    
    movsd 16(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 24(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd 32(%rsp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm0
    movsd 8(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0
    addsd 56(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)
    
    # Compute E_R
    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 80(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd 88(%rsp), %xmm2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm0
    movsd 64(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    mulsd %xmm15, %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    
    # Compute left physical flux
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 168(%rsp)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    movsd 24(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 184(%rsp)
    
    movsd 8(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 152(%rsp), %xmm0
    addsd 40(%rsp), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 200(%rsp)
    
    # Compute right physical flux
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 208(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    mulsd %xmm1, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 224(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    movsd 88(%rsp), %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 160(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 240(%rsp)
    
    # Check hybrid and shock
    xorl %r14d, %r14d
    cmpq $0, %r8
    je .L_use_hllc
    
    cmpq $0, %r10
    je .L_check_right_shock
    movl -8(%rcx, %r10, 8), %r11d
    testl %r11d, %r11d
    jnz .L_set_hlle
    
.L_check_right_shock:
    movl (%rcx, %r10, 8), %r11d
    testl %r11d, %r11d
    jz .L_use_hllc
    
.L_set_hlle:
    movl $1, %r14d
    
.L_use_hllc:
    cmpq $0, %r14
    jnz .L_hlle
    
    # HLLC flux
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jge .L_use_left_flux
    
    # Compute qs
    movsd 64(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd 8(%rsp), %xmm1
    movsd 136(%rsp), %xmm2
    movsd 16(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm1
    
    subsd %xmm1, %xmm0
    
    movsd 40(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    subsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Denominator
    movsd 64(%rsp), %xmm1
    movsd 144(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    movsd 8(%rsp), %xmm2
    movsd 136(%rsp), %xmm3
    movsd 16(%rsp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 248(%rsp)
    
    # ps
    movsd 8(%rsp), %xmm0
    movsd 136(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    addsd 40(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    
    # Check qs
    movsd 248(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jge .L_hllc_left_side
    
    movsd 144(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jl .L_use_right_flux
    
    jmp .L_hllc_right_side
    
.L_hllc_left_side:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_hllc_right_side:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 208(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_hlle:
    movsd 136(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jg .L_use_left_flux
    
    movsd 144(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jl .L_use_right_flux
    
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_use_left_flux:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 168(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 32(%r9, %r11)
    
    jmp .L_next_face
    
.L_use_right_flux:
    movq %r10, %r11
    imulq $5, %r11
    shlq $3, %r11
    
    movsd 208(%rsp), %xmm0
    movsd %xmm0, (%r9, %r11)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 8(%r9, %r11)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 16(%r9, %r11)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 24(%r9, %r11)
    movsd 240(%rsp), %xmm0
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
    addq $320, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
