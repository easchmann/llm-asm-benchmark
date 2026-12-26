.globl spark_shockdetect

.section .rodata
.align 8
dbl_max: .quad 0x7fefffffffffffff  # DBL_MAX
dbl_half: .quad 0x3fe0000000000000 # 0.5
dbl_one_tenth: .quad 0x3fb999999999999a # 0.1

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
    lea dbl_max(%rip), %rax
    movsd (%rax), %xmm1      # xmm1 = DBL_MAX for minp
    movsd (%rax), %xmm2      # xmm2 = DBL_MAX for minc
    movsd 8(%rax), %xmm14    # xmm14 = 0.5
    movsd 16(%rax), %xmm13   # xmm13 = 0.1
    movsd -8(%rbp), %xmm15   # xmm15 = tiny
    
    # Loop over ii = i-1, i, i+1
    mov $-1, %r11            # r11 = offset (-1, 0, 1)
    
.loop_ii:
    cmp $2, %r11
    jg .end_loop_ii
    
    # Compute cell index in q: Q(i+r11, v) = q[7*((i+r11)+1)+v]
    mov %r10, %rax
    add %r11, %rax           # rax = i + r11
    add $1, %rax             # rax = i + r11 + 1 (G=1)
    imul $56, %rax           # rax = byte offset to cell (7*8=56)
    
    # Get density and pressure
    movsd (%r13, %rax), %xmm3    # xmm3 = density
    movsd 32(%r13, %rax), %xmm4  # xmm4 = pressure (field 4, offset 32)
    
    # Update minp
    minsd %xmm4, %xmm1
    
    # Compute sound speed: sqrt(gamma * pressure / max(density, tiny))
    movsd 40(%r13, %rax), %xmm5  # xmm5 = gamma (field 5, offset 40)
    
    # max(density, tiny): use cmov with integer regs after bit casting
    movsd %xmm3, %xmm6
    comisd %xmm15, %xmm6
    ja .density_gt_tiny
    # density <= tiny, use tiny
    movsd %xmm15, %xmm3
    jmp .have_denom
.density_gt_tiny:
    # density > tiny, keep xmm3
.have_denom:
    
    # gamma * pressure / density
    mulsd %xmm4, %xmm5           # xmm5 = gamma * pressure
    divsd %xmm3, %xmm5           # xmm5 = gamma * pressure / density
    sqrtsd %xmm5, %xmm5          # xmm5 = sqrt(...)
    
    # Update minc
    minsd %xmm5, %xmm2
    
    inc %r11
    jmp .loop_ii
    
.end_loop_ii:
    # xmm1 = minp, xmm2 = minc, xmm14 = 0.5, xmm13 = 0.1, xmm15 = tiny
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX) at offset 56*(i+2) + 8
    mov %r10, %rax
    add $2, %rax
    add $1, %rax             # i + 3
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm3   # xmm3 = Q(i+1, VELX)
    
    # Q(i-1, VELX) at offset 56*i + 8
    mov %r10, %rax
    add $1, %rax             # i (for i-1: (i-1)+1 = i)
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm4   # xmm4 = Q(i-1, VELX)
    
    subsd %xmm4, %xmm3           # xmm3 = Q(i+1, VELX) - Q(i-1, VELX)
    mulsd %xmm14, %xmm3          # xmm3 = divv = 0.5 * (...)
    
    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # Q(i+1, PRES) at offset 56*(i+3) + 32
    mov %r10, %rax
    add $2, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4  # xmm4 = Q(i+1, PRES)
    
    # Q(i-1, PRES) at offset 56*i + 32
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5  # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4           # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    mulsd %xmm14, %xmm4          # xmm4 = gradp = 0.5 * (...)
    
    # Take absolute value of gradp
    movsd %xmm4, %xmm5
    pxor %xmm7, %xmm7
    comisd %xmm7, %xmm5
    jae .gradp_already_pos
    # gradp < 0, negate it
    xorpd %xmm4, %xmm4
    subsd %xmm5, %xmm4
.gradp_already_pos:
    # xmm4 = abs(gradp)
    
    # Check condition 1: gradp >= 0.5 * minp
    movsd %xmm1, %xmm5
    mulsd %xmm14, %xmm5          # xmm5 = 0.5 * minp
    comisd %xmm5, %xmm4
    jb .cond_false
    
    # Check condition 2: -(0.1 * minc) >= divv
    movsd %xmm2, %xmm6
    mulsd %xmm13, %xmm6           # xmm6 = 0.1 * minc
    xorpd %xmm4, %xmm4
    subsd %xmm6, %xmm4            # xmm4 = -(0.1 * minc)
    
    comisd %xmm3, %xmm4
    jb .cond_false
    
    mov $1, %rax
    jmp .store_result
    
.cond_false:
    xor %rax, %rax
    
.store_result:
    mov %rax, (%rbx, %r10, 8)
    
    inc %r10
    jmp .loop_i
    
.end:
    pop %r13
    pop %r12
    pop %rbx
    add $16, %rsp
    pop %rbp
    ret
