/* x86-64 assembly implementation of spark_weno */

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
    sub $256, %rsp
    
    /* Parameters: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp */
    mov %rdi, %r12           /* n */
    mov %rsi, %r13           /* q */
    mov %rdx, %r14           /* flat */
    movsd %xmm0, -8(%rbp)    /* smalldens */
    movsd %xmm1, -16(%rbp)   /* smallpres */
    mov %rcx, %r15           /* qm */
    mov %r8, -24(%rbp)       /* qp */
    
    xor %r10, %r10           /* i = 0 */
    
.Li:
    cmp %r12, %r10
    jge .Ldone
    
    /* Load flat[i] */
    movsd (%r14, %r10, 8), %xmm8
    
    xor %r11, %r11           /* v = 0 */
    
.Lv:
    cmp $7, %r11
    jge .Lnext_i
    
    /* Compute cell indices with guard cell offset */
    mov %r10, %rbx
    add $2, %rbx             /* index in padded q array */
    
    /* Load s0, s1, s2, s3, s4 from cells i-2..i+2 */
    mov %rbx, %rax
    sub $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm0   /* s0 */
    
    mov %rbx, %rax
    sub $1, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm1   /* s1 */
    
    mov %rbx, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm2   /* s2 */
    
    mov %rbx, %rax
    add $1, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm3   /* s3 */
    
    mov %rbx, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm4   /* s4 */
    
    /* Save stencil values */
    movsd %xmm0, -32(%rbp)
    movsd %xmm1, -40(%rbp)
    movsd %xmm2, -48(%rbp)
    movsd %xmm3, -56(%rbp)
    movsd %xmm4, -64(%rbp)
    
    /* Compute b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2 */
    movsd %xmm0, %xmm5
    mulsd .Lc2(%rip), %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    mulsd .Lc4(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc3(%rip), %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -72(%rbp)   /* b1 */
    
    /* Compute b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2 */
    movsd %xmm1, %xmm5
    mulsd .Lc2(%rip), %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -80(%rbp)   /* b2 */
    
    /* Compute b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2 */
    movsd %xmm2, %xmm5
    mulsd .Lc2(%rip), %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13_12(%rip), %xmm5
    
    movsd %xmm2, %xmm6
    mulsd .Lc3(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1_4(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -88(%rbp)   /* b3 */
    
    /* tau = |b1 - b3| */
    movsd -72(%rbp), %xmm5
    subsd -88(%rbp), %xmm5
    /* Take absolute value: AND with sign bit mask */
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -96(%rbp)
    
    /* c1 = 1 + tau / (b1 + eps) */
    movsd -72(%rbp), %xmm5
    addsd .Leps(%rip), %xmm5
    movsd -96(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc1(%rip), %xmm6
    movsd %xmm6, -104(%rbp)
    
    /* c2 = 1 + tau / (b2 + eps) */
    movsd -80(%rbp), %xmm5
    addsd .Leps(%rip), %xmm5
    movsd -96(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc1(%rip), %xmm6
    movsd %xmm6, -112(%rbp)
    
    /* c3 = 1 + tau / (b3 + eps) */
    movsd -88(%rbp), %xmm5
    addsd .Leps(%rip), %xmm5
    movsd -96(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .Lc1(%rip), %xmm6
    movsd %xmm6, -120(%rbp)
    
    /* Right face: d = (0.1, 0.6, 0.3) */
    movsd .Ld1(%rip), %xmm5
    mulsd -104(%rbp), %xmm5
    movsd %xmm5, -128(%rbp)  /* a1 */
    
    movsd .Ld2(%rip), %xmm5
    mulsd -112(%rbp), %xmm5
    movsd %xmm5, -136(%rbp)  /* a2 */
    
    movsd .Ld3(%rip), %xmm5
    mulsd -120(%rbp), %xmm5
    movsd %xmm5, -144(%rbp)  /* a3 */
    
    /* sum_a = a1 + a2 + a3 */
    movsd -128(%rbp), %xmm5
    addsd -136(%rbp), %xmm5
    addsd -144(%rbp), %xmm5
    movsd %xmm5, -152(%rbp)
    
    /* Right stencil 1: (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd -32(%rbp), %xmm5
    mulsd .Lc2(%rip), %xmm5
    movsd -40(%rbp), %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd -48(%rbp), %xmm6
    mulsd .Lc11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lc6(%rip), %xmm5
    movsd %xmm5, -160(%rbp)
    
    /* Right stencil 2: (-s1 + 5*s2 + 2*s3) / 6 */
    movsd -40(%rbp), %xmm5
    xor %rax, %rax
    mov $0x8000000000000000, %rax
    movq %rax, %xmm6
    xorpd %xmm6, %xmm5
    movsd -48(%rbp), %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -56(%rbp), %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lc6(%rip), %xmm5
    movsd %xmm5, -168(%rbp)
    
    /* Right stencil 3: (2*s2 + 5*s3 - s4) / 6 */
    movsd -48(%rbp), %xmm5
    mulsd .Lc2(%rip), %xmm5
    movsd -56(%rbp), %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -64(%rbp), %xmm6
    subsd %xmm6, %xmm5
    divsd .Lc6(%rip), %xmm5
    movsd %xmm5, -176(%rbp)
    
    /* r = w1*st1 + w2*st2 + w3*st3 */
    movsd -128(%rbp), %xmm5
    divsd -152(%rbp), %xmm5
    mulsd -160(%rbp), %xmm5
    
    movsd -136(%rbp), %xmm6
    divsd -152(%rbp), %xmm6
    mulsd -168(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd -144(%rbp), %xmm6
    divsd -152(%rbp), %xmm6
    mulsd -176(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -184(%rbp)  /* r */
    
    /* Left face: d = (0.3, 0.6, 0.1) */
    movsd .Ld3(%rip), %xmm5
    mulsd -104(%rbp), %xmm5
    movsd %xmm5, -128(%rbp)  /* a1 */
    
    movsd .Ld2(%rip), %xmm5
    mulsd -112(%rbp), %xmm5
    movsd %xmm5, -136(%rbp)  /* a2 */
    
    movsd .Ld1(%rip), %xmm5
    mulsd -120(%rbp), %xmm5
    movsd %xmm5, -144(%rbp)  /* a3 */
    
    /* sum_a */
    movsd -128(%rbp), %xmm5
    addsd -136(%rbp), %xmm5
    addsd -144(%rbp), %xmm5
    movsd %xmm5, -152(%rbp)
    
    /* Left stencil 1: (-s0 + 5*s1 + 2*s2) / 6 */
    movsd -32(%rbp), %xmm5
    xor %rax, %rax
    mov $0x8000000000000000, %rax
    movq %rax, %xmm6
    xorpd %xmm6, %xmm5
    movsd -40(%rbp), %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -48(%rbp), %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lc6(%rip), %xmm5
    movsd %xmm5, -160(%rbp)
    
    /* Left stencil 2: (2*s1 + 5*s2 - s3) / 6 */
    movsd -40(%rbp), %xmm5
    mulsd .Lc2(%rip), %xmm5
    movsd -48(%rbp), %xmm6
    mulsd .Lc5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd -56(%rbp), %xmm6
    subsd %xmm6, %xmm5
    divsd .Lc6(%rip), %xmm5
    movsd %xmm5, -168(%rbp)
    
    /* Left stencil 3: (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd -48(%rbp), %xmm5
    mulsd .Lc11(%rip), %xmm5
    movsd -56(%rbp), %xmm6
    mulsd .Lc7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd -64(%rbp), %xmm6
    mulsd .Lc2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lc6(%rip), %xmm5
    movsd %xmm5, -176(%rbp)
    
    /* l = w1*st1 + w2*st2 + w3*st3 */
    movsd -128(%rbp), %xmm5
    divsd -152(%rbp), %xmm5
    mulsd -160(%rbp), %xmm5
    
    movsd -136(%rbp), %xmm6
    divsd -152(%rbp), %xmm6
    mulsd -168(%rbp), %xmm6
    addsd %xmm6, %xmm5
    
    movsd -144(%rbp), %xmm6
    divsd -152(%rbp), %xmm6
    mulsd -176(%rbp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)  /* l */
    
    /* Apply flatness: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2 */
    movsd %xmm8, %xmm5       /* f */
    movsd -48(%rbp), %xmm6   /* s2 */
    
    movsd -184(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    movsd .Lc1(%rip), %xmm1
    subsd %xmm5, %xmm1
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm0
    movsd %xmm0, -184(%rbp)  /* r */
    
    movsd %xmm8, %xmm5
    movsd -48(%rbp), %xmm6
    movsd -192(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    movsd .Lc1(%rip), %xmm1
    subsd %xmm5, %xmm1
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm0
    movsd %xmm0, -192(%rbp)  /* l */
    
    /* Monotonicity check: if (r - s2) * (s2 - l) <= 0 */
    movsd -184(%rbp), %xmm0
    subsd -48(%rbp), %xmm0   /* r - s2 */
    movsd -48(%rbp), %xmm1
    subsd -192(%rbp), %xmm1  /* s2 - l */
    mulsd %xmm1, %xmm0
    
    xorpd %xmm1, %xmm1      /* zero */
    comisd %xmm1, %xmm0
    jg .Lskip_mono
    
    movsd -48(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)
    movsd %xmm0, -192(%rbp)
    
.Lskip_mono:
    /* Store in qp and qm */
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    
    movsd -184(%rbp), %xmm0
    mov -24(%rbp), %rbx
    movsd %xmm0, (%rbx, %rax, 8)
    
    movsd -192(%rbp), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %r11
    jmp .Lv
    
.Lnext_i:
    /* Apply density and pressure floors */
    mov %r10, %rax
    imul $7, %rax
    
    /* qm density */
    movsd (%r15, %rax, 8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqm_dens_ok
    movsd %xmm1, (%r15, %rax, 8)
.Lqm_dens_ok:
    
    /* qm pressure (offset 4*8 = 32 bytes) */
    movsd 32(%r15, %rax, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqm_pres_ok
    movsd %xmm1, 32(%r15, %rax, 8)
.Lqm_pres_ok:
    
    /* qp density */
    mov -24(%rbp), %rbx
    movsd (%rbx, %rax, 8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqp_dens_ok
    movsd %xmm1, (%rbx, %rax, 8)
.Lqp_dens_ok:
    
    /* qp pressure */
    movsd 32(%rbx, %rax, 8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .Lqp_pres_ok
    movsd %xmm1, 32(%rbx, %rax, 8)
.Lqp_pres_ok:
    
    inc %r10
    jmp .Li
    
.Ldone:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.align 8
.Lc1:       .double 1.0
.Lc2:       .double 2.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc13_12:   .double 1.083333333333333
.Lc1_4:     .double 0.25
.Ld1:       .double 0.1
.Ld2:       .double 0.6
.Ld3:       .double 0.3
.Leps:      .double 1e-36
