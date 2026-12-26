.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    mov %rdx, %r14           /* r14 = flat */
    
    cmp $1, %r12
    jl .L_done
    
    xor %r15, %r15           /* r15 = i */
    
.L_cell_loop:
    cmp %r15, %r12
    jle .L_done
    
    movsd .LC_1(%rip), %xmm0 /* m = 1.0 */
    
    mov $-1, %rbx            /* j_offset = -1 */
    
.L_j_loop:
    cmp $2, %rbx
    jg .L_j_done
    
    /* j = i + j_offset */
    mov %r15, %rax
    add %rbx, %rax           /* rax = j */
    
    /* Compute j+3 for base indexing */
    mov %rax, %rcx
    add $3, %rcx             /* rcx = j + 3 */
    
    /* Load p[j-1] from q[7*(j+2)+4] */
    mov %rcx, %r8
    sub $1, %r8
    imul $56, %r8
    movsd 32(%r13,%r8), %xmm1
    
    /* Load p[j] from q[7*(j+3)+4] */
    mov %rcx, %r8
    imul $56, %r8
    movsd 32(%r13,%r8), %xmm2
    
    /* Load p[j+1] from q[7*(j+4)+4] */
    mov %rcx, %r8
    add $1, %r8
    imul $56, %r8
    movsd 32(%r13,%r8), %xmm3
    
    /* Load p[j-2] from q[7*(j+1)+4] */
    mov %rcx, %r8
    sub $2, %r8
    imul $56, %r8
    movsd 32(%r13,%r8), %xmm4
    
    /* Load p[j+2] from q[7*(j+5)+4] */
    mov %rcx, %r8
    add $2, %r8
    imul $56, %r8
    movsd 32(%r13,%r8), %xmm5
    
    /* Load u[j-1] from q[7*(j+2)+1] */
    mov %rcx, %r8
    sub $1, %r8
    imul $56, %r8
    movsd 8(%r13,%r8), %xmm6
    
    /* Load u[j+1] from q[7*(j+4)+1] */
    mov %rcx, %r8
    add $1, %r8
    imul $56, %r8
    movsd 8(%r13,%r8), %xmm7
    
    /* Load gamma[j] from q[7*(j+3)+5] */
    mov %rcx, %r8
    imul $56, %r8
    movsd 40(%r13,%r8), %xmm8
    
    /* d1 = |p[j+1] - p[j-1]| */
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9
    /* Take absolute value */
    movsd .LC_sign_mask(%rip), %xmm11
    andpd %xmm11, %xmm9
    
    /* d2 = |p[j+2] - p[j-2]| */
    movsd %xmm5, %xmm10
    subsd %xmm4, %xmm10
    /* Take absolute value */
    andpd %xmm11, %xmm10
    
    /* beta = d1 / max(d2, 1e-99) */
    movsd .LC_1e99(%rip), %xmm11
    maxsd %xmm10, %xmm11
    movsd %xmm9, %xmm10
    divsd %xmm11, %xmm10     /* xmm10 = beta */
    
    /* z = d1 / (gamma[j] * p[j]) */
    movsd %xmm8, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm9, %xmm12
    divsd %xmm11, %xmm12     /* xmm12 = z */
    
    /* f = max(0, min(1, (0.85 - beta) / 0.1)) */
    movsd .LC_085(%rip), %xmm11
    subsd %xmm10, %xmm11
    movsd .LC_01(%rip), %xmm13
    divsd %xmm13, %xmm11
    movsd .LC_1(%rip), %xmm13
    minsd %xmm13, %xmm11
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm11     /* xmm11 = f */
    
    /* Check if u[j+1] < u[j-1] */
    comisd %xmm6, %xmm7
    jge .L_else_j
    
    /* if branch: f = max(f, min(1, (0.75 - z) / 0.5)) */
    movsd .LC_075(%rip), %xmm13
    subsd %xmm12, %xmm13
    movsd .LC_05(%rip), %xmm14
    divsd %xmm14, %xmm13
    movsd .LC_1(%rip), %xmm14
    minsd %xmm14, %xmm13
    maxsd %xmm13, %xmm11
    movsd %xmm11, %xmm10
    jmp .L_continue_j
    
.L_else_j:
    /* else: f = 1 */
    movsd .LC_1(%rip), %xmm10
    
.L_continue_j:
    /* m = min(m, f) */
    minsd %xmm10, %xmm0
    
    inc %rbx
    jmp .L_j_loop
    
.L_j_done:
    /* flat[i] = m */
    mov %r15, %rax
    imul $8, %rax
    movsd %xmm0, (%r14,%rax)
    
    inc %r15
    jmp .L_cell_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_sign_mask: .quad 0x7FFFFFFFFFFFFFFF
.LC_0:        .double 0.0
.LC_1:        .double 1.0
.LC_01:       .double 0.1
.LC_05:       .double 0.5
.LC_075:      .double 0.75
.LC_085:      .double 0.85
.LC_1e99:     .double 1e-99
