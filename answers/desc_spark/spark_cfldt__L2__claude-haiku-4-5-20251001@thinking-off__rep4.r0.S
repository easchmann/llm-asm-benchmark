.section .rodata
.align 8
dbl_max: .quad 0x7fefffffffffffff  /* DBL_MAX */
sign_mask: .quad 0x7fffffffffffffff  /* Mask to clear sign bit */

.section .text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    /* Arguments:
       rdi = n (number of cells)
       rsi = q (pointer to primitive state array)
       xmm0 = dx (positive)
       xmm1 = cfl (positive)
    */
    
    push rbp
    mov rbp, rsp
    
    /* xmm0 = dx, xmm1 = cfl */
    /* Compute lambda = 1/dx */
    mov rax, 0x3ff0000000000000  /* 1.0 as double */
    movq xmm2, rax
    divsd xmm2, xmm0            /* xmm2 = lambda = 1/dx */
    
    /* Initialize R* = 0 */
    xorpd xmm3, xmm3            /* xmm3 = R* = 0.0 */
    
    /* Loop through cells */
    xor rcx, rcx                /* rcx = i = 0 */
    
.loop_cells:
    cmp rcx, rdi
    jge .loop_end
    
    /* Compute index: 7*i */
    mov rax, rcx
    imul rax, 7
    
    /* Load rho = q[7*i + 0] */
    movsd xmm4, [rsi + rax*8]
    
    /* Load u = q[7*i + 1] */
    movsd xmm5, [rsi + rax*8 + 8]
    
    /* Load p = q[7*i + 4] */
    movsd xmm6, [rsi + rax*8 + 32]
    
    /* Load gamma = q[7*i + 5] */
    movsd xmm7, [rsi + rax*8 + 40]
    
    /* Compute a^2 = gamma * p / rho */
    movsd xmm8, xmm7            /* xmm8 = gamma */
    mulsd xmm8, xmm6            /* xmm8 = gamma * p */
    divsd xmm8, xmm4            /* xmm8 = a^2 */
    
    /* Compute a = sqrt(a^2) */
    sqrtsd xmm8, xmm8           /* xmm8 = a */
    
    /* Compute |u| by masking sign bit */
    lea rax, [rip + sign_mask]
    movsd xmm9, [rax]
    andpd xmm5, xmm9            /* xmm5 = |u| */
    
    /* s = |u| + a */
    addsd xmm5, xmm8            /* xmm5 = s */
    
    /* R_i = s * lambda */
    movsd xmm10, xmm5
    mulsd xmm10, xmm2           /* xmm10 = R_i */
    
    /* if cfl * R_i > cfl * R* then R* = R_i */
    movsd xmm11, xmm10
    mulsd xmm11, xmm1           /* xmm11 = cfl * R_i */
    
    movsd xmm12, xmm3
    mulsd xmm12, xmm1           /* xmm12 = cfl * R* */
    
    comisd xmm11, xmm12
    jbe .no_update
    
    movsd xmm3, xmm10           /* R* = R_i */
    
.no_update:
    inc rcx
    jmp .loop_cells
    
.loop_end:
    /* Check if R* == 0 */
    xorpd xmm4, xmm4            /* xmm4 = 0.0 */
    comisd xmm3, xmm4
    je .return_dbl_max
    
    /* Return cfl / R* */
    movsd xmm0, xmm1            /* xmm0 = cfl */
    divsd xmm0, xmm3            /* xmm0 = cfl / R* */
    jmp .return
    
.return_dbl_max:
    /* Return DBL_MAX */
    lea rax, [rip + dbl_max]
    movsd xmm0, [rax]
    
.return:
    pop rbp
    ret
