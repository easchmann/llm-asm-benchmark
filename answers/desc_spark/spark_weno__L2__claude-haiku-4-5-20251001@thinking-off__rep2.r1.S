.globl spark_weno
.text

/*
 * spark_weno x86-64 assembly implementation
 * Calling convention: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
 */

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp
    
    /* Arguments:
       rdi = n
       rsi = q (pointer)
       rdx = flat (pointer)
       xmm0 = smalldens
       xmm1 = smallpres
       rcx = qm (pointer)
       r8 = qp (pointer)
    */
    
    movq %rdi, %r12              /* r12 = n */
    movq %rsi, %r13              /* r13 = q */
    movq %rdx, %r14              /* r14 = flat */
    movsd %xmm0, -16(%rbp)       /* save smalldens */
    movsd %xmm1, -24(%rbp)       /* save smallpres */
    movq %rcx, %r15              /* r15 = qm */
    movq %r8, %rbx               /* rbx = qp */
    
    xorq %r9, %r9                /* r9 = cell index i */
    
.loop_cells:
    cmpq %r12, %r9
    jge .done
    
    /* For cell i, process 7 variables */
    xorq %r10, %r10              /* r10 = variable index v */
    
.loop_vars:
    cmpq $7, %r10
    jge .next_cell
    
    /* Compute indices for q access: q[7*(i+2)+v] */
    movq %r9, %rax
    addq $2, %rax
    imulq $7, %rax
    addq %r10, %rax
    
    /* Load cell values q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
    movsd -56(%r13,%rax,8), %xmm7   /* q_{i-2} */
    movsd -49(%r13,%rax,8), %xmm8   /* q_{i-1} */
    movsd -42(%r13,%rax,8), %xmm9   /* q_i */
    movsd -35(%r13,%rax,8), %xmm10  /* q_{i+1} */
    movsd -28(%r13,%rax,8), %xmm11  /* q_{i+2} */
    
    /* Compute P candidates for right face */
    /* P1 = (1/3) q_{i-2} - (7/6) q_{i-1} + (11/6) q_i */
    movsd const_1_3(%rip), %xmm2
    movsd const_7_6(%rip), %xmm3
    movsd const_11_6(%rip), %xmm4
    
    movsd %xmm7, %xmm12
    mulsd %xmm2, %xmm12         /* (1/3) q_{i-2} */
    movsd %xmm8, %xmm13
    mulsd %xmm3, %xmm13         /* (7/6) q_{i-1} */
    subsd %xmm13, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm4, %xmm13         /* (11/6) q_i */
    addsd %xmm13, %xmm12        /* P1 */
    
    /* P2 = -(1/6) q_{i-1} + (5/6) q_i + (1/3) q_{i+1} */
    movsd const_1_6(%rip), %xmm6
    movsd const_5_6(%rip), %xmm5
    
    movsd %xmm8, %xmm13
    mulsd %xmm6, %xmm13         /* (1/6) q_{i-1} */
    movsd %xmm9, %xmm14
    mulsd %xmm5, %xmm14         /* (5/6) q_i */
    movsd %xmm10, %xmm15
    mulsd %xmm2, %xmm15         /* (1/3) q_{i+1} */
    addsd %xmm15, %xmm14
    subsd %xmm13, %xmm14        /* P2 */
    
    /* P3 = (1/3) q_i + (5/6) q_{i+1} - (1/6) q_{i+2} */
    movsd %xmm9, %xmm13
    mulsd %xmm2, %xmm13         /* (1/3) q_i */
    movsd %xmm10, %xmm15
    mulsd %xmm5, %xmm15         /* (5/6) q_{i+1} */
    addsd %xmm15, %xmm13
    movsd %xmm11, %xmm15
    mulsd %xmm6, %xmm15         /* (1/6) q_{i+2} */
    subsd %xmm15, %xmm13        /* P3 */
    
    /* Save P candidates */
    movsd %xmm12, -32(%rbp)     /* P1 */
    movsd %xmm14, -40(%rbp)     /* P2 */
    movsd %xmm13, -48(%rbp)     /* P3 */
    
    /* Compute M candidates for left face */
    /* M1 = -(1/6) q_{i-2} + (5/6) q_{i-1} + (1/3) q_i */
    movsd %xmm7, %xmm12
    mulsd %xmm6, %xmm12         /* (1/6) q_{i-2} */
    movsd %xmm8, %xmm13
    mulsd %xmm5, %xmm13         /* (5/6) q_{i-1} */
    movsd %xmm9, %xmm14
    mulsd %xmm2, %xmm14         /* (1/3) q_i */
    addsd %xmm14, %xmm13
    subsd %xmm12, %xmm13        /* M1 */
    
    /* M2 = (1/3) q_{i-1} + (5/6) q_i - (1/6) q_{i+1} */
    movsd %xmm8, %xmm12
    mulsd %xmm2, %xmm12         /* (1/3) q_{i-1} */
    movsd %xmm9, %xmm14
    mulsd %xmm5, %xmm14         /* (5/6) q_i */
    addsd %xmm14, %xmm12
    movsd %xmm10, %xmm14
    mulsd %xmm6, %xmm14         /* (1/6) q_{i+1} */
    subsd %xmm14, %xmm12        /* M2 */
    
    /* M3 = (11/6) q_i - (7/6) q_{i+1} + (1/3) q_{i+2} */
    movsd %xmm9, %xmm14
    mulsd %xmm4, %xmm14         /* (11/6) q_i */
    movsd %xmm10, %xmm15
    mulsd %xmm3, %xmm15         /* (7/6) q_{i+1} */
    subsd %xmm15, %xmm14
    movsd %xmm11, %xmm15
    mulsd %xmm2, %xmm15         /* (1/3) q_{i+2} */
    addsd %xmm15, %xmm14        /* M3 */
    
    /* Save M candidates */
    movsd %xmm13, -56(%rbp)     /* M1 */
    movsd %xmm12, -64(%rbp)     /* M2 */
    movsd %xmm14, -72(%rbp)     /* M3 */
    
    /* Compute smoothness indicators */
    /* beta1 = 13/12 (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4 q_{i-1} + 3 q_i)^2 */
    movsd const_2(%rip), %xmm1
    movsd %xmm7, %xmm12
    movsd %xmm8, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm12
    addsd %xmm9, %xmm12         /* q_{i-2} - 2 q_{i-1} + q_i */
    movsd %xmm12, %xmm13
    mulsd %xmm13, %xmm13        /* squared */
    movsd const_13_12(%rip), %xmm0
    mulsd %xmm0, %xmm13
    
    movsd %xmm7, %xmm12
    movsd const_4(%rip), %xmm1
    movsd %xmm8, %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm12
    movsd const_3(%rip), %xmm1
    movsd %xmm9, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm14, %xmm12        /* q_{i-2} - 4 q_{i-1} + 3 q_i */
    movsd %xmm12, %xmm14
    mulsd %xmm14, %xmm14        /* squared */
    movsd const_1_4(%rip), %xmm1
    mulsd %xmm1, %xmm14
    addsd %xmm14, %xmm13        /* beta1 */
    movsd %xmm13, -80(%rbp)
    
    /* beta2 = 13/12 (q_{i-1} - 2 q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2 */
    movsd const_2(%rip), %xmm1
    movsd %xmm8, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm1, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm10, %xmm12        /* q_{i-1} - 2 q_i + q_{i+1} */
    movsd %xmm12, %xmm13
    mulsd %xmm13, %xmm13        /* squared */
    movsd const_13_12(%rip), %xmm0
    mulsd %xmm0, %xmm13
    
    movsd %xmm8, %xmm12
    subsd %xmm10, %xmm12        /* q_{i-1} - q_{i+1} */
    movsd %xmm12, %xmm14
    mulsd %xmm14, %xmm14        /* squared */
    movsd const_1_4(%rip), %xmm1
    mulsd %xmm1, %xmm14
    addsd %xmm14, %xmm13        /* beta2 */
    movsd %xmm13, -88(%rbp)
    
    /* beta3 = 13/12 (q_i - 2 q_{i+1} + q_{i+2})^2 + 1/4 (3 q_i - 4 q_{i+1} + q_{i+2})^2 */
    movsd const_2(%rip), %xmm1
    movsd %xmm9, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm1, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm11, %xmm12        /* q_i - 2 q_{i+1} + q_{i+2} */
    movsd %xmm12, %xmm13
    mulsd %xmm13, %xmm13        /* squared */
    movsd const_13_12(%rip), %xmm0
    mulsd %xmm0, %xmm13
    
    movsd const_3(%rip), %xmm1
    movsd %xmm9, %xmm12
    mulsd %xmm1, %xmm12
    movsd const_4(%rip), %xmm1
    movsd %xmm10, %xmm14
    mulsd %xmm1, %xmm14
    subsd %xmm14, %xmm12
    addsd %xmm11, %xmm12        /* 3 q_i - 4 q_{i+1} + q_{i+2} */
    movsd %xmm12, %xmm14
    mulsd %xmm14, %xmm14        /* squared */
    movsd const_1_4(%rip), %xmm1
    mulsd %xmm1, %xmm14
    addsd %xmm14, %xmm13        /* beta3 */
    movsd %xmm13, -96(%rbp)
    
    /* Compute tau5 = |beta1 - beta3| */
    movsd -80(%rbp), %xmm12     /* beta1 */
    movsd -96(%rbp), %xmm13     /* beta3 */
    subsd %xmm13, %xmm12
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm12
    jge .tau5_pos
    movsd const_neg_mask(%rip), %xmm13
    xorpd %xmm13, %xmm12
