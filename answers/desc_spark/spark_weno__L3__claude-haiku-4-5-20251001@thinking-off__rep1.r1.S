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
     * Local variables stored relative to rbp
     */
    sub $160, %rsp
    
    /* Save small values */
    movsd %xmm0, -8(%rbp)      /* smalldens at -8(%rbp) */
    movsd %xmm1, -16(%rbp)     /* smallpres at -16(%rbp) */
    
    /* n, q, flat, qm, qp in rdi, rsi, rdx, rcx, r8 respectively */
    /* r9 will be loop counter for cell i */
    
    xor %r9, %r9               /* i = 0 */
    
.cell_loop:
    cmp %rdi, %r9              /* if i >= n, exit loop */
    jge .done_all
    
    /* Process each of 7 variables */
    xor %r10, %r10             /* v = 0 (variable index) */
    
.var_loop:
    cmp $7, %r10
    jge .next_cell
    
    /* Load 5 stencil values s0, s1, s2, s3, s4 for variable v */
    /* Cell j has base at q[7*(j+2)], so cell (i-2+k) is at q[7*(i+k)] */
    
    /* s0: cell i-2 */
    mov %r9, %rax
    lea (%rax, %rax, 2), %rax  /* rax = 3*i */
    lea (%rsi, %rax, 8), %r11  /* r11 = q + 24*i */
    movsd (%r11, %r10, 8), %xmm2  /* s0 in xmm2 */
    
    /* s1: cell i-1 */
    mov %r9, %rax
    add $1, %rax
    lea (%rax, %rax, 2), %rax  /* rax = 3*(i+1) */
    lea (%rsi, %rax, 8), %r11
    movsd (%r11, %r10, 8), %xmm3  /* s1 in xmm3 */
    
    /* s2: cell i */
    mov %r9, %rax
    add $2, %rax
    lea (%rax, %rax, 2), %rax  /* rax = 3*(i+2) */
    lea (%rsi, %rax, 8), %r11
    movsd (%r11, %r10, 8), %xmm4  /* s2 in xmm4 */
    
    /* s3: cell i+1 */
    mov %r9, %rax
    add $3, %rax
    lea (%rax, %rax, 2), %rax  /* rax = 3*(i+3) */
    lea (%rsi, %rax, 8), %r11
    movsd (%r11, %r10, 8), %xmm5  /* s3 in xmm5 */
    
    /* s4: cell i+2 */
    mov %r9, %rax
    add $4, %rax
    lea (%rax, %rax, 2), %rax  /* rax = 3*(i+4) */
    lea (%rsi, %rax, 8), %r11
    movsd (%r11, %r10, 8), %xmm6  /* s4 in xmm6 */
    
    /* Compute smoothness measures b1, b2, b3 */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    
    /* First term of b1: s0 - 2*s1 + s2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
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
    
    /* Take absolute value by XORing with sign bit if negative */
    movsd %xmm7, %xmm8
    pxor %xmm9, %xmm9
    comisd %xmm9, %xmm8
    jae .tau_positive          /* jump if b1-b3 >= 0 */
    movsd .sign_mask(%rip), %xmm9
    pxor %xmm9, %xmm7          /* flip sign bit */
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
    
    /* Right face candidates and weights */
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
    movsd %xmm7, -80(%rbp)      /* cand1_right */
    
    /* candidate2 = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm7
    movsd .sign_mask(%rip), %xmm8
    pxor %xmm8, %xmm7           /* negate s1 */
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -88(%rbp)      /* cand2_right */
    
    /* candidate3 = (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    movsd .sign_mask(%rip), %xmm9
    pxor %xmm9, %xmm8           /* negate s4 */
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -96(%rbp)      /* cand3_right */
    
    /* Left face candidates */
    /* candidate1 = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm7
    movsd .sign_mask(%rip), %xmm8
    pxor %xmm8, %xmm7           /* negate s0 */
    movsd %xmm3, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -104(%rbp)     /* cand1_left */
    
    /* candidate2 = (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm3, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    movsd .sign_mask(%rip), %xmm9
    pxor %xmm9, %xmm8           /* negate s3 */
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -112(%rbp)     /* cand2_left */
    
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
    movsd %xmm7, -120(%rbp)     /* cand3_left */
    
    /* Compute right face value with weights 0.1*c1, 0.6*c2, 0.3*c3 */
    movsd -56(%rbp), %xmm7      /* c1 */
    mulsd .const_0_1(%rip), %xmm7
    movsd -80(%rbp), %xmm8      /* cand1_right */
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7      /* c2 */
    mulsd .const_0_6(%rip), %xmm7
    movsd -88(%rbp), %xmm9      /* cand2_right */
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7      /* c3 */
    mulsd .const_0_3(%rip), %xmm7
    movsd -96(%rbp), %xmm9      /* cand3_right */
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Normalize by sum of weights */
    movsd -56(%rbp), %xmm7      /* c1 */
    mulsd .const_0_1(%rip), %xmm7
    movsd -64(%rbp), %xmm9      /* c2 */
    mulsd .const_0_6(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9      /* c3 */
    mulsd .const_0_3(%rip), %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -128(%rbp)     /* right_face before mix */
    
    /* Compute left face value with weights 0.3*c1, 0.6*c2, 0.1*c3 */
    movsd -56(%rbp), %xmm7      /* c1 */
    mulsd .const_0_3(%rip), %xmm7
    movsd -104(%rbp), %xmm8     /* cand1_left */
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7      /* c2 */
    mulsd .const_0_6(%rip), %xmm7
    movsd -112(%rbp), %xmm9     /* cand2_left */
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7      /* c3 */
    mulsd .const_0_1(%rip), %xmm7
    movsd -120(%rbp), %xmm9     /* cand3_left */
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Normalize by sum of weights */
    movsd -56(%rbp), %xmm7      /* c1 */
    mulsd .const_0_3(%rip), %xmm7
    movsd -64(%rbp), %xmm9      /* c2 */
    mulsd .const_0_6(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9      /* c3 */
    mulsd .const_0_1(%rip), %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -136(%rbp)     /* left_face before mix */
    
    /* Mix with cell value: face = flat[i] * face + (1 - flat[i]) * s2 */
    movsd (%rdx, %r9, 8), %xmm7 /* flat[i] */
    
    /* Right face */
    movsd -128(%rbp), %xmm8     /* right_face */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd .const_1(%rip), %xmm10
    subsd %xmm7, %xmm10
    mulsd %xmm4, %xmm10         /* s2 */
    addsd %xmm10, %xmm9
    movsd %xmm9, -128(%rbp)     /* right_face after mix */
    
    /* Left face */
    movsd -136(%rbp), %xmm8     /* left_face */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd .const_1(%rip), %xmm10
    subsd %xmm7, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -136(%rbp)     /* left_face after mix */
    
    /* Check if (right - s2) * (s2 - left) <= 0 */
    movsd -128(%rbp), %xmm7     /* right */
    subsd %xmm4, %xmm7          /* right - s2 */
    movsd %xmm4, %xmm8          /* s2 */
    movsd -136(%rbp), %xmm9     /* left */
    subsd %xmm9, %xmm8          /* s2 - left */
    
    mulsd %xmm8, %xmm7          /* (right - s2) * (s2 - left) */
    
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jge .faces_ok               /* if 0 <= product, keep faces */
    
    /* Product is negative, set both faces to s2 */
    movsd %xmm4, -128(%rbp)     /* right = s2 */
    movsd %xmm4, -136(%rbp)     /* left = s2 */
    
.faces_ok:
    /* Store qm and qp values for this variable */
    mov %r9, %rax
    lea (%rax, %rax, 2), %rax
    lea (%rcx, %rax, 8), %rax
    movsd -136(%rbp), %xmm7     /* left face */
    movsd %xmm7, (%rax, %r10, 8)  /* qm[7*i+v] */
    
    lea (%r8, %rax, 8), %rax    /* switch to qp base */
    movsd -128(%rbp), %xmm7     /* right face */
    movsd %xmm7, (%rax, %r10, 8)  /* qp[7*i+v] */
    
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
    add $160, %rsp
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
.sign_mask:
    .quad 0x8000000000000000
