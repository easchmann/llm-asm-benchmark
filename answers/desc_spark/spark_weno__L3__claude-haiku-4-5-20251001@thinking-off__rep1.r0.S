/* spark_weno: WENO-Z reconstruction for primitive variables
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 * Arguments (System V AMD64 ABI):
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Stack layout for local storage (aligned to 16 bytes):
     * - smalldens, smallpres (xmm registers spilled if needed)
     * - temporary storage for computations
     */
    sub $128, %rsp
    
    /* Save small values */
    movsd %xmm0, -8(%rbp)      /* smalldens at -8(%rbp) */
    movsd %xmm1, -16(%rbp)     /* smallpres at -16(%rbp) */
    
    /* n, q, flat, qm, qp in rdi, rsi, rdx, rcx, r8 respectively */
    /* r9 will be loop counter for cell i */
    /* r10 will hold base pointer for current cell in q array */
    
    xor %r9, %r9               /* i = 0 */
    
.cell_loop:
    cmp %rdi, %r9              /* if i >= n, exit loop */
    jge .done_all
    
    /* For cell i, we need cells i-2, i-1, i, i+1, i+2 in q
     * These correspond to q indices -2+i, -1+i, i, i+1, i+2
     * With the layout: cell index j has base at q[7*(j+2)]
     * So cell (i-2) is at q[7*i], cell (i-1) at q[7*(i+1)], etc.
     */
    
    /* Process each of 7 variables */
    xor %r10, %r10             /* v = 0 (variable index) */
    
.var_loop:
    cmp $7, %r10
    jge .next_cell
    
    /* Load 5 stencil values s0, s1, s2, s3, s4 for variable v */
    /* s_j corresponds to cell i-2+j */
    
    /* s0: cell i-2 */
    mov %r9, %rax
    sub $2, %rax
    add $2, %rax               /* rax = i (adjusted for guard cells) */
    lea (%rax, %rax, 2), %rax  /* rax = 3*i */
    lea (%rsi, %rax, 8), %r11
    lea (%r11, %r10, 8), %r11  /* pointer to s0 */
    movsd (%r11), %xmm2        /* s0 in xmm2 */
    
    /* s1: cell i-1 */
    mov %r9, %rax
    sub $1, %rax
    add $2, %rax
    lea (%rax, %rax, 2), %rax
    lea (%rsi, %rax, 8), %r11
    lea (%r11, %r10, 8), %r11
    movsd (%r11), %xmm3        /* s1 in xmm3 */
    
    /* s2: cell i */
    mov %r9, %rax
    add $2, %rax
    lea (%rax, %rax, 2), %rax
    lea (%rsi, %rax, 8), %r11
    lea (%r11, %r10, 8), %r11
    movsd (%r11), %xmm4        /* s2 in xmm4 */
    
    /* s3: cell i+1 */
    mov %r9, %rax
    add $1, %rax
    add $2, %rax
    lea (%rax, %rax, 2), %rax
    lea (%rsi, %rax, 8), %r11
    lea (%r11, %r10, 8), %r11
    movsd (%r11), %xmm5        /* s3 in xmm5 */
    
    /* s4: cell i+2 */
    mov %r9, %rax
    add $2, %rax
    add $2, %rax
    lea (%rax, %rax, 2), %rax
    lea (%rsi, %rax, 8), %r11
    lea (%r11, %r10, 8), %r11
    movsd (%r11), %xmm6        /* s4 in xmm6 */
    
    /* Compute smoothness measures b1, b2, b3 */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    
    /* First term of b1: s0 - 2*s1 + s2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    movsd %xmm1, %xmm9         /* reuse xmm1 temp (not smallpres directly) */
    
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7         /* xmm7 = s0 - 2*s1 */
    addsd %xmm4, %xmm7         /* xmm7 = s0 - 2*s1 + s2 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8         /* xmm8 = (s0 - 2*s1 + s2)^2 */
    mulsd .const_13_12(%rip), %xmm8
    
    /* Second term of b1: s0 - 4*s1 + 3*s2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    mulsd .const_4(%rip), %xmm9
    subsd %xmm9, %xmm7         /* xmm7 = s0 - 4*s1 */
    movsd %xmm4, %xmm9
    mulsd .const_3(%rip), %xmm9
    addsd %xmm9, %xmm7         /* xmm7 = s0 - 4*s1 + 3*s2 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9         /* xmm9 = (s0 - 4*s1 + 3*s2)^2 */
    mulsd .const_1_4(%rip), %xmm9
    
    addsd %xmm9, %xmm8         /* xmm8 = b1 */
    movsd %xmm8, -24(%rbp)     /* save b1 */
    
    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    
    /* First term of b2 */
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7         /* xmm7 = s1 - 2*s2 */
    addsd %xmm5, %xmm7         /* xmm7 = s1 - 2*s2 + s3 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .const_13_12(%rip), %xmm8
    
    /* Second term of b2 */
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7         /* xmm7 = s1 - s3 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .const_1_4(%rip), %xmm9
    
    addsd %xmm9, %xmm8         /* xmm8 = b2 */
    movsd %xmm8, -32(%rbp)     /* save b2 */
    
    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    
    /* First term of b3 */
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7         /* xmm7 = s2 - 2*s3 */
    addsd %xmm6, %xmm7         /* xmm7 = s2 - 2*s3 + s4 */
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .const_13_12(%rip), %xmm8
    
    /* Second term of b3 */
    movsd %xmm4, %xmm7
    mulsd .const_3(%rip), %xmm7 /* xmm7 = 3*s2 */
    movsd %xmm5, %xmm9
    mulsd .const_4(%rip), %xmm9
    subsd %xmm9, %xmm7         /* xmm7 = 3*s2 - 4*s3 */
    addsd %xmm6, %xmm7         /* xmm7 = 3*s2 - 4*s3 + s4 */
    
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .const_1_4(%rip), %xmm9
    
    addsd %xmm9, %xmm8         /* xmm8 = b3 */
    movsd %xmm8, -40(%rbp)     /* save b3 */
    
    /* Compute tau = |b1 - b3| */
    movsd -24(%rbp), %xmm7     /* b1 */
    movsd -40(%rbp), %xmm8     /* b3 */
    subsd %xmm8, %xmm7         /* xmm7 = b1 - b3 */
    
    /* Take absolute value */
    movsd %xmm7, %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm8, %xmm9         /* compare 0 with b1-b3 */
    jle .tau_positive
    negsd %xmm7                 /* negate if negative */
