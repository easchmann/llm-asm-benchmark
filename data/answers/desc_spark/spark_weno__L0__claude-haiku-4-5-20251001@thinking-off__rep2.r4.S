/* x86-64 assembly implementation of spark_weno */

.globl spark_weno

.section .rodata
const_13_12: .double 1.0833333333333333   /* 13/12 */
const_0_25:  .double 0.25
const_0_1:   .double 0.1
const_0_6:   .double 0.6
const_0_3:   .double 0.3
const_1e36:  .double 1e-36
const_1_0:   .double 1.0
const_2_6:   .double 0.33333333333333333  /* 2/6 */
const_n7_6:  .double -1.1666666666666667  /* -7/6 */
const_11_6:  .double 1.8333333333333333   /* 11/6 */
const_n1_6:  .double -0.16666666666666667 /* -1/6 */
const_5_6:   .double 0.8333333333333333   /* 5/6 */

spark_weno:
    /* Arguments (System V calling convention):
       rdi = n
       rsi = q
       rdx = flat
       xmm0 = smalldens
       xmm1 = smallpres
       r8 = qm
       r9 = qp
    */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp         /* Allocate space, maintaining 16-byte alignment */
    
    movq %rdi, %r12        /* r12 = n */
    movq %rsi, %r13        /* r13 = q */
    movq %rdx, %r14        /* r14 = flat */
    movq %r8, %rbx         /* rbx = qm */
    movq %r9, %r15         /* r15 = qp */
    
    movsd %xmm0, -8(%rbp)   /* smalldens on stack */
    movsd %xmm1, -16(%rbp)  /* smallpres on stack */
    
    xorq %r10, %r10        /* r10 = i */

.loop_i:
    cmpq %r12, %r10
    jge .end_loop_i
    
    movsd (%r14, %r10, 8), %xmm0  /* Load flat[i] */
    
    xorq %r11, %r11        /* r11 = v */

.loop_v:
    cmpq $7, %r11
    jge .end_loop_v
    
    /* Compute offset in q array for indices i-2 to i+2 */
    /* Q(j, v) = q[7*(j+2)+v], byte offset = (7*(j+2)+v)*8 */
    /* For i-2: (7*(i-2+2)+v)*8 = (7*i+v)*8 */
    /* For i-1: (7*(i-1+2)+v)*8 = (7*i+7+v)*8 */
    /* For i:   (7*(i+2)+v)*8 = (7*i+14+v)*8 */
    /* For i+1: (7*(i+3)+v)*8 = (7*i+21+v)*8 */
    /* For i+2: (7*(i+4)+v)*8 = (7*i+28+v)*8 */
    
    movq %r10, %rax
    imulq $56, %rax        /* 7*i*8 */
    addq %r11, %rax
    shlq $3, %rax          /* (7*i+v)*8 */
    
    /* Load s0, s1, s2, s3, s4 */
    movsd (%r13, %rax), %xmm2      /* Q(i-2, v) */
    movsd 56(%r13, %rax), %xmm3    /* Q(i-1, v) */
    movsd 112(%r13, %rax), %xmm4   /* Q(i, v) */
    movsd 168(%r13, %rax), %xmm5   /* Q(i+1, v) */
    movsd 224(%r13, %rax), %xmm6   /* Q(i+2, v) */
    
    /* Calculate b1: 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2 */
    movapd %xmm2, %xmm7
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8    /* 2*s1 */
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7    /* t = s0 - 2*s1 + s2 */
    
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm8    /* 4*s1 */
    movapd %xmm2, %xmm9
    subsd %xmm8, %xmm9
    movapd %xmm4, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm4, %xmm8    /* 3*s2 */
    addsd %xmm8, %xmm9    /* u = s0 - 4*s1 + 3*s2 */
    
    movapd %xmm7, %xmm10
    mulsd %xmm7, %xmm10
    mulsd const_13_12(%rip), %xmm10
    movapd %xmm9, %xmm11
    mulsd %xmm9, %xmm11
    mulsd const_0_25(%rip), %xmm11
    addsd %xmm11, %xmm10  /* b1 */
    
    /* Calculate b2: 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2 */
    movapd %xmm3, %xmm7
    movapd %xmm4, %xmm8
    addsd %xmm8, %xmm8    /* 2*s2 */
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7    /* t = s1 - 2*s2 + s3 */
    
    movapd %xmm3, %xmm8
    subsd %xmm5, %xmm8    /* u = s1 - s3 */
    
    movapd %xmm7, %xmm11
    mulsd %xmm7, %xmm11
    mulsd const_13_12(%rip), %xmm11
    movapd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    mulsd const_0_25(%rip), %xmm12
    addsd %xmm12, %xmm11  /* b2 */
    
    /* Calculate b3: 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2 */
    movapd %xmm4, %xmm7
    movapd %xmm5, %xmm8
    addsd %xmm8, %xmm8    /* 2*s3 */
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7    /* t = s2 - 2*s3 + s4 */
    
    movapd %xmm4, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm4, %xmm8    /* 3*s2 */
    movapd %xmm5, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm9    /* 4*s3 */
    subsd %xmm9, %xmm8
    addsd %xmm6, %xmm8    /* u = 3*s2 - 4*s3 + s4 */
    
    movapd %xmm7, %xmm12
    mulsd %xmm7, %xmm12
    mulsd const_13_12(%rip), %xmm12
    movapd %xmm8, %xmm13
    mulsd %xmm8, %xmm13
    mulsd const_0_25(%rip), %xmm13
    addsd %xmm13, %xmm12  /* b3 */
    
    /* tau = |b1 - b3| */
    movapd %xmm10, %xmm7
    subsd %xmm12, %xmm7
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jb .tau_neg
    jmp .tau_pos