.tau5_pos:
    movsd %xmm12, -104(%rbp)    /* tau5 */
    
    /* Compute weights for right face (P): gamma+ = (0.1, 0.6, 0.3) */
    movsd const_eps(%rip), %xmm0
    movsd const_0_1(%rip), %xmm1
    
    movsd -80(%rbp), %xmm12     /* beta1 */
    addsd %xmm0, %xmm12
    movsd -104(%rbp), %xmm13    /* tau5 */
    movsd %xmm13, %xmm14
    divsd %xmm12, %xmm14        /* tau5 / (beta1 + eps) */
    movsd const_1(%rip), %xmm12
    addsd %xmm14, %xmm12        /* 1 + tau5/(beta1+eps) */
    mulsd %xmm1, %xmm12         /* gamma+ * (1 + tau5/(beta1+eps)) */
    movsd %xmm12, -112(%rbp)    /* alpha+_1 */
    
    movsd const_0_6(%rip), %xmm1
    movsd const_eps(%rip), %xmm0
    movsd -88(%rbp), %xmm12     /* beta2 */
    addsd %xmm0, %xmm12
    movsd -104(%rbp), %xmm14    /* tau5 */
    movsd %xmm14, %xmm15
    divsd %xmm12, %xmm15        /* tau5 / (beta2 + eps) */
    movsd const_1(%rip), %xmm12
    addsd %xmm15, %xmm12        /* 1 + tau5/(beta2+eps) */
    mulsd %xmm1, %xmm12         /* gamma+ * (1 + tau5/(beta2+eps)) */
    movsd %xmm12, -120(%rbp)    /* alpha+_2 */
    
    /* Compute alpha+_3 and sum for right face */
    movsd const_0_3(%rip), %xmm1
    movsd const_eps(%rip), %xmm0
    movsd -96(%rbp), %xmm14     /* beta3 */
    addsd %xmm0, %xmm14
    movsd -104(%rbp), %xmm15    /* tau5 */
    movsd %xmm15, %xmm2
    divsd %xmm14, %xmm2         /* tau5 / (beta3 + eps) */
    movsd const_1(%rip), %xmm14
    addsd %xmm2, %xmm14         /* 1 + tau5/(beta3+eps) */
    mulsd %xmm1, %xmm14         /* gamma+ * alpha+_3 */
    movsd %xmm14, -124(%rbp)    /* alpha+_3 */
    
    movsd -112(%rbp), %xmm12
    movsd -120(%rbp), %xmm13
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12        /* sum of alphas+ */
    movsd %xmm12, -108(%rbp)    /* save sum for right face */
    
    /* Compute u+ */
    movsd -32(%rbp), %xmm12     /* P1 */
    movsd -112(%rbp), %xmm13
    mulsd %xmm13, %xmm12        /* P1 * alpha+_1 */
    movsd -40(%rbp), %xmm13     /* P2 */
    movsd -120(%rbp), %xmm14
    mulsd %xmm14, %xmm13        /* P2 * alpha+_2 */
    addsd %xmm13, %xmm12
    movsd -48(%rbp), %xmm13     /* P3 */
    movsd -124(%rbp), %xmm14
    mulsd %xmm14, %xmm13        /* P3 * alpha+_3 */
    addsd %xmm13, %xmm12
    movsd -108(%rbp), %xmm14    /* sum alpha+ */
    divsd %xmm14, %xmm12        /* weighted sum / total alpha */
    
    movsd (%r14,%r9,8), %xmm13  /* flat[i] */
    movsd const_1(%rip), %xmm14
    subsd %xmm13, %xmm14        /* 1 - f */
    movsd %xmm9, %xmm15
    mulsd %xmm14, %xmm15        /* (1-f) q_i */
    mulsd %xmm13, %xmm12        /* f * weighted_sum */
    addsd %xmm15, %xmm12        /* u+ = f*sum + (1-f)*q_i */
    movsd %xmm12, -128(%rbp)    /* save u+ */
    
    /* Compute weights for left face (M): gamma- = (0.3, 0.6, 0.1) */
    movsd const_eps(%rip), %xmm0
    movsd const_0_3(%rip), %xmm1
    
    movsd -80(%rbp), %xmm12     /* beta1 */
    addsd %xmm0, %xmm12
    movsd -104(%rbp), %xmm13    /* tau5 */
    movsd %xmm13, %xmm14
    divsd %xmm12, %xmm14        /* tau5 / (beta1 + eps) */
    movsd const_1(%rip), %xmm12
    addsd %xmm14, %xmm12        /* 1 + tau5/(beta1+eps) */
    mulsd %xmm1, %xmm12         /* gamma- * (1 + tau5/(beta1+eps)) */
    movsd %xmm12, -112(%rbp)    /* alpha-_1 */
    
    movsd const_0_6(%rip), %xmm1
    movsd const_eps(%rip), %xmm0
    movsd -88(%rbp), %xmm12     /* beta2 */
    addsd %xmm0, %xmm12
    movsd -104(%rbp), %xmm14    /* tau5 */
    movsd %xmm14, %xmm15
    divsd %xmm12, %xmm15        /* tau5 / (beta2 + eps) */
    movsd const_1(%rip), %xmm12
    addsd %xmm15, %xmm12        /* 1 + tau5/(beta2+eps) */
    mulsd %xmm1, %xmm12         /* gamma- * (1 + tau5/(beta2+eps)) */
    movsd %xmm12, -120(%rbp)    /* alpha-_2 */
    
    /* Compute alpha-_3 and sum for left face */
    movsd const_0_1(%rip), %xmm1
    movsd const_eps(%rip), %xmm0
    movsd -96(%rbp), %xmm14     /* beta3 */
    addsd %xmm0, %xmm14
    movsd -104(%rbp), %xmm15    /* tau5 */
    movsd %xmm15, %xmm2
    divsd %xmm14, %xmm2         /* tau5 / (beta3 + eps) */
    movsd const_1(%rip), %xmm14
    addsd %xmm2, %xmm14         /* 1 + tau5/(beta3+eps) */
    mulsd %xmm1, %xmm14         /* gamma- * alpha-_3 */
    movsd %xmm14, -124(%rbp)    /* alpha-_3 */
    
    movsd -112(%rbp), %xmm12
    movsd -120(%rbp), %xmm13
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12        /* sum of alphas- */
    movsd %xmm12, -116(%rbp)    /* save sum for left face */
    
    /* Compute u- */
    movsd -56(%rbp), %xmm12     /* M1 */
    movsd -112(%rbp), %xmm13
    mulsd %xmm13, %xmm12        /* M1 * alpha-_1 */
    movsd -64(%rbp), %xmm13     /* M2 */
    movsd -120(%rbp), %xmm14
    mulsd %xmm14, %xmm13        /* M2 * alpha-_2 */
    addsd %xmm13, %xmm12
    movsd -72(%rbp), %xmm13     /* M3 */
    movsd -124(%rbp), %xmm14
    mulsd %xmm14, %xmm13        /* M3 * alpha-_3 */
    addsd %xmm13, %xmm12
    movsd -116(%rbp), %xmm14    /* sum alpha- */
    divsd %xmm14, %xmm12        /* weighted sum / total alpha */
    
    movsd (%r14,%r9,8), %xmm13  /* flat[i] */
    movsd const_1(%rip), %xmm14
    subsd %xmm13, %xmm14        /* 1 - f */
    movsd %xmm9, %xmm15
    mulsd %xmm14, %xmm15        /* (1-f) q_i */
    mulsd %xmm13, %xmm12        /* f * weighted_sum */
    addsd %xmm15, %xmm12        /* u- = f*sum + (1-f)*q_i */
    
    /* Check monotonicity: if (u+ - q_i)(q_i - u-) <= 0, set u+ = u- = q_i */
    movsd -128(%rbp), %xmm13    /* u+ */
    movsd %xmm13, %xmm14
    subsd %xmm9, %xmm14         /* u+ - q_i */
    movsd %xmm9, %xmm15
    subsd %xmm12, %xmm15        /* q_i - u- */
    mulsd %xmm15, %xmm14        /* (u+ - q_i)(q_i - u-) */
    
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jg .no_limit
    movsd %xmm9, %xmm12         /* u- = q_i */
    movsd %xmm9, -128(%rbp)     /* u+ = q_i */
    
