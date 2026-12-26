/* spark_weno x86-64 implementation */
.globl spark_weno
.text
.align 16

spark_weno:
    /* Arguments (System V x86-64 calling convention):
       rdi = n (long)
       rsi = q (const double *)
       rdx = flat (const double *)
       xmm0 = smalldens (double)
       xmm1 = smallpres (double)
       rcx = qm (double *)
       r8  = qp (double *)
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    /* Save smalldens and smallpres on stack */
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    /* r12 = n, r13 = q, r14 = flat, r15 = qm, rbx = qp */
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    
    /* Loop over cells i = 0 to n-1 */
    xor %r9, %r9                /* r9 = i (loop counter) */
    
.cell_loop:
    cmp %r9, %r12
    jle .done
    
    /* Process all 7 variables */
    xor %r10, %r10              /* r10 = variable index (0 to 6) */
    
.var_loop:
    cmp $7, %r10
    jge .next_cell
    
    /* Get s0, s1, s2, s3, s4 for this variable */
    /* Base offset: cell (i+2) in q array */
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax              /* rax = byte offset to cell (i+2) in q */
    
    /* Variable offset */
    mov %r10, %rcx
    shl $3, %rcx                /* rcx = variable * 8 */
    
    /* Load s0, s1, s2, s3, s4 */
    mov %rax, %rdx
    sub $112, %rdx              /* cell i-2 */
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm2   /* s0 */
    
    mov %rax, %rdx
    sub $56, %rdx               /* cell i-1 */
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm3   /* s1 */
    
    mov %rax, %rdx
    add %rcx, %rdx              /* cell i */
    movsd (%r13, %rdx), %xmm4   /* s2 */
    
    mov %rax, %rdx
    add $56, %rdx               /* cell i+1 */
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm5   /* s3 */
    
    mov %rax, %rdx
    add $112, %rdx              /* cell i+2 */
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm6   /* s4 */
    
    /* Compute smoothness measures */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    
    movsd %xmm2, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7         /* s0 - 2*s1 + s2 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm7, %xmm8         /* (s0 - 2*s1 + s2)^2 */
    
    movsd %xmm2, %xmm7
    mulsd .const_4(%rip), %xmm7
    movsd %xmm3, %xmm9
    mulsd .const_4(%rip), %xmm9
    subsd %xmm9, %xmm7
    movsd %xmm4, %xmm9
    mulsd .const_3(%rip), %xmm9
    addsd %xmm9, %xmm7         /* 4*s0 - 4*s1 + 3*s2 = s0 - 4*s1 + 3*s2 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9         /* (s0 - 4*s1 + 3*s2)^2 */
    
    movsd .const_13_12(%rip), %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .const_1_4(%rip), %xmm8
    mulsd %xmm9, %xmm8
    
    addsd %xmm8, %xmm7         /* b1 */
    movsd %xmm7, -24(%rbp)
    
    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    
    movsd %xmm3, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7         /* s1 - 2*s2 + s3 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm7, %xmm8         /* (s1 - 2*s2 + s3)^2 */
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7         /* s1 - s3 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9         /* (s1 - s3)^2 */
    
    movsd .const_13_12(%rip), %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .const_1_4(%rip), %xmm8
    mulsd %xmm9, %xmm8
    
    addsd %xmm8, %xmm7         /* b2 */
    movsd %xmm7, -32(%rbp)
    
    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    
    movsd %xmm4, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7         /* s2 - 2*s3 + s4 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm7, %xmm8         /* (s2 - 2*s3 + s4)^2 */
    
    movsd %xmm4, %xmm7
    mulsd .const_3(%rip), %xmm7
    movsd %xmm5, %xmm9
    mulsd .const_4(%rip), %xmm9
    subsd %xmm9, %xmm7
    addsd %xmm6, %xmm7         /* 3*s2 - 4*s3 + s4 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9         /* (3*s2 - 4*s3 + s4)^2 */
    
    movsd .const_13_12(%rip), %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .const_1_4(%rip), %xmm8
    mulsd %xmm9, %xmm8
    
    addsd %xmm8, %xmm7         /* b3 */
    movsd %xmm7, -40(%rbp)
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm8     /* b1 */
    movsd -40(%rbp), %xmm9     /* b3 */
    subsd %xmm9, %xmm8         /* b1 - b3 */
    
    /* Use abs by clearing sign bit */
    movsd .const_abs_mask(%rip), %xmm9
    andpd %xmm9, %xmm8         /* |b1 - b3| */
    movsd %xmm8, -48(%rbp)     /* tau */
    
    /* Compute c_k = 1 + tau / (b_k + 1e-36) */
    movsd .const_eps(%rip), %xmm9
    
    /* c1 */
    movsd -24(%rbp), %xmm10    /* b1 */
    addsd %xmm9, %xmm10
    movsd -48(%rbp), %xmm11    /* tau */
    divsd %xmm10, %xmm11
    movsd .const_1(%rip), %xmm10
    addsd %xmm11, %xmm10       /* c1 */
    movsd %xmm10, -24(%rbp)
    
    /* c2 */
    movsd -32(%rbp), %xmm10    /* b2 */
    addsd %xmm9, %xmm10
    movsd -48(%rbp), %xmm11    /* tau */
    divsd %xmm10, %xmm11
    movsd .const_1(%rip), %xmm10
    addsd %xmm11, %xmm10       /* c2 */
    movsd %xmm10, -32(%rbp)
    
    /* c3 */
    movsd -40(%rbp), %xmm10    /* b3 */
    addsd %xmm9, %xmm10
    movsd -48(%rbp), %xmm11    /* tau */
    divsd %xmm10, %xmm11
    movsd .const_1(%rip), %xmm10
    addsd %xmm11, %xmm10       /* c3 */
    movsd %xmm10, -40(%rbp)
    
    /* Compute right-face value: 0.1*c1, 0.6*c2, 0.3*c3 */
    
    /* Candidate 1: (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm2, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_11(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7 /* cand1 */
    movsd %xmm7, -56(%rbp)
    
    /* Candidate 2: (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm7
    movsd .const_neg1(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7 /* cand2 */
    movsd %xmm7, -64(%rbp)
    
    /* Candidate 3: (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm6, %xmm7
    divsd .const_6(%rip), %xmm7 /* cand3 */
    
    /* Weights for right: 0.1*c1, 0.6*c2, 0.3*c3 */
    movsd -24(%rbp), %xmm8     /* c1 */
    mulsd .const_0_1(%rip), %xmm8
    
    movsd -32(%rbp), %xmm9     /* c2 */
    mulsd .const_0_6(%rip), %xmm9
    
    movsd -40(%rbp), %xmm10    /* c3 */
    mulsd .const_0_3(%rip), %xmm10
    
    /* Sum of weights */
    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11       /* w_sum */
    
    /* Weighted sum */
    movsd -56(%rbp), %xmm0     /* cand1 */
    mulsd %xmm8, %xmm0
    
    movsd -64(%rbp), %xmm1     /* cand2 */
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    
    mulsd %xmm10, %xmm7        /* cand3 * weight */
    addsd %xmm7, %xmm0
    
    divsd %xmm11, %xmm0        /* right value (before mixing) */
    movsd %xmm0, -56(%rbp)
    
    /* Left-face value: 0.3*c1, 0.6*c2, 0.1*c3 */
    
    /* Candidate 1: (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm7
    movsd .const_neg1(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7 /* cand1 */
    movsd %xmm7, -56(%rbp)
    
    /* Candidate 2: (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm3, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm5, %xmm7
    divsd .const_6(%rip), %xmm7 /* cand2 */
    movsd %xmm7, -64(%rbp)
    
    /* Candidate 3: (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .const_11(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7 /* cand3 */
    
    /* Weights for left: 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd -24(%rbp), %xmm8     /* c1 */
    mulsd .const_0_3(%rip), %xmm8
    
    movsd -32(%rbp), %xmm9     /* c2 */
    mulsd .const_0_6(%rip), %xmm9
    
    movsd -40(%rbp), %xmm10    /* c3 */
    mulsd .const_0_1(%rip), %xmm10
    
    /* Sum of weights */
    movsd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11       /* w_sum */
    
    /* Weighted sum */
    movsd -56(%rbp), %xmm0     /* cand1 */
    mulsd %xmm8, %xmm0
    
    movsd -64(%rbp), %xmm1     /* cand2 */
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    
    mulsd %xmm10, %xmm7        /* cand3 * weight */
    addsd %xmm7, %xmm0
    
    divsd %xmm11, %xmm0        /* left value (before mixing) */
    
    /* Now xmm0 = left_cand, -56(%rbp) = right_cand, xmm4 = s2 */
    
    /* Mix with cell value */
    movsd (%r14, %r9, 8), %xmm1 /* flat[i] */
    
    /* left_mixed = flat[i] * left + (1 - flat[i]) * s2 */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    
    movsd .const_1(%rip), %xmm3
    subsd %xmm1, %xmm3
    
    movsd %xmm4, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm2         /* left_mixed */
    
    /* right_mixed = flat[i] * right + (1 - flat[i]) * s2 */
    movsd -56(%rbp), %xmm5     /* right_cand */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6         /* right_mixed */
    
    /* Oscillation check: (right_cand - s2) * (s2 - left_cand) */
    movsd -56(%rbp), %xmm7     /* right_cand */
    subsd %xmm4, %xmm7         /* right_cand - s2 */
    
    movsd %xmm4, %xmm8
    subsd %xmm0, %xmm8         /* s2 - left_cand */
    
    mulsd %xmm8, %xmm7         /* product */
    
    /* Check if product <= 0 */
    xorpd %xmm8, %xmm8
    cmplepd %xmm7, %xmm8
    
    /* Extract scalar comparison result */
    movmskpd %xmm8, %rax
    test $1, %rax
    jz .no_oscillation
    
    /* Oscillation detected, use s2 for both */
    movsd %xmm4, %xmm2         /* left = s2 */
    movsd %xmm4, %xmm6         /* right = s2 */
    
