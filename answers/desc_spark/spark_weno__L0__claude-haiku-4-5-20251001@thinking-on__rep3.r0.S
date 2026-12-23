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
LC_0:           .double 0.0
LC_sign_mask:   .quad 0x8000000000000000

.text
.align 16
spark_weno:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp
    
    # Save parameters: n, q, flat, qm, qp, smalldens, smallpres
    mov     %rdi, -8(%rbp)      # n
    mov     %rsi, -16(%rbp)     # q
    mov     %rdx, -24(%rbp)     # flat
    mov     %rcx, -32(%rbp)     # qm
    mov     %r8, -40(%rbp)      # qp
    movsd   %xmm0, -48(%rbp)    # smalldens
    movsd   %xmm1, -56(%rbp)    # smallpres
    
    xor     %rbx, %rbx          # i = 0
    
.Louter_loop:
    mov     -8(%rbp), %r12
    cmp     %rbx, %r12
    jle     .Ldone_outer
    
    # Load flat[i]
    mov     -24(%rbp), %r13
    movsd   (%r13, %rbx, 8), %xmm15
    movsd   %xmm15, -64(%rbp)   # save flat[i]
    
    # Inner loop: v = 0 to 6
    xor     %r14, %r14          # v = 0
    
.Linner_loop:
    cmp     $7, %r14
    jge     .Lend_inner_loop
    
    # Calculate base index: 7 * (i + 2) + v
    mov     %rbx, %r15
    add     $2, %r15
    imul    $7, %r15
    add     %r14, %r15          # base index
    
    # Load stencil values
    mov     -16(%rbp), %r13
    movsd   -14(%r13, %r15), %xmm8   # s0
    movsd   -7(%r13, %r15), %xmm9    # s1
    movsd   (%r13, %r15), %xmm10     # s2
    movsd   7(%r13, %r15), %xmm11    # s3
    movsd   14(%r13, %r15), %xmm12   # s4
    
    # Store base index for later
    mov     %r15, -72(%rbp)
    
    # Calculate b1, b2, b3
    # b1: t = s0 - 2*s1 + s2
    movsd   %xmm8, %xmm0
    movsd   LC_2(%rip), %xmm1
    mulsd   %xmm9, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0       # t
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1        # t*t
    mulsd   LC_13_12(%rip), %xmm1
    
    # u = s0 - 4*s1 + 3*s2
    movsd   %xmm8, %xmm0
    movsd   LC_4(%rip), %xmm2
    mulsd   %xmm9, %xmm2
    subsd   %xmm2, %xmm0
    movsd   LC_3(%rip), %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   %xmm0, %xmm0        # u*u
    mulsd   LC_0_25(%rip), %xmm0
    addsd   %xmm0, %xmm1        # b1
    movsd   %xmm1, -80(%rbp)    # save b1
    
    # b2: t = s1 - 2*s2 + s3
    movsd   %xmm9, %xmm0
    movsd   LC_2(%rip), %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1        # t*t
    mulsd   LC_13_12(%rip), %xmm1
    
    # u = s1 - s3
    movsd   %xmm9, %xmm0
    subsd   %xmm11, %xmm0
    mulsd   %xmm0, %xmm0        # u*u
    mulsd   LC_0_25(%rip), %xmm0
    addsd   %xmm0, %xmm1        # b2
    movsd   %xmm1, -88(%rbp)    # save b2
    
    # b3: t = s2 - 2*s3 + s4
    movsd   %xmm10, %xmm0
    movsd   LC_2(%rip), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1        # t*t
    mulsd   LC_13_12(%rip), %xmm1
    
    # u = 3*s2 - 4*s3 + s4
    movsd   LC_3(%rip), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   LC_4(%rip), %xmm2
    mulsd   %xmm11, %xmm2
    subsd   %xmm2, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm0        # u*u
    mulsd   LC_0_25(%rip), %xmm0
    addsd   %xmm0, %xmm1        # b3
    movsd   %xmm1, -96(%rbp)    # save b3
    
    # tau = |b1 - b3|
    movsd   -80(%rbp), %xmm0    # b1
    movsd   -96(%rbp), %xmm1    # b3
    subsd   %xmm1, %xmm0        # b1 - b3
    movsd   %xmm0, %xmm1
    psrlq   $1, %xmm1           # abs
    psrlq   $63, %xmm0
    shlq    $63, %rax
    movq    %rax, %xmm2
    por     %xmm2, %xmm1
    movsd   %xmm1, (%rsp)       # save tau
    
    # Use simpler approach for abs
    xorpd   %xmm2, %xmm2
    movsd   -80(%rbp), %xmm0    # b1
    movsd   -96(%rbp), %xmm1    # b3
    subsd   %xmm1, %xmm0
    comisd  %xmm2, %xmm0
    jge     .Ltau_positive
    mulsd   LC_neg_1_6(%rip), %xmm0  # negate (using any neg constant)
    movsd   LC_neg_1_6(%rip), %xmm3
    divsd   %xmm3, %xmm0
    mulsd   LC_neg_1_6(%rip), %xmm0
