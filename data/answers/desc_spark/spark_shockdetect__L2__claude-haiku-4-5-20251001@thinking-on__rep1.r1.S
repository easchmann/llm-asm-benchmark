.globl spark_shockdetect
spark_shockdetect:
    push %rbx
    
    test %rdi, %rdi
    jle .Lend
    
    xor %rax, %rax          # loop counter: i = 0
    
.Lloop:
    cmp %rax, %rdi
    jle .Lend
    
    # Compute byte offset (each cell is 56 bytes)
    mov %rax, %rbx
    imul $56, %rbx
    
    # Cell addresses
    lea (%rsi, %rbx), %r8       # cell i-1
    lea 56(%r8), %r9            # cell i
    lea 112(%r8), %r10          # cell i+1
    
    # Compute sound speeds c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    
    # c[i-1]
    movsd 40(%r8), %xmm1        # gamma[i-1]
    mulsd 32(%r8), %xmm1        # * p[i-1]
    movsd 0(%r8), %xmm2         # rho[i-1]
    maxsd %xmm0, %xmm2          # max(rho[i-1], tiny)
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm13        # xmm13 = c[i-1]
    
    # c[i]
    movsd 40(%r9), %xmm1        # gamma[i]
    mulsd 32(%r9), %xmm1        # * p[i]
    movsd 0(%r9), %xmm2         # rho[i]
    maxsd %xmm0, %xmm2          # max(rho[i], tiny)
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm14        # xmm14 = c[i]
    
    # c[i+1]
    movsd 40(%r10), %xmm1       # gamma[i+1]
    mulsd 32(%r10), %xmm1       # * p[i+1]
    movsd 0(%r10), %xmm2        # rho[i+1]
    maxsd %xmm0, %xmm2          # max(rho[i+1], tiny)
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm15        # xmm15 = c[i+1]
    
    # Load pressures
    movsd 32(%r8), %xmm1        # p[i-1]
    movsd 32(%r9), %xmm2        # p[i]
    movsd 32(%r10), %xmm3       # p[i+1]
    
    # Compute p_min
    movapd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4          # xmm4 = p_min
    
    # Compute c_min
    movapd %xmm13, %xmm5
    minsd %xmm14, %xmm5
    minsd %xmm15, %xmm5         # xmm5 = c_min
    
    # Compute D_i = (1/2)(u[i+1] - u[i-1])
    movsd 8(%r10), %xmm6        # u[i+1]
    subsd 8(%r8), %xmm6         # u[i+1] - u[i-1]
    divsd two_const(%rip), %xmm6   # xmm6 = D_i
    
    # Compute G_i = |(1/2)(p[i+1] - p[i-1])|
    movsd 32(%r10), %xmm7       # p[i+1]
    subsd 32(%r8), %xmm7        # p[i+1] - p[i-1]
    divsd two_const(%rip), %xmm7
    andpd sign_mask(%rip), %xmm7  # xmm7 = G_i (absolute value)
    
    # Check condition 1: G_i >= 0.5 * p_min
    movapd %xmm4, %xmm8
    mulsd half_const(%rip), %xmm8  # xmm8 = 0.5 * p_min
    comisd %xmm8, %xmm7         # G_i compared to 0.5 * p_min
    jb .Lfail                  # jump if G_i < 0.5 * p_min
    
    # Check condition 2: D_i <= -0.1 * c_min
    movapd %xmm5, %xmm9
    mulsd neg_tenth_const(%rip), %xmm9  # xmm9 = -0.1 * c_min
    comisd %xmm9, %xmm6         # D_i compared to -0.1 * c_min
    ja .Lfail                  # jump if D_i > -0.1 * c_min
    
    # Both conditions satisfied
    mov $1, %r8
    jmp .Lstore
    
.Lfail:
    xor %r8, %r8
    
.Lstore:
    mov %r8, (%rcx, %rax, 8)    # shock[i] = r8
    inc %rax
    jmp .Lloop
    
.Lend:
    pop %rbx
    ret

.section .rodata
.align 16
sign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0xFFFFFFFFFFFFFFFF

.align 8
half_const:
    .quad 0x3FE0000000000000

two_const:
    .quad 0x4000000000000000

neg_tenth_const:
    .quad 0xBFB999999999999A
