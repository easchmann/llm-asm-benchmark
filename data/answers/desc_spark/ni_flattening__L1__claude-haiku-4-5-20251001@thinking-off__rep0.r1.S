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
    sub $16, %rsp           /* Local storage for constants */
    
    /* Save callee-saved registers we'll use */
    push %rbx
    push %r12
    
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %rbx          /* rbx = q */
    mov %rdx, %r8           /* r8 = flat */
    
    /* xmm registers for constants */
    movsd .LC_1e99(%rip), %xmm8    /* 1e-99 */
    
    xor %r9, %r9            /* i = 0 */
    
.loop:
    cmp %r12, %r9
    jge .done
    
    /* Calculate cell offsets in q array
       Cell i is at q[7*(i+2)+...]
       Byte offset: 56*(i+2)
    */
    
    /* Load pressures and velocities */
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax          /* offset for cell i */
    
    /* p[i] at offset 4*8 = 32 */
    movsd 32(%rbx,%rax), %xmm0  /* p[i] */
    
    /* u[i] at offset 1*8 = 8 */
    movsd 8(%rbx,%rax), %xmm1   /* u[i] */
    
    /* gamma[i] at offset 5*8 = 40 */
    movsd 40(%rbx,%rax), %xmm2  /* gamma[i] */
    
    /* p[i-1] from cell i+1 */
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm3  /* p[i-1] */
    
    /* p[i+1] from cell i+3 */
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm4  /* p[i+1] */
    
    /* p[i-2] from cell i */
    mov %r9, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm5  /* p[i-2] */
    
    /* p[i+2] from cell i+4 */
    mov %r9, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%rbx,%rax), %xmm6  /* p[i+2] */
    
    /* u[i+1] from cell i+3 */
    mov %r9, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%rbx,%rax), %xmm7   /* u[i+1] */
    
    /* d1 = |p[i+1] - p[i-1]| */
    movsd %xmm4, %xmm9
    subsd %xmm3, %xmm9
    /* Take absolute value */
    movsd .LC_ABS(%rip), %xmm10
    andpd %xmm10, %xmm9
    
    /* d2 = |p[i+2] - p[i-2]| */
    movsd %xmm6, %xmm11
    subsd %xmm5, %xmm11
    andpd %xmm10, %xmm11
    
    /* b = d1 / max(d2, 1e-99) */
    maxsd %xmm8, %xmm11
    movsd %xmm9, %xmm12
    divsd %xmm11, %xmm12   /* b */
    
    /* z = d1 / (gamma[i] * p[i]) */
    movsd %xmm2, %xmm11
    mulsd %xmm0, %xmm11    /* gamma[i] * p[i] */
    movsd %xmm9, %xmm13
    divsd %xmm11, %xmm13   /* z */
    
    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd .LC_085(%rip), %xmm11
    subsd %xmm12, %xmm11   /* 0.85 - b */
    movsd .LC_010(%rip), %xmm14
    divsd %xmm14, %xmm11   /* (0.85 - b) / 0.10 */
    movsd .LC_1(%rip), %xmm14
    minsd %xmm14, %xmm11
    movsd .LC_0(%rip), %xmm14
    maxsd %xmm14, %xmm11   /* a */
    
    /* f = 1 initially */
    movsd .LC_1(%rip), %xmm12
    
    /* if u[i+1] < u[i] */
    comisd %xmm1, %xmm7
    jae .no_compression
    
    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd .LC_075(%rip), %xmm14
    subsd %xmm13, %xmm14   /* 0.75 - z */
    movsd .LC_050(%rip), %xmm15
    divsd %xmm15, %xmm14   /* (0.75 - z) / 0.50 */
    movsd .LC_1(%rip), %xmm15
    minsd %xmm15, %xmm14
    maxsd %xmm11, %xmm14   /* max(a, ...) */
    movsd %xmm14, %xmm12
    
.no_compression:
    /* flat[i] = min(1, f) */
    movsd .LC_1(%rip), %xmm14
    minsd %xmm14, %xmm12
    
    /* Store result: flat[i] = xmm12 */
    mov %r9, %rax
    imul $8, %rax
    movsd %xmm12, (%r8,%rax)
    
    inc %r9
    jmp .loop
    
.done:
    pop %r12
    pop %rbx
    add $16, %rsp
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
.LC_ABS: .quad 0x7fffffffffffffff
