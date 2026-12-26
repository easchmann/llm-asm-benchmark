/* x86-64 assembly implementation of ni_flattening */
.text
.globl ni_flattening

ni_flattening:
    /* Arguments:
       rdi = n (number of cells)
       rsi = q (primitive state array)
       rdx = flat (output array)
    */
    
    push %rbp
    mov %rsp, %rbp
    
    /* Save callee-saved registers we'll use */
    push %rbx
    push %r12
    
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %rbx          /* rbx = q */
    /* rdx = flat (use directly, don't save to r13) */
    
    xor %r9, %r9            /* i = 0 */
    
.loop:
    cmp %r12, %r9
    jge .done
    
    /* For cell i (logically numbered 0 to n-1), we access:
       - Cell array indices: i, i+1, i+2, i+3, i+4
       - Which map to q indices: i, i+1, i+2, i+3, i+4
       - Byte offsets: 56*i, 56*(i+1), 56*(i+2), 56*(i+3), 56*(i+4)
    */
    
    /* Load p[i-2] from cell i at q offset 56*i + 32 (pressure is at offset 4) */
    mov %r9, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm5  /* p[i-2] */
    
    /* Load p[i-1] from cell i+1 at q offset 56*(i+1) + 32 */
    mov %r9, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm3  /* p[i-1] */
    
    /* Load p[i] from cell i+2 at q offset 56*(i+2) + 32 */
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm0  /* p[i] */
    
    /* Load p[i+1] from cell i+3 at q offset 56*(i+3) + 32 */
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm4  /* p[i+1] */
    
    /* Load p[i+2] from cell i+4 at q offset 56*(i+4) + 32 */
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm6  /* p[i+2] */
    
    /* Load u[i] from cell i+2 at q offset 56*(i+2) + 8 */
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax
    movsd 8(%rbx,%rax), %xmm1   /* u[i] */
    
    /* Load u[i+1] from cell i+3 at q offset 56*(i+3) + 8 */
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%rbx,%rax), %xmm7   /* u[i+1] */
    
    /* Load gamma[i] from cell i+2 at q offset 56*(i+2) + 40 */
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax
    movsd 40(%rbx,%rax), %xmm2  /* gamma[i] */
    
    /* d1 = |p[i+1] - p[i-1]| */
    movsd %xmm4, %xmm9
    subsd %xmm3, %xmm9
    /* Take absolute value using sign bit mask */
    movsd .LC_ABSMASK(%rip), %xmm10
    andpd %xmm10, %xmm9         /* d1 */
    
    /* d2 = |p[i+2] - p[i-2]| */
    movsd %xmm6, %xmm11
    subsd %xmm5, %xmm11
    andpd %xmm10, %xmm11        /* d2 */
    
    /* Load 1e-99 constant */
    movsd .LC_1e99(%rip), %xmm8
    
    /* b = d1 / max(d2, 1e-99) */
    maxsd %xmm8, %xmm11
    movsd %xmm9, %xmm12
    divsd %xmm11, %xmm12        /* b */
    
    /* z = d1 / (gamma[i] * p[i]) */
    movsd %xmm2, %xmm11
    mulsd %xmm0, %xmm11         /* gamma[i] * p[i] */
    movsd %xmm9, %xmm13
    divsd %xmm11, %xmm13        /* z */
    
    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd .LC_085(%rip), %xmm11
    subsd %xmm12, %xmm11        /* 0.85 - b */
    movsd .LC_010(%rip), %xmm14
    divsd %xmm14, %xmm11        /* (0.85 - b) / 0.10 */
    movsd .LC_1(%rip), %xmm14
    minsd %xmm14, %xmm11
    movsd .LC_0(%rip), %xmm14
    maxsd %xmm14, %xmm11        /* a in xmm11 */
    
    /* f = 1 initially */
    movsd .LC_1(%rip), %xmm12
    
    /* if u[i+1] < u[i] */
    comisd %xmm1, %xmm7
    jae .no_compression
    
    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd .LC_075(%rip), %xmm14
    subsd %xmm13, %xmm14        /* 0.75 - z */
    movsd .LC_050(%rip), %xmm15
    divsd %xmm15, %xmm14        /* (0.75 - z) / 0.50 */
    movsd .LC_1(%rip), %xmm15
    minsd %xmm15, %xmm14
    maxsd %xmm11, %xmm14        /* max(a, ...) */
    movsd %xmm14, %xmm12
    
.no_compression:
    /* flat[i] = min(1, f) */
    movsd .LC_1(%rip), %xmm14
    minsd %xmm14, %xmm12
    
    /* Store result: flat[i] = xmm12 */
    mov %r9, %rax
    imul $8, %rax
    movsd %xmm12, (%rdx,%rax)
    
    inc %r9
    jmp .loop
    
.done:
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.LC_0: .double 0.0
.LC_1: .double 1.0
.LC_010: .double 0.10
.LC_050: .double 0.50
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_1e99: .double 1e-99
.LC_ABSMASK: .quad 0x7fffffffffffffff
