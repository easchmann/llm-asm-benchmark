.section .rodata
.align 8
dbl_max_val: .quad 0x7fefffffffffffff

.text
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    /* Arguments (System V x86-64 calling convention):
     * rdi: n (number of cells)
     * rsi: q (pointer to primitive state array)
     * xmm0: dx (double)
     * xmm1: cfl (double)
     */
    
    push %rbx
    push %r12
    sub $32, %rsp
    
    /* Save parameters */
    mov %rdi, %r12              /* r12 = n */
    mov %rsi, %rbx              /* rbx = q */
    movsd %xmm0, (%rsp)         /* [rsp+0] = dx */
    movsd %xmm1, 8(%rsp)        /* [rsp+8] = cfl */
    
    /* Initialize maxrate to 0 */
    xorpd %xmm2, %xmm2         /* xmm2 = maxrate */
    
    /* Loop counter */
    xor %rcx, %rcx              /* rcx = i = 0 */
    
.loop_cells:
    cmp %r12, %rcx              /* compare i with n */
    jge .loop_done              /* if i >= n, done */
    
    /* offset = i * 7 * 8 */
    mov %rcx, %rax
    imul $56, %rax              /* rax = i * 7 * 8 */
    
    /* Load cell values:
     * q[7*i + 0] = density
     * q[7*i + 1] = x-velocity (u)
     * q[7*i + 4] = pressure
     * q[7*i + 5] = gamma
     */
    movsd (%rbx, %rax), %xmm3           /* xmm3 = rho */
    movsd 8(%rbx, %rax), %xmm4          /* xmm4 = u */
    movsd 32(%rbx, %rax), %xmm5         /* xmm5 = p */
    movsd 40(%rbx, %rax), %xmm6         /* xmm6 = gamma */
    
    /* Calculate |u| using bit manipulation to clear sign bit */
    movsd %xmm4, %xmm7
    movq %xmm7, %rax
    mov $0x7fffffffffffffff, %r8
    and %r8, %rax
    movq %rax, %xmm7                    /* xmm7 = |u| */
    
    /* Calculate sqrt(gamma * p / rho) */
    mulsd %xmm5, %xmm6                  /* xmm6 = gamma * p */
    divsd %xmm3, %xmm6                  /* xmm6 = (gamma * p) / rho */
    sqrtsd %xmm6, %xmm6                 /* xmm6 = sqrt(...) */
    
    /* rate = (|u| + sqrt(gamma * p / rho)) / dx */
    addsd %xmm6, %xmm7                  /* xmm7 = |u| + sqrt(...) */
    movsd (%rsp), %xmm8                 /* xmm8 = dx */
    divsd %xmm8, %xmm7                  /* xmm7 = rate */
    
    /* Update maxrate if needed */
    comisd %xmm7, %xmm2                 /* cmp maxrate, rate */
    jae .skip_update                    /* if maxrate >= rate, skip */
    movsd %xmm7, %xmm2                  /* maxrate = rate */
    
.skip_update:
    inc %rcx
    jmp .loop_cells
    
.loop_done:
    /* Check if maxrate == 0 using ucomisd for unordered compare */
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    je .return_dbl_max
    
    /* Return cfl / maxrate */
    movsd 8(%rsp), %xmm0                /* xmm0 = cfl */
    divsd %xmm2, %xmm0                  /* xmm0 = cfl / maxrate */
    
    add $32, %rsp
    pop %r12
    pop %rbx
    ret
    
.return_dbl_max:
    movsd dbl_max_val(%rip), %xmm0
    add $32, %rsp
    pop %r12
    pop %rbx
    ret
