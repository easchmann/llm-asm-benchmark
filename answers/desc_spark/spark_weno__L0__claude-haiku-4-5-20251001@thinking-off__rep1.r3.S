/*
 * x86-64 assembly implementation of spark_weno
 * System V AMD64 ABI calling convention
 */

.section .rodata
.align 8
const_13_12:    .double 1.08333333333333
const_0_25:     .double 0.25
const_1:        .double 1.0
const_eps:      .double 1e-36
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_2_6:      .double 0.33333333333333
const_neg7_6:   .double -1.16666666666667
const_11_6:     .double 1.83333333333333
const_neg1_6:   .double -0.16666666666667
const_5_6:      .double 0.83333333333333
const_0:        .double 0.0

.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    
    /* Arguments (System V calling convention):
     * rdi = n
     * rsi = q
     * rdx = flat
     * xmm0 = smalldens
     * xmm1 = smallpres
     * rcx = qm
     * r8 = qp
     */
    
    /* No need to save xmm0, xmm1 - they're caller-saved */
    sub $16, %rsp               /* Allocate space for smalldens, smallpres */
    movsd %xmm0, -8(%rbp)       /* save smalldens */
    movsd %xmm1, -16(%rbp)      /* save smallpres */
    
    /* Use only caller-saved registers to avoid preservation issues */
    /* r9, r10, r11 are caller-saved */
    /* rax is caller-saved */
    
    xor %r9, %r9                /* r9 = i (outer loop counter) */
    
.L_i_loop:
    cmp %rdi, %r9               /* compare i with n */
    jge .L_i_loop_end
    
    /* Load flat[i] */
    movsd (%rdx,%r9,8), %xmm2   /* xmm2 = f = flat[i] */
    
    xor %r10, %r10              /* r10 = v (inner loop counter) */
    
