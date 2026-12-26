.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx
    # xmm1 = cfl
    
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    # Save arguments
    mov qword [rbp-8], rdi          # n
    mov qword [rbp-16], rsi         # q
    movsd qword [rbp-24], xmm0      # dx
    movsd qword [rbp-32], xmm1      # cfl
    
    # Compute 1/dx
    movsd xmm2, qword [rbp-24]      # xmm2 = dx
    movsd xmm3, [rip + one_addr]    # xmm3 = 1.0
    divsd xmm3, xmm2                # xmm3 = 1/dx
    
    # Initialize maxrate to 0
    xorpd xmm4, xmm4                # xmm4 = maxrate = 0.0
    
    xor r8, r8                      # r8 = loop counter i
    
.loop:
    cmp r8, qword [rbp-8]           # if i >= n, exit loop
    jge .loop_end
    
    # Calculate offset: 7*i
    mov rax, r8
    imul rax, 7
    
    # Load values for cell i
    mov rsi, qword [rbp-16]         # rsi = q
    
    # q[7*i+0] = density (rho)
    movsd xmm5, [rsi + rax*8]
    
    # q[7*i+1] = x-velocity (u)
    movsd xmm6, [rsi + rax*8 + 8]
    
    # q[7*i+4] = pressure (p)
    movsd xmm7, [rsi + rax*8 + 32]
    
    # q[7*i+5] = gamma
    movsd xmm8, [rsi + rax*8 + 40]
    
    # Compute |u|
    movsd xmm9, xmm6
    andpd xmm9, [rip + abs_mask_addr]
    
    # Compute sqrt(gamma * p / rho)
    movsd xmm10, xmm8
    mulsd xmm10, xmm7               # xmm10 = gamma * p
    divsd xmm10, xmm5               # xmm10 = gamma * p / rho
    sqrtsd xmm10, xmm10             # xmm10 = sqrt(gamma * p / rho)
    
    # Compute |u| + sqrt(gamma * p / rho)
    addsd xmm9, xmm10
    
    # Compute rate = (|u| + sqrt(gamma * p / rho)) / dx
    mulsd xmm9, xmm3                # xmm9 = rate
    
    # Update maxrate if rate > maxrate
    comisd xmm9, xmm4
    jbe .skip_update
    movsd xmm4, xmm9
.skip_update:
    
    inc r8
    jmp .loop
    
.loop_end:
    # Check if maxrate is 0
    xorpd xmm5, xmm5
    comisd xmm4, xmm5
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd xmm0, qword [rbp-32]      # xmm0 = cfl
    divsd xmm0, xmm4                # xmm0 = cfl / maxrate
    jmp .return
    
.return_dbl_max:
    # Return DBL_MAX
    movsd xmm0, [rip + dbl_max_addr]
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

one_addr = one_value
abs_mask_addr = abs_mask_value
dbl_max_addr = dbl_max_value
