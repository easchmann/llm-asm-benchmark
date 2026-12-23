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
    subq $40, %rsp               # Align to 16-byte boundary (8+40=48, which is divisible by 16)
    
    # Save arguments
    movq %rdi, -8(%rbp)          # n
    movq %rsi, -16(%rbp)         # q
    movsd %xmm0, -24(%rbp)       # dx
    movsd %xmm1, -32(%rbp)       # cfl
    
    # Compute 1/dx
    movsd -24(%rbp), %xmm2       # xmm2 = dx
    movsd .Lone(%rip), %xmm3     # xmm3 = 1.0
    divsd %xmm2, %xmm3           # xmm3 = 1/dx
    
    # Initialize maxrate to 0
    xorpd %xmm4, %xmm4           # xmm4 = maxrate = 0.0
    
    xorq %r8, %r8                # r8 = loop counter i
    
.Lloop:
    cmpq -8(%rbp), %r8           # if i >= n, exit loop
    jge .Lloop_end
    
    # Calculate byte offset: 7*i*8 = 56*i
    movq %r8, %rax
    imulq $56, %rax              # rax = 56*i (7 doubles * 8 bytes)
    
    # Load base address of q
    movq -16(%rbp), %rsi         # rsi = q
    
    # q[7*i+0] = density (rho) at offset 0*8
    movsd (%rsi,%rax), %xmm5
    
    # q[7*i+1] = x-velocity (u) at offset 1*8
    movsd 8(%rsi,%rax), %xmm6
    
    # q[7*i+4] = pressure (p) at offset 4*8
    movsd 32(%rsi,%rax), %xmm7
    
    # q[7*i+5] = gamma at offset 5*8
    movsd 40(%rsi,%rax), %xmm8
    
    # Compute |u|
    movsd %xmm6, %xmm9
    andpd .Labs_mask(%rip), %xmm9
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10          # xmm10 = gamma * p
    divsd %xmm5, %xmm10          # xmm10 = gamma * p / rho
    sqrtsd %xmm10, %xmm10        # xmm10 = sqrt(gamma * p / rho)
    
    # Compute |u| + sqrt(gamma * p / rho)
    addsd %xmm10, %xmm9
    
    # Compute rate = (|u| + sqrt(gamma * p / rho)) / dx
    mulsd %xmm3, %xmm9           # xmm9 = rate
    
    # Update maxrate if rate > maxrate
    comisd %xmm4, %xmm9
    jbe .Lskip_update
    movsd %xmm9, %xmm4
.Lskip_update:
    
    incq %r8
    jmp .Lloop
    
.Lloop_end:
    # Check if maxrate is 0
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm4
    je .Lreturn_dbl_max
    
    # Return cfl / maxrate
    movsd -32(%rbp), %xmm0       # xmm0 = cfl
    divsd %xmm4, %xmm0           # xmm0 = cfl / maxrate
    jmp .Lreturn
    
.Lreturn_dbl_max:
    # Return DBL_MAX
    movsd .Ldbl_max(%rip), %xmm0
    jmp .Lreturn
    
.Lreturn:
    leave
    ret

.section .rodata
.align 8
.Lone:
    .double 1.0

.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF

.Ldbl_max:
    .double 1.7976931348623157e+308
