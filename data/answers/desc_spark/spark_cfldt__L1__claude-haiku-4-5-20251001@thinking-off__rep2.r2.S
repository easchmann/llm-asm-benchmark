.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx
    # xmm1 = cfl
    
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    
    # Save arguments
    movq %rdi, -8(%rbp)             # n
    movq %rsi, -16(%rbp)            # q
    movsd %xmm0, -24(%rbp)          # dx
    movsd %xmm1, -32(%rbp)          # cfl
    
    # Compute 1/dx
    movsd -24(%rbp), %xmm2          # xmm2 = dx
    movsd one_value(%rip), %xmm3    # xmm3 = 1.0
    divsd %xmm2, %xmm3              # xmm3 = 1/dx
    
    # Initialize maxrate to 0
    xorpd %xmm4, %xmm4              # xmm4 = maxrate = 0.0
    
    xorq %r8, %r8                   # r8 = loop counter i
    
.loop:
    cmpq %r8, -8(%rbp)              # if i >= n, exit loop
    jle .loop_end
    
    # Calculate offset: 7*i
    movq %r8, %rax
    imulq $7, %rax
    
    # Load values for cell i
    movq -16(%rbp), %rsi            # rsi = q
    
    # q[7*i+0] = density (rho)
    movsd (%rsi,%rax,8), %xmm5
    
    # q[7*i+1] = x-velocity (u)
    movsd 8(%rsi,%rax,8), %xmm6
    
    # q[7*i+4] = pressure (p)
    movsd 32(%rsi,%rax,8), %xmm7
    
    # q[7*i+5] = gamma
    movsd 40(%rsi,%rax,8), %xmm8
    
    # Compute |u|
    movsd %xmm6, %xmm9
    andpd abs_mask_value(%rip), %xmm9
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10             # xmm10 = gamma * p
    divsd %xmm5, %xmm10             # xmm10 = gamma * p / rho
    sqrtsd %xmm10, %xmm10           # xmm10 = sqrt(gamma * p / rho)
    
    # Compute |u| + sqrt(gamma * p / rho)
    addsd %xmm10, %xmm9
    
    # Compute rate = (|u| + sqrt(gamma * p / rho)) / dx
    mulsd %xmm3, %xmm9              # xmm9 = rate
    
    # Update maxrate if rate > maxrate
    comisd %xmm4, %xmm9
    jbe .skip_update
    movsd %xmm9, %xmm4
.skip_update:
    
    incq %r8
    jmp .loop
    
.loop_end:
    # Check if maxrate is 0
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd -32(%rbp), %xmm0          # xmm0 = cfl
    divsd %xmm4, %xmm0              # xmm0 = cfl / maxrate
    jmp .return
    
.return_dbl_max:
    # Return DBL_MAX
    movsd dbl_max_value(%rip), %xmm0
    jmp .return
    
.return:
    leave
    ret

.section .rodata
.align 8
one_value:
    .double 1.0

abs_mask_value:
    .quad 0x7FFFFFFFFFFFFFFF

dbl_max_value:
    .double 1.7976931348623157e+308
