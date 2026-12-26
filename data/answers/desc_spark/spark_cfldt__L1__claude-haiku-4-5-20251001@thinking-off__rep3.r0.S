.section .text
.globl spark_cfldt

spark_cfldt:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    push rbx
    
    # xmm2 = dx, xmm3 = cfl
    movsd xmm2, xmm0
    movsd xmm3, xmm1
    
    # Initialize maxrate to 0
    xorpd xmm4, xmm4
    
    # i = 0
    xor r8, r8
    
.loop_cells:
    cmp r8, rdi
    jge .done_loop
    
    # Calculate base offset: 7*i*8 (bytes)
    mov rax, r8
    imul rax, 56            # 7 * 8 = 56 bytes per cell
    
    # Load rho = q[7*i + 0]
    movsd xmm5, [rsi + rax]
    
    # Load u = q[7*i + 1]
    movsd xmm6, [rsi + rax + 8]
    
    # Load p = q[7*i + 4]
    movsd xmm7, [rsi + rax + 32]
    
    # Load gamma = q[7*i + 5]
    movsd xmm8, [rsi + rax + 40]
    
    # Calculate |u|
    movsd xmm9, xmm6
    andpd xmm9, [.abs_mask]
    
    # Calculate sqrt(gamma * p / rho)
    movsd xmm10, xmm8
    mulsd xmm10, xmm7
    divsd xmm10, xmm5
    sqrtsd xmm10, xmm10
    
    # rate = (|u| + sqrt(gamma * p / rho)) / dx
    addsd xmm9, xmm10
    divsd xmm9, xmm2
    
    # Update maxrate if rate > maxrate
    comisd xmm9, xmm4
    jbe .skip_update
    movsd xmm4, xmm9
    
.skip_update:
    inc r8
    jmp .loop_cells
    
.done_loop:
    # Check if maxrate == 0
    xorpd xmm5, xmm5
    comisd xmm4, xmm5
    je .return_dbl_max
    
    # Return cfl / maxrate
    movsd xmm0, xmm3
    divsd xmm0, xmm4
    jmp .done
    
.return_dbl_max:
    # Return DBL_MAX
    mov rax, 0x7fefffffffffffff
    movq xmm0, rax
    
.done:
    pop rbx
    ret

.section .rodata
.align 8
.abs_mask:
    .quad 0x7fffffffffffffff
