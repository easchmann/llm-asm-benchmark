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
    sub $32, %rsp
    
    /* Save smalldens and smallpres */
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
    
    /* For cell i, we need cells i-2 to i+2 from q */
    /* Cell index in q is (i+2), so we get indices (i, i+1, i+2, i+3, i+4) */
    
    /* Process all 7 variables */
    xor %r10, %r10              /* r10 = variable index (0 to 6) */
    
.var_loop:
    cmp $7, %r10
    jge .next_cell
    
    /* Get s0, s1, s2, s3, s4 for this variable */
    /* s_j corresponds to cell (i + j - 2) */
    
    /* Compute base offsets */
    mov %r9, %rax
    add $2, %rax                /* cell index in q: i + 2 */
    
    imul $56, %rax              /* rax = byte offset to cell (i+2) in q (7 doubles * 8 bytes) */
    
    /* Load s0 (cell i-2) which is at index (i+2-2) = i */
    mov %r10, %rcx
    shl $3, %rcx                /* rcx = variable offset * 8 */
    mov %rax, %rdx
    sub $112, %rdx              /* go back to cell i */
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm2
    
    /* Load s1 (cell i-1) which is at index i+1 */
    mov %rax, %rdx
    sub $56, %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm3
    
    /* Load s2 (cell i) which is at index i+2 */
    mov %rax, %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm4
    
    /* Load s3 (cell i+1) which is at index i+3 */
    mov %rax, %rdx
    add $56, %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm5
    
    /* Load s4 (cell i+2) which is at index i+4 */
    mov %rax, %rdx
    add $112, %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx), %xmm6
    
    /* Compute smoothness measures */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    
    movsd %xmm2, %xmm7         /* xmm7 = s0 */
    mulsd .const_2(%rip), %xmm7 /* xmm7 = 2*s0 */
    subsd %xmm3, %xmm7         /* xmm7 = 2*s0 - s1 */
    subsd %xmm3, %xmm7         /* xmm7 = 2*s0 - 2*s1 */
    addsd %xmm4, %xmm7         /* xmm7 = s0 - 2*s1 + s2 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm7, %xmm8         /* xmm8 = (s0 - 2*s1 + s2)^2 */
    
    movsd %xmm2, %xmm7         /* xmm7 = s0 */
    mulsd .const_4(%rip), %xmm7 /* xmm7 = 4*s0 */
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7         /* xmm7 = 4*s0 - 4*s1 */
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm4, %xmm7         /* xmm7 = s0 - 4*s1 + 3*s2 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9         /* xmm9 = (s0 - 4*s1 + 3*s2)^2 */
    
    movsd .const_13_12(%rip), %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .const_1_4(%rip), %xmm8
    mulsd %xmm9, %xmm8
    
    addsd %xmm8, %xmm7         /* xmm7 = b1 */
    
    /* Store b1 for later */
    movsd %xmm7, -24(%rbp)
    
    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    
    movsd %xmm3, %xmm7         /* xmm7 = s1 */
    mulsd .const_2(%rip), %xmm7 /* xmm7 = 2*s1 */
    subsd %xmm4, %xmm7         /* xmm7 = 2*s1 - s2 */
    subsd %xmm4, %xmm7         /* xmm7 = 2*s1 - 2*s2 */
    addsd %xmm5, %xmm7         /* xmm7 = s1 - 2*s2 + s3 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm7, %xmm8         /* xmm8 = (s1 - 2*s2 + s3)^2 */
    
    movsd %xmm3, %xmm7         /* xmm7 = s1 */
    subsd %xmm5, %xmm7         /* xmm7 = s1 - s3 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9         /* xmm9 = (s1 - s3)^2 */
    
    movsd .const_13_12(%rip), %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .const_1_4(%rip), %xmm8
    mulsd %xmm9, %xmm8
    
    addsd %xmm8, %xmm7         /* xmm7 = b2 */
    
    /* Store b2 for later */
    movsd %xmm7, -32(%rbp)
    
    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    
    movsd %xmm4, %xmm7         /* xmm7 = s2 */
    mulsd .const_2(%rip), %xmm7 /* xmm7 = 2*s2 */
    subsd %xmm5, %xmm7         /* xmm7 = 2*s2 - s3 */
    subsd %xmm5, %xmm7         /* xmm7 = 2*s2 - 2*s3 */
    addsd %xmm6, %xmm7         /* xmm7 = s2 - 2*s3 + s4 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm7, %xmm8         /* xmm8 = (s2 - 2*s3 + s4)^2 */
    
    movsd %xmm4, %xmm7         /* xmm7 = s2 */
    mulsd .const_3(%rip), %xmm7 /* xmm7 = 3*s2 */
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7
    subsd %xmm5, %xmm7         /* xmm7 = 3*s2 - 4*s3 */
    addsd %xmm6, %xmm7         /* xmm7 = 3*s2 - 4*s3 + s4 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm7, %xmm9         /* xmm9 = (3*s2 - 4*s3 + s4)^2 */
    
    movsd .const_13_12(%rip), %xmm7
    mulsd %xmm8, %xmm7
    
    movsd .const_1_4(%rip), %xmm8
    mulsd %xmm9, %xmm8
    
    addsd %xmm8, %xmm7         /* xmm7 = b3 */
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm8     /* xmm8 = b1 */
    subsd %xmm7, %xmm8         /* xmm8 = b1 - b3 */
    
    movsd %xmm8, %xmm9
    movsd .const_neg1(%rip), %xmm10
    mulsd %xmm10, %xmm9        /* xmm9 = -(b1 - b3) */
    
    maxsd %xmm8, %xmm9         /* xmm9 = |b1 - b3| */
    
    /* Compute c_k = 1 + tau / (b_k + 1e-36) */
    movsd .const_eps(%rip), %xmm8
    
    /* c1 */
    movsd -24(%rbp), %xmm10    /* xmm10 = b1 */
    addsd %xmm8, %xmm10        /* xmm10 = b1 + eps */
    movsd %xmm9, %xmm11        /* xmm11 = tau */
    divsd %xmm10, %xmm11       /* xmm11 = tau / (b1 + eps) */
    movsd .const_1(%rip), %xmm10
    addsd %xmm11, %xmm10       /* xmm10 = 1 + tau/(b1+eps) = c1 */
    movsd %xmm10, -24(%rbp)    /* save c1 */
    
    /* c2 */
    movsd -32(%rbp), %xmm10    /* xmm10 = b2 */
    addsd %xmm8, %xmm10        /* xmm10 = b2 + eps */
    movsd %xmm9, %xmm11        /* xmm11 = tau */
    divsd %xmm10, %xmm11       /* xmm11 = tau / (b2 + eps) */
    movsd .const_1(%rip), %xmm10
    addsd %xmm11, %xmm10       /* xmm10 = c2 */
    movsd %xmm10, -32(%rbp)    /* save c2 */
    
    /* c3 */
    addsd %xmm8, %xmm7         /* xmm7 = b3 + eps */
    movsd %xmm9, %xmm11        /* xmm11 = tau */
    divsd %xmm7, %xmm11        /* xmm11 = tau / (b3 + eps) */
    movsd .const_1(%rip), %xmm7
    addsd %xmm11, %xmm7        /* xmm7 = c3 */
    
    /* Compute right-face value: weighted sum of candidates with weights 0.1*c1, 0.6*c2, 0.3*c3 */
    
    /* Candidate 1: (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm2, %xmm8         /* xmm8 = s0 */
    mulsd .const_2(%rip), %xmm8
    movsd %xmm3, %xmm10        /* xmm10 = s1 */
    mulsd .const_7(%rip), %xmm10
    subsd %xmm10, %xmm8
    movsd %xmm4, %xmm10        /* xmm10 = s2 */
    mulsd .const_11(%rip), %xmm10
    addsd %xmm10, %xmm8
    divsd .const_6(%rip), %xmm8 /* xmm8 = candidate 1 */
    
    /* Candidate 2: (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm10        /* xmm10 = s1 */
    movsd .const_neg1(%rip), %xmm11
    mulsd %xmm11, %xmm10       /* xmm10 = -s1 */
    movsd %xmm4, %xmm11        /* xmm11 = s2 */
    mulsd .const_5(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm5, %xmm11        /* xmm11 = s3 */
    mulsd .const_2(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .const_6(%rip), %xmm10 /* xmm10 = candidate 2 */
    
    /* Candidate 3: (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm4, %xmm11        /* xmm11 = s2 */
    mulsd .const_2(%rip), %xmm11
    movsd %xmm5, %xmm12        /* xmm12 = s3 */
    mulsd .const_5(%rip), %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm6, %xmm12        /* xmm12 = s4 */
    subsd %xmm12, %xmm11
    divsd .const_6(%rip), %xmm11 /* xmm11 = candidate 3 */
    
    /* Weights: 0.1*c1, 0.6*c2, 0.3*c3 */
    movsd -24(%rbp), %xmm12    /* xmm12 = c1 */
    mulsd .const_0_1(%rip), %xmm12 /* xmm12 = 0.1*c1 */
    
    movsd -32(%rbp), %xmm13    /* xmm13 = c2 */
    mulsd .const_0_6(%rip), %xmm13 /* xmm13 = 0.6*c2 */
    
    movsd %xmm7, %xmm14        /* xmm14 = c3 */
    mulsd .const_0_3(%rip), %xmm14 /* xmm14 = 0.3*c3 */
    
    /* Sum of weights */
    movsd %xmm12, %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm14, %xmm15       /* xmm15 = w1 + w2 + w3 */
    
    /* Weighted sum */
    movsd %xmm8, %xmm0
    mulsd %xmm12, %xmm0        /* xmm0 = 0.1*c1*candidate1 */
    
    movsd %xmm10, %xmm1
    mulsd %xmm13, %xmm1        /* xmm1 = 0.6*c2*candidate2 */
    addsd %xmm1, %xmm0
    
    movsd %xmm11, %xmm1
    mulsd %xmm14, %xmm1        /* xmm1 = 0.3*c3*candidate3 */
    addsd %xmm1, %xmm0
    
    divsd %xmm15, %xmm0        /* xmm0 = right-face value (before mixing) */
    
    /* Left-face value: weighted sum of candidates with weights 0.3*c1, 0.6*c2, 0.1*c3 */
    
    /* Candidate 1: (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm8         /* xmm8 = s0 */
    movsd .const_neg1(%rip), %xmm10
    mulsd %xmm10, %xmm8        /* xmm8 = -s0 */
    movsd %xmm3, %xmm10        /* xmm10 = s1 */
    mulsd .const_5(%rip), %xmm10
    addsd %xmm10, %xmm8
    movsd %xmm4, %xmm10        /* xmm10 = s2 */
    mulsd .const_2(%rip), %xmm10
    addsd %xmm10, %xmm8
    divsd .const_6(%rip), %xmm8 /* xmm8 = candidate 1 */
    
    /* Candidate 2: (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm3, %xmm10        /* xmm10 = s1 */
    mulsd .const_2(%rip), %xmm10
    movsd %xmm4, %xmm11        /* xmm11 = s2 */
    mulsd .const_5(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm5, %xmm11        /* xmm11 = s3 */
    subsd %xmm11, %xmm10
    divsd .const_6(%rip), %xmm10 /* xmm10 = candidate 2 */
    
    /* Candidate 3: (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd %xmm4, %xmm11        /* xmm11 = s2 */
    mulsd .const_11(%rip), %xmm11
    movsd %xmm5, %xmm12        /* xmm12 = s3 */
    mulsd .const_7(%rip), %xmm12
    subsd %xmm12, %xmm11
    movsd %xmm6, %xmm12        /* xmm12 = s4 */
    mulsd .const_2(%rip), %xmm12
    addsd %xmm12, %xmm11
    divsd .const_6(%rip), %xmm11 /* xmm11 = candidate 3 */
    
    /* Weights: 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd -24(%rbp), %xmm12    /* xmm12 = c1 */
    mulsd .const_0_3(%rip), %xmm12 /* xmm12 = 0.3*c1 */
    
    movsd -32(%rbp), %xmm13    /* xmm13 = c2 */
    mulsd .const_0_6(%rip), %xmm13 /* xmm13 = 0.6*c2 */
    
    movsd %xmm7, %xmm14        /* xmm14 = c3 */
    mulsd .const_0_1(%rip), %xmm14 /* xmm14 = 0.1*c3 */
    
    /* Sum of weights (same as before) */
    movsd %xmm12, %xmm15
    addsd %xmm13, %xmm15
    addsd %xmm14, %xmm15       /* xmm15 = w1 + w2 + w3 */
    
    /* Weighted sum */
    movsd %xmm8, %xmm1
    mulsd %xmm12, %xmm1        /* xmm1 = 0.3*c1*candidate1 */
    
    movsd %xmm10, %xmm9
    mulsd %xmm13, %xmm9        /* xmm9 = 0.6*c2*candidate2 */
    addsd %xmm9, %xmm1
    
    movsd %xmm11, %xmm9
    mulsd %xmm14, %xmm9        /* xmm9 = 0.1*c3*candidate3 */
    addsd %xmm9, %xmm1
    
    divsd %xmm15, %xmm1        /* xmm1 = left-face value (before mixing) */
    
    /* Mix with cell value and apply oscillation check */
    movsd (%r14, %r9, 8), %xmm9 /* xmm9 = flat[i] */
    
    movsd %xmm0, %xmm10        /* xmm10 = right-face value */
    mulsd %xmm9, %xmm10        /* xmm10 = flat[i] * right */
    
    movsd .const_1(%rip), %xmm11
    subsd %xmm9, %xmm11        /* xmm11 = 1 - flat[i] */
    
    movsd %xmm4, %xmm12        /* xmm12 = s2 (cell value) */
    mulsd %xmm11, %xmm12       /* xmm12 = (1 - flat[i]) * s2 */
    addsd %xmm12, %xmm10       /* xmm10 = mixed right value */
    
    movsd %xmm1, %xmm12        /* xmm12 = left-face value */
    mulsd %xmm9, %xmm12        /* xmm12 = flat[i] * left */
    
    movsd %xmm4, %xmm13        /* xmm13 = s2 (cell value) */
    mulsd %xmm11, %xmm13       /* xmm13 = (1 - flat[i]) * s2 */
    addsd %xmm13, %xmm12       /* xmm12 = mixed left value */
    
    /* Oscillation check: if (right - s2) * (s2 - left) <= 0, set both to s2 */
    movsd %xmm10, %xmm13
    subsd %xmm4, %xmm13        /* xmm13 = right - s2 */
    
    movsd %xmm4, %xmm14
    subsd %xmm12, %xmm14       /* xmm14 = s2 - left */
    
    mulsd %xmm14, %xmm13       /* xmm13 = (right - s2) * (s2 - left) */
    
    xorpd %xmm15, %xmm15
    cmplepd %xmm13, %xmm15     /* xmm15 has -1 if product <= 0 */
    
    /* Use xmm15 to select between s2 and computed values */
    movsd %xmm4, %xmm14        /* xmm14 = s2 */
    
    /* For right face: if product <= 0, use s2, else use xmm10 */
    movsd %xmm10, %xmm13
    /* xmm15 is 0 or all 1s, if all 1s we want s2 */
    blendvpd %xmm15, %xmm14, %xmm13 /* xmm13 = s2 if xmm15 < 0, else xmm10 */
    
    /* For left face: if product <= 0, use s2, else use xmm12 */
    movsd %xmm12, %xmm11
    blendvpd %xmm15, %xmm14, %xmm11 /* xmm11 = s2 if xmm15 < 0, else xmm12 */
    
    /* Store left and right face values in qm and qp */
    /* qm[7*i + variable] and qp[7*i + variable] */
    mov %r9, %rax
    imul $56, %rax             /* rax = 7*i*8 */
    mov %r10, %rcx
    shl $3, %rcx               /* rcx = variable offset * 8 */
    add %rcx, %rax
    
    movsd %xmm11, (%r15, %rax) /* qm[7*i + variable] = left */
    movsd %xmm13, (%rbx, %rax) /* qp[7*i + variable] = right */
    
    /* Move to next variable */
    inc %r10
    jmp .var_loop
    
.next_cell:
    /* Apply density and pressure limits to both faces */
    mov %r9, %rax
    imul $56, %rax             /* rax = 7*i*8 */
    
    /* Load current qm and qp values */
    movsd (%r15, %rax), %xmm0  /* qm[7*i + 0] = density_left */
    movsd (%rbx, %rax), %xmm1  /* qp[7*i + 0] = density_right */
    
    /* Apply minimum density */
    movsd -8(%rbp), %xmm2      /* xmm2 = smalldens */
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    
    movsd %xmm0, (%r15, %rax)  /* qm[7*i + 0] = max(density_left, smalldens) */
    movsd %xmm1, (%rbx, %rax)  /* qp[7*i + 0] = max(density_right, smalldens) */
    
    /* Apply minimum pressure */
    add $32, %rax              /* offset to pressure (variable 4) */
    
    movsd (%r15, %rax), %xmm0  /* qm[7*i + 4] = pressure_left */
    movsd (%rbx, %rax), %xmm1  /* qp[7*i + 4] = pressure_right */
    
    movsd -16(%rbp), %xmm2     /* xmm2 = smallpres */
    maxsd %xmm2, %xmm0
    maxsd %xmm2, %xmm1
    
    movsd %xmm0, (%r15, %rax)  /* qm[7*i + 4] = max(pressure_left, smallpres) */
    movsd %xmm1, (%rbx, %rax)  /* qp[7*i + 4] = max(pressure_right, smallpres) */
    
    /* Move to next cell */
    inc %r9
    jmp .cell_loop
    
.done:
    add $32, %rsp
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
.const_neg1:    .double -1.0
.const_0:       .double 0.0
.const_0_1:     .double 0.1
.const_0_3:     .double 0.3
.const_0_6:     .double 0.6
.const_1:       .double 1.0
.const_1_4:     .double 0.25
.const_2:       .double 2.0
.const_3:       .double 3.0
.const_4:       .double 4.0
.const_5:       .double 5.0
.const_6:       .double 6.0
.const_7:       .double 7.0
.const_11:      .double 11.0
.const_13_12:   .double 1.083333333333
.const_eps:     .double 1e-36
