.section .text
.globl spark_cfldt
spark_cfldt:
    pushq %rbp
    movq %rsp, %rbp
    subq $16, %rsp
    
    # %rdi = n
    # %rsi = q
    # %xmm0 = dx
    # %xmm1 = cfl
    
    # Save dx and cfl on stack
    movsd %xmm0, (%rsp)     # dx at 0(%rsp)
    movsd %xmm1, 8(%rsp)    # cfl at 8(%rsp)
    
    # Compute 1/dx
    mov $1, %eax
    cvtsi2sd %eax, %xmm2    # xmm2 = 1.0
    movsd (%rsp), %xmm3     # xmm3 = dx
    divsd %xmm3, %xmm2      # xmm2 = 1/dx
    
    # Initialize maxrate to 0.0
    xorpd %xmm4, %xmm4      # maxrate = 0.0
    
    # Loop counter
    xorq %rcx, %rcx
    
.Lloop:
    cmpq %rdi, %rcx
    jge .Ldone
    
    # Compute offset: 56*i (7 doubles per cell * 8 bytes)
    movq %rcx, %rax
    imulq $56, %rax
    
    # Load cell values
    movsd (%rsi, %rax), %xmm5       # density
    movsd 8(%rsi, %rax), %xmm6      # u (x-velocity)
    movsd 32(%rsi, %rax), %xmm7     # pressure
    movsd 40(%rsi, %rax), %xmm8     # gamma
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9              # gamma * p
    divsd %xmm5, %xmm9              # gamma * p / rho
    sqrtsd %xmm9, %xmm9             # sqrt(...)
    
    # Compute |u| using max(-u, u)
    xorpd %xmm10, %xmm10
    subsd %xmm6, %xmm10             # xmm10 = -u
    maxsd %xmm10, %xmm6             # xmm6 = max(-u, u) = |u|
    
    # Add to get |u| + sqrt(gamma * p / rho)
    addsd %xmm9, %xmm6
    
    # Multiply by 1/dx to get rate
    mulsd %xmm2, %xmm6              # xmm6 = rate
    
    # Update maxrate if rate > maxrate
    ucomisd %xmm4, %xmm6
    jbe .Lskip_update
    movsd %xmm6, %xmm4              # maxrate = rate
    
.Lskip_update:
    incq %rcx
    jmp .Lloop
    
.Ldone:
    # Check if maxrate is 0
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    je .Lreturn_dbl_max
    
    # Return cfl / maxrate
    movsd 8(%rsp), %xmm0    # xmm0 = cfl
    divsd %xmm4, %xmm0      # xmm0 = cfl / maxrate
    jmp .Lfinish
    
.Lreturn_dbl_max:
    movsd .LC0(%rip), %xmm0
    
.Lfinish:
    addq $16, %rsp
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 1.7976931348623157e+308
