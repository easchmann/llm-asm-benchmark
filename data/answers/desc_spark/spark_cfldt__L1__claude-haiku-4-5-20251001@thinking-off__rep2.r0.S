.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx
    # xmm1 = cfl
    
    # We need to find the maximum of (|u[i]| + sqrt(gamma[i] * p[i] / rho[i])) / dx
    # for i = 0..n-1
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = q
    movsd xmm2, xmm0        # xmm2 = dx
    movsd xmm3, xmm1        # xmm3 = cfl
    
    # Compute 1/dx and store in xmm4
    movsd xmm4, [rel one]   # xmm4 = 1.0
    divsd xmm4, xmm2        # xmm4 = 1/dx
    
    # Initialize maxrate to 0
    xorpd xmm5, xmm5        # xmm5 = maxrate = 0.0
    
    xor r8, r8              # r8 = loop counter i
    
.loop:
    cmp r8, r12             # if i >= n, exit loop
    jge .loop_end
    
    # Calculate offset: 7*i (each cell has 7 doubles)
    mov rax, r8
    imul rax, 7
    
    # Load values for cell i
    # q[7*i+0] = density (rho)
    # q[7*i+1] = x-velocity (u)
    # q[7*i+4] = pressure (p)
    # q[7*i+5] = gamma
    
    movsd xmm6, [r13 + rax*8]       # xmm6 = rho (q[7*i+0])
    movsd xmm7, [r13 + rax*8 + 8]   # xmm7 = u (q[7*i+1])
    movsd xmm8, [r13 + rax*8 + 32]  # xmm8 = p (q[7*i+4])
    movsd xmm9, [r13 + rax*8 + 40]  # xmm9 = gamma (q[7*i+5])
    
    # Compute |u|
    movsd xmm10, xmm7
    andpd xmm10, [rel abs_mask]     # xmm10 = |u|
    
    # Compute sqrt(gamma * p / rho)
    movsd xmm11, xmm9
    mulsd xmm11, xmm8               # xmm11 = gamma * p
    divsd xmm11, xmm6               # xmm11 = gamma * p / rho
    sqrtsd xmm11, xmm11             # xmm11 = sqrt(gamma * p / rho)
    
    # Compute |u| + sqrt(gamma * p / rho)
    addsd xmm10, xmm11              # xmm10 = |u| + sqrt(gamma * p / rho)
    
    # Compute rate = (|u| + sqrt(gamma * p / rho)) / dx
    mulsd xmm10, xmm4               # xmm10 = rate * (1/dx)
    
    # Update maxrate if rate > maxrate
    comisd xmm10, xmm5              # Compare rate with maxrate
    jbe .skip_update
    movsd xmm5, xmm10               # maxrate = rate
.skip_update:
    
    inc r8                           # i++
    jmp .loop
    
.loop_end:
    # Check if maxrate is 0
    xorpd xmm6, xmm6
    comisd xmm5, xmm6               # Compare maxrate with 0
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd xmm0, xmm3                # xmm0 = cfl
    divsd xmm0, xmm5                # xmm0 = cfl / maxrate
    jmp .return
    
.return_dbl_max:
    # Return DBL_MAX
    movsd xmm0, [rel dbl_max]
    jmp .return
    
.return:
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
one:
    .double 1.0

abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF

dbl_max:
    .double 1.7976931348623157e+308
