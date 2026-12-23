.globl spark_flattening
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
    sub $48, %rsp                    /* Align stack to 16 bytes + space for locals */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* r12 = n, r13 = q, r14 = flat */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    
    /* Load constants */
    movsd .eta(%rip), %xmm15         /* xmm15 = eta = 1e-99 */
    
    /* Loop through cells i from 0 to n-1 */
    xor %r15, %r15                   /* r15 = i */
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    /* Compute f_{i-1}, f_i, f_{i+1} and take minimum */
    
    /* j = i-1 */
    mov %r15, %rax
    dec %rax
    call .compute_f
    movsd %xmm0, -8(%rbp)            /* Save f_{i-1} */
    
    /* j = i */
    mov %r15, %rax
    call .compute_f
    movsd %xmm0, -16(%rbp)           /* Save f_i */
    
    /* j = i+1 */
    mov %r15, %rax
    inc %rax
    call .compute_f
    movsd %xmm0, -24(%rbp)           /* Save f_{i+1} */
    
    /* flat[i] = min(f_{i-1}, f_i, f_{i+1}) */
    movsd -8(%rbp), %xmm0
    minsd -16(%rbp), %xmm0
    minsd -24(%rbp), %xmm0
    
    movsd %xmm0, (%r14, %r15, 8)
    
    inc %r15
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $48, %rsp
    pop %rbp
    ret

/* Compute f_j for cell j (passed in rax)
   Result in xmm0
   Uses: xmm0-xmm11, rbx, r10
*/
.compute_f:
    push %rbx
    push %r10
    
    mov %rax, %rbx                   /* rbx = j */
    
    /* Compute cell indices (j + 3 for the guard cell offset) */
    /* Each cell has 7 doubles = 56 bytes */
    
    /* Get p_{j-2} */
    mov %rbx, %r10
    sub $2, %r10
    add $3, %r10                     /* Cell index in q array */
    imul $56, %r10                   /* Byte offset */
    movsd 32(%r13, %r10), %xmm4      /* p_{j-2} at offset 4*8=32 */
    
    /* Get p_{j-1} */
    mov %rbx, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm5      /* p_{j-1} */
    
    /* Get p_j and save offset for later use */
    mov %rbx, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm6      /* p_j */
    mov %r10, %rbx                   /* rbx = byte offset of cell j */
    
    /* Get p_{j+1} */
    mov %rax, %r10
    add $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm7      /* p_{j+1} */
    
    /* Get p_{j+2} */
    mov %rax, %r10
    add $2, %r10
    add $3, %r10
    imul $56, %r10
    movsd 32(%r13, %r10), %xmm8      /* p_{j+2} */
    
    /* Delta p_j = |p_{j+1} - p_{j-1}| */
    movsd %xmm7, %xmm9
    subsd %xmm5, %xmm9
    call .abs_xmm9                   /* xmm9 = |xmm9| */
    
    /* |p_{j+2} - p_{j-2}| */
    movsd %xmm8, %xmm10
    subsd %xmm4, %xmm10
    call .abs_xmm10                  /* xmm10 = |xmm10| */
    
    /* b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|) */
    maxsd %xmm15, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11             /* b_j in xmm11 */
    
    /* Get gamma_j (offset 5*8=40) */
    movsd 40(%r13, %rbx), %xmm2      /* gamma_j */
    
    /* Get u_{j-1} (offset 1*8=8) */
    mov %rax, %r10
    sub $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 8(%r13, %r10), %xmm3       /* u_{j-1} */
    
    /* Get u_j */
    movsd 8(%r13, %rbx), %xmm4       /* u_j */
    
    /* Get u_{j+1} */
    mov %rax, %r10
    add $1, %r10
    add $3, %r10
    imul $56, %r10
    movsd 8(%r13, %r10), %xmm5       /* u_{j+1} */
    
    /* Z_j = Delta p_j / (gamma_j * p_j) */
    movsd %xmm2, %xmm10
    mulsd %xmm6, %xmm10              /* gamma_j * p_j */
    movsd %xmm9, %xmm7
    divsd %xmm10, %xmm7              /* Z_j in xmm7 */
    
    /* a_j = max(0, min(1, (0.85 - b_j) / 0.1)) */
    movsd .coeff_085(%rip), %xmm10
    subsd %xmm11, %xmm10             /* 0.85 - b_j */
    movsd .coeff_01(%rip), %xmm8
    divsd %xmm8, %xmm10              /* (0.85 - b_j) / 0.1 */
    movsd .one(%rip), %xmm8
    minsd %xmm8, %xmm10
    movsd .zero(%rip), %xmm8
    maxsd %xmm8, %xmm10              /* a_j in xmm10 */
    
    /* Check if u_{j+1} < u_{j-1} */
    ucomisd %xmm3, %xmm5
    jae .no_flux                     /* if u_{j+1} >= u_{j-1}, f_j = 1 */
    
    /* f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5)) */
    movsd .coeff_075(%rip), %xmm8
    subsd %xmm7, %xmm8               /* 0.75 - Z_j */
    movsd .coeff_05(%rip), %xmm9
    divsd %xmm9, %xmm8               /* (0.75 - Z_j) / 0.5 */
    movsd .one(%rip), %xmm9
    minsd %xmm9, %xmm8
    maxsd %xmm10, %xmm8              /* max(a_j, ...) */
    movsd %xmm8, %xmm0
    jmp .compute_f_done
    
.no_flux:
    movsd .one(%rip), %xmm0
    
.compute_f_done:
    pop %r10
    pop %rbx
    ret

.abs_xmm9:
    pxor %xmm0, %xmm0
    pcmpgtq %xmm9, %xmm0
    psllq $63, %xmm0
    pxor %xmm0, %xmm9
    ret

.abs_xmm10:
    pxor %xmm0, %xmm0
    pcmpgtq %xmm10, %xmm0
    psllq $63, %xmm0
    pxor %xmm0, %xmm10
    ret

.section .data
.align 8
.eta: .double 1e-99
.coeff_085: .double 0.85
.coeff_075: .double 0.75
.coeff_01: .double 0.1
.coeff_05: .double 0.5
.one: .double 1.0
.zero: .double 0.0
