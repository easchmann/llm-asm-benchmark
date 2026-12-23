.globl spark_shockdetect
.align 16
spark_shockdetect:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # xmm0 = tiny
    # rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    movsd %xmm0, %xmm15      # tiny
    mov %rdx, %r14           # shock
    
    cmp $1, %r12
    jl .Ldone
    
    xor %r15, %r15           # i = 0
    
.Lloop_i:
    cmp %r15, %r12
    jge .Ldone
    
    # Get cell indices: i-1, i, i+1
    # q[7*(j+1)+v] gives value v of cell j
    # For cell (i-1): q[7*((i-1)+1)+v] = q[7*i+v]
    # For cell i: q[7*(i+1)+v]
    # For cell (i+1): q[7*(i+2)+v]
    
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
    
    # Calculate c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    movapd %xmm1, %xmm0
    maxsd %xmm15, %xmm0
    movapd %xmm4, %xmm13
    mulsd %xmm2, %xmm13
    divsd %xmm0, %xmm13
    sqrtsd %xmm13, %xmm13
    
    # Calculate c_i
    movapd %xmm5, %xmm0
    maxsd %xmm15, %xmm0
    movapd %xmm8, %xmm14
    mulsd %xmm6, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    
    # Calculate c_{i+1}
    movapd %xmm9, %xmm0
    maxsd %xmm15, %xmm0
    movapd %xmm12, %xmm19
    mulsd %xmm10, %xmm19
    divsd %xmm0, %xmm19
    sqrtsd %xmm19, %xmm19
    
    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movapd %xmm2, %xmm20
    minsd %xmm6, %xmm20
    minsd %xmm10, %xmm20
    
    # c_min = min(c_{i-1}, c_i, c_{i+1})
    movapd %xmm13, %xmm21
    minsd %xmm14, %xmm21
    minsd %xmm19, %xmm21
    
    # D_i = (1/2)(u_{i+1} - u_{i-1})
    movapd %xmm11, %xmm22
    subsd %xmm3, %xmm22
    mulsd .Lhalf(%rip), %xmm22
    
    # G_i = |(1/2)(p_{i+1} - p_{i-1})|
    movapd %xmm10, %xmm23
    subsd %xmm2, %xmm23
    mulsd .Lhalf(%rip), %xmm23
    abssd %xmm23, %xmm23
    
    # Check: G_i >= 0.5 * p_min
    movapd %xmm20, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    comisd %xmm0, %xmm23
    jb .Lnot_shocked
    
    # Check: D_i <= -0.1 * c_min
    movapd %xmm21, %xmm0
    mulsd .Lneg_tenth(%rip), %xmm0
    comisd %xmm22, %xmm0
    jae .Lshocked
    
.Lnot_shocked:
    xor %eax, %eax
    jmp .Lstore_shock
    
.Lshocked:
    mov $1, %eax
    
.Lstore_shock:
    mov %rax, (%r14, %r15, 8)
    
    inc %r15
    jmp .Lloop_i
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
