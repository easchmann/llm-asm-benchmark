/* spark_weno.S */
.globl spark_weno

.text

spark_weno:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          /* alignment */

    /* Arguments:
       rdi = n
       rsi = q
       rdx = flat
       xmm0 = smalldens
       xmm1 = smallpres
       rcx = qm
       r8  = qp
    */

    movq    %rdi, %r15        /* n */
    testq   %r15, %r15
    jle     .Lend

    /* Save smalldens and smallpres in xmm14, xmm15 */
    movapd  %xmm0, %xmm14
    movapd  %xmm1, %xmm15

    /* Process cell by cell */
    xorl    %r14d, %r14d      /* i = 0 */

.Lcell_loop:
    /* Compute 7*i in r12 */
    movq    %r14, %r13
    leaq    (%r13,%r13,4), %r12   /* 5*i */
    leaq    (%r12,%r13), %r12     /* 6*i */
    addq    %r13, %r12            /* 7*i */

    /* Load flat[i] into xmm13 */
    movsd   (%rdx,%r13,8), %xmm13

    /* Iterate over 7 variables */
    xorl    %r11d, %r11d          /* var index v = 0 */

.Lvar_loop:
    /* Compute base offset = 7*i + v */
    leaq    (%r12,%r11), %rax

    /* Load s0..s4 */
    /* s0: q[7*(i-2)+v] = q[7*i - 14 + v] */
    leaq    -14(%rax), %rbx
    movsd   (%rsi,%rbx), %xmm0    /* s0 */

    /* s1: q[7*(i-1)+v] = q[7*i - 7 + v] */
    leaq    -7(%rax), %rbx
    movsd   (%rsi,%rbx), %xmm1    /* s1 */

    /* s2: q[7*i + v] = q[7*(i)+v] */
    movsd   (%rsi,%rax), %xmm2    /* s2 */

    /* s3: q[7*(i+1)+v] = q[7*i + 7 + v] */
    leaq    7(%rax), %rbx
    movsd   (%rsi,%rbx), %xmm3    /* s3 */

    /* s4: q[7*(i+2)+v] = q[7*i + 14 + v] */
    leaq    14(%rax), %rbx
    movsd   (%rsi,%rbx), %xmm4    /* s4 */

    /* Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movapd  %xmm0, %xmm5
    addsd   %xmm2, %xmm5          /* s0+s2 */
    movapd  %xmm1, %xmm6
    addsd   %xmm1, %xmm6          /* 2*s1 */
    subsd   %xmm6, %xmm5          /* s0-2s1+s2 */
    mulsd   %xmm5, %xmm5          /* square */
    mulsd   .L_13_12(%rip), %xmm5

    movapd  %xmm0, %xmm7
    movapd  %xmm1, %xmm8
    addsd   %xmm1, %xmm8          /* 2*s1 */
    addsd   %xmm1, %xmm8          /* 3*s1 */
    addsd   %xmm1, %xmm8          /* 4*s1 */
    subsd   %xmm8, %xmm7          /* s0-4s1 */
    movapd  %xmm2, %xmm8
    addsd   %xmm2, %xmm8          /* 2*s2 */
    addsd   %xmm2, %xmm8          /* 3*s2 */
    addsd   %xmm8, %xmm7          /* s0-4s1+3s2 */
    mulsd   %xmm7, %xmm7
    mulsd   .L_1_4(%rip), %xmm7
    addsd   %xmm5, %xmm7          /* b1 in xmm7 */

    /* Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd  %xmm1, %xmm5
    addsd   %xmm3, %xmm5          /* s1+s3 */
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6          /* 2*s2 */
    subsd   %xmm6, %xmm5          /* s1-2s2+s3 */
    mulsd   %xmm5, %xmm5
    mulsd   .L_13_12(%rip), %xmm5

    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6          /* s1-s3 */
    mulsd   %xmm6, %xmm6
    mulsd   .L_1_4(%rip), %xmm6
    addsd   %xmm5, %xmm6          /* b2 in xmm6 */

    /* Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movapd  %xmm2, %xmm5
    addsd   %xmm4, %xmm5          /* s2+s4 */
    movapd  %xmm3, %xmm8
    addsd   %xmm3, %xmm8          /* 2*s3 */
    subsd   %xmm8, %xmm5          /* s2-2s3+s4 */
    mulsd   %xmm5, %xmm5
    mulsd   .L_13_12(%rip), %xmm5

    movapd  %xmm2, %xmm8
    addsd   %xmm2, %xmm8          /* 2*s2 */
    addsd   %xmm2, %xmm8          /* 3*s2 */
    movapd  %xmm3, %xmm9
    addsd   %xmm3, %xmm9          /* 2*s3 */
    addsd   %xmm3, %xmm9          /* 3*s3 */
    addsd   %xmm3, %xmm9          /* 4*s3 */
    subsd   %xmm9, %xmm8          /* 3s2-4s3 */
    addsd   %xmm4, %xmm8          /* 3s2-4s3+s4 */
    mulsd   %xmm8, %xmm8
    mulsd   .L_1_4(%rip), %xmm8
    addsd   %xmm5, %xmm8          /* b3 in xmm8 */

    /* Compute tau = |b1 - b3| */
    movapd  %xmm7, %xmm5
    subsd   %xmm8, %xmm5
    andpd   .L_abs_mask(%rip), %xmm5   /* tau in xmm5 */

    /* Compute c1 = 1 + tau/(b1+1e-36) */
    movsd   .L_eps(%rip), %xmm9
    movapd  %xmm7, %xmm10
    addsd   %xmm9, %xmm10
    movapd  %xmm5, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .L_one(%rip), %xmm11   /* c1 in xmm11 */

    /* Compute c2 = 1 + tau/(b2+1e-36) */
    movapd  %xmm6, %xmm10
    addsd   %xmm9, %xmm10
    movapd  %xmm5, %xmm12
    divsd   %xmm10, %xmm12
    addsd   .L_one(%rip), %xmm12   /* c2 in xmm12 */

    /* Compute c3 = 1 + tau/(b3+1e-36) */
    movapd  %xmm8, %xmm10
    addsd   %xmm9, %xmm10
    movapd  %xmm5, %xmm13
    divsd   %xmm10, %xmm13
    addsd   .L_one(%rip), %xmm13   /* c3 in xmm13 */

    /* Right face weights: w1r=0.1*c1, w2r=0.6*c2, w3r=0.3*c3 */
    movapd  %xmm11, %xmm0          /* c1 copy */
    mulsd   .L_0_1(%rip), %xmm0    /* w1r */
    movapd  %xmm12, %xmm1
    mulsd   .L_0_6(%rip), %xmm1    /* w2r */
    movapd  %xmm13, %xmm2
    mulsd   .L_0_3(%rip), %xmm2    /* w3r */

    /* sum_r = w1r+w2r+w3r */
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3           /* sum_r in xmm3 */

    /* Compute right candidates:
       cr1 = (2*s0 - 7*s1 + 11*s2)/6
       cr2 = (-s1 + 5*s2 + 2*s3)/6
       cr3 = (2*s2 + 5*s3 - s4)/6   */
    /* cr1 */
    movapd  %xmm0, %xmm4           /* save w1r */
    movapd  %xmm0, %xmm10          /* save w1r for later */
    movapd  %xmm1, %xmm11          /* save w2r */
    movapd  %xmm2, %xmm12          /* save w3r */

    movapd  %xmm0, %xmm5
    addsd   %xmm0, %xmm5           /* 2*s0 */
    movapd  %xmm1, %xmm6
    mulsd   .L_7(%rip), %xmm6      /* 7*s1 */
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .L_11(%rip), %xmm6     /* 11*s2 */
    addsd   %xmm6, %xmm5
    mulsd   .L_1_6(%rip), %xmm5    /* cr1 in xmm5 */
    movapd  %xmm5, %xmm13          /* save cr1 */

    /* cr2 */
    movapd  %xmm1, %xmm5
    xorpd   .L_sign(%rip), %xmm5   /* -s1 */
    movapd  %xmm2, %xmm6
    mulsd   .L_5(%rip), %xmm6      /* 5*s2 */
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    addsd   %xmm3, %xmm6           /* 2*s3 */
    addsd   %xmm6, %xmm5
    mulsd   .L_1_6(%rip), %xmm5    /* cr2 in xmm5 */
    movapd  %xmm5, %xmm14          /* save cr2 */

    /* cr3 */
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5           /* 2*s2 */
    movapd  %xmm3, %xmm6
    mulsd   .L_5(%rip), %xmm6      /* 5*s3 */
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5           /* -s4 */
    mulsd   .L_1_6(%rip), %xmm5    /* cr3 in xmm5 */

    /* right = (w1r*cr1 + w2r*cr2 + w3r*cr3)/sum_r */
    movapd  %xmm10, %xmm0          /* w1r */
    mulsd   %xmm13, %xmm0          /* w1r*cr1 */
    movapd  %xmm11, %xmm1          /* w2r */
    mulsd   %xmm14, %xmm1          /* w2r*cr2 */
    addsd   %xmm0, %xmm1
    movapd  %xmm12, %xmm2          /* w3r */
    mulsd   %xmm5, %xmm2           /* w3r*cr3 */
    addsd   %xmm1, %xmm2
    divsd   %xmm3, %xmm2           /* right in xmm2 */

    /* Compute left weights: w1l=0.3*c1, w2l=0.6*c2, w3l=0.1*c3 */
    movapd  %xmm11, %xmm0          /* c1 */
    mulsd   .L_0_3(%rip), %xmm0    /* w1l */
    movapd  %xmm12, %xmm1          /* c2 */
    mulsd   .L_0_6(%rip), %xmm1    /* w2l */
    movapd  %xmm13, %xmm3          /* c3 */
    mulsd   .L_0_1(%rip), %xmm3    /* w3l */

    /* sum_l = w1l+w2l+w3l */
    movapd  %xmm0, %xmm4
    addsd   %xmm1, %xmm4
    addsd   %xmm3, %xmm4           /* sum_l in xmm4 */

    /* Compute left candidates:
       cl1 = (-s0 + 5*s1 + 2*s2)/6
       cl2 = (2*s1 + 5*s2 - s3)/6
       cl3 = (11*s2 - 7*s3 + 2*s4)/6 */
    /* cl1 */
    movapd  %xmm0, %xmm5           /* -s0 */
    xorpd   .L_sign(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .L_5(%rip), %xmm6      /* 5*s1 */
    addsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6           /* 2*s2 */
    addsd   %xmm6, %xmm5
    mulsd   .L_1_6(%rip), %xmm5    /* cl1 in xmm5 */
    movapd  %xmm5, %xmm13          /* save cl1 */

    /* cl2 */
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5           /* 2*s1 */
    movapd  %xmm2, %xmm6
    mulsd   .L_5(%rip), %xmm6      /* 5*s2 */
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5           /* -s3 */
    mulsd   .L_1_6(%rip), %xmm5    /* cl2 in xmm5 */
    movapd  %xmm5, %xmm14          /* save cl2 */

    /* cl3 */
    movapd  %xmm2, %xmm5
    mulsd   .L_11(%rip), %xmm5     /* 11*s2 */
    movapd  %xmm3, %xmm6
    mulsd   .L_7(%rip), %xmm6      /* 7*s3 */
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    addsd   %xmm4, %xmm6           /* 2*s4 */
    addsd   %xmm6, %xmm5
    mulsd   .L_1_6(%rip), %xmm5    /* cl3 in xmm5 */

    /* left = (w1l*cl1 + w2l*cl2 + w3l*cl3)/sum_l */
    mulsd   %xmm13, %xmm0          /* w1l*cl1 */
    mulsd   %xmm14, %xmm1          /* w2l*cl2 */
    addsd   %xmm0, %xmm1
    mulsd   %xmm5, %xmm3           /* w3l*cl3 */
    addsd   %xmm1, %xmm3
    divsd   %xmm4, %xmm3           /* left in xmm3 */

    /* Mix with cell value: face = flat[i]*face + (1-flat[i])*s2 */
    /* right_mixed = flat*s2? Actually: face = flat*face + (1-flat)*s2 */
    movapd  %xmm13, %xmm0          /* flat */
    mulsd   %xmm2, %xmm0           /* flat*right */
    movapd  %xmm13, %xmm1
    movsd   .L_one(%rip), %xmm6
    subsd   %xmm1, %xmm6           /* 1-flat */
    mulsd   %xmm2, %xmm6           /* (1-flat)*s2 */
    addsd   %xmm0, %xmm6           /* right_mixed in xmm6 */

    movapd  %xmm13, %xmm0          /* flat */
    mulsd   %xmm3, %xmm0           /* flat*left */
    movapd  %xmm13, %xmm1
    movsd   .L_one(%rip), %xmm7
    subsd   %xmm1, %xmm7           /* 1-flat */
    mulsd   %xmm2, %xmm7           /* (1-flat)*s2 */
    addsd   %xmm0, %xmm7           /* left_mixed in xmm7 */

    /* Check monotonicity: if (right-s2)*(s2-left) <= 0, both = s2 */
    movapd  %xmm6, %xmm0
    subsd   %xmm2, %xmm0           /* right-s2 */
    movapd  %xmm2, %xmm1
    subsd   %xmm7, %xmm1           /* s2-left */
    mulsd   %xmm1, %xmm0           /* product */
    xorpd   .L_sign(%rip), %xmm0   /* check sign */
    movapd  %xmm0, %xmm1
    andpd   .L_abs_mask(%rip), %xmm1
    /* If product <= 0, use s2 for both */
    comisd  .L_zero(%rip), %xmm0
    jbe    .L_use_cell

    /* Store right face */
    movapd  %xmm6, %xmm2           /* right_mixed */
    movapd  %xmm7, %xmm3           /* left_mixed */
    jmp    .L_store

.L_use_cell:
    movapd  %xmm2, %xmm2           /* s2 */
    movapd  %xmm2, %xmm3           /* s2 */

.L_store:
    /* Apply positivity: density >= smalldens, pressure >= smallpres */
    /* We don't know which variables are density (0) and pressure (4) in this loop,
       so we check v: if v==0 or v==4, apply minimum */
    cmpq    $0, %r11
    je      .L_apply_min
    cmpq    $4, %r11
    je      .L_apply_min
    jmp     .L_no_min

.L_apply_min:
    /* Apply minimum to both right and left */
    movapd  %xmm14, %xmm0          /* smalldens or smallpres */
    comisd  %xmm0, %xmm2
    jae     .L_right_ok
    movapd  %xmm0, %xmm2
.L_right_ok:
    comisd  %xmm0, %xmm3
    jae     .L_left_ok
    movapd  %xmm0, %xmm3
.L_left_ok:

.L_no_min:
    /* Store qm[7*i+v] = left_mixed */
    leaq    (%rcx,%rax), %rbx
    movsd   %xmm3, (%rbx)
    /* Store qp[7*i+v] = right_mixed */
    leaq    (%r8,%rax), %rbx
    movsd   %xmm2, (%rbx)

    /* Increment variable index */
    incq    %r11
    cmpq    $7, %r11
    jl      .Lvar_loop

    /* Increment cell index */
    incq    %r14
    cmpq    %r15, %r14
    jl      .Lcell_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.L_13_12: .double 1.0833333333333333
.L_1_4:   .double 0.25
.L_eps:   .double 1e-36
.L_one:   .double 1.0
.L_0_1:   .double 0.1
.L_0_6:   .double 0.6
.L_0_3:   .double 0.3
.L_1_6:   .double 0.16666666666666666
.L_7:     .double 7.0
.L_11:    .double 11.0
.L_5:     .double 5.0
.L_abs_mask: .octa 0x7fffffffffffffff
.L_sign:  .octa 0x8000000000000000
.L_zero:  .double 0.0
