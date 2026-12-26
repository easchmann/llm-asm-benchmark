/* x86-64 assembly implementation of spark_weno function */
.globl spark_weno
.text

/*
 * void spark_weno(long n, const double *q, const double *flat, double smalldens, 
 *                  double smallpres, double *qm, double *qp)
 *
 * Arguments (System V calling convention):
 * rdi = n
 * rsi = q
 * rdx = flat
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm
 * r8 = qp
 */

spark_weno:
    pushq rbp
    movq rbp, rsp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    
    subq $48, rsp
    
    /* Save parameters */
    movq rdi, r12            /* r12 = n */
    movq rsi, r13            /* r13 = q */
    movq rdx, r14            /* r14 = flat */
    movsd xmm0, [rsp]        /* [rsp] = smalldens */
    movsd xmm1, [rsp+8]      /* [rsp+8] = smallpres */
    movq rcx, r15            /* r15 = qm */
    movq r8, rbx             /* rbx = qp */
    
    xorq r9, r9              /* r9 = i (loop counter) */
    
.loop_i:
    cmpq r9, r12
    jge .end_loop_i
    
    /* f = flat[i] */
    movsd [r14 + r9*8], xmm8
    
    /* for v = 0 to 6 */
    xorl r10d, r10d          /* r10 = v */
    
.loop_v:
    cmpl r10d, 7
    jge .end_loop_v
    
    /* Calculate indices for q array */
    movq r9, rax
    imulq $7, rax
    movq rax, rcx
    addq r10, rcx            /* rcx = 7*i + v */
    
    movsd [r13 + rcx*8], xmm0       /* s2 = q[7*i+v] */
    movsd [r13 + rcx*8 - 56], xmm1  /* s0 = q[7*(i-2)+v] */
    movsd [r13 + rcx*8 - 28], xmm2  /* s1 = q[7*(i-1)+v] */
    movsd [r13 + rcx*8 + 28], xmm3  /* s3 = q[7*(i+1)+v] */
    movsd [r13 + rcx*8 + 56], xmm4  /* s4 = q[7*(i+2)+v] */
    
    /* Calculate b1 */
    /* t = s0 - 2*s1 + s2 */
    movsd xmm5, xmm2
    mulsd xmm5, [rip + .const_2]
    movsd xmm6, xmm1
    subsd xmm6, xmm5
    addsd xmm6, xmm0
    /* u = s0 - 4*s1 + 3*s2 */
    movsd xmm7, xmm2
    mulsd xmm7, [rip + .const_4]
    movsd xmm9, xmm1
    subsd xmm9, xmm7
    movsd xmm10, xmm0
    mulsd xmm10, [rip + .const_3]
    addsd xmm9, xmm10
    /* b1 = 13/12*t*t + 0.25*u*u */
    movsd xmm11, xmm6
    mulsd xmm11, xmm6
    mulsd xmm11, [rip + .const_13_12]
    movsd xmm12, xmm9
    mulsd xmm12, xmm9
    mulsd xmm12, [rip + .const_0_25]
    addsd xmm11, xmm12
    
    /* Calculate b2 */
    /* t = s1 - 2*s2 + s3 */
    movsd xmm5, xmm0
    mulsd xmm5, [rip + .const_2]
    movsd xmm6, xmm2
    subsd xmm6, xmm5
    addsd xmm6, xmm3
    /* u = s1 - s3 */
    movsd xmm7, xmm2
    subsd xmm7, xmm3
    /* b2 = 13/12*t*t + 0.25*u*u */
    movsd xmm9, xmm6
    mulsd xmm9, xmm6
    mulsd xmm9, [rip + .const_13_12]
    movsd xmm10, xmm7
    mulsd xmm10, xmm7
    mulsd xmm10, [rip + .const_0_25]
    addsd xmm9, xmm10
    
    /* Calculate b3 */
    /* t = s2 - 2*s3 + s4 */
    movsd xmm5, xmm3
    mulsd xmm5, [rip + .const_2]
    movsd xmm6, xmm0
    subsd xmm6, xmm5
    addsd xmm6, xmm4
    /* u = 3*s2 - 4*s3 + s4 */
    movsd xmm7, xmm0
    mulsd xmm7, [rip + .const_3]
    movsd xmm10, xmm3
    mulsd xmm10, [rip + .const_4]
    subsd xmm7, xmm10
    addsd xmm7, xmm4
    /* b3 = 13/12*t*t + 0.25*u*u */
    movsd xmm10, xmm6
    mulsd xmm10, xmm6
    mulsd xmm10, [rip + .const_13_12]
    movsd xmm12, xmm7
    mulsd xmm12, xmm7
    mulsd xmm12, [rip + .const_0_25]
    addsd xmm10, xmm12
    
    /* Store b values */
    movsd [rsp+16], xmm11      /* b1 */
    movsd [rsp+24], xmm9       /* b2 */
    movsd [rsp+32], xmm10      /* b3 */
    
    /* tau = |b1 - b3| */
    movsd xmm5, xmm11
    subsd xmm5, xmm10
    
    /* Take absolute value */
    xorpd xmm7, xmm7
    comisd xmm5, xmm7
    jae .tau_positive
    mulsd xmm5, [rip + .const_neg1]
