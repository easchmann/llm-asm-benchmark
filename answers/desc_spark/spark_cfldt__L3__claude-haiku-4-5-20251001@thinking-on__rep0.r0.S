.globl spark_cfldt
spark_cfldt:
    # Initialize max_rate to 0
    xorpd %xmm2, %xmm2
    
    # Load absolute value mask into xmm9
    movq .abs_mask(%rip), %r9
    movq %r9, %xmm9
    
    # Initialize loop counter
    xor %r8, %r8
    
.loop:
    cmp %rdi, %r8
    jge .loop_done
    
    # Calculate address of cell i: rax = q + 56*i (56 = 7*8)
    imul $56, %r8, %rax
    add %rsi, %rax
    
    # Load density, v_x, pressure, gamma
    movsd (%rax), %xmm3
    movsd 8(%rax), %xmm4
    movsd 32(%rax), %xmm5
    movsd 40(%rax), %xmm6
    
    # Calculate sound_speed = sqrt(gamma * pressure / density)
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm3, %xmm7
    sqrtsd %xmm7, %xmm7
    
    # Calculate abs(v_x) by clearing sign bit
    movsd %xmm4, %xmm8
    andpd %xmm9, %xmm8
    
    # rate = abs(v_x) + sound_speed
    addsd %xmm7, %xmm8
    
    # rate /= dx
    divsd %xmm0, %xmm8
    
    # Update max_rate if rate > max_rate
    comisd %xmm2, %xmm8
    jbe .skip_update
    movsd %xmm8, %xmm2
    
.skip_update:
    inc %r8
    jmp .loop
    
.loop_done:
    # Check if max_rate == 0
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm2
    je .return_max_double
    
    # Return cfl / max_rate
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    ret
    
.return_max_double:
    movsd .dbl_max(%rip), %xmm0
    ret

.section .rodata
.align 8
.abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.dbl_max:
    .quad 0x7FEFFFFFFFFFFFFF
