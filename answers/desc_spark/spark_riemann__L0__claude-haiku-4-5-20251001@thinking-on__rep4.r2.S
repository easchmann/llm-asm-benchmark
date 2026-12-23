.section .text
.globl spark_riemann

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $512, %rsp
    
    # Stack layout:
    # 0: tiny
    # 8-48: UL[0-4]
    # 48-88: UR[0-4]
    # 88-128: FL[0-4]
    # 128-168: FR[0-4]
    # 168: SL
    # 176: SR
    # 184: vL, 192: wL, 200: vR, 208: wR
    # 216: u2L, 224: u2R
    
    movsd %xmm0, 0(%rsp)
    
    xorq %r10, %r10
    
.L_face_loop:
    cmpq %rdi, %r10
    jg .L_face_loop_end
    
    movq %r10, %rax
    imulq $56, %rax
    leaq (%rdx, %rax), %r11
    leaq 56(%rsi, %rax), %r12
    
    movq %r10, %rax
    imulq $40, %rax
    leaq (%r9, %rax), %r13
    
    movsd 0(%r11), %xmm1
    movsd 8(%r11), %xmm2
    movsd 16(%r11), %xmm7
    movsd 24(%r11), %xmm8
    movsd 32(%r11), %xmm3
    movsd 40(%r11), %xmm4
    movsd 48(%r11), %xmm5
    
    movsd %xmm7, 184(%rsp)
    movsd %xmm8, 192(%rsp)
    
    movsd 0(%r12), %xmm9
    movsd 8(%r12), %xmm10
    movsd 16(%r12), %xmm11
    movsd 24(%r12), %xmm12
    movsd 32(%r12), %xmm6
    movsd 40(%r12), %xmm13
    movsd 48(%r12), %xmm14
    
    movsd %xmm11, 200(%rsp)
    movsd %xmm12, 208(%rsp)
    
    movsd 0(%rsp), %xmm0
    xorpd %xmm15, %xmm15
    
    ucomisd %xmm15, %xmm1
    jp .L_check_rR
    jbe .L_check_rR
    ucomisd %xmm1, %xmm0
    jbe .L_check_rR
    jmp .L_zero_flux
    
.L_check_rR:
    ucomisd %xmm15, %xmm9
    jp .L_check_pL
    jbe .L_check_pL
    ucomisd %xmm9, %xmm0
    jbe .L_check_pL
    jmp .L_zero_flux
    
.L_check_pL:
    ucomisd %xmm15, %xmm3
    jp .L_check_pR
    jbe .L_check_pR
    ucomisd %xmm3, %xmm0
    jbe .L_check_pR
    jmp .L_zero_flux
    
.L_check_pR:
    ucomisd %xmm15, %xmm6
    jp .L_compute_speeds
    jbe .L_compute_speeds
    ucomisd %xmm6, %xmm0
    jbe .L_compute_speeds
    jmp .L_zero_flux
    
.L_zero_flux:
    xorpd %xmm15, %xmm15
    movsd %xmm15, 0(%r13)
    movsd %xmm15, 8(%r13)
    movsd %xmm15, 16(%r13)
    movsd %xmm15, 24(%r13)
    movsd %xmm15, 32(%r13)
    jmp .L_next_face
    