.tau_positive:
    
    /* Recalculate b1, b2, b3 with tau */
    movsd xmm6, xmm11
    addsd xmm6, [rip + .const_1e_36]
    divsd xmm5, xmm6
    addsd xmm5, [rip + .const_1]
    movsd xmm11, xmm5   /* b1 updated */
    
    movsd xmm6, xmm9
    addsd xmm6, [rip + .const_1e_36]
    movsd xmm7, [rsp+32]
    subsd xmm7, [rsp+32]
    movsd xmm7, [rsp+32]
    subsd xmm7, [rsp+24]
    xorpd xmm12, xmm12
    comisd xmm7, xmm12
    jae .tau_pos2
    mulsd xmm7, [rip + .const_neg1]
.tau_pos2:
    divsd xmm7, xmm6
    addsd xmm7, [rip + .const_1]
    movsd xmm9, xmm7    /* b2 updated */
    
    movsd xmm6, [rsp+32]
    addsd xmm6, [rip + .const_1e_36]
    movsd xmm7, [rsp+16]
    subsd xmm7, [rsp+32]
    xorpd xmm12, xmm12
    comisd xmm7, xmm12
    jae .tau_pos3
    mulsd xmm7, [rip + .const_neg1]
.tau_pos3:
    divsd xmm7, xmm6
    addsd xmm7, [rip + .const_1]
    movsd xmm10, xmm7   /* b3 updated */
    
    /* Calculate up */
    movsd xmm6, xmm11
    mulsd xmm6, [rip + .const_0_1]
    movsd xmm12, xmm9
    mulsd xmm12, [rip + .const_0_6]
    movsd xmm13, xmm10
    mulsd xmm13, [rip + .const_0_3]
    
    movsd xmm14, xmm6
    addsd xmm14, xmm12
    addsd xmm14, xmm13
    
    movsd xmm15, [rip + .const_1]
    divsd xmm15, xmm14
    
    /* Compute weighted stencil for up */
    movsd xmm14, xmm1
    mulsd xmm14, [rip + .const_2_6]
    movsd xmm7, xmm2
    mulsd xmm7, [rip + .const_neg7_6]
    addsd xmm14, xmm7
    movsd xmm7, xmm0
    mulsd xmm7, [rip + .const_11_6]
    addsd xmm14, xmm7
    mulsd xmm14, xmm6
    mulsd xmm14, xmm15
    
    movsd xmm5, xmm2
    mulsd xmm5, [rip + .const_neg1_6]
    movsd xmm7, xmm0
    mulsd xmm7, [rip + .const_5_6]
    addsd xmm5, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, [rip + .const_2_6]
    addsd xmm5, xmm7
    mulsd xmm5, xmm12
    mulsd xmm5, xmm15
    addsd xmm14, xmm5
    
    movsd xmm5, xmm0
    mulsd xmm5, [rip + .const_2_6]
    movsd xmm7, xmm3
    mulsd xmm7, [rip + .const_5_6]
    addsd xmm5, xmm7
    movsd xmm7, xmm4
    mulsd xmm7, [rip + .const_neg1_6]
    addsd xmm5, xmm7
    mulsd xmm5, xmm13
    mulsd xmm5, xmm15
    addsd xmm14, xmm5
    
    /* Apply flattening */
    movsd xmm5, xmm8
    mulsd xmm5, xmm14
    movsd xmm7, [rip + .const_1]
    subsd xmm7, xmm8
    mulsd xmm7, xmm0
    addsd xmm5, xmm7
    movsd [rsp+40], xmm5  /* Store up */
    
    /* Calculate um */
    movsd xmm6, xmm11
    mulsd xmm6, [rip + .const_0_3]
    movsd xmm12, xmm9
    mulsd xmm12, [rip + .const_0_6]
    movsd xmm13, xmm10
    mulsd xmm13, [rip + .const_0_1]
    
    movsd xmm14, xmm6
    addsd xmm14, xmm12
    addsd xmm14, xmm13
    
    movsd xmm15, [rip + .const_1]
    divsd xmm15, xmm14
    
    /* Compute weighted stencil for um */
    movsd xmm14, xmm1
    mulsd xmm14, [rip + .const_neg1_6]
    movsd xmm7, xmm2
    mulsd xmm7, [rip + .const_5_6]
    addsd xmm14, xmm7
    movsd xmm7, xmm0
    mulsd xmm7, [rip + .const_2_6]
    addsd xmm14, xmm7
    mulsd xmm14, xmm6
    mulsd xmm14, xmm15
    
    movsd xmm5, xmm2
    mulsd xmm5, [rip + .const_2_6]
    movsd xmm7, xmm0
    mulsd xmm7, [rip + .const_5_6]
    addsd xmm5, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, [rip + .const_neg1_6]
    addsd xmm5, xmm7
    mulsd xmm5, xmm12
    mulsd xmm5, xmm15
    addsd xmm14, xmm5
    
    movsd xmm5, xmm0
    mulsd xmm5, [rip + .const_11_6]
    movsd xmm7, xmm3
    mulsd xmm7, [rip + .const_neg7_6]
    addsd xmm5, xmm7
    movsd xmm7, xmm4
    mulsd xmm7, [rip + .const_2_6]
    addsd xmm5, xmm7
    mulsd xmm5, xmm13
    mulsd xmm5, xmm15
    addsd xmm14, xmm5
    
    /* Apply flattening */
    movsd xmm5, xmm8
    mulsd xmm5, xmm14
    movsd xmm7, [rip + .const_1]
    subsd xmm7, xmm8
    mulsd xmm7, xmm0
    addsd xmm5, xmm7
    
    /* Check monotonicity */
    movsd xmm6, [rsp+40]  /* Load up */
    movsd xmm7, xmm6
    subsd xmm7, xmm0
    movsd xmm11, xmm0
    subsd xmm11, xmm5
    mulsd xmm7, xmm11
    
    xorpd xmm12, xmm12
    comisd xmm7, xmm12
    ja .monotonic_ok
    
    movsd xmm5, xmm0
    movsd xmm6, xmm0
    
