.globl spark_cfldt

spark_cfldt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    # We need to find the maximum of |vx| + c over all cells,
    # where c = sqrt(gamma * p / rho)
    
    # Setup: initialize max_rate to 0.0
    xorpd %xmm2, %xmm2          # xmm2 = 0.0 (max_rate)
    
    # Loop counter
    xor %rax, %rax              # i = 0
    
.loop:
    cmp %rax, %rdi              # compare i with n
    jge .done_loop
    
    # Calculate offset: 7*i*8 (since each value is 8 bytes)
    mov %rax, %rcx
    imul $7, %rcx
    imul $8, %rcx               # rcx = 7*i*8
    
    # Load values from q[7*i + v]
    # v=0: density at q + rcx
    movsd (%rsi,%rcx), %xmm3    # xmm3 = rho
    
    # v=1: x-velocity at q + rcx + 8
    movsd 8(%rsi,%rcx), %xmm4   # xmm4 = vx
    
    # v=4: pressure at q + rcx + 32
    movsd 32(%rsi,%rcx), %xmm5  # xmm5 = p
    
    # v=5: gamma at q + rcx + 40
    movsd 40(%rsi,%rcx), %xmm6  # xmm6 = gamma
    
    # Calculate |vx|
    movsd %xmm4, %xmm7
    andpd .LC0(%rip), %xmm7     # xmm7 = |vx| (clear sign bit)
    
    # Calculate sound speed: sqrt(gamma * p / rho)
    movsd %xmm6, %xmm8          # xmm8 = gamma
    mulsd %xmm5, %xmm8          # xmm8 = gamma * p
    divsd %xmm3, %xmm8          # xmm8 = gamma * p / rho
    sqrtsd %xmm8, %xmm8         # xmm8 = sqrt(gamma * p / rho)
    
    # Add |vx| + c
    addsd %xmm8, %xmm7          # xmm7 = |vx| + c
    
    # Multiply by 1/dx: rate = (|vx| + c) / dx
    divsd %xmm0, %xmm7          # xmm7 = (|vx| + c) / dx
    
    # Update max_rate
    maxsd %xmm7, %xmm2          # xmm2 = max(max_rate, rate)
    
    # Increment counter
    inc %rax
    jmp .loop
    
.done_loop:
    # Now xmm2 contains max_rate
    # Check if max_rate is zero
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2        # compare max_rate with 0.0
    je .return_dbl_max
    
    # Return cfl / max_rate
    movsd %xmm1, %xmm0          # xmm0 = cfl
    divsd %xmm2, %xmm0          # xmm0 = cfl / max_rate
    ret
    
.return_dbl_max:
    # Return DBL_MAX
    movsd .LC1(%rip), %xmm0     # xmm0 = DBL_MAX
    ret

.section .data
.align 8
.LC0:
    # Mask for clearing sign bit (creates absolute value)
    .quad 0x7fffffffffffffff
.LC1:
    # DBL_MAX (1.7976931348623157e+308)
    .quad 0x7fefffffffffffff
