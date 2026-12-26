.globl spark_shockdetect

.section .rodata
.align 8
dbl_max: .quad 0x7fefffffffffffff  # DBL_MAX
dbl_half: .quad 0x3fe0000000000000 # 0.5
dbl_one_tenth: .quad 0x3fb999999999999a # 0.1
dbl_neg_zero: .quad 0x8000000000000000 # -0.0

.text
spark_shockdetect:
    # Arguments:
    # rdi = n
    # rsi = q
    # xmm0 = tiny (double)
    # rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    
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
    
    lea dbl_max(%rip), %r14  # r14 = address of constants
    
.loop_i:
    cmp %r10, %r12
    jle .end
    
    # Compute min pressure and min sound speed over i-1, i, i+1
    movsd (%r14), %xmm1      # xmm1 = DBL_MAX for minp
    movsd (%r14), %xmm2      # xmm2 = DBL_MAX for minc
    
    # Helper macro-like: compute for each of i-1, i, i+1
    # First iteration: ii = i-1
    mov %r10, %rax
    sub $1, %rax
    add $1, %rax             # (i-1+1) = i, but we want offset for cell i-1
    # Actually: Q(i,v) = q[7*(i+1)+v], so Q(i-1,v) = q[7*((i-1)+1)+v] = q[7*i+v]
    mov %r10, %rax
    add $1, %rax             # Add G=1 for cell 0, so for cell i-1: (i-1)+1 = i
    imul $56, %rax           # 7 * 8 = 56
    
    # Pressure at i-1
    movsd 32(%r13, %rax), %xmm3  # xmm3 = Q(i-1, PRES) at offset 32
    minsd %xmm3, %xmm1
    
    # Sound speed at i-1
    movsd (%r13, %rax), %xmm4    # xmm4 = Q(i-1, DENS)
    movsd 40(%r13, %rax), %xmm5  # xmm5 = Q(i-1, GAMC)
    movsd 32(%r13, %rax), %xmm6  # xmm6 = Q(i-1, PRES)
    mulsd %xmm6, %xmm5           # xmm5 = gamma * pres
    
    movsd -8(%rbp), %xmm7        # xmm7 = tiny
    movsd %xmm4, %xmm8           # xmm8 = dens
    comisd %xmm7, %xmm8
    jge .use_dens_im1
    movsd %xmm7, %xmm8           # Use tiny instead
.use_dens_im1:
    divsd %xmm8, %xmm5           # xmm5 = gamma * pres / dens
    sqrtsd %xmm5, %xmm5
    minsd %xmm5, %xmm2
    
    # Second iteration: ii = i
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    
    movsd 32(%r13, %rax), %xmm3
    minsd %xmm3, %xmm1
    
    movsd (%r13, %rax), %xmm4
    movsd 40(%r13, %rax), %xmm5
    movsd 32(%r13, %rax), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -8(%rbp), %xmm7
    movsd %xmm4, %xmm8
    comisd %xmm7, %xmm8
    jge .use_dens_i0
    movsd %xmm7, %xmm8
.use_dens_i0:
    divsd %xmm8, %xmm5
    sqrtsd %xmm5, %xmm5
    minsd %xmm5, %xmm2
    
    # Third iteration: ii = i+1
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    
    movsd 32(%r13, %rax), %xmm3
    minsd %xmm3, %xmm1
    
    movsd (%r13, %rax), %xmm4
    movsd 40(%r13, %rax), %xmm5
    movsd 32(%r13, %rax), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd -8(%rbp), %xmm7
    movsd %xmm4, %xmm8
    comisd %xmm7, %xmm8
    jge .use_dens_ip1
    movsd %xmm7, %xmm8
.use_dens_ip1:
    divsd %xmm8, %xmm5
    sqrtsd %xmm5, %xmm5
    minsd %xmm5, %xmm2
    
    # xmm1 = minp, xmm2 = minc
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm3   # xmm3 = Q(i+1, VELX)
    
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm4   # xmm4 = Q(i-1, VELX)
    
    subsd %xmm4, %xmm3
    movsd 8(%r14), %xmm5         # xmm5 = 0.5
    mulsd %xmm5, %xmm3           # xmm3 = divv
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4  # xmm4 = Q(i+1, PRES)
    
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5  # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4
    movsd 8(%r14), %xmm5         # xmm5 = 0.5
    mulsd %xmm5, %xmm4           # xmm4 = gradp
    
    # Take absolute value of gradp
    movsd %xmm4, %xmm5
    comisd 16(%r14), %xmm5       # Compare with -0.0
    jge .gradp_pos
    movsd %xmm4, %xmm5
    xorpd 16(%r14), %xmm5        # Flip sign using XOR with -0.0
    movsd %xmm5, %xmm4
.gradp_pos:
    # xmm4 = abs(gradp)
    
    # Compute 0.5 * minp
    movsd 8(%r14), %xmm5         # xmm5 = 0.5
    mulsd %xmm1, %xmm5           # xmm5 = 0.5 * minp
    
    # Check: gradp >= 0.5 * minp
    comisd %xmm5, %xmm4
    jb .cond1_false
    
    # Compute -0.1 * minc
    movsd 12(%r14), %xmm5        # xmm5 = 0.1
    mulsd %xmm2, %xmm5           # xmm5 = 0.1 * minc
    
    # Negate to get -0.1 * minc
    xorpd 16(%r14), %xmm5        # xmm5 = -0.1 * minc
    
    # Check: -(0.1 * minc) >= divv, i.e., -0.1*minc >= divv
    comisd %xmm3, %xmm5
    jb .cond1_false
    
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
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $16, %rsp
    pop %rbp
    ret