.L_compute_speeds:
    movsd %xmm3, %xmm11
    mulsd %xmm4, %xmm11
    divsd %xmm1, %xmm11
    sqrtsd %xmm11, %xmm11
    
    movsd %xmm6, %xmm12
    mulsd %xmm13, %xmm12
    divsd %xmm9, %xmm12
    sqrtsd %xmm12, %xmm12
    
    movsd %xmm2, %xmm7
    subsd %xmm11, %xmm7
    movsd %xmm10, %xmm8
    subsd %xmm12, %xmm8
    comisd %xmm7, %xmm8
    cmovgesd %xmm7, %xmm8
    movsd %xmm8, 168(%rsp)
    
    movsd %xmm2, %xmm7
    addsd %xmm11, %xmm7
    movsd %xmm10, %xmm8
    addsd %xmm12, %xmm8
    comisd %xmm8, %xmm7
    cmovlesd %xmm8, %xmm7
    movsd %xmm7, 176(%rsp)
    
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    movsd 184(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd 192(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 216(%rsp)
    
    movsd %xmm10, %xmm7
    mulsd %xmm10, %xmm7
    movsd 200(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd 208(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, 224(%rsp)
    
    movsd %xmm1, 8(%rsp)
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rsp)
    movsd 184(%rsp), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm8, 24(%rsp)
    movsd 192(%rsp), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm8, 32(%rsp)
    
    movq $0x3fe0000000000000, %rax
    movq %rax, 240(%rsp)
    movsd 240(%rsp), %xmm0
    
    movsd 216(%rsp), %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, 40(%rsp)
    
    movsd %xmm9, 48(%rsp)
    movsd %xmm9, %xmm7
    mulsd %xmm10, %xmm7
    movsd %xmm7, 56(%rsp)
    movsd 200(%rsp), %xmm7
    movsd %xmm9, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm8, 64(%rsp)
    movsd 208(%rsp), %xmm7
    movsd %xmm9, %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm8, 72(%rsp)
    
    movsd 224(%rsp), %xmm7
    mulsd %xmm9, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm14, %xmm7
    movsd %xmm7, 80(%rsp)
    
    movsd 16(%rsp), %xmm7
    movsd %xmm7, 88(%rsp)
    movsd %xmm7, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm8, 96(%rsp)
    movsd %xmm7, %xmm8
    mulsd 184(%rsp), %xmm8
    movsd %xmm8, 104(%rsp)
    movsd %xmm7, %xmm8
    mulsd 192(%rsp), %xmm8
    movsd %xmm8, 112(%rsp)
    movsd 40(%rsp), %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm8, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 120(%rsp)
    
    movsd 56(%rsp), %xmm7
    movsd %xmm7, 128(%rsp)
    movsd %xmm7, %xmm8
    mulsd %xmm10, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, 136(%rsp)
    movsd %xmm7, %xmm8
    mulsd 200(%rsp), %xmm8
    movsd %xmm8, 144(%rsp)
    movsd %xmm7, %xmm8
    mulsd 208(%rsp), %xmm8
    movsd %xmm8, 152(%rsp)
    movsd 80(%rsp), %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, %xmm7
    mulsd %xmm10, %xmm7
    movsd %xmm7, 160(%rsp)
    
    cmpq $0, %r8
    je .L_not_hybrid
    
    cmpq $0, %rcx
    je .L_check_shock2
    movq 0(%rcx), %rax
    cmpq $0, %rax
    jne .L_hybrid_shock
.L_check_shock2:
    movq %r10, %rax
    addq $1, %rax
    cmpq 0(%rcx, %rax, 8), $0
    je .L_not_hybrid
    
.L_hybrid_shock:
    movsd 168(%rsp), %xmm0
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0
    jle .L_check_sr_hybrid
    
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .L_next_face
    
.L_check_sr_hybrid:
    movsd 176(%rsp), %xmm0
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0
    jge .L_hybrid_hllc
    
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .L_next_face
    
.L_hybrid_hllc:
    movsd 176(%rsp), %xmm0
    movsd 168(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 232(%rsp)
    
    xorq %rbx, %rbx
.L_hybrid_loop:
    cmpq $5, %rbx
    je .L_next_face
    
    movq %rbx, %rax
    imulq $8, %rax
    
    movsd 88(%rsp, %rax), %xmm0
    movsd 176(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd 128(%rsp, %rax), %xmm0
    movsd 168(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd 48(%rsp, %rax), %xmm2
    movsd 8(%rsp, %rax), %xmm3
    subsd %xmm3, %xmm2
    
    movsd 176(%rsp), %xmm3
    movsd 168(%rsp), %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm2, %xmm4
    
    addsd %xmm4, %xmm1
    movsd 232(%rsp), %xmm4
    divsd %xmm4, %xmm1
    
    movq %rbx, %rax
    imulq $8, %rax
    movsd %xmm1, 0(%r13, %rax)
    
    incq %rbx
    jmp .L_hybrid_loop
    
.L_not_hybrid:
    movsd 168(%rsp), %xmm0
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm0
    jle .L_compute_hllc
    
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    jmp .L_next_face
    
.L_compute_hllc:
    movsd 56(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    movsd %xmm1, %xmm2
    subsd %xmm10, %xmm2
    mulsd %xmm2, %xmm0
    
    movsd 16(%rsp), %xmm1
    movsd 168(%rsp), %xmm2
    movsd %xmm2, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm1
    
    subsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    subsd %xmm6, %xmm0
    
    movsd %xmm9, %xmm1
    movsd 176(%rsp), %xmm2
    subsd %xmm10, %xmm2
    mulsd %xmm2, %xmm1
    
    movsd %xmm1, %xmm2
    subsd 16(%rsp), %xmm2
    movsd %xmm2, %xmm3
    
    movsd 168(%rsp), %xmm1
    subsd %xmm2, %xmm1
    movsd %xmm1, 250(%rsp)
    
    movsd %xmm0, %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, 258(%rsp)
    
    xorpd %xmm7, %xmm7
    comisd %xmm7, 258(%rsp)
    jl .L_qs_negative
    
    movsd %xmm1, %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm10, %xmm1
    divsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 266(%rsp)
    
    movsd 266(%rsp), %xmm0
    movsd 258(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 274(%rsp)
    
    movsd 266(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm10, %xmm1
    divsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 282(%rsp)
    
    movsd 168(%rsp), %xmm7
    
    xorq %rbx, %rbx
.L_hllc_loop1:
    cmpq $5, %rbx
    je .L_next_face
    
    movq %rbx, %rax
    imulq $8, %rax
    
    movsd 88(%rsp, %rax), %xmm0
    movsd 266(%rsp), %xmm1
    movsd 8(%rsp, %rax), %xmm2
    
    subsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, 0(%r13, %rax)
    
    incq %rbx
    jmp .L_hllc_loop1
    
.L_qs_negative:
    xorpd %xmm7, %xmm7
    comisd %xmm7, 176(%rsp)
    jl .L_sr_negative
    
    movsd %xmm1, %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm10, %xmm1
    divsd %xmm1, %xmm0
    movsd 56(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 266(%rsp)
    
    movsd 266(%rsp), %xmm0
    movsd 258(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, 274(%rsp)
    
    movsd 266(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    subsd %xmm10, %xmm1
    divsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 282(%rsp)
    
    movsd 176(%rsp), %xmm7
    
    xorq %rbx, %rbx
.L_hllc_loop2:
    cmpq $5, %rbx
    je .L_next_face
    
    movq %rbx, %rax
    imulq $8, %rax
    
    movsd 128(%rsp, %rax), %xmm0
    movsd 266(%rsp), %xmm1
    movsd 48(%rsp, %rax), %xmm2
    
    subsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, 0(%r13, %rax)
    
    incq %rbx
    jmp .L_hllc_loop2
    
.L_sr_negative:
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 0(%r13)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 8(%r13)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 16(%r13)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 24(%r13)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 32(%r13)
    
.L_next_face:
    incq %r10
    jmp .L_face_loop
    
.L_face_loop_end:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