.no_limit:
    /* Get output indices */
    movq %r9, %rax
    imulq $7, %rax
    addq %r10, %rax
    
    /* Store u+ in qp and u- in qm */
    movsd -128(%rbp), %xmm13    /* u+ */
    movsd %xmm13, (%rbx,%rax,8)
    movsd %xmm12, (%r15,%rax,8) /* u- */
    
    incq %r10
    jmp .loop_vars
    
.next_cell:
    incq %r9
    jmp .loop_cells
    
.done:
    /* Final pass: apply density and pressure floors */
    xorq %r9, %r9
.loop_floor:
    cmpq %r12, %r9
    jge .exit
    
    movq %r9, %rax
    imulq $7, %rax
    
    /* Process qm (u-) - density at offset 0 */
    movsd (%r15,%rax,8), %xmm2
    movsd -16(%rbp), %xmm3      /* smalldens */
    maxsd %xmm3, %xmm2
    movsd %xmm2, (%r15,%rax,8)
    
    /* Process qm (u-) - pressure at offset 32 bytes = 4 doubles */
    movsd 32(%r15,%rax,8), %xmm2
    movsd -24(%rbp), %xmm3      /* smallpres */
    maxsd %xmm3, %xmm2
    movsd %xmm2, 32(%r15,%rax,8)
    
    /* Process qp (u+) - density at offset 0 */
    movsd (%rbx,%rax,8), %xmm2
    movsd -16(%rbp), %xmm3      /* smalldens */
    maxsd %xmm3, %xmm2
    movsd %xmm2, (%rbx,%rax,8)
    
    /* Process qp (u+) - pressure at offset 32 bytes = 4 doubles */
    movsd 32(%rbx,%rax,8), %xmm2
    movsd -24(%rbp), %xmm3      /* smallpres */
    maxsd %xmm3, %xmm2
    movsd %xmm2, 32(%rbx,%rax,8)
    
    incq %r9
    jmp .loop_floor
    
.exit:
    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.align 8
const_1: .double 1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1_3: .double 0.333333333333333
const_1_4: .double 0.25
const_1_6: .double 0.166666666666667
const_5_6: .double 0.833333333333333
const_7_6: .double 1.166666666666667
const_11_6: .double 1.833333333333333
const_13_12: .double 1.083333333333333
const_eps: .double 1e-36
const_neg_mask: .quad 0x8000000000000000