.no_oscillation:
    /* Store left and right values in qm and qp */
    /* qm[7*i + variable] and qp[7*i + variable] */
    mov %r9, %rax
    imul $56, %rax             /* 7*i*8 */
    mov %r10, %rcx
    shl $3, %rcx               /* variable * 8 */
    add %rcx, %rax
    
    movsd %xmm2, (%r15, %rax)  /* qm[7*i + variable] */
    movsd %xmm6, (%rbx, %rax)  /* qp[7*i + variable] */
    
    /* Next variable */
    inc %r10
    jmp .var_loop
    
.next_cell:
    /* Apply density and pressure limits */
    mov %r9, %rax
    imul $56, %rax             /* 7*i*8 */
    
    /* Density (variable 0) */
    movsd (%r15, %rax), %xmm0  /* qm density */
    movsd (%rbx, %rax), %xmm1  /* qp density */
    
    movsd -8(%rbp), %xmm2      /* smalldens */
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, (%rbx, %rax)
    
    /* Pressure (variable 4, offset 32) */
    add $32, %rax
    
    movsd (%r15, %rax), %xmm0  /* qm pressure */
    movsd (%rbx, %rax), %xmm1  /* qp pressure */
    
    movsd -16(%rbp), %xmm2     /* smallpres */
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, (%rbx, %rax)
    
    /* Next cell */
    inc %r9
    jmp .cell_loop
    
.done:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Constants */
.section .rodata
.align 8
.const_neg1:     .double -1.0
.const_0:        .double 0.0
.const_0_1:      .double 0.1
.const_0_3:      .double 0.3
.const_0_6:      .double 0.6
.const_1:        .double 1.0
.const_1_4:      .double 0.25
.const_2:        .double 2.0
.const_3:        .double 3.0
.const_4:        .double 4.0
.const_5:        .double 5.0
.const_6:        .double 6.0
.const_7:        .double 7.0
.const_11:       .double 11.0
.const_13_12:    .double 1.083333333333
.const_eps:      .double 1e-36
.const_abs_mask: .double 0x7fffffffffffffff
