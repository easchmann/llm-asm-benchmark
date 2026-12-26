.globl spark_shockdetect

spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q
    # xmm0 = tiny (double)
    # rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock
    
    # Early exit if n <= 0
    test %rdi, %rdi
    jle .end
    
    movsd %xmm0, -8(%rbp)    # Save tiny on stack
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %rbx           # rbx = shock
    xor %r10, %r10           # r10 = i (loop counter)
    
.loop_i:
    cmp %r10, %r12
    jle .end
    
    # Compute min pressure and min sound speed over i-1, i, i+1
    movsd $0x1.fffffffffffffp+1023, %xmm1  # xmm1 = DBL_MAX for minp
    movsd $0x1.fffffffffffffp+1023, %xmm2  # xmm2 = DBL_MAX for minc
    
    # Loop over ii = i-1, i, i+1
    mov %r10, %r11
    sub $1, %r11             # r11 = i - 1
    
    # First iteration: ii = i-1
    mov %r11, %rax
    add $1, %rax             # Add G=1
    imul $56, %rax           # 7 * 8 * (i-1+1) = 56 * (i-1+1)
    movsd (%r13, %rax), %xmm3  # xmm3 = Q(i-1, PRES)
    minsd %xmm3, %xmm1      # minp = min(minp, p)
    
    # Compute sound speed for ii = i-1
    movsd (%r13, %rax), %xmm4  # xmm4 = Q(i-1, DENS)
    movsd 40(%r13, %rax), %xmm5 # xmm5 = Q(i-1, GAMC)
    movsd 32(%r13, %rax), %xmm6 # xmm6 = Q(i-1, PRES)
    mulsd %xmm6, %xmm5       # xmm5 = gamma * pres
    movsd -8(%rbp), %xmm7    # xmm7 = tiny
    cmpsd %xmm7, %xmm4       # Compare dens > tiny
    movsd %xmm7, %xmm8
    cmpsd %xmm7, %xmm4, %xmm9 # Set condition based on comparison
    
    # Handle density: use max(dens, tiny)
    movsd %xmm4, %xmm8
    comisd %xmm7, %xmm8
    jge .use_dens_i1
    movsd %xmm7, %xmm8
.use_dens_i1:
    divsd %xmm8, %xmm5       # xmm5 = gamma * pres / dens
    sqrtsd %xmm5, %xmm5      # xmm5 = sound speed
    minsd %xmm5, %xmm2      # minc = min(minc, c)
    
    # Second iteration: ii = i
    mov %r10, %rax
    add $1, %rax             # Add G=1
    imul $56, %rax           # 56 * i
    movsd 32(%r13, %rax), %xmm3  # xmm3 = Q(i, PRES)
    minsd %xmm3, %xmm1      # minp = min(minp, p)
    
    # Compute sound speed for ii = i
    movsd (%r13, %rax), %xmm4   # xmm4 = Q(i, DENS)
    movsd 40(%r13, %rax), %xmm5  # xmm5 = Q(i, GAMC)
    movsd 32(%r13, %rax), %xmm6  # xmm6 = Q(i, PRES)
    mulsd %xmm6, %xmm5          # xmm5 = gamma * pres
    movsd -8(%rbp), %xmm7       # xmm7 = tiny
    movsd %xmm4, %xmm8
    comisd %xmm7, %xmm8
    jge .use_dens_i2
    movsd %xmm7, %xmm8
.use_dens_i2:
    divsd %xmm8, %xmm5       # xmm5 = gamma * pres / dens
    sqrtsd %xmm5, %xmm5      # xmm5 = sound speed
    minsd %xmm5, %xmm2      # minc = min(minc, c)
    
    # Third iteration: ii = i+1
    mov %r10, %rax
    add $2, %rax             # Add G=1 and +1
    imul $56, %rax           # 56 * (i+1)
    movsd 32(%r13, %rax), %xmm3  # xmm3 = Q(i+1, PRES)
    minsd %xmm3, %xmm1      # minp = min(minp, p)
    
    # Compute sound speed for ii = i+1
    movsd (%r13, %rax), %xmm4   # xmm4 = Q(i+1, DENS)
    movsd 40(%r13, %rax), %xmm5  # xmm5 = Q(i+1, GAMC)
    movsd 32(%r13, %rax), %xmm6  # xmm6 = Q(i+1, PRES)
    mulsd %xmm6, %xmm5          # xmm5 = gamma * pres
    movsd -8(%rbp), %xmm7       # xmm7 = tiny
    movsd %xmm4, %xmm8
    comisd %xmm7, %xmm8
    jge .use_dens_i3
    movsd %xmm7, %xmm8
.use_dens_i3:
    divsd %xmm8, %xmm5       # xmm5 = gamma * pres / dens
    sqrtsd %xmm5, %xmm5      # xmm5 = sound speed
    minsd %xmm5, %xmm2      # minc = min(minc, c)
    
    # xmm1 = minp, xmm2 = minc
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm3   # xmm3 = Q(i+1, VELX)
    
    mov %r10, %rax
    sub $1, %rax
    add $1, %rax             # i-1+1 = i
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm4   # xmm4 = Q(i-1, VELX)
    
    subsd %xmm4, %xmm3       # xmm3 = Q(i+1, VELX) - Q(i-1, VELX)
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm3       # xmm3 = divv = 0.5 * ...
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4  # xmm4 = Q(i+1, PRES)
    
    mov %r10, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5  # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4       # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    movsd $0.5, %xmm5
    mulsd %xmm5, %xmm4       # xmm4 = gradp
    
    # Take absolute value of gradp
    movsd $-0.0, %xmm5
    xorpd %xmm5, %xmm4       # This flips sign, use different approach
    movsd %xmm4, %xmm5
    comisd $0.0, %xmm5
    jge .gradp_pos
    movsd $-1.0, %xmm5
    mulsd %xmm5, %xmm4
.gradp_pos:
    # xmm4 = abs(gradp)
    
    # Compute 0.5 * minp
    movsd $0.5, %xmm5
    mulsd %xmm1, %xmm5       # xmm5 = 0.5 * minp
    
    # Check: gradp >= 0.5 * minp
    comisd %xmm5, %xmm4
    jl .cond1_false
    
    # Compute -0.1 * minc
    movsd $0.1, %xmm5
    mulsd %xmm2, %xmm5       # xmm5 = 0.1 * minc
    movsd $-1.0, %xmm6
    mulsd %xmm6, %xmm5       # xmm5 = -0.1 * minc
    
    # Check: -(0.1 * minc) >= divv, i.e., -0.1*minc >= divv
    comisd %xmm3, %xmm5
    jl .cond1_false
    
    # Both conditions true
    mov $1, %rax
    jmp .store_shock
    
.cond1_false:
    xor %rax, %rax
    
.store_shock:
    mov %rax, (%rbx, %r10, 8)
    
    inc %r10
    jmp .loop_i
    
.end:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
