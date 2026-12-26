.global spark_cfldt
.section .text
spark_cfldt:
    # Arguments (System V calling convention):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp           # Align stack and reserve space
    push %rbx
    push %r12
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %rbx          # rbx = q pointer
    movsd %xmm0, -8(%rsp)   # Save dx on stack
    movsd %xmm1, -16(%rsp)  # Save cfl on stack
    
    # Initialize maxrate = 0.0
    xorpd %xmm0, %xmm0      # xmm0 = maxrate
    
    # Compute 1.0 / dx in xmm1
    movsd .LC_ONE(%rip), %xmm1
    divsd -8(%rsp), %xmm1   # xmm1 = 1.0 / dx
    
    xor %rcx, %rcx          # rcx = loop counter (i)
    
.loop_start:
    cmp %r12, %rcx
    jge .loop_end
    
    # Compute offset: 7*i
    mov %rcx, %rax
    imul $7, %rax           # rax = 7*i
    
    # Load values for cell i:
    # rho = q[7*i + 0]
    movsd (%rbx, %rax, 8), %xmm2
    
    # u = q[7*i + 1] (x-velocity)
    movsd 8(%rbx, %rax, 8), %xmm3
    
    # p = q[7*i + 4] (pressure)
    movsd 32(%rbx, %rax, 8), %xmm4
    
    # gamma = q[7*i + 5] (adiabatic index)
    movsd 40(%rbx, %rax, 8), %xmm5
    
    # Compute |u|
    movsd %xmm3, %xmm6
    andpd .LC_ABSMASK(%rip), %xmm6    # Take absolute value
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7        # gamma * p
    divsd %xmm2, %xmm7        # (gamma * p) / rho
    sqrtsd %xmm7, %xmm7       # sqrt(...)
    
    # rate = (|u| + sqrt(gamma * p / rho)) / dx
    addsd %xmm6, %xmm7        # |u| + sqrt(gamma * p / rho)
    mulsd %xmm1, %xmm7        # multiply by (1/dx)
    
    # Update maxrate if rate > maxrate
    comisd %xmm0, %xmm7
    jge .next_iteration
    movsd %xmm7, %xmm0        # maxrate = rate
    
.next_iteration:
    inc %rcx
    jmp .loop_start
    
.loop_end:
    # Check if maxrate == 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd -16(%rsp), %xmm1   # Load cfl
    divsd %xmm0, %xmm1       # cfl / maxrate
    movsd %xmm1, %xmm0       # Result in xmm0
    jmp .return
    
.return_dbl_max:
    # Return DBL_MAX
    movsd .LC_DBL_MAX(%rip), %xmm0
    
.return:
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret

.section .rodata
.LC_ONE:
    .double 1.0
.LC_ABSMASK:
    .quad 0x7FFFFFFFFFFFFFFF
.LC_DBL_MAX:
    .quad 0x7FEFFFFFFFFFFFFF
