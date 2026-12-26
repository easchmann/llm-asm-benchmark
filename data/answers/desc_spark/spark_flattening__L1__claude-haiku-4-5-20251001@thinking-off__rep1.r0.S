.globl spark_flattening
.type spark_flattening, @function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 * 
 * Arguments (System V x86-64):
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 */

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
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
    
    mov $-1, %r8             /* j_offset = -1 */
    mov $0, %r9              /* counter = 0 */
    
.L_j_loop:
    cmp $3, %r9
    jge .L_j_done
    
    /* j = i + j_offset */
    mov %r15, %rax
    add %r8, %rax            /* rax = j */
    
    /* Load pressure values at indices relative to j */
    lea 0(%r13), %rcx
    
    /* p[j-1] at q[7*(j-1+3)+0] */
    mov %rax, %rbx
    sub $1, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%rcx,%rbx), %xmm1 /* p[j-1] */
    
    /* p[j] at q[7*(j+3)+0] */
    mov %rax, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%rcx,%rbx), %xmm2 /* p[j] */
    
    /* p[j+1] at q[7*(j+1+3)+0] */
    mov %rax, %rbx
    add $1, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%rcx,%rbx), %xmm3 /* p[j+1] */
    
    /* p[j-2] at q[7*(j-2+3)+0] */
    mov %rax, %rbx
    sub $2, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%rcx,%rbx), %xmm4 /* p[j-2] */
    
    /* p[j+2] at q[7*(j+2+3)+0] */
    mov %rax, %rbx
    add $2, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd (%rcx,%rbx), %xmm5 /* p[j+2] */
    
    /* u[j-1] at q[7*(j-1+3)+1] */
    mov %rax, %rbx
    sub $1, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd 8(%rcx,%rbx), %xmm6 /* u[j-1] */
    
    /* u[j+1] at q[7*(j+1+3)+1] */
    mov %rax, %rbx
    add $1, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd 8(%rcx,%rbx), %xmm7 /* u[j+1] */
    
    /* gamma[j] at q[7*(j+3)+5] */
    mov %rax, %rbx
    add $3, %rbx
    imul $56, %rbx
    movsd 40(%rcx,%rbx), %xmm8 /* gamma[j] */
    
    /* d1 = |p[j+1] - p[j-1]| */
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9
    call .L_abs_d1
    
    /* d2 = |p[j+2] - p[j-2]| */
    movsd %xmm5, %xmm10
    subsd %xmm4, %xmm10
    call .L_abs_d2
    
    /* beta = d1 / max(d2, 1e-99) */
    movsd .LC_1e99(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11     /* xmm11 = beta */
    
    /* z = d1 / (gamma[j] * p[j]) */
    movsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm9, %xmm12
    divsd %xmm10, %xmm12     /* xmm12 = z */
    
    /* f = max(0, min(1, (0.85 - beta) / 0.1)) */
    movsd .LC_085(%rip), %xmm10
    subsd %xmm11, %xmm10
    movsd .LC_01(%rip), %xmm11
    divsd %xmm11, %xmm10
    movsd .LC_1(%rip), %xmm11
    minsd %xmm11, %xmm10
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10     /* xmm10 = f */
    
    /* Check if u[j+1] < u[j-1] */
    comisd %xmm6, %xmm7
    jge .L_else_j
    
    /* if branch: f = max(f, min(1, (0.75 - z) / 0.5)) */
    movsd .LC_075(%rip), %xmm11
    subsd %xmm12, %xmm11
    movsd .LC_05(%rip), %xmm13
    divsd %xmm13, %xmm11
    movsd .LC_1(%rip), %xmm13
    minsd %xmm13, %xmm11
    maxsd %xmm11, %xmm10
    jmp .L_continue_j
    
.L_else_j:
    /* else: f = 1 */
    movsd .LC_1(%rip), %xmm10
    
.L_continue_j:
    /* m = min(m, f) */
    minsd %xmm10, %xmm0
    
    inc %r8
    inc %r9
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
    add $64, %rsp
    pop %rbp
    ret

.L_abs_d1:
    xorpd %xmm10, %xmm10
    comisd %xmm10, %xmm9
    jge .L_abs_d1_done
    movsd %xmm9, %xmm10
    movsd .LC_negzero(%rip), %xmm11
    xorpd %xmm11, %xmm10
    movsd %xmm10, %xmm9
.L_abs_d1_done:
    ret

.L_abs_d2:
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm10
    jge .L_abs_d2_done
    movsd %xmm10, %xmm11
    movsd .LC_negzero(%rip), %xmm13
    xorpd %xmm13, %xmm11
    movsd %xmm11, %xmm10
.L_abs_d2_done:
    ret

.section .rodata
.LC_negzero: .quad 0x8000000000000000
.LC_0:       .double 0.0
.LC_1:       .double 1.0
.LC_01:      .double 0.1
.LC_05:      .double 0.5
.LC_075:     .double 0.75
.LC_085:     .double 0.85
.LC_1e99:    .double 1e-99