.Ltau_positive:
    movsd   %xmm0, 8(%rsp)      # tau
    
    # Update b values: b = 1 + tau / (b + 1e-36)
    movsd   -80(%rbp), %xmm0    # b1
    addsd   LC_1e36(%rip), %xmm0
    movsd   8(%rsp), %xmm1      # tau
    divsd   %xmm0, %xmm1
    addsd   LC_1(%rip), %xmm1
    movsd   %xmm1, 16(%rsp)     # updated b1
    
    movsd   -88(%rbp), %xmm0    # b2
    addsd   LC_1e36(%rip), %xmm0
    movsd   8(%rsp), %xmm1      # tau
    divsd   %xmm0, %xmm1
    addsd   LC_1(%rip), %xmm1
    movsd   %xmm1, 24(%rsp)     # updated b2
    
    movsd   -96(%rbp), %xmm0    # b3
    addsd   LC_1e36(%rip), %xmm0
    movsd   8(%rsp), %xmm1      # tau
    divsd   %xmm0, %xmm1
    addsd   LC_1(%rip), %xmm1
    movsd   %xmm1, 32(%rsp)     # updated b3
    
    # Weights for up: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd   16(%rsp), %xmm0
    mulsd   LC_0_1(%rip), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   LC_0_6(%rip), %xmm1
    movsd   32(%rsp), %xmm2
    mulsd   LC_0_3(%rip), %xmm2
    
    movsd   %xmm0, 40(%rsp)     # a1_up
    movsd   %xmm1, 48(%rsp)     # a2_up
    movsd   %xmm2, 56(%rsp)     # a3_up
    
    # inv_up = 1 / (a1 + a2 + a3)
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   LC_1(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 64(%rsp)     # inv_up
    
    # Calculate up
    # up = inv * [a1 * (2/6*s0 - 7/6*s1 + 11/6*s2) + a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3) + a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)]
    xorpd   %xmm0, %xmm0
    
    # a1 contribution
    movsd   %xmm8, %xmm1
    mulsd   LC_2_6(%rip), %xmm1
    movsd   %xmm9, %xmm2
    mulsd   LC_neg_7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm10, %xmm2
    mulsd   LC_11_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   40(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    
    # a2 contribution
    movsd   %xmm9, %xmm1
    mulsd   LC_neg_1_6(%rip), %xmm1
    movsd   %xmm10, %xmm2
    mulsd   LC_5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm11, %xmm2
    mulsd   LC_2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   48(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    
    # a3 contribution
    movsd   %xmm10, %xmm1
    mulsd   LC_2_6(%rip), %xmm1
    movsd   %xmm11, %xmm2
    mulsd   LC_5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm12, %xmm2
    mulsd   LC_neg_1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   56(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   64(%rsp), %xmm0     # up * inv
    
    # Apply flattening: up = f * up + (1-f) * s2
    movsd   -64(%rbp), %xmm1    # f
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   LC_1(%rip), %xmm3
    subsd   %xmm1, %xmm3        # 1-f
    movsd   %xmm10, %xmm4       # s2
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 72(%rsp)     # up
    
    # Weights for um: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd   16(%rsp), %xmm0
    mulsd   LC_0_3(%rip), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   LC_0_6(%rip), %xmm1
    movsd   32(%rsp), %xmm2
    mulsd   LC_0_1(%rip), %xmm2
    
    movsd   %xmm0, 40(%rsp)     # a1_um
    movsd   %xmm1, 48(%rsp)     # a2_um
    movsd   %xmm2, 56(%rsp)     # a3_um
    
    # inv_um = 1 / (a1 + a2 + a3)
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movsd   LC_1(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 64(%rsp)     # inv_um
    
    # Calculate um
    xorpd   %xmm0, %xmm0
    
    # a1 contribution
    movsd   %xmm8, %xmm1
    mulsd   LC_neg_1_6(%rip), %xmm1
    movsd   %xmm9, %xmm2
    mulsd   LC_5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm10, %xmm2
    mulsd   LC_2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   40(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    
    # a2 contribution
    movsd   %xmm9, %xmm1
    mulsd   LC_2_6(%rip), %xmm1
    movsd   %xmm10, %xmm2
    mulsd   LC_5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm11, %xmm2
    mulsd   LC_neg_1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   48(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    
    # a3 contribution
    movsd   %xmm10, %xmm1
    mulsd   LC_11_6(%rip), %xmm1
    movsd   %xmm11, %xmm2
    mulsd   LC_neg_7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm12, %xmm2
    mulsd   LC_2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   56(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    
    mulsd   64(%rsp), %xmm0     # um * inv
    
    # Apply flattening: um = f * um + (1-f) * s2
    movsd   -64(%rbp), %xmm1    # f
    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   LC_1(%rip), %xmm3
    subsd   %xmm1, %xmm3
    movsd   %xmm10, %xmm4       # s2
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 80(%rsp)     # um
    
    # Monotonicity check: if (up - s2) * (s2 - um) <= 0
    movsd   72(%rsp), %xmm0     # up
    movsd   %xmm10, %xmm1       # s2
    subsd   %xmm1, %xmm0        # up - s2
    
    movsd   %xmm10, %xmm2       # s2
    movsd   80(%rsp), %xmm3     # um
    subsd   %xmm3, %xmm2        # s2 - um
    
    mulsd   %xmm2, %xmm0        # (up - s2) * (s2 - um)
    comisd  LC_0(%rip), %xmm0
    ja      .Lmonotone_ok
    
    # Not monotone: set up = um = s2
    movsd   %xmm10, %xmm1
    movsd   %xmm1, 72(%rsp)
    movsd   %xmm1, 80(%rsp)
    
.Lmonotone_ok:
    # Store results
    mov     -40(%rbp), %r13     # qp
    mov     -32(%rbp), %r12     # qm
    
    mov     %rbx, %rax
    imul    $7, %rax
    add     %r14, %rax          # 7*i + v
    
    movsd   72(%rsp), %xmm0     # up
    movsd   %xmm0, (%r13, %rax, 1)
    
    movsd   80(%rsp), %xmm0     # um
    movsd   %xmm0, (%r12, %rax, 1)
    
    inc     %r14
    jmp     .Linner_loop
    
.Lend_inner_loop:
    # Post-process: enforce minimum densities and pressures
    mov     %rbx, %rax
    imul    $7, %rax            # 7*i
    
    mov     -40(%rbp), %r13     # qp
    mov     -32(%rbp), %r12     # qm
    movsd   -48(%rbp), %xmm0    # smalldens
    movsd   -56(%rbp), %xmm1    # smallpres
    
    # qp[7*i + 0] (density)
    comisd  (%r13, %rax), %xmm0
    jbe     .Lqp_dens_ok
    movsd   %xmm0, (%r13, %rax)
.Lqp_dens_ok:
    
    # qp[7*i + 4] (pressure)
    comisd  32(%r13, %rax), %xmm1
    jbe     .Lqp_pres_ok
    movsd   %xmm1, 32(%r13, %rax)
.Lqp_pres_ok:
    
    # qm[7*i + 0] (density)
    comisd  (%r12, %rax), %xmm0
    jbe     .Lqm_dens_ok
    movsd   %xmm0, (%r12, %rax)
.Lqm_dens_ok:
    
    # qm[7*i + 4] (pressure)
    comisd  32(%r12, %rax), %xmm1
    jbe     .Lqm_pres_ok
    movsd   %xmm1, 32(%r12, %rax)
.Lqm_pres_ok:
    
    inc     %rbx
    jmp     .Louter_loop
    
.Ldone_outer:
    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
