.section .rodata
.align 8
const_13_12: .double 1.08333333333333333
const_0_25: .double 0.25
const_1e_36: .double 1e-36
const_1_0: .double 1.0
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_2_0: .double 2.0
const_3_0: .double 3.0
const_4_0: .double 4.0
const_5_0: .double 5.0
const_6_0: .double 6.0
const_7_0: .double 7.0
const_11_0: .double 11.0
const_neg1: .double -1.0

.text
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
    sub $144, %rsp
    
    /* Arguments: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp */
    mov %rdi, %r12                  /* r12 = n */
    mov %rsi, %r13                  /* r13 = q */
    mov %rdx, %r14                  /* r14 = flat */
    movsd %xmm0, -8(%rbp)           /* smalldens on stack */
    movsd %xmm1, -16(%rbp)          /* smallpres on stack */
    mov %rcx, %rbx                  /* rbx = qm */
    mov %r8, %r15                   /* r15 = qp */
    
    xor %r9, %r9                    /* r9 = cell counter i */
    
.Lcell_loop:
    cmp %r9, %r12
    jle .Ldone
    
    /* Process 7 variables for cell i */
    xor %r10, %r10                  /* r10 = variable counter */
    
.Lvar_loop:
    cmp $7, %r10
    jge .Lnext_cell
    
    /* Load stencil values s0-s4 from cells i-2 to i+2 */
    /* q indexing: cell j has base at (j+2)*56 bytes, variable v at offset v*8 */
    
    mov %r9, %rax
    sub $2, %rax                    /* cell i-2 */
    add $2, %rax                    /* offset: (i-2+2)*7 = i*7 */
    imul $8, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm2        /* s0 */
    
    mov %r9, %rax
    sub $1, %rax                    /* cell i-1 */
    add $2, %rax                    /* offset: (i-1+2)*7 = (i+1)*7 */
    imul $8, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm3        /* s1 */
    
    mov %r9, %rax
    add $2, %rax                    /* cell i, offset (i+2)*7 */
    imul $8, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm4        /* s2 */
    
    mov %r9, %rax
    add $3, %rax                    /* cell i+1, offset (i+3)*7 */
    imul $8, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm5        /* s3 */
    
    mov %r9, %rax
    add $4, %rax                    /* cell i+2, offset (i+4)*7 */
    imul $8, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%r13,%rax), %xmm6        /* s4 */
    
    /* Calculate b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7              /* s0-2*s1+s2 */
    mulsd %xmm7, %xmm7             /* square */
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm2, %xmm8
    movsd %xmm3, %xmm9
    movsd const_4_0(%rip), %xmm10
    mulsd %xmm10, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm9
    movsd const_3_0(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm8              /* s0-4*s1+3*s2 */
    mulsd %xmm8, %xmm8
    movsd const_0_25(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* b1 */
    movsd %xmm7, -24(%rbp)
    
    /* Calculate b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7              /* s1-2*s2+s3 */
    mulsd %xmm7, %xmm7
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm3, %xmm8
    subsd %xmm5, %xmm8              /* s1-s3 */
    mulsd %xmm8, %xmm8
    movsd const_0_25(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* b2 */
    movsd %xmm7, -32(%rbp)
    
    /* Calculate b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7              /* s2-2*s3+s4 */
    mulsd %xmm7, %xmm7
    movsd const_13_12(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm4, %xmm8
    movsd const_3_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    movsd %xmm5, %xmm9
    movsd const_4_0(%rip), %xmm10
    mulsd %xmm10, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm6, %xmm8              /* 3*s2-4*s3+s4 */
    mulsd %xmm8, %xmm8
    movsd const_0_25(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* b3 */
    movsd %xmm7, -40(%rbp)
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movapd %xmm7, %xmm8
    psrlq $63, %xmm8                /* extract sign bit */
    movmskpd %xmm8, %eax
    test %eax, %eax
    jz .Ltau_done
    movsd const_neg1(%rip), %xmm8
    mulsd %xmm8, %xmm7
.Ltau_done:
    movsd %xmm7, -48(%rbp)          /* tau */
    
    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd const_1e_36(%rip), %xmm0
    movsd -24(%rbp), %xmm7
    addsd %xmm0, %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd const_1_0(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -56(%rbp)          /* c1 */
    
    movsd const_1e_36(%rip), %xmm0
    movsd -32(%rbp), %xmm7
    addsd %xmm0, %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd const_1_0(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -64(%rbp)          /* c2 */
    
    movsd const_1e_36(%rip), %xmm0
    movsd -40(%rbp), %xmm7
    addsd %xmm0, %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd const_1_0(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -72(%rbp)          /* c3 */
    
    /* Right-face candidates */
    /* r0 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm2, %xmm7
    movsd const_2_0(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    movsd const_7_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    movsd const_11_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd const_6_0(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -80(%rbp)
    
    /* r1 = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm7
    movsd const_neg1(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    movsd const_5_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    movsd const_2_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd const_6_0(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -88(%rbp)
    
    /* r2 = (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm4, %xmm7
    movsd const_2_0(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    movsd const_5_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm6, %xmm7
    movsd const_6_0(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -96(%rbp)
    
    /* Left-face candidates */
    /* l0 = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm7
    movsd const_neg1(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    movsd const_5_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    movsd const_2_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd const_6_0(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -104(%rbp)
    
    /* l1 = (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm3, %xmm7
    movsd const_2_0(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    movsd const_5_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm5, %xmm7
    movsd const_6_0(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -112(%rbp)
    
    /* l2 = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd %xmm4, %xmm7
    movsd const_11_0(%rip), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    movsd const_7_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    movsd const_2_0(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd const_6_0(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -120(%rbp)
    
    /* Compute right-face weighted average */
    movsd -56(%rbp), %xmm7
    movsd const_0_1(%rip), %xmm8
    mulsd %xmm8, %xmm7              /* 0.1*c1 */
    movsd -80(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7
    movsd const_0_6(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.6*c2 */
    movsd -88(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    movsd const_0_3(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.3*c3 */
    movsd -96(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Weight sum */
    movsd -56(%rbp), %xmm7
    movsd const_0_1(%rip), %xmm9
    mulsd %xmm9, %xmm7
    movsd -64(%rbp), %xmm9
    movsd const_0_6(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    movsd const_0_3(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -128(%rbp)         /* qp_raw */
    
    /* Compute left-face weighted average */
    movsd -56(%rbp), %xmm7
    movsd const_0_3(%rip), %xmm8
    mulsd %xmm8, %xmm7              /* 0.3*c1 */
    movsd -104(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7
    movsd const_0_6(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.6*c2 */
    movsd -112(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    movsd const_0_1(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.1*c3 */
    movsd -120(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Weight sum */
    movsd -56(%rbp), %xmm7
    movsd const_0_3(%rip), %xmm9
    mulsd %xmm9, %xmm7
    movsd -64(%rbp), %xmm9
    movsd const_0_6(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    movsd const_0_1(%rip), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -136(%rbp)         /* qm_raw */
    
    /* Mix with cell value using flattening */
    mov %r9, %rax
    imul $8, %rax
    movsd (%r14,%rax), %xmm7        /* flat[i] */
    
    movsd -128(%rbp), %xmm8         /* qp_raw */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd const_1_0(%rip), %xmm8
    subsd %xmm7, %xmm8
    mulsd %xmm4, %xmm8              /* (1-flat[i])*s2 */
    addsd %xmm8, %xmm9
    movsd %xmm9, -128(%rbp)         /* qp_mix */
    
    movsd -136(%rbp), %xmm8         /* qm_raw */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd const_1_0(%rip), %xmm8
    subsd %xmm7, %xmm8
    mulsd %xmm4, %xmm8              /* (1-flat[i])*s2 */
    addsd %xmm8, %xmm9
    movsd %xmm9, -136(%rbp)         /* qm_mix */
    
    /* Monotonicity check: (qp - s2) * (s2 - qm) <= 0 */
    movsd -128(%rbp), %xmm7
    subsd %xmm4, %xmm7              /* qp - s2 */
    movsd %xmm4, %xmm8
    movsd -136(%rbp), %xmm9
    subsd %xmm9, %xmm8              /* s2 - qm */
    mulsd %xmm8, %xmm7              /* (qp - s2) * (s2 - qm) */
    
    xorpd %xmm8, %xmm8
    comisd %xmm7, %xmm8
    jbe .Lstore_faces
    
    /* Monotonicity violated, use cell value */
    movsd %xmm4, -128(%rbp)         /* qp = s2 */
    movsd %xmm4, -136(%rbp)         /* qm = s2 */
    
.Lstore_faces:
    /* Store qm[7*i + v] and qp[7*i + v] */
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    imul $8, %rax
    
    movsd -136(%rbp), %xmm7
    movsd %xmm7, (%rbx,%rax)        /* qm */
    
    movsd -128(%rbp), %xmm7
    movsd %xmm7, (%r15,%rax)        /* qp */
    
    inc %r10
    jmp .Lvar_loop
    
.Lnext_cell:
    /* Apply density and pressure floors */
    mov %r9, %rax
    imul $56, %rax                  /* i*7*8 */
    
    movsd -8(%rbp), %xmm0           /* smalldens */
    movsd -16(%rbp), %xmm1          /* smallpres */
    
    /* qm density */
    movsd (%rbx,%rax), %xmm7
    comisd %xmm0, %xmm7
    jae .Lqm_dens_ok
    movsd %xmm0, (%rbx,%rax)
.Lqm_dens_ok:
    
    /* qp density */
    movsd (%r15,%rax), %xmm7
    comisd %xmm0, %xmm7
    jae .Lqp_dens_ok
    movsd %xmm0, (%r15,%rax)
.Lqp_dens_ok:
    
    /* qm pressure (offset 32) */
    movsd 32(%rbx,%rax), %xmm7
    comisd %xmm1, %xmm7
    jae .Lqm_pres_ok
    movsd %xmm1, 32(%rbx,%rax)
.Lqm_pres_ok:
    
    /* qp pressure (offset 32) */
    movsd 32(%r15,%rax), %xmm7
    comisd %xmm1, %xmm7
    jae .Lqp_pres_ok
    movsd %xmm1, 32(%r15,%rax)
.Lqp_pres_ok:
    
    inc %r9
    jmp .Lcell_loop
    
.Ldone:
    add $144, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
