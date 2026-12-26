.globl spark_flattening

.text

spark_flattening:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* rdi=n, rsi=q, rdx=flat */
    movq %rdi, %rbx          /* n */
    movq %rsi, %r12          /* q */
    movq %rdx, %r13          /* flat */
    
    xorq %r14, %r14          /* i = 0 */
    
.L_i_loop:
    cmpq %rbx, %r14
    jge .L_done
    
    movsd .L_one(%rip), %xmm14      /* m = 1.0 */
    
    /* ii from i-1 to i+1 */
    movq %r14, %r15
    subq $1, %r15                   /* ii = i-1 */
    leaq 1(%r14), %r9               /* i+1 (limit) */
    
.L_ii_loop:
    cmpq %r9, %r15
    jg .L_flat_store
    
    /* Address calculations:
       q + 7*(ii+3)*8  = q + 56*(ii+3)
       r10 = base ptr for cell ii */
    leaq 3(%r15), %r10
    imulq $56, %r10, %r10
    addq %r12, %r10
    
    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    leaq 4(%r15), %r11
    imulq $56, %r11, %r11
    addq %r12, %r11
    movsd 32(%r11), %xmm0
    leaq 2(%r15), %r11
    imulq $56, %r11, %r11
    addq %r12, %r11
    subsd 32(%r11), %xmm0          /* dp in xmm0 */
    
    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    leaq 5(%r15), %r11
    imulq $56, %r11, %r11
    addq %r12, %r11
    movsd 32(%r11), %xmm1
    leaq 1(%r15), %r11
    imulq $56, %r11, %r11
    addq %r12, %r11
    subsd 32(%r11), %xmm1          /* dp2 */
    
    /* ad = |dp| */
    movapd %xmm0, %xmm2
    andpd .L_abs_mask(%rip), %xmm2
    
    /* ad2 = |dp2| */
    movapd %xmm1, %xmm3
    andpd .L_abs_mask(%rip), %xmm3
    
    /* beta = ad / max(ad2, 1e-99) */
    movsd .L_1e_99(%rip), %xmm4
    maxsd %xmm4, %xmm3
    divsd %xmm3, %xmm2             /* beta in xmm2 */
    
    /* z = ad / (gamma * pressure) */
    movsd 40(%r10), %xmm3          /* gamma */
    mulsd 32(%r10), %xmm3          /* gamma*P */
    movapd %xmm2, %xmm5            /* save beta */
    movapd %xmm2, %xmm6            /* ad for z */
    divsd %xmm3, %xmm6             /* z */
    
    /* f = (0.85 - beta) / 0.10 */
    movsd .L_085(%rip), %xmm0
    subsd %xmm5, %xmm0
    divsd .L_010(%rip), %xmm0      /* f */
    movsd .L_one(%rip), %xmm1
    minsd %xmm1, %xmm0             /* f = min(f,1.0) */
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0             /* f = max(f,0.0) */
    
    /* check Q(ii+1,VELX) < Q(ii-1,VELX) */
    leaq 4(%r15), %r11
    imulq $56, %r11, %r11
    addq %r12, %r11
    movsd 8(%r11), %xmm1           /* Q(ii+1,VELX) */
    leaq 2(%r15), %r11
    imulq $56, %r11, %r11
    addq %r12, %r11
    movsd 8(%r11), %xmm2           /* Q(ii-1,VELX) */
    ucomisd %xmm2, %xmm1
    jae .L_else_branch
    
    /* if (Q(ii+1,VELX) < Q(ii-1,VELX)) */
    /* fz = (0.75 - z)/(0.75 - 0.25) = (0.75 - z)/0.5 */
    movsd .L_075(%rip), %xmm3
    subsd %xmm6, %xmm3
    divsd .L_05(%rip), %xmm3       /* fz */
    movsd .L_one(%rip), %xmm4
    minsd %xmm4, %xmm3             /* min(fz,1) */
    maxsd %xmm3, %xmm0             /* f = max(f, fz) */
    jmp .L_after_if
    
.L_else_branch:
    movsd .L_one(%rip), %xmm0      /* f = 1.0 */
    
.L_after_if:
    /* m = min(m, f) */
    minsd %xmm0, %xmm14
    
    /* next ii */
    incq %r15
    jmp .L_ii_loop
    
.L_flat_store:
    /* store m to flat[i] */
    movsd %xmm14, (%r13, %r14, 8)
    incq %r14
    jmp .L_i_loop
    
.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.L_one:      .double 1.0
.L_1e_99:    .double 1e-99
.L_085:      .double 0.85
.L_075:      .double 0.75
.L_05:       .double 0.5
.L_010:      .double 0.10
.L_abs_mask: .quad 0x7fffffffffffffff, 0
