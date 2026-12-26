.globl spark_shockdetect
.align 16
spark_shockdetect:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # xmm0 = tiny
    # rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    movsd %xmm0, -8(%rbp)    # tiny on stack
    mov %rdx, %r14           # shock
    
    cmp $1, %r12
    jl .Ldone
    
    xor %r15, %r15           # i = 0
    
.Lloop_i:
    cmp %r15, %r12
    jge .Ldone
    
    # Load cell i-1
    mov %r15, %rax
    imul $56, %rax           # 7 * 8 * i
    add %r13, %rax           # q + 56*i
    movsd 0(%rax), %xmm1     # rho_{i-1}
    movsd 32(%rax), %xmm2    # p_{i-1}
    movsd 8(%rax), %xmm3     # u_{i-1}
    movsd 40(%rax), %xmm4    # gamma_{i-1}
    
    # Load cell i
    mov %r15, %rax
    imul $56, %rax
    add %r13, %rax
    add $56, %rax            # q + 56*(i+1)
    movsd 0(%rax), %xmm5     # rho_i
    movsd 32(%rax), %xmm6    # p_i
    movsd 8(%rax), %xmm7     # u_i
    movsd 40(%rax), %xmm8    # gamma_i
    
    # Load cell i+1
    mov %r15, %rax
    imul $56, %rax
    add %r13, %rax
    add $112, %rax           # q + 56*(i+2)
    movsd 0(%rax), %xmm9     # rho_{i+1}
    movsd 32(%rax), %xmm10   # p_{i+1}
    movsd 8(%rax), %xmm11    # u_{i+1}
    movsd 40(%rax), %xmm12   # gamma_{i+1}
    
    # Calculate c_{i-1}
    movsd %xmm1, %xmm0
    maxsd -8(%rbp), %xmm0
    movsd %xmm4, %xmm13
    mulsd %xmm2, %xmm13
    divsd %xmm0, %xmm13
    sqrtsd %xmm13, %xmm13
    
    # Calculate c_i
    movsd %xmm5, %xmm0
    maxsd -8(%rbp), %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm6, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    
    # Calculate c_{i+1}
    movsd %xmm9, %xmm0
    maxsd -8(%rbp), %xmm0
    movsd %xmm12, %xmm15
    mulsd %xmm10, %xmm15
    divsd %xmm0, %xmm15
    sqrtsd %xmm15, %xmm15
    
    # p_min
    movsd %xmm2, %xmm0
    minsd %xmm6, %xmm0
    minsd %xmm10, %xmm0
    movsd %xmm0, -16(%rbp)
    
    # c_min
    movsd %xmm13, %xmm0
    minsd %xmm14, %xmm0
    minsd %xmm15, %xmm0
    movsd %xmm0, -24(%rbp)
    
    # D_i = (1/2)(u_{i+1} - u_{i-1})
    movsd %xmm11, %xmm0
    subsd %xmm3, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    movsd %xmm0, -32(%rbp)
    
    # G_i = |(1/2)(p_{i+1} - p_{i-1})|
    movsd %xmm10, %xmm0
    subsd %xmm2, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    # Take absolute value
    movsd .Lsign_mask(%rip), %xmm1
    andnpd %xmm1, %xmm0
    
    # Check: G_i >= 0.5 * p_min
    movsd -16(%rbp), %xmm1
    mulsd .Lhalf(%rip), %xmm1
    comisd %xmm1, %xmm0
    jb .Lnot_shocked
    
    # Check: D_i <= -0.1 * c_min
    movsd -24(%rbp), %xmm1
    mulsd .Lneg_tenth(%rip), %xmm1
    movsd -32(%rbp), %xmm2
    comisd %xmm2, %xmm1
    jae .Lshocked
    
.Lnot_shocked:
    xor %eax, %eax
    jmp .Lstore_shock
    
.Lshocked:
    mov $1, %eax
    
.Lstore_shock:
    mov %eax, (%r14, %r15, 8)
    inc %r15
    jmp .Lloop_i
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $16, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
.Lsign_mask:
    .quad 0x7fffffffffffffff
