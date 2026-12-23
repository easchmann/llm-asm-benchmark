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
    and $-16, %rsp              /* Align stack to 16 bytes */
    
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
    /* Cell at index j has offset 7*(j+2) cells, each cell has 7 doubles */
    /* So byte offset is 56*(j+2) + 8*v */
    
    /* s0: cell i-2 */
    mov %r9, %rax
    add $2, %rax                /* j = i - 2 + 2 = i */
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm2
    
    /* s1: cell i-1 */
    mov %r9, %rax
    add $3, %rax                /* j = i - 1 + 2 = i + 1 */
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm3
    
    /* s2: cell i */
    mov %r9, %rax
    add $4, %rax                /* j = i + 2 = i + 2 */
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm4
    
    /* s3: cell i+1 */
    mov %r9, %rax
    add $5, %rax                /* j = i + 1 + 2 = i + 3 */
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm5
    
    /* s4: cell i+2 */
    mov %r9, %rax
    add $6, %rax                /* j = i + 2 + 2 = i + 4 */
    imul $56, %rax
    add %r10, %rax
    shl $3, %rax
    movsd (%rsi, %rax), %xmm6
    
    /* Compute smoothness measures b1, b2, b3 */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC13_12(%rip), %xmm8
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    mulsd .LC4(%rip), %xmm9
    subsd %xmm9, %xmm7
    movsd %xmm4, %xmm9
    mulsd .LC3(%rip), %xmm9
    addsd %xmm9, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC1_4(%rip), %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, -24(%rbp)      /* b1 */
    
    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC13_12(%rip), %xmm8
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC1_4(%rip), %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, -32(%rbp)      /* b2 */
    
    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    mulsd .LC2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC13_12(%rip), %xmm8
    
    movsd %xmm4, %xmm7
    mulsd .LC3(%rip), %xmm7
    movsd %xmm5, %xmm9
    mulsd .LC4(%rip), %xmm9
    subsd %xmm9, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC1_4(%rip), %xmm7
    addsd %xmm7, %xmm8
    movsd %xmm8, -40(%rbp)      /* b3 */
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm8, %xmm7
    
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jae .tau_pos
    movsd .LSIGN_MASK(%rip), %xmm8
    xorpd %xmm8, %xmm7
.tau_pos:
    movsd %xmm7, -48(%rbp)      /* tau */
    
    /* c1 = 1 + tau / (b1 + 1e-36) */
    movsd -24(%rbp), %xmm7
    addsd .LC1e_36(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .LC1(%rip), %xmm8
    movsd %xmm8, -56(%rbp)      /* c1 */
    
    /* c2 = 1 + tau / (b2 + 1e-36) */
    movsd -32(%rbp), %xmm7
    addsd .LC1e_36(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .LC1(%rip), %xmm8
    movsd %xmm8, -64(%rbp)      /* c2 */
    
    /* c3 = 1 + tau / (b3 + 1e-36) */
    movsd -40(%rbp), %xmm7
    addsd .LC1e_36(%rip), %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    addsd .LC1(%rip), %xmm8
    movsd %xmm8, -72(%rbp)      /* c3 */
    
    /* Right face candidates */
    /* cand1: (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm2, %xmm7
    mulsd .LC2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC11(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC6(%rip), %xmm7
    movsd %xmm7, -80(%rbp)
    
    /* cand2: (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm3, %xmm7
    movsd .LSIGN_MASK(%rip), %xmm8
    xorpd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    mulsd .LC2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC6(%rip), %xmm7
    movsd %xmm7, -88(%rbp)
    
    /* cand3: (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .LC2(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    movsd .LSIGN_MASK(%rip), %xmm9
    xorpd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    divsd .LC6(%rip), %xmm7
    movsd %xmm7, -96(%rbp)
    
    /* Left face candidates */
    /* cand1: (-s0 + 5*s1 + 2*s2) / 6 */
    movsd %xmm2, %xmm7
    movsd .LSIGN_MASK(%rip), %xmm8
    xorpd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC6(%rip), %xmm7
    movsd %xmm7, -104(%rbp)
    
    /* cand2: (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm3, %xmm7
    mulsd .LC2(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    movsd .LSIGN_MASK(%rip), %xmm9
    xorpd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    divsd .LC6(%rip), %xmm7
    movsd %xmm7, -112(%rbp)
    
    /* cand3: (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd %xmm4, %xmm7
    mulsd .LC11(%rip), %xmm7
    movsd %xmm5, %xmm8
    mulsd .LC7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    mulsd .LC2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC6(%rip), %xmm7
    movsd %xmm7, -120(%rbp)
    
    /* Right face weighted average */
    movsd -56(%rbp), %xmm7
    mulsd .LC0_1(%rip), %xmm7
    movsd -80(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7
    mulsd .LC0_6(%rip), %xmm7
    movsd -88(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    mulsd .LC0_3(%rip), %xmm7
    movsd -96(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Normalize */
    movsd -56(%rbp), %xmm7
    mulsd .LC0_1(%rip), %xmm7
    movsd -64(%rbp), %xmm9
    mulsd .LC0_6(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    mulsd .LC0_3(%rip), %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -128(%rbp)
    
    /* Left face weighted average */
    movsd -56(%rbp), %xmm7
    mulsd .LC0_3(%rip), %xmm7
    movsd -104(%rbp), %xmm8
    mulsd %xmm7, %xmm8
    
    movsd -64(%rbp), %xmm7
    mulsd .LC0_6(%rip), %xmm7
    movsd -112(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    mulsd .LC0_1(%rip), %xmm7
    movsd -120(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    
    /* Normalize */
    movsd -56(%rbp), %xmm7
    mulsd .LC0_3(%rip), %xmm7
    movsd -64(%rbp), %xmm9
    mulsd .LC0_6(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    mulsd .LC0_1(%rip), %xmm9
    addsd %xmm9, %xmm7
    
    divsd %xmm7, %xmm8
    movsd %xmm8, -136(%rbp)
    
    /* Mix with cell value */
    movsd (%rdx, %r9, 8), %xmm7 /* flat[i] */
    
    /* Right face mix */
    movsd -128(%rbp), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd .LC1(%rip), %xmm10
    subsd %xmm7, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm9, -128(%rbp)
    
    /* Left face mix */
    movsd -136(%rbp), %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd .LC1(%rip), %xmm10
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
    
    xorpd %xmm8, %xmm8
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

.LC1:
    .double 1.0
.LC2:
    .double 2.0
.LC3:
    .double 3.0
.LC4:
    .double 4.0
.LC5:
    .double 5.0
.LC6:
    .double 6.0
.LC7:
    .double 7.0
.LC11:
    .double 11.0
.LC13_12:
    .double 1.083333333333333
.LC1_4:
    .double 0.25
.LC0_1:
    .double 0.1
.LC0_3:
    .double 0.3
.LC0_6:
    .double 0.6
.LC1e_36:
    .double 1.0e-36
.LSIGN_MASK:
    .quad 0x8000000000000000