.tau_positive:
    movsd %xmm7, -48(%rbp)     /* save tau */
    
    /* Compute weights c_k = 1 + tau / (b_k + 1e-36) for k=1,2,3 */
    movsd .const_1e_36(%rip), %xmm7
    
    /* c1 = 1 + tau / (b1 + 1e-36) */
    movsd -24(%rbp), %xmm8
    addsd %xmm7, %xmm8          /* xmm8 = b1 + 1e-36 */
    movsd -48(%rbp), %xmm9      /* tau */
    divsd %xmm8, %xmm9
    movsd .const_1(%rip), %xmm8
    addsd %xmm9, %xmm8          /* xmm8 = c1 */
    movsd %xmm8, -56(%rbp)      /* save c1 */
    
    /* c2 = 1 + tau / (b2 + 1e-36) */
    movsd -32(%rbp), %xmm8
    addsd %xmm7, %xmm8
    movsd -48(%rbp), %xmm9
    divsd %xmm8, %xmm9
    movsd .const_1(%rip), %xmm8
    addsd %xmm9, %xmm8
    movsd %xmm8, -64(%rbp)      /* save c2 */
    
    /* c3 = 1 + tau / (b3 + 1e-36) */
    movsd -40(%rbp), %xmm8
    addsd %xmm7, %xmm8
    movsd -48(%rbp), %xmm9
    divsd %xmm8, %xmm9
    movsd .const_1(%rip), %xmm8
    addsd %xmm9, %xmm8
    movsd %xmm8, -72(%rbp)      /* save c3 */
    
    /* Compute right-face value candidate weights: 0.1*c1, 0.6*c2, 0.3*c3 */
    movsd -56(%rbp), %xmm8
    mulsd .const_0_1(%rip), %xmm8
    movsd %xmm8, -80(%rbp)      /* w1_right = 0.1*c1 */
    
    movsd -64(%rbp), %xmm8
    mulsd .const_0_6(%rip), %xmm8
    movsd %xmm8, -88(%rbp)      /* w2_right = 0.6*c2 */
    
    movsd -72(%rbp), %xmm8
    mulsd .const_0_3(%rip), %xmm8
    movsd %xmm8, -96(%rbp)      /* w3_right = 0.3*c3 */
    
    /* Sum of weights */
    movsd -80(%rbp), %xmm8
    addsd -88(%rbp), %xmm8
    addsd -96(%rbp), %xmm8
    movsd %xmm8, -104(%rbp)     /* weight_sum_right */
    
    /* Right face candidates */
    /* candidate1 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm2, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_11(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -112(%rbp)     /* cand1_right */
    
    /* candidate2 = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm7
    negsd %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -120(%rbp)     /* cand2_right */
    
    /* candidate3 = (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm6, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -128(%rbp)     /* cand3_right */
    
    /* Compute left-face value candidate weights: 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd -56(%rbp), %xmm8
    mulsd .const_0_3(%rip), %xmm8
    movsd %xmm8, -80(%rbp)      /* w1_left = 0.3*c1 */
    
    /* w2_left = 0.6*c2 (same as right) */
    
    movsd -72(%rbp), %xmm8
    mulsd .const_0_1(%rip), %xmm8
    movsd %xmm8, -96(%rbp)      /* w3_left = 0.1*c3 */
    
    /* Sum of weights for left */
    movsd -80(%rbp), %xmm8
    addsd -88(%rbp), %xmm8
    addsd -96(%rbp), %xmm8
    movsd %xmm8, -104(%rbp)     /* weight_sum_left (overwrite) */
    
    /* Left face candidates */
    /* candidate1 = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm7
    negsd %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -112(%rbp)     /* cand1_left (overwrite) */
    
    /* candidate2 = (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm3, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm5, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -120(%rbp)     /* cand2_left (overwrite) */
    
    /* candidate3 = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .const_11(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -128(%rbp)     /* cand3_left (overwrite) */
    
    /* Recompute right face value with proper weights */
    movsd -80(%rbp), %xmm7      /* w1_right = 0.3*c1 for left (need to recalculate) */
    movsd -56(%rbp), %xmm8
    mulsd .const_0_1(%rip), %xmm8
    
    movsd -112(%rbp), %xmm7     /* cand1_right */
    mulsd %xmm8, %xmm7
    movsd -88(%rbp), %xmm9      /* w2_right */
    movsd -120(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    movsd -96(%rbp), %xmm9
    movsd -128(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    
    movsd -104(%rbp), %xmm9
    divsd %xmm9, %xmm7
    movsd %xmm7, -56(%rbp)      /* right_face value (save temporarily) */
    
    /* Compute left face value */
    movsd -56(%rbp), %xmm8      /* c1 */
    mulsd .const_0_3(%rip), %xmm8
    movsd -112(%rbp), %xmm7
    mulsd %xmm8, %xmm7
    
    movsd -88(%rbp), %xmm9      /* w2_left = 0.6*c2 */
    movsd -120(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    
    movsd -72(%rbp), %xmm9      /* c3 */
    mulsd .const_0_1(%rip), %xmm9
    movsd -128(%rbp), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    
    movsd -104(%rbp), %xmm9
    divsd %xmm9, %xmm7
    movsd %xmm7, -64(%rbp)      /* left_face value (save temporarily) */
    
    /* Mix with cell value: face = flat[i] * face + (1 - flat[i]) * s2 */
    movsd (%rdx, %r9, 8), %xmm8 /* flat[i] */
    
    /* Right face */
    movsd -56(%rbp), %xmm7      /* right_face */
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9
    movsd .const_1(%rip), %xmm10
    subsd %xmm8, %xmm10
    mulsd %xmm4, %xmm10         /* s2 */
    addsd %xmm10, %xmm9
    movsd %xmm9, -56(%rbp)      /* right_face after mix */
    
    /* Left face */
    movsd -64(%rbp), %xmm7      /* left_face */
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9
    movsd .const_1(%rip), %xmm10
    subsd %xmm8, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -64(%rbp)      /* left_face after mix */
    
    /* Check if (right - s2) * (s2 - left) <= 0 */
    movsd -56(%rbp), %xmm7      /* right */
    subsd %xmm4, %xmm7          /* right - s2 */
    movsd %xmm4, %xmm8          /* s2 */
    movsd -64(%rbp), %xmm9      /* left */
    subsd %xmm9, %xmm8          /* s2 - left */
    
    mulsd %xmm8, %xmm7          /* (right - s2) * (s2 - left) */
    
    xorpd %xmm8, %xmm8
    comisd %xmm7, %xmm8
    jge .keep_faces             /* if 0 >= product, continue */
    
    /* Product is positive (both faces maintain s2) - no change needed */
    
.keep_faces:
    comisd %xmm8, %xmm7
    jl .use_s2                  /* if product < 0, use s2 */
    
    /* Product is >= 0, keep computed faces */
    jmp .faces_done
    
.use_s2:
    movsd %xmm4, -56(%rbp)      /* right = s2 */
    movsd %xmm4, -64(%rbp)      /* left = s2 */
    
.faces_done:
    /* Store qm and qp values for this variable */
    mov %r9, %rax
    lea (%rax, %rax, 2), %rax
    lea (%rcx, %rax, 8), %rax
    lea (%rax, %r10, 8), %rax
    
    movsd -64(%rbp), %xmm7      /* left face */
    movsd %xmm7, (%rax)         /* qm[7*i+v] */
    
    mov %r9, %rax
    lea (%rax, %rax, 2), %rax
    lea (%r8, %rax, 8), %rax
    lea (%rax, %r10, 8), %rax
    
    movsd -56(%rbp), %xmm7      /* right face */
    movsd %xmm7, (%rax)         /* qp[7*i+v] */
    
    /* Next variable */
    inc %r10
    jmp .var_loop
    
.next_cell:
    /* Post-process: raise density and pressure to minimums */
    movsd -8(%rbp), %xmm7       /* smalldens */
    movsd -16(%rbp), %xmm8      /* smallpres */
    
    /* Process qm */
    mov %r9, %rax
    lea (%rax, %rax, 2), %rax
    lea (%rcx, %rax, 8), %rax
    
    movsd (%rax), %xmm9         /* density */
    comisd %xmm7, %xmm9
    jge .qm_dens_ok
    movsd %xmm7, (%rax)
.qm_dens_ok:
    
    movsd 32(%rax), %xmm9       /* pressure at offset 4*8 = 32 */
    comisd %xmm8, %xmm9
    jge .qm_pres_ok
    movsd %xmm8, 32(%rax)
.qm_pres_ok:
    
    /* Process qp */
    mov %r9, %rax
    lea (%rax, %rax, 2), %rax
    lea (%r8, %rax, 8), %rax
    
    movsd (%rax), %xmm9
    comisd %xmm7, %xmm9
    jge .qp_dens_ok
    movsd %xmm7, (%rax)
.qp_dens_ok:
    
    movsd 32(%rax), %xmm9
    comisd %xmm8, %xmm9
    jge .qp_pres_ok
    movsd %xmm8, 32(%rax)
.qp_pres_ok:
    
    inc %r9
    jmp .cell_loop
    
.done_all:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* Constants */
.const_1:
    .double 1.0
.const_2:
    .double 2.0
.const_3:
    .double 3.0
.const_4:
    .double 4.0
.const_5:
    .double 5.0
.const_6:
    .double 6.0
.const_7:
    .double 7.0
.const_11:
    .double 11.0
.const_13_12:
    .double 1.083333333333333
.const_1_4:
    .double 0.25
.const_0_1:
    .double 0.1
.const_0_3:
    .double 0.3
.const_0_6:
    .double 0.6
.const_1e_36:
    .double 1.0e-36
