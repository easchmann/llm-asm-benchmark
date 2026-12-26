.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    movsd %xmm0, 56(%rsp)    # tiny
    mov %rdx, %r15           # shock
    
    xor %r8, %r8             # i = 0
    
.Lloop:
    cmp %r8, %r12
    jge .Ldone
    
    # Compute cell base indices in double array
    # For cell i: base index is 7*(i+1), so cell indices are 7*i, 7*(i+1), 7*(i+2)
    mov %r8, %r9
    add $1, %r9
    imul $7, %r9             # 7*(i+1) - base for cell i
    
    mov %r9, %r10
    sub $7, %r10             # 7*i - base for cell i-1
    
    mov %r9, %r11
    add $7, %r11             # 7*(i+2) - base for cell i+1
    
    # Load density, u, p, gamma for cells i-1, i, i+1
    movsd (%r13,%r10,8), %xmm0      # rho[i-1]
    movsd (%r13,%r9,8), %xmm1       # rho[i]
    movsd (%r13,%r11,8), %xmm2      # rho[i+1]
    
    movsd 8(%r13,%r10,8), %xmm3     # u[i-1]
    movsd 8(%r13,%r9,8), %xmm4      # u[i]
    movsd 8(%r13,%r11,8), %xmm5     # u[i+1]
    
    movsd 32(%r13,%r10,8), %xmm6    # p[i-1]
    movsd 32(%r13,%r9,8), %xmm7     # p[i]
    movsd 32(%r13,%r11,8), %xmm8    # p[i+1]
    
    movsd 40(%r13,%r10,8), %xmm9    # gamma[i-1]
    movsd 40(%r13,%r9,8), %xmm10    # gamma[i]
    movsd 40(%r13,%r11,8), %xmm11   # gamma[i+1]
    
    # Save u and p values for later use
    movsd %xmm3, (%rsp)
    movsd %xmm5, 8(%rsp)
    movsd %xmm6, 16(%rsp)
    movsd %xmm8, 24(%rsp)
    
    movsd 56(%rsp), %xmm12          # reload tiny
    
    # Compute sound speeds: c_j = sqrt(gamma_j * p_j / max(rho_j, tiny))
    
    # c[i-1]
    movsd %xmm0, %xmm13
    maxsd %xmm12, %xmm13
    movsd %xmm9, %xmm14
    mulsd %xmm6, %xmm14
    divsd %xmm13, %xmm14
    sqrtsd %xmm14, %xmm14   # xmm14 = c[i-1]
    
    # c[i]
    movsd %xmm1, %xmm13
    maxsd %xmm12, %xmm13
    movsd %xmm10, %xmm3
    mulsd %xmm7, %xmm3
    divsd %xmm13, %xmm3
    sqrtsd %xmm3, %xmm3     # xmm3 = c[i]
    
    # c[i+1]
    movsd %xmm2, %xmm13
    maxsd %xmm12, %xmm13
    movsd %xmm11, %xmm4
    mulsd %xmm8, %xmm4
    divsd %xmm13, %xmm4
    sqrtsd %xmm4, %xmm4     # xmm4 = c[i+1]
    
    # c_min = min(c[i-1], c[i], c[i+1])
    minsd %xmm3, %xmm14
    minsd %xmm4, %xmm14     # xmm14 = c_min
    
    # p_min = min(p[i-1], p[i], p[i+1])
    minsd %xmm7, %xmm6
    minsd %xmm8, %xmm6      # xmm6 = p_min
    
    # D_i = 0.5 * (u[i+1] - u[i-1])
    movsd 8(%rsp), %xmm0
    subsd (%rsp), %xmm0
    mulsd .LC_half(%rip), %xmm0    # xmm0 = D_i
    
    # G_i = |0.5 * (p[i+1] - p[i-1])|
    movsd 24(%rsp), %xmm1
    subsd 16(%rsp), %xmm1
    mulsd .LC_half(%rip), %xmm1
    
    # Take absolute value
    andpd .LC_absmask(%rip), %xmm1  # xmm1 = G_i
    
    # Check condition 1: G_i >= 0.5 * p_min
    movsd %xmm6, %xmm2
    mulsd .LC_half(%rip), %xmm2
    comisd %xmm2, %xmm1
    jb .Lshock0
    
    # Check condition 2: D_i <= -0.1 * c_min
    movsd %xmm14, %xmm2
    mulsd .LC_neg_tenth(%rip), %xmm2
    comisd %xmm2, %xmm0
    ja .Lshock0
    
    # Both conditions true: shock[i] = 1
    movq $1, (%r15,%r8,8)
    jmp .Lnext
    
.Lshock0:
    # Condition false: shock[i] = 0
    movq $0, (%r15,%r8,8)
    
.Lnext:
    inc %r8
    jmp .Lloop
    
.Ldone:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 8
.LC_half:
    .double 0.5
.LC_neg_tenth:
    .double -0.1
.LC_absmask:
    .quad 0x7FFFFFFFFFFFFFFF
