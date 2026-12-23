.globl spark_rkupdate
.text
spark_rkupdate:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    testq %rdi, %rdi
    jle .Lend
    
    subq $120, %rsp
    
    # xmm0 = dt, xmm1 = dx: compute r = dt/dx
    divsd %xmm1, %xmm0
    
    xorq %r8, %r8
    
.Lloop:
    cmpq %rdi, %r8
    jge .Lend_loop
    
    movq %r8, %rax
    imulq $6, %rax
    movq %r8, %r9
    imulq $5, %r9
    
    leaq (%rsi, %rax, 8), %r10
    leaq (%rdx, %rax, 8), %r11
    leaq (%rcx, %r9, 8), %r12
    leaq 40(%r12), %r13
    
    # Load a[0..4] and compute u0
    movsd (%r10), %xmm8
    movsd 8(%r10), %xmm9
    movsd 16(%r10), %xmm10
    movsd 24(%r10), %xmm11
    movsd 32(%r10), %xmm12
    
    movsd %xmm8, (%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    movsd %xmm13, 8(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm13, 16(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm11, %xmm13
    movsd %xmm13, 24(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, 32(%rsp)
    
    # Load b[0..4] and compute us
    movsd (%r11), %xmm8
    movsd 8(%r11), %xmm9
    movsd 16(%r11), %xmm10
    movsd 24(%r11), %xmm11
    movsd 32(%r11), %xmm12
    
    movsd %xmm8, 40(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm9, %xmm13
    movsd %xmm13, 48(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm13, 56(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm11, %xmm13
    movsd %xmm13, 64(%rsp)
    
    movsd %xmm8, %xmm13
    mulsd %xmm12, %xmm13
    movsd %xmm13, 72(%rsp)
    
    # Compute u[0..4]
    xorq %r14, %r14
    
.Lv_loop:
    cmpq $5, %r14
    jge .Lv_loop_end
    
    movsd (%r12, %r14, 8), %xmm7
    movsd (%r13, %r14, 8), %xmm8
    subsd %xmm8, %xmm7
    
    movsd %xmm0, %xmm8
    mulsd %xmm7, %xmm8
    mulsd %xmm4, %xmm8
    
    movsd (%rsp, %r14, 8), %xmm7
    movsd %xmm7, %xmm9
    mulsd %xmm2, %xmm9
    
    movsd 40(%rsp, %r14, 8), %xmm7
    movsd %xmm7, %xmm10
    mulsd %xmm3, %xmm10
    
    addsd %xmm10, %xmm9
    addsd %xmm8, %xmm9
    
    movsd %xmm9, 80(%rsp, %r14, 8)
    
    incq %r14
    jmp .Lv_loop
    
.Lv_loop_end:
    
    movsd 80(%rsp), %xmm7
    comisd %xmm5, %xmm7
    jae .Lrho_use_u0
    movsd %xmm5, %xmm9
    jmp .Lrho_set
.Lrho_use_u0:
    movsd %xmm7, %xmm9
.Lrho_set:
    
    movsd 88(%rsp), %xmm10
    movsd 96(%rsp), %xmm11
    movsd 104(%rsp), %xmm12
    movsd 112(%rsp), %xmm13
    
    movsd %xmm10, %xmm7
    divsd %xmm9, %xmm7
    
    movsd %xmm11, %xmm8
    divsd %xmm9, %xmm8
    
    movsd %xmm12, %xmm14
    divsd %xmm9, %xmm14
    
    movsd %xmm13, %xmm15
    divsd %xmm9, %xmm15
    
    comisd %xmm15, %xmm6
    jbe .Le_ok
    movsd %xmm6, %xmm15
.Le_ok:
    
    movsd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    
    movsd %xmm8, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm14, %xmm11
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm10
    
    movsd .Lhalf(%rip), %xmm11
    mulsd %xmm11, %xmm10
    
    movsd %xmm15, %xmm11
    subsd %xmm10, %xmm11
    
    comisd %xmm11, %xmm6
    jbe .Lei_ok
    movsd %xmm6, %xmm11
.Lei_ok:
    
    movsd %xmm9, (%r11)
    movsd %xmm7, 8(%r11)
    movsd %xmm8, 16(%r11)
    movsd %xmm14, 24(%r11)
    movsd %xmm15, 32(%r11)
    movsd %xmm11, 40(%r11)
    
    incq %r8
    jmp .Lloop
    
.Lend_loop:
    addq $120, %rsp
    
.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.align 8
.Lhalf: .double 0.5
