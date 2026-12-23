.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    # Return value: xmm0 (double)
    
    # Save arguments
    movsd %xmm1, %xmm4      # xmm4 = cfl
    movsd %xmm0, %xmm5      # xmm5 = dx
    
    # Compute 1/dx: xmm5 = 1.0 / dx
    movsd .Lone(%rip), %xmm0   # xmm0 = 1.0
    divsd %xmm5, %xmm0      # xmm0 = 1.0/dx
    movsd %xmm0, %xmm5      # xmm5 = 1.0/dx
    
    # Initialize maxrate to 0.0
    xorpd %xmm2, %xmm2      # xmm2 = maxrate = 0.0
    
    # Initialize loop counter
    xor %r8, %r8            # r8 = i = 0
    
.Lloop:
    # Check if i < n (exit if i >= n)
    cmp %rdi, %r8           # Compare i with n (i - n)
    jge .Lend_loop          # Exit if i >= n
    
    # Calculate base address: q + 56*i (each cell is 7 doubles = 56 bytes)
    mov %r8, %r9
    imul $56, %r9           # r9 = 56*i
    add %rsi, %r9           # r9 = q + 56*i
    
    # Load cell values
    movsd 0(%r9), %xmm0     # xmm0 = rho (density)
    movsd 8(%r9), %xmm1     # xmm1 = u (x-velocity)
    movsd 32(%r9), %xmm3    # xmm3 = p (pressure)
    movsd 40(%r9), %xmm6    # xmm6 = gamma (adiabatic index)
    
    # Compute |u|
    movsd %xmm1, %xmm7      # xmm7 = u
    andpd .Lmask(%rip), %xmm7  # xmm7 = |u| (clear sign bit)
    
    # Compute sound speed = sqrt(gamma * p / rho)
    movsd %xmm6, %xmm1      # xmm1 = gamma
    mulsd %xmm3, %xmm1      # xmm1 = gamma * p
    divsd %xmm0, %xmm1      # xmm1 = gamma * p / rho
    sqrtsd %xmm1, %xmm1     # xmm1 = sqrt(gamma * p / rho)
    
    # Compute rate = (|u| + sound_speed) * (1/dx)
    addsd %xmm7, %xmm1      # xmm1 = |u| + sound_speed
    mulsd %xmm5, %xmm1      # xmm1 = rate
    
    # Update maxrate if rate > maxrate
    comisd %xmm1, %xmm2     # Compare: xmm2 (maxrate) vs xmm1 (rate)
    jae .Lno_update         # If maxrate >= rate, skip update
    movsd %xmm1, %xmm2      # maxrate = rate
    
.Lno_update:
    inc %r8                 # i++
    jmp .Lloop
    
.Lend_loop:
    # Check if maxrate == 0
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    comisd %xmm0, %xmm2     # Compare: xmm2 (maxrate) vs xmm0 (0.0)
    je .Lreturn_dblmax      # If maxrate == 0, return DBL_MAX
    
    # Return cfl / maxrate
    movsd %xmm4, %xmm0      # xmm0 = cfl
    divsd %xmm2, %xmm0      # xmm0 = cfl / maxrate
    ret
    
.Lreturn_dblmax:
    movsd .Ldblmax(%rip), %xmm0  # xmm0 = DBL_MAX
    ret

.section .rodata
    .align 8
.Lone:
    .double 1.0
    .align 16
.Lmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Ldblmax:
    .double 1.7976931348623157e+308
