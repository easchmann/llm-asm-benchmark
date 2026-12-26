.globl spark_shockdetect
.align 16
spark_shockdetect:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # xmm0 = tiny
    # rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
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
    
    # Cell i-1 is at q[7*i], cell i at q[7*(i+1)], cell i+1 at q[7*(i+2)]
    
    # Load cell i-1: offset 7*i*8 = 56*i
    mov %r15, %rax
    imul $56, %rax           # 56*i
    add %r13, %rax           # q + 56*i
    movsd 0(%rax), %xmm1     # rho_{i-1}
    movsd 8(%rax), %xmm3     # u_{i-1}
    movsd 32(%rax), %xmm2    # p_{i-1}
    movsd 40(%rax), %xmm4    # gamma_{i-1}
    
    # Load cell i: offset 7*(i+1)*8 = 56*(i+1)
    mov %r15, %rax
    imul $56, %rax
    add $56, %rax            # 56*(i+1)
    add %r13, %rax           # q + 56*(i+1)
    movsd 0(%rax), %xmm5     # rho_i
    movsd 8(%rax), %xmm7     # u_i
    movsd 32(%rax), %xmm6    # p_i
    movsd 40(%rax), %xmm8    # gamma_i
    
    # Load cell i+1: offset 7*(i+2)*8 = 56*(i+2)
    mov %r15, %rax
    imul $56, %rax
    add $112, %rax           # 56*(i+2)
    add %r13, %rax           # q + 56*(i+2)
    movsd 0(%rax), %xmm9     # rho_{i+1}
    movsd 8(%rax), %xmm11    # u_{i+1}
    movsd 32(%rax), %xmm10   # p_{i+1}
    movsd 40(%rax), %xmm12   # gamma_{i+1}
    
    # Calculate c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    movsd %xmm1, %xmm0
    maxsd -8(%rbp), %xmm0    # max(rho_{i-1}, tiny)
    movsd %xmm4, %xmm13
    mulsd %xmm2, %xmm13      # gamma_{i-1} * p_{i-1}
    divsd %xmm0, %xmm13      # divide by max(rho, tiny)
    sqrtsd %xmm13, %xmm13    # c_{i-1}
    
    # Calculate c_i = sqrt(gamma_i * p_i / max(rho_i, tiny))
    movsd %xmm5, %xmm0
    maxsd -8(%rbp), %xmm0
    movsd %xmm8, %xmm14
    mulsd %xmm6, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14    # c_i
    
    # Calculate c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny))
    movsd %xmm9, %xmm0
    maxsd -8(%rbp), %xmm0
    movsd %xmm12, %xmm15
    mulsd %xmm10, %xmm15
    divsd %xmm0, %xmm15
    sqrtsd %xmm15, %xmm15    # c_{i+1}
    
    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd %xmm2, %xmm0
    minsd %xmm6, %xmm0
    minsd %xmm10, %xmm0
    movsd %xmm0, -16(%rbp)   # p_min
    
    # c_min = min(c_{i-1}, c_i, c_{i+1})
    movsd %xmm13, %xmm0
    minsd %xmm14, %xmm0
    minsd %xmm15, %xmm0
    movsd %xmm0, -24(%rbp)   # c_min
    
    # D_i = (1/2)(u_{i+1} - u_{i-1})
    movsd %xmm11, %xmm0
    subsd %xmm3, %xmm0       # u_{i+1} - u_{i-1}
    mulsd .Lhalf(%rip), %xmm0
    movsd %xmm0, -32(%rbp)   # D_i
    
    # G_i = |(1/2)(p_{i+1} - p_{i-1})|
    movsd %xmm10, %xmm0
    subsd %xmm2, %xmm0       # p_{i+1} - p_{i-1}
    mulsd .Lhalf(%rip), %xmm0
    # Take absolute value
    movsd .Lsign_mask(%rip), %xmm1
    andpd %xmm1, %xmm0       # abs value
    movsd %xmm0, -40(%rbp)   # G_i
    
    # Check condition 1: G_i >= 0.5 * p_min
    movsd -40(%rbp), %xmm0   # G_i
    movsd -16(%rbp), %xmm1   # p_min
    mulsd .Lhalf(%rip), %xmm1 # 0.5 * p_min
    comisd %xmm1, %xmm0      # compare G_i with 0.5*p_min
    jb .Lnot_shocked         # if G_i < 0.5*p_min, not shocked
    
    # Check condition 2: D_i <= -0.1 * c_min
    movsd -24(%rbp), %xmm1   # c_min
    mulsd .Lneg_tenth(%rip), %xmm1 # -0.1 * c_min
    movsd -32(%rbp), %xmm2   # D_i
    comisd %xmm2, %xmm1      # compare -0.1*c_min with D_i
    jae .Lshocked            # if -0.1*c_min >= D_i, shocked
    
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
    add $64, %rsp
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
