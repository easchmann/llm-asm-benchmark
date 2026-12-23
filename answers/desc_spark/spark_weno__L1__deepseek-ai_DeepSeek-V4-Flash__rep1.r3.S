.text
.globl spark_weno
spark_weno:
    # args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    
    # Save callee-saved registers and frame pointer
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $0x200, %rsp
    
    # Save smalldens and smallpres constants
    movsd  %xmm0, -24(%rbp)   # smalldens
    movsd  %xmm1, -32(%rbp)   # smallpres
    
    # Load constants into XMM registers
    movsd  .Lc13_12(%rip), %xmm13   # 13/12
    movsd  .Lc1_4(%rip), %xmm14     # 1/4
    movsd  .Lc1e36(%rip), %xmm12    # 1e-36
    movsd  .Lc1_6(%rip), %xmm11     # 1/6
    movsd  .Lc0_1(%rip), %xmm10     # 0.1
    movsd  .Lc0_6(%rip), %xmm9      # 0.6
    movsd  .Lc0_3(%rip), %xmm8      # 0.3
    movsd  .Lc1_0(%rip), %xmm7      # 1.0
    
    xor    %r9d, %r9d              # i = 0
    
.Li_loop:
    cmp    %rdi, %r9
    jae    .Lend_i
    
    # Load flat[i]
    movsd  (%rdx,%r9,8), %xmm0
    movsd  %xmm0, -40(%rbp)        # store f
    
    # Loop over 7 variables
    xor    %r10d, %r10d            # v = 0
    
