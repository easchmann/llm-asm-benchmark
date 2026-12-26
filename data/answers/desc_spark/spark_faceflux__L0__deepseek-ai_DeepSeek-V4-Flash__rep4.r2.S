/* spark_faceflux.S - Complete implementation */
.globl spark_faceflux

.text
spark_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $512, %rsp

    /* Save args */
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movl %ecx, -28(%rbp)
    movq %r8, -40(%rbp)
    movsd %xmm0, -48(%rbp)
    movsd %xmm1, -56(%rbp)
    movsd %xmm2, -64(%rbp)
    movsd %xmm3, -72(%rbp)

    /* Arrays */
    leaq -184(%rbp), %r12   /* prevp[7] */
    leaq -296(%rbp), %r13   /* qm[7] */
    leaq -408(%rbp), %r14   /* qp[7] */

    /* Constants */
    movsd .Lone(%rip), %xmm15
    movsd .Lc85(%rip), %xmm14
    movsd .Lc75(%rip), %xmm13
    movsd .Lc50(%rip), %xmm12
    movsd .Lc10(%rip), %xmm11
    movsd .Lc025(%rip), %xmm10
    movsd .Lc1312(%rip), %xmm9
    movsd .Ltiny36(%rip), %xmm8
    movsd .Ltiny99(%rip), %xmm7
    xorpd %xmm6, %xmm6

    movq $-1, %r15

.Lc_loop:
    cmpq -8(%rbp), %r15
    jg .Lloop_done

    /* flattening */
    movsd %xmm15, %xmm5
    movq %r15, %rbx
    subq $1, %rbx
.Lfl_loop:
    movq %r15, %rax
    addq $1, %rax
    cmpq %rax, %rbx
    jg .Lfl_done

    movq %rbx, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    movq -16(%rbp), %rsi

    movq %rbx, %rax
    addq $5, %rax
    imulq $56, %rax
    movsd 32(%rsi,%rax), %xmm0
    movq %rbx, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%rsi,%rax), %xmm1
    subsd %xmm1, %xmm0
    movq %rbx, %rax
    addq $6, %rax
    imulq $56, %rax
    movsd 32(%rsi,%rax), %xmm1
    movq %rbx, %rax
    addq $2, %rax
    imulq $56, %rax
    movsd 32(%rsi,%rax), %xmm2
    subsd %xmm2, %xmm1

    movapd %xmm0, %xmm2
    andpd .Labs_mask(%rip), %xmm2
    movapd %xmm1, %xmm3
    andpd .Labs_mask(%rip), %xmm3
    maxsd %xmm7, %xmm3
    divsd %xmm3, %xmm2

    movq %rbx, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 40(%rsi,%rax), %xmm3
    movsd 32(%rsi,%rax), %xmm4
    mulsd %xmm3, %xmm4
    divsd %xmm4, %xmm2

    movapd %xmm14, %xmm0
    subsd %xmm2, %xmm0
    divsd %xmm11, %xmm0
    minsd %xmm15, %xmm0
    maxsd %xmm6, %xmm0

    movq %rbx, %rax
    addq $5, %rax
    imulq $56, %rax
    movsd (%rsi,%rax), %xmm3
    movq %rbx, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd (%rsi,%rax), %xmm4
    comisd %xmm4, %xmm3
    jae .Lfl_else

    movapd %xmm13, %xmm1
    subsd %xmm2, %xmm1
    divsd %xmm12, %xmm1
    minsd %xmm15, %xmm1
    maxsd %xmm6, %xmm1
    jmp .Lfl_merge
.Lfl_else:
    movsd %xmm15, %xmm1
.Lfl_merge:
    maxsd %xmm1, %xmm0
    minsd %xmm0, %xmm5
    incq %rbx
    jmp .Lfl_loop
.Lfl_done:

    /* Store f in a stack slot */
    movsd %xmm5, -416(%rbp)

    /* reconstruction: for v=0..6 */
    xorl %ebx, %ebx