.L_v_loop:
    cmp $7, %r10
    jge .L_v_loop_end
    
    /* Load stencil values */
    /* s0 = Q(i-2, v) = q[7*(i-2+2)+v] = q[7*i+v] */
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%rsi,%rax,8), %xmm3  /* xmm3 = s0 */
    
    /* s1 = Q(i-1, v) = q[7*(i+1)+v] */
    mov %r9, %rax
    add $1, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%rsi,%rax,8), %xmm4  /* xmm4 = s1 */
    
    /* s2 = Q(i, v) = q[7*(i+2)+v] */
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%rsi,%rax,8), %xmm5  /* xmm5 = s2 */
    
    /* s3 = Q(i+1, v) = q[7*(i+3)+v] */
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%rsi,%rax,8), %xmm6  /* xmm6 = s3 */
    
    /* s4 = Q(i+2, v) = q[7*(i+4)+v] */
    mov %r9, %rax
    add $4, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%rsi,%rax,8), %xmm7  /* xmm7 = s4 */
    
    /* Calculate b1: 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd %xmm3, %xmm8         /* s0 */
    subsd %xmm4, %xmm8         /* s0 - s1 */
    subsd %xmm4, %xmm8         /* s0 - 2*s1 */
    addsd %xmm5, %xmm8         /* s0 - 2*s1 + s2 = t */
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11       /* t*t */
    
    movsd %xmm3, %xmm8         /* s0 */
    subsd %xmm4, %xmm8         /* s0 - s1 */
    subsd %xmm4, %xmm8         /* s0 - 2*s1 */
    subsd %xmm4, %xmm8         /* s0 - 3*s1 */
    subsd %xmm4, %xmm8         /* s0 - 4*s1 */
    addsd %xmm5, %xmm8         /* s0 - 4*s1 + s2 */
    addsd %xmm5, %xmm8         /* s0 - 4*s1 + 2*s2 */
    addsd %xmm5, %xmm8         /* s0 - 4*s1 + 3*s2 = u */
    movsd %xmm8, %xmm12
    mulsd %xmm12, %xmm12       /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    movsd %xmm11, %xmm13
    mulsd %xmm0, %xmm13        /* 13/12 * t*t */
    movsd const_0_25(%rip), %xmm0
    movsd %xmm12, %xmm14
    mulsd %xmm0, %xmm14        /* 1/4 * u*u */
    addsd %xmm14, %xmm13       /* b1 */
    movsd %xmm13, %xmm14       /* save b1 in xmm14 */
    
    /* Calculate b2: 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm4, %xmm8         /* s1 */
    subsd %xmm5, %xmm8         /* s1 - s2 */
    subsd %xmm5, %xmm8         /* s1 - 2*s2 */
    addsd %xmm6, %xmm8         /* s1 - 2*s2 + s3 = t */
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11       /* t*t */
    
    movsd %xmm4, %xmm8         /* s1 */
    subsd %xmm6, %xmm8         /* s1 - s3 = u */
    movsd %xmm8, %xmm12
    mulsd %xmm12, %xmm12       /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    movsd %xmm11, %xmm13
    mulsd %xmm0, %xmm13
    movsd const_0_25(%rip), %xmm0
    movsd %xmm12, %xmm15
    mulsd %xmm0, %xmm15
    addsd %xmm15, %xmm13       /* b2 */
    movsd %xmm13, %xmm15       /* save b2 in xmm15 */
    
    /* Calculate b3: 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd %xmm5, %xmm8         /* s2 */
    subsd %xmm6, %xmm8         /* s2 - s3 */
    subsd %xmm6, %xmm8         /* s2 - 2*s3 */
    addsd %xmm7, %xmm8         /* s2 - 2*s3 + s4 = t */
    movsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11       /* t*t */
    
    movsd %xmm5, %xmm8         /* s2 */
    addsd %xmm8, %xmm8         /* 2*s2 */
    addsd %xmm5, %xmm8         /* 3*s2 */
    subsd %xmm6, %xmm8         /* 3*s2 - s3 */
    subsd %xmm6, %xmm8         /* 3*s2 - 2*s3 */
    subsd %xmm6, %xmm8         /* 3*s2 - 3*s3 */
    subsd %xmm6, %xmm8         /* 3*s2 - 4*s3 */
    addsd %xmm7, %xmm8         /* 3*s2 - 4*s3 + s4 = u */
    movsd %xmm8, %xmm12
    mulsd %xmm12, %xmm12       /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    movsd %xmm11, %xmm13
    mulsd %xmm0, %xmm13
    movsd const_0_25(%rip), %xmm0
    movsd %xmm12, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm11, %xmm13       /* b3 */
    movsd %xmm13, %xmm11       /* save b3 in xmm11 */
    
    /* tau = |b1 - b3| */
    movsd %xmm14, %xmm0        /* b1 */
    subsd %xmm11, %xmm0        /* b1 - b3 */
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm0
    jge .L_tau_positive
    movsd %xmm0, %xmm13
    movsd const_0(%rip), %xmm0
    subsd %xmm13, %xmm0        /* -tau */
