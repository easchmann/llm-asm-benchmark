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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* r12 = n, r13 = q, r14 = flat */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    
    /* Constants in xmm registers */
    movsd .LC0(%rip), %xmm0  /* 1e-99 */
    movsd .LC1(%rip), %xmm1  /* 0.85 */
    movsd .LC2(%rip), %xmm2  /* 0.10 */
    movsd .LC3(%rip), %xmm3  /* 0.75 */
    movsd .LC4(%rip), %xmm4  /* 0.50 */
    movsd .LC5(%rip), %xmm5  /* 1.0 */
    pxor %xmm6, %xmm6       /* 0.0 */
    movsd .LC6(%rip), %xmm7  /* 0.85/0.10 = 8.5 */
    movsd .LC7(%rip), %xmm8  /* 0.75/0.50 = 1.5 */
    
    /* Loop through cells i = 0 to n-1 */
    xor %r15, %r15          /* i = 0 */
    
.loop:
    cmp %r12, %r15
    jge .done
    
    /* Calculate indices for accessing q array
       q[7*(i+2)+v] where v is: 0=density, 1=u, 3=pressure, 5=gamma
       Base offset for cell i: 7*(i+2)*8 = 56*(i+2)
    */
    
    /* Load pressure values: p[i-1], p[i], p[i+1], p[i-2], p[i+2] */
    /* p[i-1]: cell i+1 in q array (offset 7*(i+1+2) = 7*(i+3)) */
    mov %r15, %rax
    add $3, %rax
    imul $56, %rax
    add $4*8, %rax          /* pressure is index 4 */
    movsd (%r13, %rax), %xmm9  /* p[i-1] */
    
    /* p[i]: cell i+2 in q array */
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    add $4*8, %rax
    movsd (%r13, %rax), %xmm10 /* p[i] */
    
    /* p[i+1]: cell i+3 in q array */
    mov %r15, %rax
    add $4, %rax
    imul $56, %rax
    add $4*8, %rax
    movsd (%r13, %rax), %xmm11 /* p[i+1] */
    
    /* p[i-2]: cell i+0 in q array */
    mov %r15, %rax
    imul $56, %rax
    add $4*8, %rax
    movsd (%r13, %rax), %xmm12 /* p[i-2] */
    
    /* p[i+2]: cell i+4 in q array */
    mov %r15, %rax
    add $4, %rax
    imul $56, %rax
    add $4*8, %rax
    movsd (%r13, %rax), %xmm13 /* p[i+2] */
    
    /* d1 = |p[i+1] - p[i-1]| */
    movsd %xmm11, %xmm14
    subsd %xmm9, %xmm14
    andpd .LC_ABS(%rip), %xmm14
    
    /* d2 = |p[i+2] - p[i-2]| */
    movsd %xmm13, %xmm15
    subsd %xmm12, %xmm15
    andpd .LC_ABS(%rip), %xmm15
    
    /* b = d1 / max(d2, 1e-99) */
    maxsd %xmm0, %xmm15    /* max(d2, 1e-99) */
    movsd %xmm14, %xmm9
    divsd %xmm15, %xmm9    /* b = d1 / max(d2, 1e-99) */
    
    /* Load gamma[i]: cell i+2 */
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    add $5*8, %rax
    movsd (%r13, %rax), %xmm11 /* gamma[i] */
    
    /* z = d1 / (gamma[i] * p[i]) */
    movsd %xmm11, %xmm12
    mulsd %xmm10, %xmm12   /* gamma[i] * p[i] */
    movsd %xmm14, %xmm13
    divsd %xmm12, %xmm13   /* z = d1 / (gamma[i] * p[i]) */
    
    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd %xmm1, %xmm12    /* 0.85 */
    subsd %xmm9, %xmm12    /* 0.85 - b */
    divsd %xmm2, %xmm12    /* (0.85 - b) / 0.10 */
    minsd %xmm5, %xmm12    /* min(1, ...) */
    maxsd %xmm6, %xmm12    /* max(0, ...) */
    
    /* Load u[i] and u[i+1] */
    /* u is at offset 1 in cell data */
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    add $1*8, %rax
    movsd (%r13, %rax), %xmm14 /* u[i] */
    
    mov %r15, %rax
    add $3, %rax
    imul $56, %rax
    add $1*8, %rax
    movsd (%r13, %rax), %xmm15 /* u[i+1] */
    
    /* f = 1 initially */
    movsd %xmm5, %xmm9
    
    /* if u[i+1] < u[i]: */
    comisd %xmm14, %xmm15
    jae .no_compression
    
    /* f = max(a, min(1, (0.75 - z) / 0.50)) */
    movsd %xmm3, %xmm10    /* 0.75 */
    subsd %xmm13, %xmm10   /* 0.75 - z */
    divsd %xmm4, %xmm10    /* (0.75 - z) / 0.50 */
    minsd %xmm5, %xmm10    /* min(1, ...) */
    maxsd %xmm12, %xmm10   /* max(a, ...) */
    movsd %xmm10, %xmm9
    
.no_compression:
    /* flat[i] = min(1, f) */
    minsd %xmm5, %xmm9
    
    /* Store result */
    mov %r15, %rax
    imul $8, %rax
    movsd %xmm9, (%r14, %rax)
    
    inc %r15
    jmp .loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.LC0: .double 1e-99
.LC1: .double 0.85
.LC2: .double 0.10
.LC3: .double 0.75
.LC4: .double 0.50
.LC5: .double 1.0
.LC6: .double 8.5
.LC7: .double 1.5
.LC_ABS: .quad 0x7fffffffffffffff
