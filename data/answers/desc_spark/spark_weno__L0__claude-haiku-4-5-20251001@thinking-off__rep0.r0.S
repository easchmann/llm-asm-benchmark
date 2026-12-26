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
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    sub rsp, 32  /* Align stack and reserve space for local vars */
    
    /* Save parameters */
    mov r12, rdi            /* r12 = n */
    mov r13, rsi            /* r13 = q */
    mov r14, rdx            /* r14 = flat */
    movsd [rsp], xmm0       /* [rsp] = smalldens */
    movsd [rsp+8], xmm1     /* [rsp+8] = smallpres */
    mov r15, rcx            /* r15 = qm */
    mov rbx, r8             /* rbx = qp */
    
    /* Constants */
    movsd xmm15, [rip + .const_13_12]
    movsd xmm14, [rip + .const_0_25]
    movsd xmm13, [rip + .const_1e_36]
    
    xor r9, r9              /* r9 = i (loop counter) */
    
.loop_i:
    cmp r9, r12
    jge .end_loop_i
    
    /* f = flat[i] */
    movsd xmm8, [r14 + r9*8]
    
    /* for v = 0 to 6 */
    xor r10d, r10d          /* r10 = v */
    
.loop_v:
    cmp r10d, 7
    jge .end_loop_v
    
    /* Calculate indices for q array */
    /* s0 = Q(i-2, v) = q[7*(i-2+2)+v] = q[7*i+v] */
    /* s1 = Q(i-1, v) = q[7*(i-1+2)+v] = q[7*(i+1)+v] */
    /* s2 = Q(i, v)   = q[7*(i+2)+v] */
    /* s3 = Q(i+1, v) = q[7*(i+3)+v] */
    /* s4 = Q(i+2, v) = q[7*(i+4)+v] */
    
    mov rax, r9
    imul rax, 7
    mov rcx, rax
    add rcx, r10
    mov r11, rcx            /* r11 = offset for s2 (q[7*i+v]) */
    
    movsd xmm0, [r13 + rcx*8]  /* s2 = q[7*i+v] */
    movsd xmm1, [r13 + rcx*8 - 56]  /* s0 = q[7*(i-2)+v] */
    movsd xmm2, [r13 + rcx*8 - 28]  /* s1 = q[7*(i-1)+v] */
    movsd xmm3, [r13 + rcx*8 + 28]  /* s3 = q[7*(i+1)+v] */
    movsd xmm4, [r13 + rcx*8 + 56]  /* s4 = q[7*(i+2)+v] */
    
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
    mulsd xmm11, xmm15
    movsd xmm12, xmm9
    mulsd xmm12, xmm9
    mulsd xmm12, xmm14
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
    mulsd xmm9, xmm15
    movsd xmm10, xmm7
    mulsd xmm10, xmm7
    mulsd xmm10, xmm14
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
    mulsd xmm10, xmm15
    movsd xmm12, xmm7
    mulsd xmm12, xmm7
    mulsd xmm12, xmm14
    addsd xmm10, xmm12
    
    /* Store b values for later use */
    mov rax, rsp
    add rax, 16
    movsd [rax], xmm11      /* b1 at [rsp+16] */
    movsd [rax+8], xmm9     /* b2 at [rsp+24] */
    movsd [rax+16], xmm10   /* b3 at [rsp+32] */
    
    /* tau = |b1 - b3| */
    movsd xmm5, xmm11
    subsd xmm5, xmm10
    /* Take absolute value */
    movsd xmm6, xmm5
    xorpd xmm7, xmm7
    comisd xmm5, xmm7
    jae .tau_positive
    movsd xmm5, [rip + .const_neg1]
    mulsd xmm5, xmm6