.tau_neg:
    xorpd %xmm7, %xmm7
    subsd %xmm10, %xmm7
    addsd %xmm12, %xmm7
.tau_pos:                  /* xmm7 = tau */
    
    /* b1 = 1 + tau / (b1 + 1e-36) */
    movapd %xmm10, %xmm8
    addsd const_1e36(%rip), %xmm8
    movsd const_1_0(%rip), %xmm9
    movapd %xmm7, %xmm13
    divsd %xmm8, %xmm13
    addsd %xmm13, %xmm9
    movapd %xmm9, %xmm10
    
    /* b2 = 1 + tau / (b2 + 1e-36) */
    movapd %xmm11, %xmm8
    addsd const_1e36(%rip), %xmm8
    movsd const_1_0(%rip), %xmm9
    movapd %xmm7, %xmm13
    divsd %xmm8, %xmm13
    addsd %xmm13, %xmm9
    movapd %xmm9, %xmm11
    
    /* b3 = 1 + tau / (b3 + 1e-36) */
    movapd %xmm12, %xmm8
    addsd const_1e36(%rip), %xmm8
    movsd const_1_0(%rip), %xmm9
    movapd %xmm7, %xmm13
    divsd %xmm8, %xmm13
    addsd %xmm13, %xmm9
    movapd %xmm9, %xmm12
    
    /* Calculate up */
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movapd %xmm10, %xmm7
    mulsd const_0_1(%rip), %xmm7
    movapd %xmm11, %xmm8
    mulsd const_0_6(%rip), %xmm8
    movapd %xmm12, %xmm9
    mulsd const_0_3(%rip), %xmm9
    
    /* inv = 1 / (a1 + a2 + a3) */
    movapd %xmm7, %xmm13
    addsd %xmm8, %xmm13
    addsd %xmm9, %xmm13
    movsd const_1_0(%rip), %xmm14
    divsd %xmm13, %xmm14
    
    /* up = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4) */
    movapd %xmm2, %xmm13
    mulsd const_2_6(%rip), %xmm13
    movsd %xmm3, %xmm15
    mulsd const_n7_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm4, %xmm15
    mulsd const_11_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm7, %xmm13
    mulsd %xmm14, %xmm13   /* term 1 */
    movsd %xmm13, -24(%rsp)
    
    movsd %xmm3, %xmm13
    mulsd const_n1_6(%rip), %xmm13
    movsd %xmm4, %xmm15
    mulsd const_5_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm5, %xmm15
    mulsd const_2_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm8, %xmm13
    mulsd %xmm14, %xmm13   /* term 2 */
    movsd -24(%rsp), %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -24(%rsp)
    
    movsd %xmm4, %xmm13
    mulsd const_2_6(%rip), %xmm13
    movsd %xmm5, %xmm15
    mulsd const_5_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm6, %xmm15
    mulsd const_n1_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm14, %xmm13   /* term 3 */
    movsd -24(%rsp), %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -24(%rsp)
    
    /* up = f*up + (1-f)*s2 */
    movsd -24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    movsd const_1_0(%rip), %xmm15
    subsd %xmm0, %xmm15
    mulsd %xmm4, %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm13, -24(%rsp)
    
    /* Calculate um */
    /* a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    movapd %xmm10, %xmm7
    mulsd const_0_3(%rip), %xmm7
    movapd %xmm11, %xmm8
    mulsd const_0_6(%rip), %xmm8
    movapd %xmm12, %xmm9
    mulsd const_0_1(%rip), %xmm9
    
    /* inv = 1 / (a1 + a2 + a3) */
    movapd %xmm7, %xmm13
    addsd %xmm8, %xmm13
    addsd %xmm9, %xmm13
    movsd const_1_0(%rip), %xmm14
    divsd %xmm13, %xmm14
    
    /* um = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4) */
    movapd %xmm2, %xmm13
    mulsd const_n1_6(%rip), %xmm13
    movsd %xmm3, %xmm15
    mulsd const_5_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm4, %xmm15
    mulsd const_2_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm7, %xmm13
    mulsd %xmm14, %xmm13   /* term 1 */
    movsd %xmm13, -32(%rsp)
    
    movsd %xmm3, %xmm13
    mulsd const_2_6(%rip), %xmm13
    movsd %xmm4, %xmm15
    mulsd const_5_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm5, %xmm15
    mulsd const_n1_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm8, %xmm13
    mulsd %xmm14, %xmm13   /* term 2 */
    movsd -32(%rsp), %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -32(%rsp)
    
    movsd %xmm4, %xmm13
    mulsd const_11_6(%rip), %xmm13
    movsd %xmm5, %xmm15
    mulsd const_n7_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm6, %xmm15
    mulsd const_2_6(%rip), %xmm15
    addsd %xmm15, %xmm13
    mulsd %xmm9, %xmm13
    mulsd %xmm14, %xmm13   /* term 3 */
    movsd -32(%rsp), %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -32(%rsp)
    
    /* um = f*um + (1-f)*s2 */
    movsd -32(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    movsd const_1_0(%rip), %xmm15
    subsd %xmm0, %xmm15
    mulsd %xmm4, %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm13, -32(%rsp)
    
    /* Monotonicity check: if ((up - s2) * (s2 - um) <= 0.0) */
    movsd -24(%rsp), %xmm1
    movsd -32(%rsp), %xmm9
    movapd %xmm1, %xmm13
    subsd %xmm4, %xmm13    /* up - s2 */
    movapd %xmm4, %xmm15
    subsd %xmm9, %xmm15    /* s2 - um */
    mulsd %xmm15, %xmm13
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm13
    ja .monotonic_ok       /* if (product > 0), OK */
    
    /* Monotonicity failed */
    movapd %xmm4, %xmm1    /* up = s2 */
    movapd %xmm4, %xmm9    /* um = s2 */
    movsd %xmm1, -24(%rsp)
    movsd %xmm9, -32(%rsp)
    
.monotonic_ok:
    
    /* Store results: qp[7*i + v] and qm[7*i + v] */
    movq %r10, %rcx
    imulq $56, %rcx        /* 7*i*8 */
    addq %r11, %rcx
    shlq $3, %rcx          /* (7*i+v)*8 */
    
    movsd -24(%rsp), %xmm1
    movsd -32(%rsp), %xmm9
    movsd %xmm1, (%r15, %rcx)  /* qp[7*i + v] = up */
    movsd %xmm9, (%rbx, %rcx)  /* qm[7*i + v] = um */
    
    incq %r11
    jmp .loop_v

.end_loop_v:
    
    /* Apply density and pressure floors */
    movq %r10, %rcx
    imulq $56, %rcx        /* 7*i*8 */
    
    movsd -8(%rbp), %xmm0   /* smalldens */
    movsd -16(%rbp), %xmm1  /* smallpres */
    
    /* Check and fix qp density */
    movsd (%r15, %rcx), %xmm2
    comisd %xmm2, %xmm0
    jbe .qp_dens_ok
    movsd %xmm0, (%r15, %rcx)
.qp_dens_ok:
    
    /* Check and fix qp pressure (at offset 4*8 = 32) */
    movsd 32(%r15, %rcx), %xmm2
    comisd %xmm2, %xmm1
    jbe .qp_pres_ok
    movsd %xmm1, 32(%r15, %rcx)
.qp_pres_ok:
    
    /* Check and fix qm density */
    movsd (%rbx, %rcx), %xmm2
    comisd %xmm2, %xmm0
    jbe .qm_dens_ok
    movsd %xmm0, (%rbx, %rcx)
.qm_dens_ok:
    
    /* Check and fix qm pressure */
    movsd 32(%rbx, %rcx), %xmm2
    comisd %xmm2, %xmm1
    jbe .qm_pres_ok
    movsd %xmm1, 32(%rbx, %rcx)
.qm_pres_ok:
    
    incq %r10
    jmp .loop_i

.end_loop_i:
    
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