.Lv_loop:
    cmp    $7, %r10d
    jae    .Lend_v
    
    # Compute index = 7*i + v
    mov    %r9, %r11
    imul   $7, %r11, %r11
    add    %r10, %r11              # r11 = 7*i + v
    
    # Load s0..s4 = q[7*(i-2)+v] .. q[7*(i+2)+v]
    movsd  (%rsi,%r11,8), %xmm0    # s0 (cell i-2, q index = 7*i+v)
    lea    7(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm1    # s1 (cell i-1)
    lea    14(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm2    # s2 (cell i)
    lea    21(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm3    # s3 (cell i+1)
    lea    28(%r11), %r12
    movsd  (%rsi,%r12,8), %xmm4    # s4 (cell i+2)
    
    # Save s0..s4 in memory for later use
    movsd  %xmm0, -48(%rbp)        # s0
    movsd  %xmm1, -56(%rbp)        # s1
    movsd  %xmm2, -64(%rbp)        # s2
    movsd  %xmm3, -72(%rbp)        # s3
    movsd  %xmm4, -80(%rbp)        # s4
    
    # ---- Compute b1 ----
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    # term1: s0 - 2*s1 + s2
    movsd  -48(%rbp), %xmm0
    movsd  -56(%rbp), %xmm1
    movsd  -64(%rbp), %xmm2
    
    movsd  %xmm1, %xmm3
    addsd  %xmm1, %xmm3            # 2*s1
    movsd  %xmm0, %xmm4
    subsd  %xmm3, %xmm4            # s0 - 2*s1
    addsd  %xmm2, %xmm4            # s0 - 2*s1 + s2
    movsd  %xmm4, %xmm5
    mulsd  %xmm4, %xmm5            # (s0-2s1+s2)^2
    mulsd  %xmm13, %xmm5           # 13/12 *
    
    # term2: s0 - 4*s1 + 3*s2
    movsd  %xmm1, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm1, %xmm3            # 4*s1
    movsd  %xmm0, %xmm4
    subsd  %xmm3, %xmm4            # s0 - 4*s1
    movsd  %xmm2, %xmm3
    addsd  %xmm2, %xmm3
    addsd  %xmm2, %xmm3            # 3*s2
    addsd  %xmm3, %xmm4            # s0-4s1+3s2
    movsd  %xmm4, %xmm3
    mulsd  %xmm4, %xmm3            # (s0-4s1+3s2)^2
    mulsd  %xmm14, %xmm3           # 1/4 *
    addsd  %xmm3, %xmm5            # b1
    
    movsd  %xmm5, -88(%rbp)        # store b1
    
    # ---- Compute b2 ----
    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd  -56(%rbp), %xmm0
    movsd  -64(%rbp), %xmm1
    movsd  -72(%rbp), %xmm2
    
    # term1: s1 - 2*s2 + s3
    movsd  %xmm1, %xmm3
    addsd  %xmm1, %xmm3            # 2*s2
    movsd  %xmm0, %xmm4
    subsd  %xmm3, %xmm4            # s1 - 2*s2
    addsd  %xmm2, %xmm4            # s1 - 2*s2 + s3
    movsd  %xmm4, %xmm5
    mulsd  %xmm4, %xmm5            # square
    mulsd  %xmm13, %xmm5           # 13/12 *
    
    # term2: s1 - s3
    movsd  %xmm0, %xmm4
    subsd  %xmm2, %xmm4            # s1 - s3
    movsd  %xmm4, %xmm3
    mulsd  %xmm4, %xmm3            # square
    mulsd  %xmm14, %xmm3           # 1/4 *
    addsd  %xmm3, %xmm5            # b2
    
    movsd  %xmm5, -96(%rbp)        # store b2
    
    # ---- Compute b3 ----
    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd  -64(%rbp), %xmm0
    movsd  -72(%rbp), %xmm1
    movsd  -80(%rbp), %xmm2
    
    # term1: s2 - 2*s3 + s4
    movsd  %xmm1, %xmm3
    addsd  %xmm1, %xmm3            # 2*s3
    movsd  %xmm0, %xmm4
    subsd  %xmm3, %xmm4            # s2 - 2*s3
    addsd  %xmm2, %xmm4            # s2 - 2*s3 + s4
    movsd  %xmm4, %xmm5
    mulsd  %xmm4, %xmm5            # square
    mulsd  %xmm13, %xmm5           # 13/12 *
    
    # term2: 3*s2 - 4*s3 + s4
    movsd  %xmm0, %xmm3
    addsd  %xmm0, %xmm3
    addsd  %xmm0, %xmm3            # 3*s2
    movsd  %xmm1, %xmm4
    addsd  %xmm1, %xmm4
    addsd  %xmm1, %xmm4
    addsd  %xmm1, %xmm4            # 4*s3
    subsd  %xmm4, %xmm3            # 3*s2 - 4*s3
    addsd  %xmm2, %xmm3            # + s4
    movsd  %xmm3, %xmm4
    mulsd  %xmm3, %xmm4            # square
    mulsd  %xmm14, %xmm4           # 1/4 *
    addsd  %xmm4, %xmm5            # b3
    
    movsd  %xmm5, -104(%rbp)       # store b3
    
    # ---- Compute tau = |b1 - b3| ----
    movsd  -88(%rbp), %xmm0
    movsd  -104(%rbp), %xmm1
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, -112(%rbp)       # tau
    
    # ---- Compute c1, c2, c3 ----
    # ck = 1 + tau/(bk + 1e-36)
    movsd  -88(%rbp), %xmm0
    addsd  %xmm12, %xmm0           # b1 + 1e-36
    movsd  -112(%rbp), %xmm1
    divsd  %xmm0, %xmm1            # tau/(b1+eps)
    addsd  %xmm7, %xmm1            # +1
    movsd  %xmm1, -120(%rbp)       # c1
    
    movsd  -96(%rbp), %xmm0
    addsd  %xmm12, %xmm0           # b2 + 1e-36
    movsd  -112(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  %xmm7, %xmm1            # +1
    movsd  %xmm1, -128(%rbp)       # c2
    
    movsd  -104(%rbp), %xmm0
    addsd  %xmm12, %xmm0           # b3 + 1e-36
    movsd  -112(%rbp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  %xmm7, %xmm1            # +1
    movsd  %xmm1, -136(%rbp)       # c3
    
    # ---- Right face weights: d1=0.1, d2=0.6, d3=0.3 ----
    movsd  -120(%rbp), %xmm0
    mulsd  %xmm10, %xmm0           # 0.1*c1
    movsd  %xmm0, -144(%rbp)       # a1r
    movsd  -128(%rbp), %xmm0
    mulsd  %xmm9, %xmm0            # 0.6*c2
    movsd  %xmm0, -152(%rbp)       # a2r
    movsd  -136(%rbp), %xmm0
    mulsd  %xmm8, %xmm0            # 0.3*c3
    movsd  %xmm0, -160(%rbp)       # a3r
    
    movsd  -144(%rbp), %xmm0
    addsd  -152(%rbp), %xmm0
    addsd  -160(%rbp), %xmm0       # sum_a
    movsd  %xmm7, %xmm1
    divsd  %xmm0, %xmm1            # 1/sum
    movsd  -144(%rbp), %xmm2
    mulsd  %xmm1, %xmm2            # w1r
    movsd  %xmm2, -168(%rbp)
    movsd  -152(%rbp), %xmm3
    mulsd  %xmm1, %xmm3            # w2r
    movsd  %xmm3, -176(%rbp)
    movsd  -160(%rbp), %xmm4
    mulsd  %xmm1, %xmm4            # w3r
    movsd  %xmm4, -184(%rbp)
    
    # Compute r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    movsd  -48(%rbp), %xmm0        # s0
    movsd  -56(%rbp), %xmm1        # s1
    movsd  -64(%rbp), %xmm2        # s2
    movsd  -72(%rbp), %xmm3        # s3
    movsd  -80(%rbp), %xmm4        # s4
    
    # term1: 2s0 - 7s1 + 11s2
    movsd  %xmm0, %xmm5
    addsd  %xmm0, %xmm5            # 2s0
    movsd  %xmm1, %xmm6
    mulsd  %xmm7, %xmm6            # 7s1 (using 1.0 * 7 = 7)
    movsd  %xmm6, -192(%rbp)       # temporary
    movsd  -192(%rbp), %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6            # 7*s1
    subsd  %xmm6, %xmm5            # 2s0 - 7s1
    movsd  %xmm2, %xmm6
    mulsd  %xmm7, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6            # 11*s2
    addsd  %xmm6, %xmm5            # 2s0-7s1+11s2
    mulsd  %xmm11, %xmm5           # /6
    mulsd  -168(%rbp), %xmm5       # *w1r
    movsd  %xmm5, -200(%rbp)       # accumulator
    
    # term2: -s1 + 5s2 + 2s3
    movsd  %xmm7, %xmm5
    subsd  %xmm1, %xmm5            # -s1
    movsd  %xmm2, %xmm6
    mulsd  %xmm7, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6            # 5s2
    addsd  %xmm5, %xmm6            # -s1+5s2
    movsd  %xmm3, %xmm5
    addsd  %xmm3, %xmm5            # 2s3
    addsd  %xmm5, %xmm6            # -s1+5s2+2s3
    mulsd  %xmm11, %xmm6           # /6
    mulsd  -176(%rbp), %xmm6       # *w2r
    addsd  -200(%rbp), %xmm6       # accumulate
    
    # term3: 2s2 + 5s3 - s4
    movsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5            # 2s2
    movsd  %xmm3, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0            # 5s3
    addsd  %xmm0, %xmm5            # 2s2+5s3
    subsd  %xmm4, %xmm5            # -s4
    mulsd  %xmm11, %xmm5           # /6
    mulsd  -184(%rbp), %xmm5       # *w3r
    addsd  %xmm5, %xmm6            # r
    
    # r = f*r + (1-f)*s2
    movsd  -40(%rbp), %xmm0        # f
    movsd  %xmm7, %xmm1
    subsd  %xmm0, %xmm1            # 1-f
    mulsd  %xmm0, %xmm6            # f*r
    movsd  -64(%rbp), %xmm2        # s2
    mulsd  %xmm1, %xmm2            # (1-f)*s2
    addsd  %xmm2, %xmm6            # r
    movsd  %xmm6, -208(%rbp)       # store r
    
    # ---- Left face weights: d1=0.3, d2=0.6, d3=0.1 ----
    movsd  -120(%rbp), %xmm0
    mulsd  %xmm8, %xmm0            # 0.3*c1
    movsd  %xmm0, -216(%rbp)       # a1l
    movsd  -128(%rbp), %xmm0
    mulsd  %xmm9, %xmm0            # 0.6*c2
    movsd  %xmm0, -224(%rbp)       # a2l
    movsd  -136(%rbp), %xmm0
    mulsd  %xmm10, %xmm0           # 0.1*c3
    movsd  %xmm0, -232(%rbp)       # a3l
    
    movsd  -216(%rbp), %xmm0
    addsd  -224(%rbp), %xmm0
    addsd  -232(%rbp), %xmm0       # sum_a
    movsd  %xmm7, %xmm1
    divsd  %xmm0, %xmm1            # 1/sum
    movsd  -216(%rbp), %xmm2
    mulsd  %xmm1, %xmm2            # w1l
    movsd  %xmm2, -240(%rbp)
    movsd  -224(%rbp), %xmm3
    mulsd  %xmm1, %xmm3            # w2l
    movsd  %xmm3, -248(%rbp)
    movsd  -232(%rbp), %xmm4
    mulsd  %xmm1, %xmm4            # w3l
    movsd  %xmm4, -256(%rbp)
    
    # Compute l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    movsd  -48(%rbp), %xmm0        # s0
    movsd  -56(%rbp), %xmm1        # s1
    movsd  -64(%rbp), %xmm2        # s2
    movsd  -72(%rbp), %xmm3        # s3
    movsd  -80(%rbp), %xmm4        # s4
    
    # term1: -s0 + 5s1 + 2s2
    movsd  %xmm7, %xmm5
    subsd  %xmm0, %xmm5            # -s0
    movsd  %xmm1, %xmm6
    mulsd  %xmm7, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6            # 5s1
    addsd  %xmm6, %xmm5            # -s0+5s1
    movsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6            # 2s2
    addsd  %xmm6, %xmm5            # -s0+5s1+2s2
    mulsd  %xmm11, %xmm5           # /6
    mulsd  -240(%rbp), %xmm5       # *w1l
    movsd  %xmm5, -264(%rbp)       # accumulator
    
    # term2: 2s1 + 5s2 - s3
    movsd  %xmm1, %xmm5
    addsd  %xmm1, %xmm5            # 2s1
    movsd  %xmm2, %xmm6
    mulsd  %xmm7, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6            # 5s2
    addsd  %xmm6, %xmm5            # 2s1+5s2
    subsd  %xmm3, %xmm5            # -s3
    mulsd  %xmm11, %xmm5           # /6
    mulsd  -248(%rbp), %xmm5       # *w2l
    addsd  -264(%rbp), %xmm5       # accumulate
    
    # term3: 11s2 - 7s3 + 2s4
    movsd  %xmm2, %xmm6
    mulsd  %xmm7, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6            # 11s2
    movsd  %xmm3, %xmm0
    mulsd  %xmm7, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm3, %xmm0            # 7s3
    subsd  %xmm0, %xmm6            # 11s2 - 7s3
    movsd  %xmm4, %xmm0
    addsd  %xmm4, %xmm0            # 2s4
    addsd  %xmm0, %xmm6            # 11s2-7s3+2s4
    mulsd  %xmm11, %xmm6           # /6
    mulsd  -256(%rbp), %xmm6       # *w3l
    addsd  %xmm5, %xmm6            # l
    
    # l = f*l + (1-f)*s2
    movsd  -40(%rbp), %xmm0        # f
    movsd  %xmm7, %xmm1
    subsd  %xmm0, %xmm1            # 1-f
    mulsd  %xmm0, %xmm6            # f*l
    movsd  -64(%rbp), %xmm2        # s2
    mulsd  %xmm1, %xmm2            # (1-f)*s2
    addsd  %xmm2, %xmm6            # l
    movsd  %xmm6, -272(%rbp)       # store l
    
    # ---- Monotonicity check: (r-s2)*(s2-l) <= 0 ----
    movsd  -208(%rbp), %xmm0       # r
    movsd  -64(%rbp), %xmm1        # s2
    subsd  %xmm1, %xmm0            # r-s2
    movsd  -272(%rbp), %xmm2       # l
    subsd  %xmm2, %xmm1            # s2-l
    mulsd  %xmm1, %xmm0            # product
    xorpd  %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    ja     .L_no_clamp
    movsd  -64(%rbp), %xmm0        # s2
    movsd  %xmm0, -208(%rbp)       # r = s2
    movsd  %xmm0, -272(%rbp)       # l = s2
.L_no_clamp:
    
    # ---- Write outputs ----
    mov    %r9, %r11
    imul   $7, %r11, %r11
    add    %r10, %r11
    movsd  -208(%rbp), %xmm0
    movsd  %xmm0, (%r8,%r11,8)     # qp[7*i+v] = r
    movsd  -272(%rbp), %xmm0
    movsd  %xmm0, (%rcx,%r11,8)    # qm[7*i+v] = l
    
    inc    %r10
    jmp    .Lv_loop
    
.Lend_v:
    # Density and pressure clamps for cell i
    mov    %r9, %r11
    imul   $7, %r11, %r11          # base = 7*i
    
    # Density clamp for qp
    movsd  (%r8,%r11,8), %xmm0
    movsd  -24(%rbp), %xmm1        # smalldens
    ucomisd %xmm1, %xmm0
    jae    .L_skip_dens_qp
    movsd  %xmm1, (%r8,%r11,8)
.L_skip_dens_qp:
    
    # Density clamp for qm
    movsd  (%rcx,%r11,8), %xmm0
    movsd  -24(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .L_skip_dens_qm
    movsd  %xmm1, (%rcx,%r11,8)
.L_skip_dens_qm:
    
    # Pressure clamp for qp (var 4)
    lea    4(%r11), %r12
    movsd  (%r8,%r12,8), %xmm0
    movsd  -32(%rbp), %xmm1        # smallpres
    ucomisd %xmm1, %xmm0
    jae    .L_skip_pres_qp
    movsd  %xmm1, (%r8,%r12,8)
.L_skip_pres_qp:
    
    # Pressure clamp for qm
    movsd  (%rcx,%r12,8), %xmm0
    movsd  -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae    .L_skip_pres_qm
    movsd  %xmm1, (%rcx,%r12,8)
.L_skip_pres_qm:
    
    inc    %r9
    jmp    .Li_loop
    
.Lend_i:
    # Restore stack and registers
    add    $0x200, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.section .rodata
.align 8
.Lc13_12: .double 1.0833333333333333
.Lc1_4:   .double 0.25
.Lc1e36:  .double 1e-36
.Lc1_6:   .double 0.16666666666666666
.Lc0_1:   .double 0.1
.Lc0_6:   .double 0.6
.Lc0_3:   .double 0.3
.Lc1_0:   .double 1.0
.Labs_mask:
    .quad 0x7fffffffffffffff
