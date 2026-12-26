.globl spark_shockdetect

.section .rodata
.align 8
dbl_max_bits: .quad 0x7fefffffffffffff
dbl_half: .quad 0x3fe0000000000000
dbl_one_tenth: .quad 0x3fb999999999999a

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
    
    # Load constants
    movsd dbl_max_bits(%rip), %xmm10     # xmm10 = DBL_MAX
    movsd dbl_half(%rip), %xmm11        # xmm11 = 0.5
    movsd dbl_one_tenth(%rip), %xmm12   # xmm12 = 0.1
    
    xor %r10, %r10           # r10 = i (loop counter)
    
.loop_i:
    cmp %r10, %r12
    jle .end
    
    # Compute min pressure and min sound speed over i-1, i, i+1
    movsd %xmm10, %xmm1      # xmm1 = DBL_MAX for minp
    movsd %xmm10, %xmm2      # xmm2 = DBL_MAX for minc
    
    mov %r10, %r11
    sub $1, %r11             # r11 starts at i-1
    
.loop_ii:
    cmp %r10, %r11
    jg .end_loop_ii          # Loop while r11 <= i+1
    
    # Cell index in q: base_offset = 7 * (ii + 1) * 8 bytes
    mov %r11, %rax
    add $1, %rax             # ii + 1 (for guard cell)
    imul $56, %rax           # 7 * 8 = 56 bytes per cell
    
    # Get pressure (field 4, offset 32 bytes) and density (field 0, offset 0)
    movsd (%r13, %rax), %xmm3        # xmm3 = density
    movsd 32(%r13, %rax), %xmm4      # xmm4 = pressure
    
    # Update minp = min(minp, pressure)
    comisd %xmm4, %xmm1
    jbe .skip_minp_update
    movsd %xmm4, %xmm1
.skip_minp_update:
    
    # Compute sound speed: sqrt(gamma * pressure / max(density, tiny))
    movsd 40(%r13, %rax), %xmm5      # xmm5 = gamma (field 5, offset 40)
    movsd -8(%rbp), %xmm9            # xmm9 = tiny
    
    # max(density, tiny)
    movsd %xmm3, %xmm6
    comisd %xmm9, %xmm6
    jbe .use_tiny
    jmp .density_ok
.use_tiny:
    movsd %xmm9, %xmm6
.density_ok:
    
    # gamma * pressure / density
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7           # xmm7 = gamma * pressure
    divsd %xmm6, %xmm7           # xmm7 = gamma * pressure / density
    sqrtsd %xmm7, %xmm7          # xmm7 = sqrt(...)
    
    # Update minc = min(minc, sound)
    comisd %xmm7, %xmm2
    jbe .skip_minc_update
    movsd %xmm7, %xmm2
.skip_minc_update:
    
    add $1, %r11             # Next ii
    jmp .loop_ii
    
.end_loop_ii:
    # xmm1 = minp, xmm2 = minc
    
    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    
    # Q(i+1, VELX): cell i+1, field 1 (velocity x)
    mov %r10, %rax
    add $1, %rax             # i+1
    add $1, %rax             # add guard cell offset: (i+1)+1
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm3       # xmm3 = Q(i+1, VELX)
    
    # Q(i-1, VELX): cell i-1, field 1
    mov %r10, %rax
    sub $1, %rax             # i-1
    add $1, %rax             # add guard cell offset: (i-1)+1
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm4       # xmm4 = Q(i-1, VELX)
    
    subsd %xmm4, %xmm3               # xmm3 = Q(i+1, VELX) - Q(i-1, VELX)
    mulsd %xmm11, %xmm3              # xmm3 = divv = 0.5 * (...)
    
    # Compute gradp = 0.5 * |Q(i+1, PRES) - Q(i-1, PRES)|
    
    # Q(i+1, PRES): cell i+1, field 4
    mov %r10, %rax
    add $1, %rax             # i+1
    add $1, %rax             # add guard cell offset
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4      # xmm4 = Q(i+1, PRES)
    
    # Q(i-1, PRES): cell i-1, field 4
    mov %r10, %rax
    sub $1, %rax             # i-1
    add $1, %rax             # add guard cell offset
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5      # xmm5 = Q(i-1, PRES)
    
    subsd %xmm5, %xmm4               # xmm4 = Q(i+1, PRES) - Q(i-1, PRES)
    mulsd %xmm11, %xmm4              # xmm4 = gradp = 0.5 * (...)
    
    # Take absolute value of gradp
    movsd %xmm4, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jae .gradp_pos
    xorpd %xmm8, %xmm8
    subsd %xmm4, %xmm8
    movsd %xmm8, %xmm4
.gradp_pos:
    # xmm4 = abs(gradp)
    
    # Check condition 1: gradp >= 0.5 * minp
    movsd %xmm1, %xmm5
    mulsd %xmm11, %xmm5          # xmm5 = 0.5 * minp
    comisd %xmm5, %xmm4
    jb .cond_false
    
    # Check condition 2: -(0.1 * minc) >= divv
    # This means: divv <= -0.1 * minc
    movsd %xmm2, %xmm6
    mulsd %xmm12, %xmm6           # xmm6 = 0.1 * minc
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7            # xmm7 = -0.1 * minc
    
    comisd %xmm3, %xmm7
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