.monotonic_ok:
    /* Store qp[7*i+v] = up and qm[7*i+v] = um */
    movq r9, rax
    imulq $7, rax
    addq r10, rax
    movsd xmm6, [rbx + rax*8]
    movsd xmm5, [r15 + rax*8]
    
    incl r10d
    jmp .loop_v
    
.end_loop_v:
    movq r9, rax
    imulq $7, rax
    
    /* Clamp densities and pressures */
    movsd xmm0, [rbx + rax*8]
    movsd xmm1, [rsp]
    comisd xmm0, xmm1
    jae .qp_dens_ok
    movsd [rbx + rax*8], xmm1
.qp_dens_ok:
    
    movsd xmm0, [rbx + rax*8 + 32]
    movsd xmm1, [rsp+8]
    comisd xmm0, xmm1
    jae .qp_pres_ok
    movsd [rbx + rax*8 + 32], xmm1
.qp_pres_ok:
    
    movsd xmm0, [r15 + rax*8]
    movsd xmm1, [rsp]
    comisd xmm0, xmm1
    jae .qm_dens_ok
    movsd [r15 + rax*8], xmm1
.qm_dens_ok:
    
    movsd xmm0, [r15 + rax*8 + 32]
    movsd xmm1, [rsp+8]
    comisd xmm0, xmm1
    jae .qm_pres_ok
    movsd [r15 + rax*8 + 32], xmm1
.qm_pres_ok:
    
    incq r9
    jmp .loop_i
    
.end_loop_i:
    addq $48, rsp
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    popq rbp
    retq

.align 8
.const_1: .double 1.0
.const_2: .double 2.0
.const_3: .double 3.0
.const_4: .double 4.0
.const_neg1: .double -1.0
.const_0_1: .double 0.1
.const_0_3: .double 0.3
.const_0_6: .double 0.6
.const_0_25: .double 0.25
.const_1e_36: .double 1e-36
.const_13_12: .double 13.0 / 12.0
.const_2_6: .double 2.0 / 6.0
.const_5_6: .double 5.0 / 6.0
.const_11_6: .double 11.0 / 6.0
.const_neg1_6: .double -1.0 / 6.0
.const_neg7_6: .double -7.0 / 6.0