.tau_positive:
    
    /* Recalculate b1, b2, b3 with tau */
    /* b1 = 1.0 + tau/(b1 + 1e-36) */
    movsd xmm6, xmm11
    addsd xmm6, xmm13
    movsd xmm7, xmm5
    divsd xmm7, xmm6
    addsd xmm7, [rip + .const_1]
    
    /* b2 = 1.0 + tau/(b2 + 1e-36) */
    movsd xmm6, xmm9
    addsd xmm6, xmm13
    movsd xmm11, xmm5
    divsd xmm11, xmm6
    addsd xmm11, [rip + .const_1]
    
    /* b3 = 1.0 + tau/(b3 + 1e-36) */
    movsd xmm6, xmm10
    addsd xmm6, xmm13
    movsd xmm9, xmm5
    divsd xmm9, xmm6
    addsd xmm9, [rip + .const_1]
    
    /* Calculate up */
    /* a1 = 0.1 * b1, a2 = 0.6 * b2, a3 = 0.3 * b3 */
    movsd xmm6, xmm7
    mulsd xmm6, [rip + .const_0_1]
    movsd xmm10, xmm11
    mulsd xmm10, [rip + .const_0_6]
    movsd xmm12, xmm9
    mulsd xmm12, [rip + .const_0_3]
    
    /* inv = 1.0 / (a1 + a2 + a3) */
    movsd xmm13, xmm6
    addsd xmm13, xmm10
    addsd xmm13, xmm12
    movsd xmm14, [rip + .const_1]
    divsd xmm14, xmm13
    
    /* up = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4) */
    
    movsd xmm13, [rip + .const_2_6]
    movsd xmm5, xmm1
    mulsd xmm5, xmm13
    movsd xmm15, [rip + .const_neg7_6]
    movsd xmm11, xmm2
    mulsd xmm11, xmm15
    addsd xmm5, xmm11
    movsd xmm11, [rip + .const_11_6]
    movsd xmm15, xmm0
    mulsd xmm15, xmm11
    addsd xmm5, xmm15
    mulsd xmm5, xmm6
    mulsd xmm5, xmm14
    
    movsd xmm11, [rip + .const_neg1_6]
    movsd xmm13, xmm2
    mulsd xmm13, xmm11
    movsd xmm15, [rip + .const_5_6]
    movsd xmm6, xmm0
    mulsd xmm6, xmm15
    addsd xmm13, xmm6
    movsd xmm6, [rip + .const_2_6]
    movsd xmm11, xmm3
    mulsd xmm11, xmm6
    addsd xmm13, xmm11
    mulsd xmm13, xmm10
    mulsd xmm13, xmm14
    addsd xmm5, xmm13
    
    movsd xmm6, [rip + .const_2_6]
    movsd xmm11, xmm0
    mulsd xmm11, xmm6
    movsd xmm6, [rip + .const_5_6]
    movsd xmm13, xmm3
    mulsd xmm13, xmm6
    addsd xmm11, xmm13
    movsd xmm6, [rip + .const_neg1_6]
    movsd xmm13, xmm4
    mulsd xmm13, xmm6
    addsd xmm11, xmm13
    mulsd xmm11, xmm12
    mulsd xmm11, xmm14
    addsd xmm5, xmm11
    
    /* up = f*up + (1-f)*s2 */
    movsd xmm6, xmm8
    mulsd xmm6, xmm5
    movsd xmm7, [rip + .const_1]
    subsd xmm7, xmm8
    mulsd xmm7, xmm0
    addsd xmm6, xmm7
    
    /* Store up temporarily */
    mov rax, rsp
    sub rax, 8
    movsd [rax], xmm6
    
    /* Reload b values for um calculation */
    mov rax, rsp
    add rax, 16
    movsd xmm7, [rax]       /* b1 */
    movsd xmm9, [rax+8]     /* b2 */
    movsd xmm10, [rax+16]   /* b3 */
    
    /* Calculate um */
    /* a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    movsd xmm11, xmm7
    mulsd xmm11, [rip + .const_0_3]
    movsd xmm12, xmm9
    mulsd xmm12, [rip + .const_0_6]
    movsd xmm13, xmm10
    mulsd xmm13, [rip + .const_0_1]
    
    /* inv = 1.0 / (a1 + a2 + a3) */
    movsd xmm14, xmm11
    addsd xmm14, xmm12
    addsd xmm14, xmm13
    movsd xmm15, [rip + .const_1]
    divsd xmm15, xmm14
    
    /* um = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4) */
    
    movsd xmm14, [rip + .const_neg1_6]
    movsd xmm5, xmm1
    mulsd xmm5, xmm14
    movsd xmm14, [rip + .const_5_6]
    movsd xmm6, xmm2
    mulsd xmm6, xmm14
    addsd xmm5, xmm6
    movsd xmm6, [rip + .const_2_6]
    movsd xmm14, xmm0
    mulsd xmm14, xmm6
    addsd xmm5, xmm14
    mulsd xmm5, xmm11
    mulsd xmm5, xmm15
    
    movsd xmm6, [rip + .const_2_6]
    movsd xmm14, xmm2
    mulsd xmm14, xmm6
    movsd xmm6, [rip + .const_5_6]
    movsd xmm7, xmm0
    mulsd xmm7, xmm6
    addsd xmm14, xmm7
    movsd xmm6, [rip + .const_neg1_6]
    movsd xmm7, xmm3
    mulsd xmm7, xmm6
    addsd xmm14, xmm7
    mulsd xmm14, xmm12
    mulsd xmm14, xmm15
    addsd xmm5, xmm14
    
    movsd xmm6, [rip + .const_11_6]
    movsd xmm14, xmm0
    mulsd xmm14, xmm6
    movsd xmm6, [rip + .const_neg7_6]
    movsd xmm7, xmm3
    mulsd xmm7, xmm6
    addsd xmm14, xmm7
    movsd xmm6, [rip + .const_2_6]
    movsd xmm7, xmm4
    mulsd xmm7, xmm6
    addsd xmm14, xmm7
    mulsd xmm14, xmm13
    mulsd xmm14, xmm15
    addsd xmm5, xmm14
    
    /* um = f*um + (1-f)*s2 */
    movsd xmm6, xmm8
    mulsd xmm6, xmm5
    movsd xmm7, [rip + .const_1]
    subsd xmm7, xmm8
    mulsd xmm7, xmm0
    addsd xmm6, xmm7
    
    /* Load up */
    mov rax, rsp
    sub rax, 8
    movsd xmm7, [rax]
    
    /* Check monotonicity: if (up - s2) * (s2 - um) <= 0, set both to s2 */
    movsd xmm9, xmm7
    subsd xmm9, xmm0
    movsd xmm10, xmm0
    subsd xmm10, xmm6
    mulsd xmm9, xmm10
    
    xorpd xmm11, xmm11
    comisd xmm9, xmm11
    ja .monotonic_ok
    
    /* Not monotonic, set to s2 */
    movsd xmm6, xmm0
    movsd xmm7, xmm0
    
