.section .text
.globl spark_cfldt

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n
# rsi = q (pointer to array of doubles)
# xmm0 = dx
# xmm1 = cfl

spark_cfldt:
    push %rbp
    mov %rsp, %rbp
    sub $48, %rsp                # Space for local variables
    
    # Save dx and cfl on stack
    movsd %xmm0, -8(%rbp)        # dx at -8(%rbp)
    movsd %xmm1, -16(%rbp)       # cfl at -16(%rbp)
    
    # Initialize max_rate to 0.0
    xorpd %xmm2, %xmm2           # xmm2 = max_rate = 0.0
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .return_max_double
    
    xor %rax, %rax               # rax = i = 0
    
.loop_cells:
    cmp %rax, %rdi
    jge .loop_end
    
    # Calculate offset: 7*i*8 bytes
    mov %rax, %rcx
    imul $56, %rcx               # 7 * 8 = 56 bytes per cell
    
    # Load values from q[7*i+v]
    movsd (%rsi, %rcx), %xmm3    # xmm3 = density (q[7*i + 0])
    movsd 8(%rsi, %rcx), %xmm4   # xmm4 = vx (q[7*i + 1])
    movsd 32(%rsi, %rcx), %xmm5  # xmm5 = pressure (q[7*i + 4])
    movsd 40(%rsi, %rcx), %xmm6  # xmm6 = gamma (q[7*i + 5])
    
    # Calculate sound speed: sqrt(gamma * pressure / density)
    movsd %xmm6, %xmm7
    mulsd %xmm5, %xmm7           # xmm7 = gamma * pressure
    divsd %xmm3, %xmm7           # xmm7 = gamma * pressure / density
    sqrtsd %xmm7, %xmm7          # xmm7 = sqrt(gamma * pressure / density)
    
    # Calculate absolute value of vx
    movsd %xmm4, %xmm8
    # Use pand with sign bit mask to get absolute value
    mov $0x7fffffffffffffff, %r8
    movq %r8, %xmm9
    andpd %xmm9, %xmm8           # xmm8 = |vx|
    
    # rate = |vx| + sound_speed
    addsd %xmm7, %xmm8           # xmm8 = |vx| + sound_speed
    
    # rate = rate / dx
    movsd -8(%rbp), %xmm0        # Load dx
    divsd %xmm0, %xmm8           # xmm8 = rate / dx
    
    # Update max_rate if rate > max_rate
    comisd %xmm8, %xmm2          # Compare max_rate with rate
    jae .skip_update              # if max_rate >= rate, skip
    movsd %xmm8, %xmm2           # max_rate = rate
    
.skip_update:
    inc %rax
    jmp .loop_cells
    
.loop_end:
    # Check if max_rate is zero
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm2          # Compare 0.0 with max_rate
    je .return_max_double        # if max_rate == 0.0, return DBL_MAX
    
    # Return cfl / max_rate
    movsd -16(%rbp), %xmm0       # Load cfl
    divsd %xmm2, %xmm0           # xmm0 = cfl / max_rate
    jmp .cleanup
    
.return_max_double:
    # Return DBL_MAX
    mov $0x7fefffffffffffff, %rax
    movq %rax, %xmm0
    
.cleanup:
    add $48, %rsp
    pop %rbp
    ret
