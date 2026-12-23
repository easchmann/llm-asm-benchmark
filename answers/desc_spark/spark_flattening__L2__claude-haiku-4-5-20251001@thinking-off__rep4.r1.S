/* spark_flattening: void spark_flattening(long n, const double *q, double *flat)
 * rdi = n
 * rsi = q
 * rdx = flat
 */

.globl spark_flattening
.p2align 4
spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp            /* Allocate 24 bytes for locals, keeping 16-byte alignment */
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    mov %rdx, %r14           /* r14 = flat */
    
    movsd .LC_eta(%rip), %xmm15  /* xmm15 = eta = 1e-99 */
    
    xor %r15, %r15           /* r15 = i (loop counter) */
    
.Lloop_i:
    cmp %r15, %r12
    jle .Ldone
    
    /* Compute flat[i] = min(f_{i-1}, f_i, f_{i+1}) */
    
    /* For j = i-1 */
    mov %r15, %rax
    sub $1, %rax
    call .Lcompute_f_for_j
    movsd %xmm0, -8(%rbp)    /* save f_{i-1} */
    
    /* For j = i */
    mov %r15, %rax
    call .Lcompute_f_for_j
    movsd %xmm0, -16(%rbp)   /* save f_i */
    
    /* For j = i+1 */
    mov %r15, %rax
    add $1, %rax
    call .Lcompute_f_for_j
    movsd %xmm0, -24(%rbp)   /* save f_{i+1} */
    
    /* flat[i] = min(f_{i-1}, f_i, f_{i+1}) */
    movsd -8(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    
    movsd %xmm0, (%r14,%r15,8)
    
    inc %r15
    jmp .Lloop_i
    
.Ldone:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Helper: compute f_j where j = rax (cell index in range [i-1, i+1])
 * Returns f_j in xmm0
 * Uses: r13, r15, xmm0-xmm14, xmm15
 * Preserves: rbx, r12, r14, r15, rbp
 */
.Lcompute_f_for_j:
    /* Cell j index -> array index */
    mov %rax, %rbx
    add $3, %rbx             /* account for guard cells */
    imul $56, %rbx           /* 7 * 8 bytes per cell */
    
    /* Cell j-1 index */
    mov %rax, %rcx
    sub $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    
    /* Cell j+1 index */
    mov %rax, %rdx
    add $1, %rdx
    add $3, %rdx
    imul $56, %rdx
    
    /* Cell j-2 index */
    mov %rax, %r8
    sub $2, %r8
    add $3, %r8
    imul $56, %r8
    
    /* Cell j+2 index */
    mov %rax, %r9
    add $2, %r9
    add $3, %r9
    imul $56, %r9
    
    /* Load values */
    movsd 32(%r13,%rbx), %xmm0   /* p_j */
    movsd 8(%r13,%rbx), %xmm1    /* u_j */
    movsd 40(%r13,%rbx), %xmm2   /* gamma_j */
    
    movsd 32(%r13,%rcx), %xmm3   /* p_{j-1} */
    movsd 8(%r13,%rcx), %xmm4    /* u_{j-1} */
    
    movsd 32(%r13,%rdx), %xmm5   /* p_{j+1} */
    movsd 8(%r13,%rdx), %xmm6    /* u_{j+1} */
    
    movsd 32(%r13,%r8), %xmm7    /* p_{j-2} */
    movsd 32(%r13,%r9), %xmm8    /* p_{j+2} */
    
    /* Delta p_j = |p_{j+1} - p_{j-1}| */
    movsd %xmm5, %xmm10
    subsd %xmm3, %xmm10
    andpd .LC_abs_mask(%rip), %xmm10
    
    /* Check u_{j+1} < u_{j-1} */
    movsd %xmm6, %xmm11
    comisd %xmm4, %xmm11
    jae .Lf_is_one           /* if u_{j+1} >= u_{j-1}, f = 1 */
    
    /* Compute b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|) */
    movsd %xmm8, %xmm12
    subsd %xmm7, %xmm12
    andpd .LC_abs_mask(%rip), %xmm12
    maxsd %xmm15, %xmm12
    
    movsd %xmm10, %xmm13
    divsd %xmm12, %xmm13     /* b_j */
    
    /* Compute Z_j = Delta p_j / (gamma_j * p_j) */
    movsd %xmm2, %xmm14
    mulsd %xmm0, %xmm14
    movsd %xmm10, %xmm11
    divsd %xmm14, %xmm11     /* Z_j */
    
    /* Compute a_j = max(0, min(1, (0.85 - b_j) / 0.1)) */
    movsd .LC_085(%rip), %xmm0
    subsd %xmm13, %xmm0      /* 0.85 - b_j */
    divsd .LC_01(%rip), %xmm0 /* / 0.1 */
    
    xorpd %xmm12, %xmm12
    movsd .LC_1(%rip), %xmm13
    maxsd %xmm12, %xmm0
    minsd %xmm13, %xmm0      /* a_j in xmm0 */
    
    /* Compute f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5)) */
    movsd .LC_075(%rip), %xmm12
    subsd %xmm11, %xmm12     /* 0.75 - Z_j */
    divsd .LC_05(%rip), %xmm12 /* / 0.5 */
    
    minsd %xmm13, %xmm12
    maxsd %xmm0, %xmm12      /* max(a_j, min(...)) */
    
    movsd %xmm12, %xmm0
    ret
    
.Lf_is_one:
    movsd .LC_1(%rip), %xmm0
    ret

.LC_eta: .double 1e-99
.LC_abs_mask: .quad 0x7fffffffffffffff
.LC_085: .double 0.85
.LC_01: .double 0.1
.LC_075: .double 0.75
.LC_05: .double 0.5
.LC_1: .double 1.0
