.section .rodata
.align 16
.L_eta: .double 1e-99

.L_sign_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 16
.L_constants:
    .double 0.0        /* 0: 0.0 */
    .double 0.1        /* 1: 0.85 - 0.75 */
    .double 0.5        /* 2: 0.75 - 0.25 */
    .double 0.75       /* 3: 0.75 */
    .double 0.85       /* 4: 0.85 */
    .double 1.0        /* 5: 1.0 */

.text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    test %edi, %edi
    jle .L_done
    
    xor %ecx, %ecx
    lea .L_constants(%rip), %r8
    
.L_loop:
    cmp %edi, %ecx
    jge .L_done
    
    /* Calculate 7*i in %rax using 64-bit arithmetic */
    movslq %ecx, %rax
    imul $7, %rax
    
    /* Load pressures: p_i, p_{i-1}, p_{i+1}, p_{i-2}, p_{i+2} */
    movsd 144(%rsi, %rax, 8), %xmm0    /* p_i at q[7*i+18] */
    movsd 88(%rsi, %rax, 8), %xmm1     /* p_{i-1} at q[7*i+11] */
    movsd 200(%rsi, %rax, 8), %xmm2    /* p_{i+1} at q[7*i+25] */
    movsd 32(%rsi, %rax, 8), %xmm3     /* p_{i-2} at q[7*i+4] */
    movsd 256(%rsi, %rax, 8), %xmm4    /* p_{i+2} at q[7*i+32] */
    
    /* Load velocities and gamma */
    movsd 120(%rsi, %rax, 8), %xmm5    /* u_i at q[7*i+15] */
    movsd 176(%rsi, %rax, 8), %xmm6    /* u_{i+1} at q[7*i+22] */
    movsd 152(%rsi, %rax, 8), %xmm7    /* gamma_i at q[7*i+19] */
    
    /* Calculate Delta p_i = |p_{i+1} - p_{i-1}| */
    subsd %xmm1, %xmm2
    andpd .L_sign_mask(%rip), %xmm2
    
    /* Calculate |p_{i+2} - p_{i-2}| */
    subsd %xmm3, %xmm4
    andpd .L_sign_mask(%rip), %xmm4
    
    /* Denominator: max(eta, |p_{i+2} - p_{i-2}|) */
    movsd .L_eta(%rip), %xmm1
    maxsd %xmm4, %xmm1
    
    /* b_i = Delta p_i / denominator */
    movsd %xmm2, %xmm4
    divsd %xmm1, %xmm4
    
    /* Z_i = Delta p_i / (gamma_i * p_i) */
    mulsd %xmm0, %xmm7
    divsd %xmm7, %xmm2
    
    /* a_i = max(0, min(1, (0.85 - b_i) / 0.1)) */
    movsd 32(%r8), %xmm0      /* 0.85 */
    subsd %xmm4, %xmm0
    movsd 8(%r8), %xmm1       /* 0.1 */
    divsd %xmm1, %xmm0
    movsd 40(%r8), %xmm1      /* 1.0 */
    minsd %xmm1, %xmm0
    movsd 0(%r8), %xmm1       /* 0.0 */
    maxsd %xmm1, %xmm0        /* a_i in xmm0 */
    
    /* Check if u_{i+1} < u_i */
    comisd %xmm5, %xmm6
    jae .L_no_flatten
    
    /* u_{i+1} < u_i: f_i = max(a_i, min(1, (0.75 - Z_i) / 0.5)) */
    movsd 24(%r8), %xmm1      /* 0.75 */
    subsd %xmm2, %xmm1
    movsd 16(%r8), %xmm3      /* 0.5 */
    divsd %xmm3, %xmm1
    movsd 40(%r8), %xmm3      /* 1.0 */
    minsd %xmm3, %xmm1
    maxsd %xmm0, %xmm1
    jmp .L_store
    
.L_no_flatten:
    movsd 40(%r8), %xmm1      /* f_i = 1.0 */
    
.L_store:
    movslq %ecx, %rax
    movsd %xmm1, (%rdx, %rax, 8)
    
    inc %ecx
    jmp .L_loop
    
.L_done:
    ret
