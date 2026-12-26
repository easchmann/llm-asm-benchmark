.globl spark_weno

.section .rodata
.align 8
LC_13_12:       .double 1.0833333333333333
LC_0_25:        .double 0.25
LC_1e36:        .double 1e-36
LC_1:           .double 1.0
LC_2:           .double 2.0
LC_3:           .double 3.0
LC_4:           .double 4.0
LC_0_1:         .double 0.1
LC_0_3:         .double 0.3
LC_0_6:         .double 0.6
LC_neg_1_6:     .double -0.16666666666666667
LC_2_6:         .double 0.33333333333333333
LC_5_6:         .double 0.83333333333333333
LC_neg_7_6:     .double -1.1666666666666667
LC_11_6:        .double 1.8333333333333333

.text
.align 16
spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $128, %rsp
    
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8, 32(%rsp)
    movsd   %xmm0, 40(%rsp)
    movsd   %xmm1, 48(%rsp)
    
    xorq    %rbx, %rbx
    
.Louter_loop:
    cmpq    0(%rsp), %rbx
    jge     .Ldone
    
    movq    16(%rsp), %rax
    movsd   (%rax, %rbx, 8), %xmm0
    movsd   %xmm0, 56(%rsp)
    
    xorq    %r14, %r14
    
.Linner_loop:
    cmpq    $7, %r14
    jge     .Lend_inner
    
    movq    %rbx, %r15
    imulq   $7, %r15
    addq    %r14, %r15
    
    movq    8(%rsp), %rax
    movsd   (%rax, %r15, 8), %xmm8
    movsd   56(%rax, %r15, 8), %xmm9
    movsd   112(%rax, %r15, 8), %xmm10
    movsd   168(%rax, %r15, 8), %xmm11
    movsd   224(%rax, %r15, 8), %xmm12
    
    movsd   %xmm8, %xmm0
    movsd   LC_2(%rip), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   LC_13_12(%rip), %xmm1
    
    movsd   %xmm8, %xmm0
    movsd   LC_4(%rip), %xmm2
    mulsd   %xmm9, %xmm2
    subsd   %xmm2, %xmm0
    movsd   LC_3(%rip), %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   LC_0_25(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 64(%rsp)
    
    movsd   %xmm9, %xmm0
    movsd   LC_2(%rip), %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   LC_13_12(%rip), %xmm1
    
    movsd   %xmm9, %xmm0
    subsd   %xmm11, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   LC_0_25(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 72(%rsp)
    
    movsd   %xmm10, %xmm0
    movsd   LC_2(%rip), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   LC_13_12(%rip), %xmm1
    
    movsd   LC_3(%rip), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   LC_4(%rip), %xmm2
    mulsd   %xmm11, %xmm2
    subsd   %xmm2, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   LC_0_25(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 80(%rsp)
    
    movsd   64(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jge     .Ltau_pos
    xorpd   %xmm1, %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm0
.Ltau_pos:
    movsd   %xmm0, 88(%rsp)
    
    movsd   64(%rsp), %xmm0
    addsd   LC_1e36(%rip), %xmm0
    movsd   88(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   LC_1(%rip), %xmm1
    movsd   %xmm1, 64(%rsp)
    
    movsd   72(%rsp), %xmm0
    addsd   LC_1e36(%rip), %xmm0
    movsd   88(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   LC_1(%rip), %xmm1
    movsd   %xmm1, 72(%rsp)
    
    movsd   80(%rsp), %xmm0
    addsd   LC_1e36(%rip), %xmm0
    movsd   88(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   LC_1(%rip), %xmm1
    movsd   %xmm1, 80(%rsp)
    
    movsd   64(%rsp), %xmm0
    mulsd   LC_0_1(%rip), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   LC_0_6(%rip), %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   LC_0_3(%rip), %xmm2
    
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   LC_1(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 112(%rsp)
    
    movsd   64(%rsp), %xmm0
    mulsd   LC_0_1(%rip), %xmm0
    xorpd   %xmm3, %xmm3
    
    movsd   %xmm8, %xmm4
    mulsd   LC_2_6(%rip), %xmm4
    movsd   %xmm9, %xmm5
    mulsd   LC_neg_7_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm10, %xmm5
    mulsd   LC_11_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm3
    
    movsd   72(%rsp), %xmm0
    mulsd   LC_0_6(%rip), %xmm0
    
    movsd   %xmm9, %xmm4
    mulsd   LC_neg_1_6(%rip), %xmm4
    movsd   %xmm10, %xmm5
    mulsd   LC_5_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm11, %xmm5
    mulsd   LC_2_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm3
    
    movsd   80(%rsp), %xmm0
    mulsd   LC_0_3(%rip), %xmm0
    
    movsd   %xmm10, %xmm4
    mulsd   LC_2_6(%rip), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   LC_5_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   LC_neg_1_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm3
    
    mulsd   112(%rsp), %xmm3
    
    movsd   56(%rsp), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   LC_1(%rip), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 96(%rsp)
    
    movsd   64(%rsp), %xmm0
    mulsd   LC_0_3(%rip), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   LC_0_6(%rip), %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   LC_0_1(%rip), %xmm2
    
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   LC_1(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 112(%rsp)
    
    movsd   64(%rsp), %xmm0
    mulsd   LC_0_3(%rip), %xmm0
    xorpd   %xmm3, %xmm3
    
    movsd   %xmm8, %xmm4
    mulsd   LC_neg_1_6(%rip), %xmm4
    movsd   %xmm9, %xmm5
    mulsd   LC_5_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm10, %xmm5
    mulsd   LC_2_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm3
    
    movsd   72(%rsp), %xmm0
    mulsd   LC_0_6(%rip), %xmm0
    
    movsd   %xmm9, %xmm4
    mulsd   LC_2_6(%rip), %xmm4
    movsd   %xmm10, %xmm5
    mulsd   LC_5_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm11, %xmm5
    mulsd   LC_neg_1_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm3
    
    movsd   80(%rsp), %xmm0
    mulsd   LC_0_1(%rip), %xmm0
    
    movsd   %xmm10, %xmm4
    mulsd   LC_11_6(%rip), %xmm4
    movsd   %xmm11, %xmm5
    mulsd   LC_neg_7_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   LC_2_6(%rip), %xmm5
    addsd   %xmm5, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   %xmm4, %xmm3
    
    mulsd   112(%rsp), %xmm3
    
    movsd   56(%rsp), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   LC_1(%rip), %xmm2
    subsd   %xmm0, %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 104(%rsp)
    
    movsd   96(%rsp), %xmm0
    subsd   %xmm10, %xmm0
    movsd   %xmm10, %xmm1
    movsd   104(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lmonotone_ok
    
    movsd   %xmm10, %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   %xmm0, 104(%rsp)
    
.Lmonotone_ok:
    movq    %rbx, %rax
    imulq   $7, %rax
    addq    %r14, %rax
    
    movq    32(%rsp), %r13
    movq    24(%rsp), %r12
    
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, (%r13, %rax, 8)
    
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, (%r12, %rax, 8)
    
    incq    %r14
    jmp     .Linner_loop
    
.Lend_inner:
    movq    %rbx, %rax
    imulq   $7, %rax
    
    movq    32(%rsp), %r13
    movq    24(%rsp), %r12
    movsd   40(%rsp), %xmm0
    movsd   48(%rsp), %xmm1
    
    movsd   (%r13, %rax, 8), %xmm2
    comisd  %xmm0, %xmm2
    jae     .Lqp_dens_ok
    movsd   %xmm0, (%r13, %rax, 8)
.Lqp_dens_ok:
    
    movsd   32(%r13, %rax, 8), %xmm2
    comisd  %xmm1, %xmm2
    jae     .Lqp_pres_ok
    movsd   %xmm1, 32(%r13, %rax, 8)
.Lqp_pres_ok:
    
    movsd   (%r12, %rax, 8), %xmm2
    comisd  %xmm0, %xmm2
    jae     .Lqm_dens_ok
    movsd   %xmm0, (%r12, %rax, 8)
.Lqm_dens_ok:
    
    movsd   32(%r12, %rax, 8), %xmm2
    comisd  %xmm1, %xmm2
    jae     .Lqm_pres_ok
    movsd   %xmm1, 32(%r12, %rax, 8)
.Lqm_pres_ok:
    
    incq    %rbx
    jmp     .Louter_loop
    
.Ldone:
    add     $128, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
