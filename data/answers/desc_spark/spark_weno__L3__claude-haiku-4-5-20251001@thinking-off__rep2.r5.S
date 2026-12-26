.globl spark_weno
.text
.align 16

spark_weno:
    /* Arguments (System V x86-64):
       rdi = n
       rsi = q
       rdx = flat
       xmm0 = smalldens
       xmm1 = smallpres
       rcx = qm
       r8 = qp
    */
    
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp          /* Local space for temporaries */
    
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12          /* n */
    mov %rsi, %r13          /* q */
    mov %rdx, %r14          /* flat */
    mov %rcx, %r15          /* qm */
    mov %r8, %rbx           /* qp */
    
    /* Save smalldens and smallpres */
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    xor %r9, %r9            /* i = 0 */
    
.cell_loop:
    cmp %r9, %r12
    jle .done
    
    xor %r10, %r10          /* variable = 0 */
    
.var_loop:
    cmp $7, %r10
    jge .next_cell
    
    /* Calculate base offsets for s0, s1, s2, s3, s4 */
    /* Cell index in q: cell = i + 2 (since q has cells -2 to n+1) */
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax          /* offset to cell (i+2) in bytes */
    add %r10, %rax
    shl $3, %rax            /* multiply variable by 8 */
    
    /* Load s0, s1, s2, s3, s4 */
    mov %rax, %rcx
    sub $112, %rcx          /* i-2 */
    movsd (%r13, %rcx), %xmm2
    
    mov %rax, %rcx
    sub $56, %rcx           /* i-1 */
    movsd (%r13, %rcx), %xmm3
    
    movsd (%r13, %rax), %xmm4   /* i */
    
    mov %rax, %rcx
    add $56, %rcx           /* i+1 */
    movsd (%r13, %rcx), %xmm5
    
    mov %rax, %rcx
    add $112, %rcx          /* i+2 */
    movsd (%r13, %rcx), %xmm6
    
    /* Compute b1 = 13/12 (s0 - 2*s1 + s2)^2 + 1/4 (s0 - 4*s1 + 3*s2)^2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    movsd %xmm4, %xmm9
    
    /* First term: s0 - 2*s1 + s2 */
    movsd %xmm7, %xmm10
    movsd .LC2(%rip), %xmm11
    mulsd %xmm8, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10    /* squared */
    
    /* Second term: s0 - 4*s1 + 3*s2 */
    movsd %xmm7, %xmm11
    movsd .LC4(%rip), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm11
    movsd .LC3(%rip), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm11
    mulsd %xmm11, %xmm11    /* squared */
    
    movsd .LC13_12(%rip), %xmm1
    mulsd %xmm10, %xmm1
    movsd .LC1_4(%rip), %xmm0
    mulsd %xmm11, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, -24(%rbp)  /* b1 */
    
    /* Compute b2 = 13/12 (s1 - 2*s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    movsd %xmm3, %xmm10
    movsd .LC2(%rip), %xmm11
    mulsd %xmm4, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm5, %xmm10
    mulsd %xmm10, %xmm10    /* squared */
    
    movsd %xmm3, %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm11, %xmm11    /* squared */
    
    movsd .LC13_12(%rip), %xmm0
    mulsd %xmm10, %xmm0
    movsd .LC1_4(%rip), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)  /* b2 */
    
    /* Compute b3 = 13/12 (s2 - 2*s3 + s4)^2 + 1/4 (3*s2 - 4*s3 + s4)^2 */
    movsd %xmm4, %xmm10
    movsd .LC2(%rip), %xmm11
    mulsd %xmm5, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm6, %xmm10
    mulsd %xmm10, %xmm10    /* squared */
    
    movsd .LC3(%rip), %xmm11
    mulsd %xmm4, %xmm11
    movsd .LC4(%rip), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm11
    addsd %xmm6, %xmm11
    mulsd %xmm11, %xmm11    /* squared */
    
    movsd .LC13_12(%rip), %xmm0
    mulsd %xmm10, %xmm0
    movsd .LC1_4(%rip), %xmm1
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)  /* b3 */
    
    /* Compute tau = |b1 - b3| */
    movsd -24(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .LC_abs_mask(%rip), %xmm1
    andpd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)  /* tau */
    
    /* Compute c1, c2, c3 */
    movsd .LC_eps(%rip), %xmm1
    
    /* c1 = 1 + tau / (b1 + eps) */
    movsd -24(%rbp), %xmm0
    addsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm10
    divsd %xmm0, %xmm10
    movsd .LC1(%rip), %xmm0
    addsd %xmm10, %xmm0
    movsd %xmm0, -24(%rbp)  /* c1 */
    
    /* c2 = 1 + tau / (b2 + eps) */
    movsd -32(%rbp), %xmm0
    addsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm10
    divsd %xmm0, %xmm10
    movsd .LC1(%rip), %xmm0
    addsd %xmm10, %xmm0
    movsd %xmm0, -32(%rbp)  /* c2 */
    
    /* c3 = 1 + tau / (b3 + eps) */
    movsd -40(%rbp), %xmm0
    addsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm10
    divsd %xmm0, %xmm10
    movsd .LC1(%rip), %xmm0
    addsd %xmm10, %xmm0
    movsd %xmm0, -40(%rbp)  /* c3 */
    
    /* Compute right-face candidates */
    /* cand1 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd .LC2(%rip), %xmm0
    mulsd %xmm2, %xmm0
    movsd .LC7(%rip), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd .LC11(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)  /* right cand1 */
    
    /* cand2 = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm0
    movsd .LC_neg1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC5(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC2(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)  /* right cand2 */
    
    /* cand3 = (2*s2 + 5*s3 - s4) / 6 */
    movsd .LC2(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd .LC5(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm6, %xmm0
    movsd .LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)  /* right cand3 */
    
    /* Compute weighted sum for right face */
    movsd -24(%rbp), %xmm0  /* c1 */
    movsd .LC0_1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -32(%rbp), %xmm1  /* c2 */
    movsd .LC0_6(%rip), %xmm10
    mulsd %xmm10, %xmm1
    
    movsd -40(%rbp), %xmm10 /* c3 */
    movsd .LC0_3(%rip), %xmm11
    mulsd %xmm11, %xmm10
    
    /* weights: w1=xmm0, w2=xmm1, w3=xmm10 */
    movsd %xmm0, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm10, %xmm11    /* sum */
    
    movsd -56(%rbp), %xmm2  /* cand1 */
    mulsd %xmm0, %xmm2
    movsd -64(%rbp), %xmm7  /* cand2 */
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm2
    movsd -72(%rbp), %xmm7  /* cand3 */
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm2
    
    divsd %xmm11, %xmm2     /* right unweighted */
    movsd %xmm2, -56(%rbp)
    
    /* Compute left-face candidates */
    /* cand1 = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm0
    movsd .LC_neg1(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd .LC5(%rip), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC2(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)  /* left cand1 */
    
    /* cand2 = (2*s1 + 5*s2 - s3) / 6 */
    movsd .LC2(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd .LC5(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm5, %xmm0
    movsd .LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)  /* left cand2 */
    
    /* cand3 = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd .LC11(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd .LC7(%rip), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd .LC2(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd .LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)  /* left cand3 */
    
    /* Compute weighted sum for left face */
    movsd -24(%rbp), %xmm0  /* c1 */
    movsd .LC0_3(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -32(%rbp), %xmm1  /* c2 */
    movsd .LC0_6(%rip), %xmm10
    mulsd %xmm10, %xmm1
    
    movsd -40(%rbp), %xmm10 /* c3 */
    movsd .LC0_1(%rip), %xmm11
    mulsd %xmm11, %xmm10
    
    /* weights: w1=xmm0, w2=xmm1, w3=xmm10 */
    movsd %xmm0, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm10, %xmm11    /* sum */
    
    movsd -64(%rbp), %xmm2  /* cand1 */
    mulsd %xmm0, %xmm2
    movsd -72(%rbp), %xmm7  /* cand2 */
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm2
    movsd -80(%rbp), %xmm7  /* cand3 */
    mulsd %xmm10, %xmm7
    addsd %xmm7, %xmm2
    
    divsd %xmm11, %xmm2     /* left unweighted */
    movsd %xmm2, -64(%rbp)
    
    /* Get flat[i] */
    movsd (%r14, %r9, 8), %xmm7
    
    /* Mix: left_mixed = flat[i] * left + (1 - flat[i]) * s2 */
    movsd -64(%rbp), %xmm0  /* left cand */
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1
    
    movsd .LC1(%rip), %xmm10
    subsd %xmm7, %xmm10
    movsd %xmm4, %xmm11     /* s2 */
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm1
    movsd %xmm1, -64(%rbp)  /* left_mixed */
    
    /* Mix: right_mixed = flat[i] * right + (1 - flat[i]) * s2 */
    movsd -56(%rbp), %xmm0  /* right cand */
    movsd %xmm0, %xmm1
    mulsd %xmm7, %xmm1
    
    movsd .LC1(%rip), %xmm10
    subsd %xmm7, %xmm10
    movsd %xmm4, %xmm11     /* s2 */
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm1
    movsd %xmm1, -72(%rbp)  /* right_mixed */
    
    /* Oscillation check: (right - s2) * (s2 - left) <= 0 */
    movsd -56(%rbp), %xmm0  /* right cand */
    subsd %xmm4, %xmm0      /* right - s2 */
    
    movsd %xmm4, %xmm1      /* s2 */
    movsd -64(%rbp), %xmm2  /* left cand (before mixing) */
    subsd %xmm2, %xmm1      /* s2 - left */
    
    mulsd %xmm1, %xmm0      /* product */
    
    /* If product <= 0, use s2 */
    xorpd %xmm1, %xmm1
    cmpsd $2, %xmm0, %xmm1  /* xmm1 = (0 <= xmm0) ? all bits : 0 */
    
    movmskpd %xmm1, %eax
    test $1, %eax
    jnz .use_s2
    
    /* Use mixed values */
    movsd -64(%rbp), %xmm0  /* left_mixed */
    movsd -72(%rbp), %xmm1  /* right_mixed */
    jmp .store_values
    
.use_s2:
    movsd %xmm4, %xmm0      /* s2 */
    movsd %xmm4, %xmm1      /* s2 */
    
.store_values:
    /* Calculate storage offset */
    mov %r9, %rax
    imul $56, %rax          /* 7*i*8 */
    mov %r10, %rcx
    shl $3, %rcx            /* variable * 8 */
    add %rcx, %rax
    
    movsd %xmm0, (%r15, %rax)   /* qm */
    movsd %xmm1, (%rbx, %rax)   /* qp */
    
    inc %r10
    jmp .var_loop
    
.next_cell:
    /* Apply density floor */
    mov %r9, %rax
    imul $56, %rax
    
    movsd (%r15, %rax), %xmm0
    movsd (%rbx, %rax), %xmm1
    movsd -8(%rbp), %xmm2
    
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, (%rbx, %rax)
    
    /* Apply pressure floor */
    add $32, %rax
    
    movsd (%r15, %rax), %xmm0
    movsd (%rbx, %rax), %xmm1
    movsd -16(%rbp), %xmm2
    
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, (%rbx, %rax)
    
    inc %r9
    jmp .cell_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret

.section .rodata
.align 8

.LC_neg1:       .double -1.0
.LC0_1:         .double 0.1
.LC0_3:         .double 0.3
.LC0_6:         .double 0.6
.LC1:           .double 1.0
.LC1_4:         .double 0.25
.LC2:           .double 2.0
.LC3:           .double 3.0
.LC4:           .double 4.0
.LC5:           .double 5.0
.LC6:           .double 6.0
.LC7:           .double 7.0
.LC11:          .double 11.0
.LC13_12:       .double 1.083333333333333
.LC_eps:        .double 1e-36
.LC_abs_mask:   .quad 0x7fffffffffffffff
