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
    
    sub $160, %rsp
    
    movsd %xmm0, -8(%rbp)       /* smalldens */
    movsd %xmm1, -16(%rbp)      /* smallpres */
    
    xor %r9, %r9                /* i = 0 */
    
.cell_loop:
    cmp %rdi, %r9
    jge .done_all
    
    xor %r10, %r10              /* v = 0 */
    
.var_loop:
    cmp $7, %r10
    jge .next_cell
    
    /* Load stencil values s0-s4 for variable v of cell i */
    /* Cell j is at q[7*(j+2)], variable v is at offset v*8 within cell */
    /* q base address is in rsi */
    
    /* s0: cell i-2, offset 7*8*(i+2-2) = 56*i */
    mov %r9, %rax
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm2
    
    /* s1: cell i-1, offset 56*(i+1) = 56*i + 56 */
    mov %r9, %rax
    imul $56, %rax
    add $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm3
    
    /* s2: cell i, offset 56*(i+2) = 56*i + 112 */
    mov %r9, %rax
    imul $56, %rax
    add $112, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm4
    
    /* s3: cell i+1, offset 56*(i+3) = 56*i + 168 */
    mov %r9, %rax
    imul $56, %rax
    add $168, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm5
    
    /* s4: cell i+2, offset 56*(i+4) = 56*i + 224 */
    mov %r9, %rax
    imul $56, %rax
    add $224, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm6
    
    /* Compute smoothness measures b1, b2, b3 */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .const_13_12(%rip), %xmm8
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    mulsd .const_4(%rip), %xmm9
    subsd %xmm9, %xmm7
    movsd %xmm4, %xmm9
    mulsd .const_3(%rip), %xmm9
    addsd %xmm9, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .const_1_4(%rip), %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, -24(%rbp)      /* b1 */
    
    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .const_13_12(%rip), %xmm8
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .const_1_4(%rip), %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, -32(%rbp)      /* b2 */
    
    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .const_13_12(%rip), %xmm8
    
    movsd %xmm4, %xmm7
    mulsd .const_3(%rip), %xmm7
    movsd %xmm5, %xmm9
    mulsd .const_4(%rip), %xmm9
    subsd %xmm9, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .const_1_4(%rip), %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, -40(%rbp)      /* b3 */
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm8, %xmm7
    
    pxor %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jae .tau_pos
    movsd .sign_mask(%rip), %xmm8
    xorpd %xmm8, %xmm7
.tau_pos:
    movsd %xmm7, -48(%rbp)      /* tau */
    
    /* c1 = 1 + tau / (b1 + 1e-36) */
    movsd -24(%rbp), %xmm7
    addsd .const_1e_36(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .const_1(%rip), %xmm8
    movsd %xmm8, -56(%rbp)      /* c1 */
    
    /* c2 = 1 + tau / (b2 + 1e-36) */
    movsd -32(%rbp), %xmm7
    addsd .const_1e_36(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .const_1(%rip), %xmm8
    movsd %xmm8, -64(%rbp)      /* c2 */
    
    /* c3 = 1 + tau / (b3 + 1e-36) */
    movsd -40(%rbp), %xmm7
    addsd .const_1e_36(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .const_1(%rip), %xmm8
    movsd %xmm8, -72(%rbp)      /* c3 */
    
    /* Right face candidates */
    /* cand1: (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm2, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_11(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -80(%rbp)
    
    /* cand2: (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm7
    xorpd .sign_mask(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -88(%rbp)
    
    /* cand3: (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    xorpd .sign_mask(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -96(%rbp)
    
    /* Left face candidates */
    /* cand1: (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm7
    xorpd .sign_mask(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -104(%rbp)
    
    /* cand2: (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm3, %xmm7
    mulsd .const_2(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .const_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    xorpd .sign_mask(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -112(%rbp)
    
    /* cand3: (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .const_11(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .const_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd .const_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .const_6(%rip), %xmm7
    movsd %xmm7, -120(%rbp)
    
    /* Right face weighted average */
    movsd -56(%rbp), %xmm7
    mulsd .const_0_1(%rip), %xmm7
    movsd -80(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7
    mulsd .const_0_6(%rip), %xmm7
    movsd -88(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    mulsd .const_0_3(%rip), %xmm7
    movsd -96(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Normalize */
    movsd -56(%rbp), %xmm7
    mulsd .const_0_1(%rip), %xmm7
    movsd -64(%rbp), %xmm9
    mulsd .const_0_6(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    mulsd .const_0_3(%rip), %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -128(%rbp)
    
    /* Left face weighted average */
    movsd -56(%rbp), %xmm7
    mulsd .const_0_3(%rip), %xmm7
    movsd -104(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7
    mulsd .const_0_6(%rip), %xmm7
    movsd -112(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    mulsd .const_0_1(%rip), %xmm7
    movsd -120(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Normalize */
    movsd -56(%rbp), %xmm7
    mulsd .const_0_3(%rip), %xmm7
    movsd -64(%rbp), %xmm9
    mulsd .const_0_6(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    mulsd .const_0_1(%rip), %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -136(%rbp)
    
    /* Mix with cell value */
    movsd (%rdx, %r9, 8), %xmm7 /* flat[i] */
    
    /* Right face mix */
    movsd -128(%rbp), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd .const_1(%rip), %xmm10
    subsd %xmm7, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -128(%rbp)
    
    /* Left face mix */
    movsd -136(%rbp), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd .const_1(%rip), %xmm10
    subsd %xmm7, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -136(%rbp)
    
    /* Check (right - s2) * (s2 - left) */
    movsd -128(%rbp), %xmm7
    subsd %xmm4, %xmm7
    movsd %xmm4, %xmm8
    movsd -136(%rbp), %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7
    
    pxor %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jge .faces_ok
    
    movsd %xmm4, -128(%rbp)
    movsd %xmm4, -136(%rbp)
    
.faces_ok:
    /* Store to qm and qp */
    mov %r9, %rax
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    
    movsd -136(%rbp), %xmm7
    movsd %xmm7, (%rcx, %rax)
    
    movsd -128(%rbp), %xmm7
    movsd %xmm7, (%r8, %rax)
    
    inc %r10
    jmp .var_loop
    
.next_cell:
    /* Enforce density and pressure minimums */
    movsd -8(%rbp), %xmm7
    movsd -16(%rbp), %xmm8
    
    mov %r9, %rax
    imul $56, %rax
    
    movsd (%rcx, %rax), %xmm9
    comisd %xmm7, %xmm9
    jge .qm_d_ok
    movsd %xmm7, (%rcx, %rax)
.qm_d_ok:
    
    movsd 32(%rcx, %rax), %xmm9
    comisd %xmm8, %xmm9
    jge .qm_p_ok
    movsd %xmm8, 32(%rcx, %rax)
.qm_p_ok:
    
    movsd (%r8, %rax), %xmm9
    comisd %xmm7, %xmm9
    jge .qp_d_ok
    movsd %xmm7, (%r8, %rax)
.qp_d_ok:
    
    movsd 32(%r8, %rax), %xmm9
    comisd %xmm8, %xmm9
    jge .qp_p_ok
    movsd %xmm8, 32(%r8, %rax)
.qp_p_ok:
    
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