.monotonic_ok:
    /* Store qp[7*i+v] = up and qm[7*i+v] = um */
    mov rax, r9
    imul rax, 7
    add rax, r10
    movsd [rbx + rax*8], xmm7
    movsd [r15 + rax*8], xmm6
    
    inc r10d
    jmp .loop_v
    
.end_loop_v:
    /* Clamp density and pressure for qp and qm */
    mov rax, r9
    imul rax, 7
    
    /* Check and clamp qp density */
    movsd xmm0, [rbx + rax*8]
    movsd xmm1, [rsp]
    comisd xmm0, xmm1
    jae .qp_dens_ok
    movsd [rbx + rax*8], xmm1
.qp_dens_ok:
    
    /* Check and clamp qp pressure */
    movsd xmm0, [rbx + rax*8 + 32]
    movsd xmm1, [rsp+8]
    comisd xmm0, xmm1
    jae .qp_pres_ok
    movsd [rbx + rax*8 + 32], xmm1
.qp_pres_ok:
    
    /* Check and clamp qm density */
    movsd xmm0, [r15 + rax*8]
    movsd xmm1, [rsp]
    comisd xmm0, xmm1
    jae .qm_dens_ok
    movsd [r15 + rax*8], xmm1
.qm_dens_ok:
    
    /* Check and clamp qm pressure */
    movsd xmm0, [r15 + rax*8 + 32]
    movsd xmm1, [rsp+8]
    comisd xmm0, xmm1
    jae .qm_pres_ok
    movsd [r15 + rax*8 + 32], xmm1
.qm_pres_ok:
    
    inc r9
    jmp .loop_i
    
.end_loop_i:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

/* Constants */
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
