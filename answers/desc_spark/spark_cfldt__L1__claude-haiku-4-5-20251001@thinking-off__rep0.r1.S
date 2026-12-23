.global spark_cfldt
.section .text
spark_cfldt:
    # Arguments (System V calling convention):
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    # We need to find the maximum rate across all cells
    # rate = (|u[i]| + sqrt(gamma[i] * p[i] / rho[i])) / dx
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    # r12 = n
    # r13 = q pointer
    # xmm12 = dx
    # xmm13 = cfl
    mov %rdi, %r12
    mov %rsi, %r13
    movsd %xmm0, %xmm12
    movsd %xmm1, %xmm13
    
    # xmm14 = maxrate (initially 0.0)
    xorpd %xmm14, %xmm14
    
    # xmm15 = 1.0 / dx
    movsd .LC_ONE(%rip), %xmm15
    divsd %xmm12, %xmm15
    
    xor %rbx, %rbx        # rbx = loop counter (i)
    
.loop:
    cmp %rbx, %r12
    jle .loop_end
    
    # Compute offset: 7*i
    mov %rbx, %rax
    imul $7, %rax
    
    # Load values for cell i:
    # rho = q[7*i + 0]
    movsd (%r13, %rax, 8), %xmm0
    
    # u = q[7*i + 1] (x-velocity)
    movsd 8(%r13, %rax, 8), %xmm1
    
    # p = q[7*i + 4] (pressure)
    movsd 32(%r13, %rax, 8), %xmm2
    
    # gamma = q[7*i + 5] (adiabatic index)
    movsd 40(%r13, %rax, 8), %xmm3
    
    # Compute |u|
    movsd %xmm1, %xmm4
    andpd .LC_ABSMASK(%rip), %xmm4    # Take absolute value using mask
    
    # Compute sqrt(gamma * p / rho)
    movsd %xmm3, %xmm5
    mulsd %xmm2, %xmm5        # gamma * p
    divsd %xmm0, %xmm5        # (gamma * p) / rho
    sqrtsd %xmm5, %xmm5
    
    # rate = (|u| + sqrt(gamma * p / rho)) / dx
    addsd %xmm4, %xmm5        # |u| + sqrt(gamma * p / rho)
    mulsd %xmm15, %xmm5       # multiply by (1/dx)
    
    # Update maxrate if rate > maxrate
    comisd %xmm5, %xmm14
    jge .no_update
    movsd %xmm5, %xmm14
    
.no_update:
    inc %rbx
    jmp .loop
    
.loop_end:
    # Check if maxrate == 0
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm14
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd %xmm13, %xmm0
    divsd %xmm14, %xmm0
    jmp .return
    
.return_dbl_max:
    # Return DBL_MAX
    movsd .LC_DBL_MAX(%rip), %xmm0
    
.return:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC_ONE:
    .double 1.0
.LC_ABSMASK:
    .quad 0x7FFFFFFFFFFFFFFF
.LC_DBL_MAX:
    .quad 0x7FEFFFFFFFFFFFFF
