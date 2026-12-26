/* spark_flattening implementation in x86-64 assembly */
.globl spark_flattening
.section .data
.align 8
eta_value: .double 1e-99
coeff_085: .double 0.85
coeff_075: .double 0.75
coeff_025: .double 0.25
one: .double 1.0
zero: .double 0.0

.section .text
.align 16
spark_flattening:
    /* Arguments:
       rdi = n (number of cells)
       rsi = q (pointer to primitive state)
       rdx = flat (pointer to output)
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* r12 = n, r13 = q, r14 = flat */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    
    /* Load constants into xmm registers */
    movsd eta_value(%rip), %xmm15    /* xmm15 = eta */
    movsd coeff_085(%rip), %xmm14    /* xmm14 = 0.85 */
    movsd coeff_075(%rip), %xmm13    /* xmm13 = 0.75 */
    movsd coeff_025(%rip), %xmm12    /* xmm12 = 0.25 */
    
    /* Loop through cells i from 0 to n-1 */
    xor %r15, %r15                   /* r15 = i (cell counter) */
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    /* Compute flat[i] based on f_{i-1}, f_i, f_{i+1} */
    movsd one(%rip), %xmm0           /* Initialize result to 1.0 */
    
    /* Process j in {i-1, i, i+1} */
    mov %r15, %rax
    sub $1, %rax                     /* j = i-1 */
    call .compute_f
    movsd %xmm0, %xmm1               /* f_{i-1} */
    
    mov %r15, %rax
    call .compute_f                  /* j = i */
    movsd %xmm0, %xmm2               /* f_i */
    
    mov %r15, %rax
    add $1, %rax                     /* j = i+1 */
    call .compute_f
    movsd %xmm0, %xmm3               /* f_{i+1} */
    
    /* flat[i] = min(f_{i-1}, f_i, f_{i+1}) */
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1
    
    movsd %xmm1, (%r14, %r15, 8)
    
    inc %r15
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
/* Compute f_j for cell j (in rax), result in xmm0 */
.compute_f:
    push %rbx
    push %r10
    push %r11
    
    mov %rax, %rbx                   /* rbx = j */
    
    /* Get pressures and velocities for cells j-2, j-1, j, j+1, j+2 */
    /* Index into q: cell i has index i+3, each cell has 7 doubles */
    
    /* p_{j-2} at offset 7*(j-2+3)*8 = 7*(j+1)*8, value 4 (pressure) */
    mov %rbx, %r10
    sub $2, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm4      /* p_{j-2} */
    
    /* p_{j-1} */
    mov %rbx, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm5      /* p_{j-1} */
    
    /* p_j */
    mov %rbx, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm6      /* p_j */
    mov %r10, %r11                   /* Save offset for gamma and u later */
    
    /* p_{j+1} */
    mov %rbx, %r10
    add $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm7      /* p_{j+1} */
    
    /* p_{j+2} */
    mov %rbx, %r10
    add $2, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm8      /* p_{j+2} */
    
    /* Delta p_j = |p_{j+1} - p_{j-1}| */
    movsd %xmm7, %xmm9
    subsd %xmm5, %xmm9
    andpd .abs_mask(%rip), %xmm9     /* |p_{j+1} - p_{j-1}| */
    
    /* |p_{j+2} - p_{j-2}| */
    movsd %xmm8, %xmm10
    subsd %xmm4, %xmm10
    andpd .abs_mask(%rip), %xmm10
    
    /* b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|) */
    maxsd %xmm15, %xmm10             /* max(eta, |p_{j+2} - p_{j-2}|) */
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11             /* b_j */
    
    /* gamma_j, u_{j-1}, u_j, u_{j+1} */
    movsd 40(%r13, %r11), %xmm2      /* gamma_j */
    
    /* u_{j-1} at offset value 1 */
    mov %rbx, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 8(%r13, %r10), %xmm3       /* u_{j-1} */
    
    /* u_j */
    movsd 8(%r13, %r11), %xmm4       /* u_j */
    
    /* u_{j+1} */
    mov %rbx, %r10
    add $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 8(%r13, %r10), %xmm5       /* u_{j+1} */
    
    /* Z_j = Delta p_j / (gamma_j * p_j) */
    movsd %xmm2, %xmm10
    mulsd %xmm6, %xmm10
    movsd %xmm9, %xmm7
    divsd %xmm10, %xmm7              /* Z_j */
    
    /* a_j = max(0, min(1, (0.85 - b_j) / (0.85 - 0.75))) */
    movsd %xmm14, %xmm10             /* 0.85 */
    subsd %xmm11, %xmm10             /* 0.85 - b_j */
    movsd coeff_075(%rip), %xmm8
    subsd %xmm14, %xmm8              /* 0.75 - 0.85 = -0.1 */
    movsd .const_01(%rip), %xmm8
    divsd %xmm8, %xmm10              /* (0.85 - b_j) / 0.1 */
    minsd one(%rip), %xmm10
    maxsd zero(%rip), %xmm10         /* a_j */
    
    /* Check if u_{j+1} < u_{j-1} */
    ucomisd %xmm3, %xmm5
    jae .no_flux                     /* if u_{j+1} >= u_{j-1}, f_j = 1 */
    
    /* f_j = max(a_j, min(1, (0.75 - Z_j) / (0.75 - 0.25))) */
    movsd %xmm13, %xmm8              /* 0.75 */
    subsd %xmm7, %xmm8               /* 0.75 - Z_j */
    movsd .const_05(%rip), %xmm9
    divsd %xmm9, %xmm8               /* (0.75 - Z_j) / 0.5 */
    minsd one(%rip), %xmm8
    maxsd %xmm10, %xmm8              /* max(a_j, ...) */
    movsd %xmm8, %xmm0
    jmp .compute_f_done
    
.no_flux:
    movsd one(%rip), %xmm0
    
.compute_f_done:
    pop %r11
    pop %r10
    pop %rbx
    ret

.section .data
.align 8
.abs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.const_01: .double 0.1
.const_05: .double 0.5
