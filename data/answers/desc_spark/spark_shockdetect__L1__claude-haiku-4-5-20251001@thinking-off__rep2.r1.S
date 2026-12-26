.globl spark_shockdetect
.text

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    movsd %xmm0, %xmm15      /* xmm15 = tiny */
    mov %rdx, %r14           /* r14 = shock */
    
    /* Allocate space for c array: (n+2) doubles = (n+2)*8 bytes */
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax             /* multiply by 8 */
    sub %rax, %rsp
    and $-16, %rsp           /* align to 16 bytes */
    mov %rsp, %rbx           /* rbx = c array */
    
    /* First pass: compute c[j] for j = -1 to n */
    mov $-1, %r8             /* j = -1 */
    
.loop_c:
    cmp %r12, %r8
    jg .end_loop_c
    
    /* Access q[7*(j+1)+v] where j is r8 */
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax           /* offset = (j+1)*56 */
    
    /* Load rho = q[7*(j+1)+0] */
    movsd (%r13,%rax), %xmm1
    
    /* Load gamma = q[7*(j+1)+5] */
    movsd 40(%r13,%rax), %xmm2
    
    /* Load p = q[7*(j+1)+4] */
    movsd 32(%r13,%rax), %xmm3
    
    /* max(rho, tiny) */
    movsd %xmm15, %xmm4
    maxsd %xmm1, %xmm4
    
    /* c = sqrt(gamma * p / max(rho, tiny)) */
    mulsd %xmm3, %xmm2       /* gamma * p */
    divsd %xmm4, %xmm2       /* / max(rho, tiny) */
    sqrtsd %xmm2, %xmm2      /* sqrt */
    
    /* Store c[j] at c[j+1] in array (offset by 1) */
    mov %r8, %rax
    add $1, %rax
    movsd %xmm2, (%rbx,%rax,8)
    
    inc %r8
    jmp .loop_c
    
.end_loop_c:
    
    /* Second pass: compute shock[i] for i = 0 to n-1 */
    xor %r8, %r8             /* i = 0 */
    
.loop_shock:
    cmp %r12, %r8
    jge .end_loop_shock
    
    /* Offsets for cells i-1, i, i+1 in q array */
    mov %r8, %r9
    sub $1, %r9
    add $1, %r9
    imul $56, %r9            /* q offset for cell i-1 */
    
    mov %r8, %r10
    add $1, %r10
    imul $56, %r10           /* q offset for cell i */
    
    mov %r8, %r11
    add $2, %r11
    imul $56, %r11           /* q offset for cell i+1 */
    
    /* Load p values */
    movsd 32(%r13,%r9), %xmm0   /* p[i-1] */
    movsd 32(%r13,%r10), %xmm1  /* p[i] */
    movsd 32(%r13,%r11), %xmm2  /* p[i+1] */
    
    /* pmin = min(p[i-1], p[i], p[i+1]) */
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, %xmm12         /* xmm12 = pmin */
    
    /* Load c values (offset by 1) */
    mov %r8, %rax
    movsd (%rbx,%rax,8), %xmm3     /* c[i-1] */
    mov %r8, %rax
    add $1, %rax
    movsd (%rbx,%rax,8), %xmm4     /* c[i] */
    mov %r8, %rax
    add $2, %rax
    movsd (%rbx,%rax,8), %xmm5     /* c[i+1] */
    
    /* cmin = min(c[i-1], c[i], c[i+1]) */
    minsd %xmm4, %xmm3
    minsd %xmm5, %xmm3
    movsd %xmm3, %xmm13         /* xmm13 = cmin */
    
    /* Load u values (x-velocity at offset 8) */
    movsd 8(%r13,%r9), %xmm6    /* u[i-1] */
    movsd 8(%r13,%r11), %xmm7   /* u[i+1] */
    
    /* div = 0.5 * (u[i+1] - u[i-1]) */
    subsd %xmm6, %xmm7
    mulsd .LC0(%rip), %xmm7      /* 0.5 */
    movsd %xmm7, %xmm14          /* xmm14 = div */
    
    /* grad = |0.5 * (p[i+1] - p[i-1])| */
    movsd 32(%r13,%r11), %xmm8   /* p[i+1] */
    subsd 32(%r13,%r9), %xmm8    /* p[i+1] - p[i-1] */
    mulsd .LC0(%rip), %xmm8       /* 0.5 */
    /* Absolute value */
    andpd .LC2(%rip), %xmm8
    movsd %xmm8, %xmm11           /* xmm11 = grad */
    
    /* Check: grad >= 0.5 * pmin */
    movsd .LC0(%rip), %xmm9
    mulsd %xmm12, %xmm9           /* 0.5 * pmin */
    comisd %xmm9, %xmm11
    jb .shock_zero
    
    /* Check: -(0.1 * cmin) >= div */
    movsd .LC1(%rip), %xmm10      /* 0.1 */
    mulsd %xmm13, %xmm10          /* 0.1 * cmin */
    xorpd %xmm9, %xmm9
    subsd %xmm10, %xmm9           /* -0.1 * cmin */
    comisd %xmm14, %xmm9
    jb .shock_zero
    
    mov $1, %rax
    jmp .shock_store
    
.shock_zero:
    xor %rax, %rax
    
.shock_store:
    mov %rax, (%r14,%r8,8)
    
    inc %r8
    jmp .loop_shock
    
.end_loop_shock:
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.LC0:
    .double 0.5
.LC1:
    .double 0.1
.LC2:
    .quad 0x7fffffffffffffff
