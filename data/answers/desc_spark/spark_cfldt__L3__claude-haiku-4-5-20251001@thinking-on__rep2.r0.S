.section .text
.globl spark_cfldt

spark_cfldt:
    # rdi = n (number of cells)
    # rsi = q (pointer to array)
    # xmm0 = dx
    # xmm1 = cfl
    
    xorpd xmm2, xmm2        # xmm2 = max_rate = 0.0
    
    test rdi, rdi
    jz .return_dbl_max
    
    xor rcx, rcx            # rcx = i = 0
    
    # Load the absolute value mask
    movsd xmm7, [rip + .abs_mask]
    
.loop:
    # Calculate 7*i for indexing (in terms of doubles)
    mov rax, rcx
    imul rax, 7             # rax = 7*i
    
    # Load values for cell i
    # q[7*i + 0] = density
    # q[7*i + 1] = x-velocity
    # q[7*i + 4] = pressure
    # q[7*i + 5] = gamma
    movsd xmm3, [rsi + rax*8]           # xmm3 = rho
    movsd xmm4, [rsi + rax*8 + 8]       # xmm4 = v_x
    movsd xmm5, [rsi + rax*8 + 32]      # xmm5 = p
    movsd xmm6, [rsi + rax*8 + 40]      # xmm6 = gamma
    
    # Calculate |v_x|
    andpd xmm4, xmm7                    # Clear sign bit
    
    # Calculate sqrt(gamma * p / rho)
    mulsd xmm6, xmm5                    # xmm6 = gamma * p
    divsd xmm6, xmm3                    # xmm6 = gamma * p / rho
    sqrtsd xmm6, xmm6                   # xmm6 = sqrt(gamma * p / rho)
    
    # Calculate rate = (|v_x| + sound_speed) / dx
    addsd xmm4, xmm6                    # xmm4 = |v_x| + sqrt(gamma * p / rho)
    divsd xmm4, xmm0                    # xmm4 = (|v_x| + sqrt(...)) / dx
    
    # Update maximum rate
    maxsd xmm2, xmm4                    # xmm2 = max(xmm2, rate)
    
    inc rcx
    cmp rcx, rdi
    jl .loop
    
    # Check if max_rate is zero
    xorpd xmm3, xmm3
    ucomisd xmm2, xmm3
    je .return_dbl_max
    
    # Return cfl / max_rate
    movsd xmm0, xmm1
    divsd xmm0, xmm2
    ret
    
.return_dbl_max:
    movsd xmm0, [rip + .dbl_max]
    ret
    
.section .rodata
.align 8
.abs_mask:
    .quad 0x7fffffffffffffff
.align 8
.dbl_max:
    .quad 0x7fefffffffffffff