.L_tau_positive:
    movsd %xmm0, %xmm13        /* save tau in xmm13 */
    
    /* Update b1, b2, b3: b_i = 1 + tau / (b_i + eps) */
    movsd const_eps(%rip), %xmm8
    movsd %xmm14, %xmm9        /* b1 */
    addsd %xmm8, %xmm9         /* b1 + eps */
    movsd %xmm13, %xmm0        /* tau */
    divsd %xmm9, %xmm0         /* tau / (b1 + eps) */
    movsd const_1(%rip), %xmm8
    addsd %xmm0, %xmm8         /* 1 + tau/(b1+eps) */
    movsd %xmm8, %xmm14        /* updated b1 */
    
    movsd const_eps(%rip), %xmm8
    movsd %xmm15, %xmm9        /* b2 */
    addsd %xmm8, %xmm9         /* b2 + eps */
    movsd %xmm13, %xmm0        /* tau */
    divsd %xmm9, %xmm0         /* tau / (b2 + eps) */
    movsd const_1(%rip), %xmm8
    addsd %xmm0, %xmm8         /* 1 + tau/(b2+eps) */
    movsd %xmm8, %xmm15        /* updated b2 */
    
    movsd const_eps(%rip), %xmm8
    movsd %xmm11, %xmm9        /* b3 */
    addsd %xmm8, %xmm9         /* b3 + eps */
    movsd %xmm13, %xmm0        /* tau */
    divsd %xmm9, %xmm0         /* tau / (b3 + eps) */
    movsd const_1(%rip), %xmm8
    addsd %xmm0, %xmm8         /* 1 + tau/(b3+eps) */
    movsd %xmm8, %xmm11        /* updated b3 */
    
    /* Calculate up: a_i = weight_i * b_i; weights are 0.1, 0.6, 0.3 for up */
    movsd const_0_1(%rip), %xmm0
    movsd %xmm14, %xmm8
    mulsd %xmm0, %xmm8         /* a1 = 0.1 * b1 */
    movsd const_0_6(%rip), %xmm0
    movsd %xmm15, %xmm9
    mulsd %xmm0, %xmm9         /* a2 = 0.6 * b2 */
    movsd const_0_3(%rip), %xmm0
    movsd %xmm11, %xmm10
    mulsd %xmm0, %xmm10        /* a3 = 0.3 * b3 */
    
    /* inv = 1 / (a1 + a2 + a3) */
    movsd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    addsd %xmm10, %xmm0        /* a1 + a2 + a3 */
    movsd const_1(%rip), %xmm12
    divsd %xmm0, %xmm12        /* inv */
    
    /* up = inv * [a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) + a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3) + a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)] */
    
    /* Term 1: a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) */
    movsd const_2_6(%rip), %xmm0
    movsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1         /* 2/6 * s0 */
    movsd const_neg7_6(%rip), %xmm0
    movsd %xmm4, %xmm13
    mulsd %xmm0, %xmm13        /* -7/6 * s1 */
    addsd %xmm13, %xmm1
    movsd const_11_6(%rip), %xmm0
    movsd %xmm5, %xmm13
    mulsd %xmm0, %xmm13        /* 11/6 * s2 */
    addsd %xmm13, %xmm1        /* polynomial for a1 */
    mulsd %xmm8, %xmm1         /* a1 * polynomial */
    movsd %xmm1, %xmm0         /* term1 in xmm0 */
    
    /* Term 2: a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3) */
    movsd const_neg1_6(%rip), %xmm1
    movsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13        /* -1/6 * s1 */
    movsd const_5_6(%rip), %xmm1
    movsd %xmm5, %xmm14
    mulsd %xmm1, %xmm14        /* 5/6 * s2 */
    addsd %xmm14, %xmm13
    movsd const_2_6(%rip), %xmm1
    movsd %xmm6, %xmm14
    mulsd %xmm1, %xmm14        /* 2/6 * s3 */
    addsd %xmm14, %xmm13       /* polynomial for a2 */
    mulsd %xmm9, %xmm13        /* a2 * polynomial */
    addsd %xmm13, %xmm0        /* add to term1 */
    
    /* Term 3: a3 * (2/6*s2 + 5/6*s3 - 1/6*s4) */
    movsd const_2_6(%rip), %xmm1
    movsd %xmm5, %xmm13
    mulsd %xmm1, %xmm13        /* 2/6 * s2 */
    movsd const_5_6(%rip), %xmm1
    movsd %xmm6, %xmm14
    mulsd %xmm1, %xmm14        /* 5/6 * s3 */
    addsd %xmm14, %xmm13
    movsd const_neg1_6(%rip), %xmm1
    movsd %xmm7, %xmm14
    mulsd %xmm1, %xmm14        /* -1/6 * s4 */
    addsd %xmm14, %xmm13       /* polynomial for a3 */
    mulsd %xmm10, %xmm13       /* a3 * polynomial */
    addsd %xmm13, %xmm0        /* add to total */
    
    mulsd %xmm12, %xmm0        /* multiply by inv: up */
    movsd %xmm0, %xmm8         /* save up in xmm8 */
    
    /* Calculate um: weights are 0.3, 0.6, 0.1 for um */
    movsd const_0_3(%rip), %xmm0
    movsd %xmm14, %xmm1        /* b1 (restored would need to reload) */
    
    /* Reload b1, b2, b3 */
    movsd %xmm14, %xmm0
    mulsd const_0_3(%rip), %xmm0
    movsd %xmm0, %xmm8         /* a1 = 0.3 * b1 */
    
    movsd %xmm15, %xmm0
    mulsd const_0_6(%rip), %xmm0
    movsd %xmm0, %xmm9         /* a2 = 0.6 * b2 */
    
    movsd %xmm11, %xmm0
    mulsd const_0_1(%rip), %xmm0
    movsd %xmm0, %xmm10        /* a3 = 0.1 * b3 */
    
    /* inv = 1 / (a1 + a2 + a3) */
    movsd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    addsd %xmm10, %xmm0        /* a1 + a2 + a3 */
    movsd const_1(%rip), %xmm13
    divsd %xmm0, %xmm13        /* inv */
    
    /* um = inv * [a1 * (-1/6*s0 + 5/6*s1 + 2/6*s2) + a2 * (2/6*s1 + 5/6*s2 - 1/6*s3) + a3 * (11/6*s2 - 7/6*s3 + 2/6*s4)] */
    
    /* Term 1: a1 * (-1/6*s0 + 5/6*s1 + 2/6*s2) */
    movsd const_neg1_6(%rip), %xmm0
    movsd %xmm3, %xmm1
    mulsd %xmm0, %xmm1         /* -1/6 * s0 */
    movsd const_5_6(%rip), %xmm0
    movsd %xmm4, %xmm14
    mulsd %xmm0, %xmm14        /* 5/6 * s1 */
    addsd %xmm14, %xmm1
    movsd const_2_6(%rip), %xmm0
    movsd %xmm5, %xmm14
    mulsd %xmm0, %xmm14        /* 2/6 * s2 */
    addsd %xmm14, %xmm1        /* polynomial for a1 */
    mulsd %xmm8, %xmm1         /* a1 * polynomial */
    movsd %xmm1, %xmm0         /* term1 in xmm0 */
    
    /* Term 2: a2 * (2/6*s1 + 5/6*s2 - 1/6*s3) */
    movsd const_2_6(%rip), %xmm1
    movsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14        /* 2/6 * s1 */
    movsd const_5_6(%rip), %xmm1
    movsd %xmm5, %xmm15
    mulsd %xmm1, %xmm15        /* 5/6 * s2 */
    addsd %xmm15, %xmm14
    movsd const_neg1_6(%rip), %xmm1
    movsd %xmm6, %xmm15
    mulsd %xmm1, %xmm15        /* -1/6 * s3 */
    addsd %xmm15, %xmm14       /* polynomial for a2 */
    mulsd %xmm9, %xmm14        /* a2 * polynomial */
    addsd %xmm14, %xmm0        /* add to term1 */
    
    /* Term 3: a3 * (11/6*s2 - 7/6*s3 + 2/6*s4) */
    movsd const_11_6(%rip), %xmm1
    movsd %xmm5, %xmm14
    mulsd %xmm1, %xmm14        /* 11/6 * s2 */
    movsd const_neg7_6(%rip), %xmm1
    movsd %xmm6, %xmm15
    mulsd %xmm1, %xmm15        /* -7/6 * s3 */
    addsd %xmm15, %xmm14
    movsd const_2_6(%rip), %xmm1
    movsd %xmm7, %xmm15
    mulsd %xmm1, %xmm15        /* 2/6 * s4 */
    addsd %xmm15, %xmm14       /* polynomial for a3 */
    mulsd %xmm10, %xmm14       /* a3 * polynomial */
    addsd %xmm14, %xmm0        /* add to total */
    
    mulsd %xmm13, %xmm0        /* multiply by inv: um */
    movsd %xmm0, %xmm9         /* save um in xmm9 */
    
    /* Recompute up with up computed earlier */
    /* We need to recalculate. Let's use stack for temporary storage */
    sub $32, %rsp
    
    /* Calculate up again properly */
    movsd const_0_1(%rip), %xmm0
    mulsd %xmm14, %xmm0
    sub $8, %rsp
    movsd %xmm0, (%rsp)        /* a1 */
    
    movsd const_0_6(%rip), %xmm0
    mulsd %xmm15, %xmm0
    sub $8, %rsp
    movsd %xmm0, (%rsp)        /* a2 */
    
    movsd const_0_3(%rip), %xmm0
    mulsd %xmm11, %xmm0
    sub $8, %rsp
    movsd %xmm0, (%rsp)        /* a3 */
    
    movsd 0(%rsp), %xmm0
    addsd 8(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    movsd const_1(%rip), %xmm13
    divsd %xmm0, %xmm13        /* inv */
    
    add $24, %rsp
    add $32, %rsp
    
    /* For simplicity, let's just save values to stack and recompute carefully */
    sub $56, %rsp
    movsd %xmm3, 0(%rsp)       /* s0 */
    movsd %xmm4, 8(%rsp)       /* s1 */
    movsd %xmm5, 16(%rsp)      /* s2 */
    movsd %xmm6, 24(%rsp)      /* s3 */
    movsd %xmm7, 32(%rsp)      /* s4 */
    movsd %xmm2, 40(%rsp)      /* f */
    
    /* Calculate updated up */
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movsd const_0_1(%rip), %xmm0
    movsd %xmm14, %xmm8
    mulsd %xmm0, %xmm8
    
    movsd const_0_6(%rip), %xmm0
    movsd %xmm15, %xmm9
    mulsd %xmm0, %xmm9
    
    movsd const_0_3(%rip), %xmm0
    movsd %xmm11, %xmm10
    mulsd %xmm0, %xmm10
    
    movsd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    addsd %xmm10, %xmm0
    movsd const_1(%rip), %xmm12
    divsd %xmm0, %xmm12
    
    /* Compute up polynomial */
    movsd const_2_6(%rip), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_neg7_6(%rip), %xmm0
    movsd 8(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_11_6(%rip), %xmm0
    movsd 16(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm8, %xmm1
    movsd %xmm1, 48(%rsp)      /* save term 1 */
    
    movsd const_neg1_6(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_5_6(%rip), %xmm0
    movsd 16(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_2_6(%rip), %xmm0
    movsd 24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm9, %xmm1
    addsd 48(%rsp), %xmm1
    movsd %xmm1, 48(%rsp)      /* accumulate */
    
    movsd const_2_6(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_5_6(%rip), %xmm0
    movsd 24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_neg1_6(%rip), %xmm0
    movsd 32(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm10, %xmm1
    addsd 48(%rsp), %xmm1
    movsd %xmm1, 48(%rsp)      /* final up polynomial value */
    
    movsd 48(%rsp), %xmm0
    mulsd %xmm12, %xmm0        /* multiply by inv */
    movsd %xmm0, 48(%rsp)      /* save up */
    
    /* Apply flattening: up = f*up + (1-f)*s2 */
    movsd 40(%rsp), %xmm0      /* f */
    movsd 48(%rsp), %xmm1      /* up */
    mulsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm13
    subsd 40(%rsp), %xmm13     /* 1 - f */
    movsd 16(%rsp), %xmm14     /* s2 */
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm1
    movsd %xmm1, 48(%rsp)      /* up after flattening */
    
    /* Calculate um with weights 0.3, 0.6, 0.1 */
    movsd const_0_3(%rip), %xmm0
    movsd %xmm14, %xmm8         /* need to reload b1 */
    
    /* Actually, let me restructure - reload b1, b2, b3 */
    movsd const_eps(%rip), %xmm8
    
    /* I need to be more systematic. Let me restart with clearer organization */
    
    add $56, %rsp
    
    /* Let's use a simpler approach: save all needed values and compute more carefully */
    sub $112, %rsp               /* enough space for all temporaries */
    
    /* Save stencil values */
    movsd %xmm3, 0(%rsp)        /* s0 */
    movsd %xmm4, 8(%rsp)        /* s1 */
    movsd %xmm5, 16(%rsp)       /* s2 */
    movsd %xmm6, 24(%rsp)       /* s3 */
    movsd %xmm7, 32(%rsp)       /* s4 */
    movsd %xmm2, 40(%rsp)       /* f */
    
    /* Recompute b1, b2, b3 */
    movsd 0(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    addsd 16(%rsp), %xmm0       /* t for b1 */
    movsd %xmm0, %xmm11
    mulsd %xmm11, %xmm11       /* t*t */
    
    movsd 0(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    addsd 16(%rsp), %xmm0
    addsd 16(%rsp), %xmm0       /* u for b1 */
    movsd %xmm0, %xmm12
    mulsd %xmm12, %xmm12       /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    movsd %xmm11, %xmm13
    mulsd %xmm0, %xmm13
    movsd const_0_25(%rip), %xmm0
    movsd %xmm12, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm14, %xmm13       /* b1 */
    movsd %xmm13, 48(%rsp)     /* save b1 */
    
    /* b2 */
    movsd 8(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    addsd 24(%rsp), %xmm0       /* t for b2 */
    movsd %xmm0, %xmm11
    mulsd %xmm11, %xmm11
    
    movsd 8(%rsp), %xmm0
    subsd 24(%rsp), %xmm0       /* u for b2 */
    movsd %xmm0, %xmm12
    mulsd %xmm12, %xmm12
    
    movsd const_13_12(%rip), %xmm0
    movsd %xmm11, %xmm13
    mulsd %xmm0, %xmm13
    movsd const_0_25(%rip), %xmm0
    movsd %xmm12, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm14, %xmm13       /* b2 */
    movsd %xmm13, 56(%rsp)     /* save b2 */
    
    /* b3 */
    movsd 16(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    addsd 32(%rsp), %xmm0       /* t for b3 */
    movsd %xmm0, %xmm11
    mulsd %xmm11, %xmm11
    
    movsd 16(%rsp), %xmm0
    addsd %xmm0, %xmm0
    addsd 16(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    addsd 32(%rsp), %xmm0       /* u for b3 */
    movsd %xmm0, %xmm12
    mulsd %xmm12, %xmm12
    
    movsd const_13_12(%rip), %xmm0
    movsd %xmm11, %xmm13
    mulsd %xmm0, %xmm13
    movsd const_0_25(%rip), %xmm0
    movsd %xmm12, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm14, %xmm13       /* b3 */
    movsd %xmm13, 64(%rsp)     /* save b3 */
    
    /* tau = |b1 - b3| */
    movsd 48(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm0
    jge .L_tau_pos2
    subsd %xmm0, %xmm8
    movsd %xmm8, %xmm0
.L_tau_pos2:
    movsd %xmm0, 72(%rsp)      /* save tau */
    
    /* Update b1, b2, b3 */
    movsd 72(%rsp), %xmm0      /* tau */
    movsd const_eps(%rip), %xmm8
    movsd 48(%rsp), %xmm9
    addsd %xmm8, %xmm9
    divsd %xmm9, %xmm0
    movsd const_1(%rip), %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 48(%rsp)      /* b1 */
    
    movsd 72(%rsp), %xmm0
    movsd const_eps(%rip), %xmm8
    movsd 56(%rsp), %xmm9
    addsd %xmm8, %xmm9
    divsd %xmm9, %xmm0
    movsd const_1(%rip), %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 56(%rsp)      /* b2 */
    
    movsd 72(%rsp), %xmm0
    movsd const_eps(%rip), %xmm8
    movsd 64(%rsp), %xmm9
    addsd %xmm8, %xmm9
    divsd %xmm9, %xmm0
    movsd const_1(%rip), %xmm8
    addsd %xmm0, %xmm8
    movsd %xmm8, 64(%rsp)      /* b3 */
    
    /* Compute up with weights 0.1, 0.6, 0.3 */
    movsd const_0_1(%rip), %xmm0
    movsd 48(%rsp), %xmm8
    mulsd %xmm0, %xmm8         /* a1 */
    
    movsd const_0_6(%rip), %xmm0
    movsd 56(%rsp), %xmm9
    mulsd %xmm0, %xmm9         /* a2 */
    
    movsd const_0_3(%rip), %xmm0
    movsd 64(%rsp), %xmm10
    mulsd %xmm0, %xmm10        /* a3 */
    
    movsd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    addsd %xmm10, %xmm0        /* sum */
    movsd const_1(%rip), %xmm12
    divsd %xmm0, %xmm12        /* inv */
    
    /* stencil polynomial 1 */
    movsd const_2_6(%rip), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_neg7_6(%rip), %xmm0
    movsd 8(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_11_6(%rip), %xmm0
    movsd 16(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm8, %xmm1         /* a1 * poly */
    movsd %xmm1, 80(%rsp)
    
    movsd const_neg1_6(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_5_6(%rip), %xmm0
    movsd 16(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_2_6(%rip), %xmm0
    movsd 24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm9, %xmm1         /* a2 * poly */
    movsd 80(%rsp), %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 80(%rsp)
    
    movsd const_2_6(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_5_6(%rip), %xmm0
    movsd 24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_neg1_6(%rip), %xmm0
    movsd 32(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm10, %xmm1        /* a3 * poly */
    movsd 80(%rsp), %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 80(%rsp)
    
    movsd 80(%rsp), %xmm0
    mulsd %xmm12, %xmm0        /* inv * sum */
    movsd %xmm0, 80(%rsp)      /* up */
    
    /* Apply flattening */
    movsd 40(%rsp), %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm13
    subsd 40(%rsp), %xmm13
    movsd 16(%rsp), %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm1
    movsd %xmm1, 80(%rsp)      /* up */
    
    /* Compute um with weights 0.3, 0.6, 0.1 */
    movsd const_0_3(%rip), %xmm0
    movsd 48(%rsp), %xmm8
    mulsd %xmm0, %xmm8         /* a1 */
    
    movsd const_0_6(%rip), %xmm0
    movsd 56(%rsp), %xmm9
    mulsd %xmm0, %xmm9         /* a2 */
    
    movsd const_0_1(%rip), %xmm0
    movsd 64(%rsp), %xmm10
    mulsd %xmm0, %xmm10        /* a3 */
    
    movsd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    addsd %xmm10, %xmm0
    movsd const_1(%rip), %xmm12
    divsd %xmm0, %xmm12        /* inv */
    
    /* stencil polynomial for um */
    movsd const_neg1_6(%rip), %xmm0
    movsd 0(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_5_6(%rip), %xmm0
    movsd 8(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_2_6(%rip), %xmm0
    movsd 16(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm8, %xmm1         /* a1 * poly */
    movsd %xmm1, 88(%rsp)
    
    movsd const_2_6(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_5_6(%rip), %xmm0
    movsd 16(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_neg1_6(%rip), %xmm0
    movsd 24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm9, %xmm1
    movsd 88(%rsp), %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 88(%rsp)
    
    movsd const_11_6(%rip), %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_neg7_6(%rip), %xmm0
    movsd 24(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    movsd const_2_6(%rip), %xmm0
    movsd 32(%rsp), %xmm13
    mulsd %xmm0, %xmm13
    addsd %xmm13, %xmm1
    mulsd %xmm10, %xmm1
    movsd 88(%rsp), %xmm13
    addsd %xmm1, %xmm13
    movsd %xmm13, 88(%rsp)
    
    movsd 88(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 88(%rsp)      /* um */
    
    /* Apply flattening */
    movsd 40(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm13
    subsd 40(%rsp), %xmm13
    movsd 16(%rsp), %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm1
    movsd %xmm1, 88(%rsp)      /* um */
    
    /* Monotonicity check */
    movsd 80(%rsp), %xmm0      /* up */
    subsd 16(%rsp), %xmm0      /* up - s2 */
    movsd 16(%rsp), %xmm1      /* s2 */
    subsd 88(%rsp), %xmm1      /* s2 - um */
    mulsd %xmm1, %xmm0         /* product */
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm0
    jg .L_mono_ok2
    /* Set both to s2 */
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd %xmm0, 88(%rsp)
.L_mono_ok2:
    
    /* Store results */
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    movsd 80(%rsp), %xmm0
    movsd %xmm0, (%r8,%rax,8)   /* qp[7*i+v] = up */
    movsd 88(%rsp), %xmm0
    movsd %xmm0, (%rcx,%rax,8)  /* qm[7*i+v] = um */
    
    add $112, %rsp
    
    inc %r10
    jmp .L_v_loop
    
.L_v_loop_end:
    
    /* Floor densities and pressures */
    mov %r9, %rax
    imul $7, %rax
    
    /* qp density */
    movsd (%r8,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_d_ok
    movsd %xmm1, (%r8,%rax,8)
.L_qp_d_ok:
    
    /* qp pressure (index 4) */
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r8,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_p_ok
    movsd %xmm1, (%r8,%rax,8)
.L_qp_p_ok:
    
    /* qm density */
    mov %r9, %rax
    imul $7, %rax
    movsd (%rcx,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_d_ok
    movsd %xmm1, (%rcx,%rax,8)
.L_qm_d_ok:
    
    /* qm pressure */
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rcx,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_p_ok
    movsd %xmm1, (%rcx,%rax,8)
.L_qm_p_ok:
    
    inc %r9
    jmp .L_i_loop
    
.L_i_loop_end:
    
    mov %rbp, %rsp
    pop %rbp
    ret

.size spark_weno, . - spark_weno
