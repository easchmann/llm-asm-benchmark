# spark_weno.S - x86-64, AT&T syntax, System V ABI
# Uses SSE2/AVX/AVX2 only

    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save scalar arguments
    movsd   %xmm0, -8(%rbp)     # smalldens
    movsd   %xmm1, -16(%rbp)    # smallpres
    
    # rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
    
    movq    %rdi, %r15          # i = 0 (loop counter)
    xorl    %r15d, %r15d
    
.Louter_loop:
    cmpq    %rdi, %r15
    jge     .Ldone
    
    # Load flat[i]
    movsd   (%rdx,%r15,8), %xmm7
    
    # Inner loop over v = 0..6
    xorl    %r14d, %r14d        # v = 0
    
.Lv_loop:
    cmpl    $7, %r14d
    jge     .Lpost_v
    
    # Calculate base offset: (i*7 + v)*8
    movq    %r15, %rax
    imulq   $7, %rax
    addq    %r14, %rax
    movq    %rax, %r13          # save index
    
    # Load s0..s4: q[7*(i-2)+v] through q[7*(i+2)+v]
    # offset = (i*7 + v + 7*(-2))*8 = (rax - 14)*8
    leaq    -112(%rsi,%rax,8), %r10  # points to s0
    movsd   (%r10), %xmm0       # s0
    movsd   8(%r10), %xmm1      # s1
    movsd   16(%r10), %xmm2     # s2
    movsd   24(%r10), %xmm3     # s3
    movsd   32(%r10), %xmm4     # s4
    
    # Save s2 for later
    movsd   %xmm2, -24(%rbp)
    
    # === Compute b1, b2, b3 ===
    
    # b1: t = s0 - 2s1 + s2, u = s0 - 4s1 + 3s2
    movapd  %xmm0, %xmm5
    addsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6        # t = s0 - 2s1
    addsd   %xmm2, %xmm6        # t = s0 - 2s1 + s2
    
    movapd  %xmm0, %xmm8
    movapd  %xmm1, %xmm9
    addsd   %xmm9, %xmm8
    addsd   %xmm9, %xmm8
    addsd   %xmm9, %xmm8        # s0 - 3s1
    subsd   %xmm1, %xmm8        # s0 - 4s1
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    addsd   %xmm9, %xmm8        # s0 - 4s1 + 3s2
    
    mulsd   %xmm6, %xmm6        # t^2
    mulsd   %xmm8, %xmm8        # u^2
    movsd   .Lc13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm6
    movsd   .Lc0_25(%rip), %xmm9
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm6        # b1 in xmm6
    
    # b2: t = s1 - 2s2 + s3, u = s1 - s3
    movapd  %xmm1, %xmm8
    movapd  %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    addsd   %xmm9, %xmm8
    movapd  %xmm1, %xmm10
    subsd   %xmm8, %xmm10       # t = s1 - 2s2
    addsd   %xmm3, %xmm10       # t = s1 - 2s2 + s3
    
    movapd  %xmm1, %xmm11
    subsd   %xmm3, %xmm11       # u = s1 - s3
    
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    movsd   .Lc13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm10
    movsd   .Lc0_25(%rip), %xmm9
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm10      # b2 in xmm10
    
    # b3: t = s2 - 2s3 + s4, u = 3s2 - 4s3 + s4
    movapd  %xmm2, %xmm11
    movapd  %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    addsd   %xmm12, %xmm11
    movapd  %xmm2, %xmm12
    subsd   %xmm11, %xmm12      # t = s2 - 2s3
    addsd   %xmm4, %xmm12       # t = s2 - 2s3 + s4
    
    movapd  %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm2, %xmm13       # 3*s2
    movapd  %xmm3, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm14
    movapd  %xmm3, %xmm14
    addsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm14      # 4*s3
    subsd   %xmm14, %xmm13      # 3s2 - 4s3
    addsd   %xmm4, %xmm13       # u = 3s2 - 4s3 + s4
    
    mulsd   %xmm12, %xmm12
    mulsd   %xmm13, %xmm13
    movsd   .Lc13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm12
    movsd   .Lc0_25(%rip), %xmm9
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm12      # b3 in xmm12
    
    # tau = |b1 - b3|
    movapd  %xmm6, %xmm13
    subsd   %xmm12, %xmm13
    andpd   .Labs_mask(%rip), %xmm13
    
    # Update b1, b2, b3
    # b1 = 1 + tau/(b1 + 1e-36)
    movapd  %xmm6, %xmm14
    addsd   .Lc_1e36(%rip), %xmm14
    movapd  %xmm13, %xmm15
    divsd   %xmm14, %xmm15
    addsd   .Lc_1(%rip), %xmm15
    movapd  %xmm15, %xmm6
    
    # b2 = 1 + tau/(b2 + 1e-36)
    movapd  %xmm10, %xmm14
    addsd   .Lc_1e36(%rip), %xmm14
    movapd  %xmm13, %xmm15
    divsd   %xmm14, %xmm15
    addsd   .Lc_1(%rip), %xmm15
    movapd  %xmm15, %xmm10
    
    # b3 = 1 + tau/(b3 + 1e-36)
    movapd  %xmm12, %xmm14
    addsd   .Lc_1e36(%rip), %xmm14
    movapd  %xmm13, %xmm15
    divsd   %xmm14, %xmm15
    addsd   .Lc_1(%rip), %xmm15
    movapd  %xmm15, %xmm12
    
    # === Compute up ===
    # a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd   .Lc0_1(%rip), %xmm13
    mulsd   %xmm6, %xmm13       # a1
    movapd  %xmm13, %xmm14      # save a1
    
    movsd   .Lc0_6(%rip), %xmm13
    mulsd   %xmm10, %xmm13      # a2
    movapd  %xmm13, %xmm15      # save a2
    
    movsd   .Lc0_3(%rip), %xmm13
    mulsd   %xmm12, %xmm13      # a3
    movapd  %xmm13, %xmm11      # save a3
    
    # inv = 1/(a1+a2+a3)
    movapd  %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    addsd   %xmm11, %xmm9
    movsd   .Lc_1(%rip), %xmm13
    divsd   %xmm9, %xmm13       # inv
    
    # up = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2)
    #    + inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
    #    + inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4)
    
    # term1
    movsd   .Lc2_6(%rip), %xmm9
    mulsd   %xmm0, %xmm9
    movsd   .Lcn7_6(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    addsd   %xmm8, %xmm9
    movsd   .Lc11_6(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm14, %xmm9
    mulsd   %xmm13, %xmm9
    movapd  %xmm9, %xmm5        # accumulate up
    
    # term2
    movsd   .Lcn1_6(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   .Lc5_6(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm9
    movsd   .Lc2_6(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm15, %xmm9
    mulsd   %xmm13, %xmm9
    addsd   %xmm9, %xmm5
    
    # term3
    movsd   .Lc2_6(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   .Lc5_6(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm9
    movsd   .Lcn1_6(%rip), %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm11, %xmm9
    mulsd   %xmm13, %xmm9
    addsd   %xmm9, %xmm5        # up in xmm5
    
    # up = f*up + (1-f)*s2
    movsd   -24(%rbp), %xmm9    # s2
    movapd  %xmm7, %xmm8
    mulsd   %xmm5, %xmm8        # f*up
    movsd   .Lc_1(%rip), %xmm5
    subsd   %xmm7, %xmm5        # 1-f
    mulsd   %xmm9, %xmm5        # (1-f)*s2
    addsd   %xmm8, %xmm5        # up final
    
    # === Compute um ===
    # a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd   .Lc0_3(%rip), %xmm8
    mulsd   %xmm6, %xmm8        # a1
    movapd  %xmm8, %xmm14
    
    movsd   .Lc0_6(%rip), %xmm8
    mulsd   %xmm10, %xmm8       # a2
    movapd  %xmm8, %xmm15
    
    movsd   .Lc0_1(%rip), %xmm8
    mulsd   %xmm12, %xmm8       # a3
    movapd  %xmm8, %xmm11
    
    # inv = 1/(a1+a2+a3)
    movapd  %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    addsd   %xmm11, %xmm9
    movsd   .Lc_1(%rip), %xmm13
    divsd   %xmm9, %xmm13       # inv
    
    # um = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
    #    + inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
    #    + inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4)
    
    # term1
    movsd   .Lcn1_6(%rip), %xmm9
    mulsd   %xmm0, %xmm9
    movsd   .Lc5_6(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    addsd   %xmm8, %xmm9
    movsd   .Lc2_6(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm14, %xmm9
    mulsd   %xmm13, %xmm9
    movapd  %xmm9, %xmm4        # accumulate um
    
    # term2
    movsd   .Lc2_6(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   .Lc5_6(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm9
    movsd   .Lcn1_6(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm15, %xmm9
    mulsd   %xmm13, %xmm9
    addsd   %xmm9, %xmm4
    
    # term3
    movsd   .Lc11_6(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   .Lcn7_6(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm9
    movsd   .Lc2_6(%rip), %xmm8
    mulsd   %xmm4, %xmm8        # wait, xmm4 was overwritten... use xmm4 for s4
    # Actually s4 is in xmm4 - let me reload it
    movsd   32(%r10), %xmm8
    mulsd   %xmm4, %xmm8
    addsd   %xmm8, %xmm9
    mulsd   %xmm11, %xmm9
    mulsd   %xmm13, %xmm9
    addsd   %xmm9, %xmm4        # um in xmm4
    
    # um = f*um + (1-f)*s2
    movsd   -24(%rbp), %xmm9    # s2
    movapd  %xmm7, %xmm8
    mulsd   %xmm4, %xmm8        # f*um
    movsd   .Lc_1(%rip), %xmm4
    subsd   %xmm7, %xmm4        # 1-f
    mulsd   %xmm9, %xmm4        # (1-f)*s2
    addsd   %xmm8, %xmm4        # um final
    
    # Check condition
    movsd   -24(%rbp), %xmm9    # s2
    movapd  %xmm4, %xmm8
    subsd   %xmm9, %xmm8        # s2 - um
    movapd  %xmm5, %xmm9
    subsd   -24(%rbp), %xmm9    # up - s2
    mulsd   %xmm8, %xmm9        # (up-s2)*(s2-um)
    xorps   %xmm8, %xmm8
    ucomisd %xmm8, %xmm9
    ja      .Lstore_ok
    
    # Set both to s2
    movsd   -24(%rbp), %xmm5
    movsd   -24(%rbp), %xmm4
    
.Lstore_ok:
    # Store qp[7*i+v] = up, qm[7*i+v] = um
    movq    %r13, %rax
    movsd   %xmm5, (%r8,%rax,8)    # qp
    movsd   %xmm4, (%rcx,%rax,8)   # qm
    
    incq    %r14
    jmp     .Lv_loop
    
.Lpost_v:
    # Apply clamps for this i
    movq    %r15, %rax
    imulq   $7, %rax
    
    # qp density
    movsd   (%r8,%rax,8), %xmm0
    movsd   -8(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_qp_d
    movsd   %xmm1, (%r8,%rax,8)
.Lskip_qp_d:
    # qp pressure (offset 4 = 32 bytes)
    movsd   32(%r8,%rax,8), %xmm0
    movsd   -16(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_qp_p
    movsd   %xmm1, 32(%r8,%rax,8)
.Lskip_qp_p:
    # qm density
    movsd   (%rcx,%rax,8), %xmm0
    movsd   -8(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_qm_d
    movsd   %xmm1, (%rcx,%rax,8)
.Lskip_qm_d:
    # qm pressure
    movsd   32(%rcx,%rax,8), %xmm0
    movsd   -16(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_qm_p
    movsd   %xmm1, 32(%rcx,%rax,8)
.Lskip_qm_p:
    
    incq    %r15
    jmp     .Louter_loop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lc13_12:  .double 1.0833333333333333
.Lc0_25:   .double 0.25
.Lc0_1:    .double 0.1
.Lc0_6:    .double 0.6
.Lc0_3:    .double 0.3
.Lc2_6:    .double 0.3333333333333333
.Lc5_6:    .double 0.8333333333333334
.Lc11_6:   .double 1.8333333333333333
.Lcn1_6:   .double -0.16666666666666666
.Lcn7_6:   .double -1.1666666666666667
.Lc_1:     .double 1.0
.Lc_1e36:  .double 1e-36
.Labs_mask: .quad 0x7fffffffffffffff
