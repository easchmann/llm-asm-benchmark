.text
.globl spark_cfldt
spark_cfldt:
    # rdi = n
    # rsi = q
    # xmm0 = dx
    # xmm1 = cfl
    # Return value in xmm0
    
    pxor %xmm2, %xmm2  # max_rate = 0.0
    
    test %rdi, %rdi
    jle .result
    
    xor %rcx, %rcx  # cell counter
    
.loop:
    cmp %rcx, %rdi
    jge .result
    
    # Calculate byte offset: 7 * cell_index * 8 = 56 * cell_index
    mov %rcx, %rax
    imul $56, %rax
    
    # Load data for this cell
    movsd (%rsi, %rax), %xmm3        # density at offset 0
    movsd 8(%rsi, %rax), %xmm4       # vx at offset 8
    movsd 32(%rsi, %rax), %xmm5      # pressure at offset 32
    movsd 40(%rsi, %rax), %xmm6      # gamma at offset 40
    
    # Compute |vx|
    movsd %xmm4, %xmm7
    pxor %xmm8, %xmm8               # xmm8 = 0.0
    comisd %xmm7, %xmm8              # Compare xmm7 with 0
    jae .vx_ok                        # Jump if xmm7 >= 0
    negsd %xmm7                       # Otherwise negate
.vx_ok:
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm6, %xmm8               # xmm8 = gamma
    mulsd %xmm5, %xmm8               # xmm8 = gamma * pressure
    divsd %xmm3, %xmm8               # xmm8 = gamma * pressure / density
    sqrtsd %xmm8, %xmm8              # xmm8 = sqrt(gamma * p / rho)
    
    # rate = |vx| + sqrt(gamma * p / rho)
    addsd %xmm8, %xmm7
    
    # rate /= dx
    divsd %xmm0, %xmm7
    
    # Update max_rate if current rate is larger
    comisd %xmm2, %xmm7              # Compare max_rate with rate
    jae .next                         # Jump if max_rate >= rate
    movsd %xmm7, %xmm2               # Update max_rate
    
.next:
    inc %rcx
    jmp .loop
    
.result:
    # Check if max_rate is zero
    pxor %xmm3, %xmm3
    comisd %xmm2, %xmm3              # Compare max_rate with 0
    jne .divide                       # Jump if max_rate != 0
    
    # max_rate == 0, return DBL_MAX
    movsd .dbl_max(%rip), %xmm0
    ret
    
.divide:
    # Return cfl / max_rate
    movsd %xmm1, %xmm0
    divsd %xmm2, %xmm0
    ret

.section .rodata
.align 8
.dbl_max:
    .double 1.7976931348623157e+308