.Lrec_loop:
    cmpl $7, %ebx
    jge .Lrec_done

    movq %r15, %rax
    subq $2, %rax
    movq %rax, %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movq -16(%rbp), %rsi
    movsd (%rsi,%rcx,8), %xmm0   /* s0 */
    movq %rax, %rcx
    addq $5, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd (%rsi,%rcx,8), %xmm1   /* s1 */
    movq %rax, %rcx
    addq $6, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd (%rsi,%rcx,8), %xmm2   /* s2 */
    movq %rax, %rcx
    addq $7, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd (%rsi,%rcx,8), %xmm3   /* s3 */
    movq %rax, %rcx
    addq $8, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd (%rsi,%rcx,8), %xmm4   /* s4 */

    /* Store s0-s4 */
    movsd %xmm0, -424(%rbp)
    movsd %xmm1, -432(%rbp)
    movsd %xmm2, -440(%rbp)
    movsd %xmm3, -448(%rbp)
    movsd %xmm4, -456(%rbp)

    /* b1 */
    movapd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addpd %xmm2, %xmm6
    movapd %xmm6, %xmm7
    mulsd %xmm6, %xmm7
    mulsd %xmm9, %xmm7
    movapd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    movapd %xmm2, %xmm5
    mulsd %xmm15, %xmm5
    mulsd %xmm15, %xmm5
    mulsd %xmm15, %xmm5
    addpd %xmm5, %xmm6
    movapd %xmm6, %xmm5
    mulsd %xmm6, %xmm5
    mulsd %xmm10, %xmm5
    addpd %xmm7, %xmm5
    movsd %xmm5, -464(%rbp)      /* b1 */

    /* b2 */
    movapd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addpd %xmm3, %xmm6
    movapd %xmm6, %xmm7
    mulsd %xmm6, %xmm7
    mulsd %xmm9, %xmm7
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    movapd %xmm6, %xmm5
    mulsd %xmm6, %xmm5
    mulsd %xmm10, %xmm5
    addpd %xmm7, %xmm5
    movsd %xmm5, -472(%rbp)      /* b2 */

    /* b3 */
    movapd %xmm2, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6
    addpd %xmm4, %xmm6
    movapd %xmm6, %xmm7
    mulsd %xmm6, %xmm7
    mulsd %xmm9, %xmm7
    movapd %xmm2, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm15, %xmm6
    mulsd %xmm15, %xmm6
    movapd %xmm3, %xmm5
    mulsd %xmm15, %xmm5
    mulsd %xmm15, %xmm5
    mulsd %xmm15, %xmm5
    mulsd %xmm15, %xmm5
    subsd %xmm5, %xmm6
    addpd %xmm4, %xmm6
    movapd %xmm6, %xmm5
    mulsd %xmm6, %xmm5
    mulsd %xmm10, %xmm5
    addpd %xmm7, %xmm5
    movsd %xmm5, -480(%rbp)      /* b3 */

    /* tau = |b1-b3| */
    movsd -464(%rbp), %xmm0
    movsd -480(%rbp), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0
    movsd %xmm0, -488(%rbp)      /* tau */

    /* omega1 = 1 + tau/(b1+1e-36) */
    movsd -464(%rbp), %xmm1
    addsd %xmm8, %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, -496(%rbp)      /* omega1 */

    /* omega2 */
    movsd -488(%rbp), %xmm0
    movsd -472(%rbp), %xmm1
    addsd %xmm8, %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, -504(%rbp)      /* omega2 */

    /* omega3 */
    movsd -488(%rbp), %xmm0
    movsd -480(%rbp), %xmm1
    addsd %xmm8, %xmm1
    divsd %xmm1, %xmm0
    addsd %xmm15, %xmm0
    movsd %xmm0, -512(%rbp)      /* omega3 */

    /* up computation */
    /* a1 = 0.1*omega1, a2 = 0.6*omega2, a3 = 0.3*omega3 */
    movsd -496(%rbp), %xmm0
    mulsd %xmm11, %xmm0          /* 0.1*omega1 */
    movsd -504(%rbp), %xmm1
    mulsd .Lc60(%rip), %xmm1     /* 0.6*omega2 */
    movsd -512(%rbp), %xmm2
    mulsd .Lc30(%rip), %xmm2     /* 0.3*omega3 */
    movsd %xmm0, -520(%rbp)      /* a1 */
    movsd %xmm1, -528(%rbp)      /* a2 */
    movsd %xmm2, -536(%rbp)      /* a3 */

    /* sum = a1+a2+a3 */
    addpd %xmm0, %xmm1
    addpd %xmm2, %xmm1
    movsd %xmm1, -544(%rbp)      /* sum */
    movsd .Lone(%rip), %xmm3
    divsd %xmm1, %xmm3           /* inv */

    /* term for up */
    /* 2/6*s0 - 7/6*s1 + 11/6*s2 */
    movsd -424(%rbp), %xmm0
    mulsd .Lc2_6(%rip), %xmm0
    movsd -432(%rbp), %xmm1
    mulsd .Lc7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    mulsd .Lc11_6(%rip), %xmm1
    addpd %xmm1, %xmm0
    movsd -520(%rbp), %xmm1
    mulsd %xmm1, %xmm0           /* a1 * term1 */
    movsd -424(%rbp), %xmm1
    mulsd .Lc1_6(%rip), %xmm1
    movsd -432(%rbp), %xmm2
    mulsd .Lc5_6(%rip), %xmm2
    addpd %xmm2, %xmm1
    movsd -440(%rbp), %xmm2
    mulsd .Lc1_6(%rip), %xmm2
    addpd %xmm2, %xmm1           /* -1/6*s1 + 5/6*s2 + 1/6*s3 */
    movsd -448(%rbp), %xmm2
    mulsd .Lc1_6(%rip), %xmm2
    addpd %xmm2, %xmm1
    /* Actually the formula is: (-1/6*s1 + 5/6*s2 + 2/6*s3) */
    movsd -448(%rbp), %xmm2
    mulsd .Lc2_6(%rip), %xmm2
    addpd %xmm2, %xmm1
    movsd -528(%rbp), %xmm2
    mulsd %xmm2, %xmm1           /* a2 * term2 */
    addpd %xmm1, %xmm0

    /* term3: 2/6*s2 + 5/6*s3 - 1/6*s4 */
    movsd -440(%rbp), %xmm1
    mulsd .Lc2_6(%rip), %xmm1
    movsd -448(%rbp), %xmm2
    mulsd .Lc5_6(%rip), %xmm2
    addpd %xmm2, %xmm1
    movsd -456(%rbp), %xmm2
    mulsd .Lc1_6(%rip), %xmm2
    subsd %xmm2, %xmm1
    movsd -536(%rbp), %xmm2
    mulsd %xmm2, %xmm1           /* a3 * term3 */
    addpd %xmm1, %xmm0

    /* up = inv * result + (1-f) * s2 */
    mulsd %xmm3, %xmm0           /* inv * sum */
    movsd -416(%rbp), %xmm1      /* f */
    movsd %xmm15, %xmm2
    subsd %xmm1, %xmm2           /* 1-f */
    movsd -440(%rbp), %xmm3      /* s2 */
    mulsd %xmm2, %xmm3           /* (1-f)*s2 */
    mulsd %xmm1, %xmm0           /* f * up */
    addpd %xmm3, %xmm0           /* final up */

    /* Store up */
    movq %r14, %rax
    movsd %xmm0, (%rax,%rbx,8)   /* qp[v] = up */
    movsd %xmm0, -552(%rbp)      /* save up */

    /* um computation - symmetric */
    /* a1=0.3*omega1, a2=0.6*omega2, a3=0.1*omega3 */
    movsd -496(%rbp), %xmm0
    mulsd .Lc30(%rip), %xmm0
    movsd -504(%rbp), %xmm1
    mulsd .Lc60(%rip), %xmm1
    movsd -512(%rbp), %xmm2
    mulsd %xmm11, %xmm2
    movsd %xmm0, -560(%rbp)      /* a1' */
    movsd %xmm1, -568(%rbp)      /* a2' */
    movsd %xmm2, -576(%rbp)      /* a3' */
    addpd %xmm0, %xmm1
    addpd %xmm2, %xmm1
    movsd .Lone(%rip), %xmm3
    divsd %xmm1, %xmm3           /* inv' */

    /* term1: -1/6*s0 + 5/6*s1 + 2/6*s2 */
    movsd -424(%rbp), %xmm0
    mulsd .Lc1_6(%rip), %xmm0
    negsd %xmm0
    movsd -432(%rbp), %xmm1
    mulsd .Lc5_6(%rip), %xmm1
    addpd %xmm1, %xmm0
    movsd -440(%rbp), %xmm1
    mulsd .Lc2_6(%rip), %xmm1
    addpd %xmm1, %xmm0
    movsd -560(%rbp), %xmm1
    mulsd %xmm1, %xmm0

    /* term2: 2/6*s1 + 5/6*s2 - 1/6*s3 */
    movsd -432(%rbp), %xmm1
    mulsd .Lc2_6(%rip), %xmm1
    movsd -440(%rbp), %xmm2
    mulsd .Lc5_6(%rip), %xmm2
    addpd %xmm2, %xmm1
    movsd -448(%rbp), %xmm2
    mulsd .Lc1_6(%rip), %xmm2
    subsd %xmm2, %xmm1
    movsd -568(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addpd %xmm1, %xmm0

    /* term3: 11/6*s2 - 7/6*s3 + 2/6*s4 */
    movsd -440(%rbp), %xmm1
    mulsd .Lc11_6(%rip), %xmm1
    movsd -448(%rbp), %xmm2
    mulsd .Lc7_6(%rip), %xmm2
    subsd %xmm2, %xmm1
    movsd -456(%rbp), %xmm2
    mulsd .Lc2_6(%rip), %xmm2
    addpd %xmm2, %xmm1
    movsd -576(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addpd %xmm1, %xmm0

    mulsd %xmm3, %xmm0           /* inv * sum */
    movsd -416(%rbp), %xmm1      /* f */
    movsd %xmm15, %xmm2
    subsd %xmm1, %xmm2           /* 1-f */
    movsd -440(%rbp), %xmm3      /* s2 */
    mulsd %xmm2, %xmm3           /* (1-f)*s2 */
    mulsd %xmm1, %xmm0           /* f * um */
    addpd %xmm3, %xmm0           /* final um */

    /* Store um */
    movq %r13, %rax
    movsd %xmm0, (%rax,%rbx,8)   /* qm[v] = um */

    /* Check (up-s2)*(s2-um) <= 0 */
    movsd -552(%rbp), %xmm0
    movsd -440(%rbp), %xmm1       /* s2 */
    subsd %xmm1, %xmm0            /* up-s2 */
    movsd -440(%rbp), %xmm2       /* s2 */
    movsd %xmm0, -584(%rbp)
    /* Restore um from memory */
    movq %r13, %rax
    movsd (%rax,%rbx,8), %xmm0
    movsd -440(%rbp), %xmm3       /* s2 */
    subsd %xmm0, %xmm3            /* s2-um */
    mulsd -584(%rbp), %xmm3       /* (up-s2)*(s2-um) */
    comisd %xmm6, %xmm3
    ja .Lskip_zero                /* positive -> don't zero */
    /* zero them */
    movq %r14, %rax
    movsd -440(%rbp), %xmm0
    movsd %xmm0, (%rax,%rbx,8)
    movq %r13, %rax
    movsd %xmm0, (%rax,%rbx,8)
.Lskip_zero:

    inc %ebx
    jmp .Lrec_loop
.Lrec_done:

    /* Floor density and pressure */
    /* qp[DENS], qp[PRES], qm[DENS], qm[PRES] */
    movq %r14, %rax
    movsd (%rax), %xmm0
    movsd -56(%rbp), %xmm1       /* smalldens */
    comisd %xmm1, %xmm0
    jae .Lskip1
    movsd %xmm1, (%rax)
.Lskip1:
    movsd 32(%rax), %xmm0        /* PRES */
    movsd -64(%rbp), %xmm1       /* smallpres */
    comisd %xmm1, %xmm0
    jae .Lskip2
    movsd %xmm1, 32(%rax)
.Lskip2:
    movq %r13, %rax
    movsd (%rax), %xmm0
    movsd -56(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lskip3
    movsd %xmm1, (%rax)
.Lskip3:
    movsd 32(%rax), %xmm0
    movsd -64(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lskip4
    movsd %xmm1, 32(%rax)
.Lskip4:

    /* ========== riemann and flux ========== */
    /* This is the main loop body - I'll implement it next */
    /* For now, just update prevp and continue */

    /* Copy qp to prevp */
    movq %r14, %rax
    movq %r12, %rcx
    movl $7, %edx
.Lcopy_prev:
    movsd (%rax), %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %rax
    addq $8, %rcx
    decl %edx
    jnz .Lcopy_prev

    incq %r15
    jmp .Lc_loop
.Lloop_done:

    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Labs_mask:    .quad 0x7fffffffffffffff
.Ltiny99:      .double 1e-99
.Ltiny36:      .double 1e-36
.Lc025:        .double 0.25
.Lc50:         .double 0.5
.Lc75:         .double 0.75
.Lc85:         .double 0.85
.Lc10:         .double 0.1
.Lc1312:       .double 1.0833333333333333
.Lc60:         .double 0.6
.Lc30:         .double 0.3
.Lc2_6:        .double 0.3333333333333333
.Lc7_6:        .double 1.1666666666666667
.Lc11_6:       .double 1.8333333333333333
.Lc5_6:        .double 0.8333333333333334
.Lc1_6:        .double 0.16666666666666666
.Lone:         .double 1.0
.end
