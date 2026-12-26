```asm
# spark_weno - x86-64 assembly implementation
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention

    .text
    .globl spark_weno
    .type spark_weno, @function
    .align 16

spark_weno:
    # System V calling convention:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # r8  = qm
    # r9  = qp

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Stack frame: 160 bytes
    # rsp+0:   b1
    # rsp+8:   b2
    # rsp+16:  b3
    # rsp+24:  tau
    # rsp+32:  ck1
    # rsp+40:  ck2
    # rsp+48:  ck3
    # rsp+56:  s0
    # rsp+64:  s1
    # rsp+72:  s2
    # rsp+80:  s3
    # rsp+88:  s4
    # rsp+96:  r
    # rsp+104: l
    # rsp+112: w1_right
    # rsp+120: w2_right
    # rsp+128: w3_right
    # rsp+136: w1_left
    # rsp+144: w2_left
    # rsp+152: w3_left

    subq    $160, %rsp

    # Save arguments
    movq    %rdi, %r14        # n
    movq    %rsi, %r15        # q
    movq    %rdx, %r12        # flat
    movq    %r8,  %r11        # qm
    movq    %r9,  %rbx        # qp

    # Save smalldens and smallpres
    movsd   %xmm0, 160(%rsp)  # smalldens
    movsd   %xmm1, 168(%rsp)  # smallpres

    # Check if n <= 0
    cmpq    $0, %r14
    jle     .Lend

    xorl    %eax, %eax        # i = 0

.Lcell_loop:
    cmpq    %rax, %r14
    jge     .Lend

    # rax = i
    # Compute base offset for cell i in q:
    # Cell i-2 is at q[7*((i-2)+2)] = q[7*i]
    # Cell i-1 is at q[7*(i+1)]
    # Cell i is at q[7*(i+2)]
    # Cell i+1 is at q[7*(i+3)]
    # Cell i+2 is at q[7*(i+4)]

    # In bytes:
    # s0 base: r15 + 7*i*8 = r15 + 56*i
    # s1 base: r15 + 56*i + 56
    # s2 base: r15 + 56*i + 112
    # s3 base: r15 + 56*i + 168
    # s4 base: r15 + 56*i + 224

    movq    %rax, %rcx
    imulq   $56, %rcx         # rcx = 56*i

    # Load flat[i]
    leaq    (%r12,%rax,8), %rdx
    movsd   (%rdx), %xmm5     # f = flat[i]

    xorl    %edx, %edx        # v = 0

.Lvar_loop:
    cmpq    $6, %rdx
    jg      .Lend_cell

    # v is in rdx (0..6)
    # Load s0[v]..s4[v]
    leaq    (%r15,%rcx,%rdx,8), %r8
    movsd   (%r8), %xmm0      # s0
    leaq    56(%r8), %r9
    movsd   (%r9), %xmm1      # s1
    leaq    112(%r8), %r10
    movsd   (%r10), %xmm2     # s2
    leaq    168(%r8), %r11
    movsd   (%r11), %xmm3     # s3
    leaq    224(%r8), %r10
    movsd   (%r10), %xmm4     # s4

    # Store s0..s4 to stack
    movsd   %xmm0, 56(%rsp)   # s0
    movsd   %xmm1, 64(%rsp)   # s1
    movsd   %xmm2, 72(%rsp)   # s2
    movsd   %xmm3, 80(%rsp)   # s3
    movsd   %xmm4, 88(%rsp)   # s4

    # --- Compute b1 ---
    # t1a = s0 - 2*s1 + s2
    movsd   56(%rsp), %xmm7   # s0
    movsd   64(%rsp), %xmm6   # s1
    addsd   %xmm6, %xmm6      # 2*s1
    subsd   %xmm6, %xmm7      # s0 - 2*s1
    addsd   72(%rsp), %xmm7   # + s2
    mulpd   %xmm7, %xmm7      # t1a^2
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7      # 13/12 * t1a^2
    movsd   %xmm7, 0(%rsp)    # save partial for b1

    # t1b = s0 - 4*s1 + 3*s2
    movsd   64(%rsp), %xmm6   # s1
    addsd   %xmm6, %xmm6      # 2*s1
    addsd   %xmm6, %xmm6      # 4*s1
    movsd   72(%rsp), %xmm7   # s2
    addsd   %xmm7, %xmm7      # 2*s2
    addsd   72(%rsp), %xmm7   # 3*s2
    movsd   56(%rsp), %xmm0   # s0
    addsd   %xmm7, %xmm0      # s0 + 3*s2
    subsd   %xmm6, %xmm0      # t1b
    mulpd   %xmm0, %xmm0      # t1b^2
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm0      # 1/4 * t1b^2
    addsd   %xmm0, 0(%rsp)    # b1

    # --- Compute b2 ---
    # t2a = s1 - 2*s2 + s3
    movsd   64(%rsp), %xmm7   # s1
    movsd   72(%rsp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s2
    subsd   %xmm6, %xmm7      # s1 - 2*s2
    addsd   80(%rsp), %xmm7   # + s3
    mulpd   %xmm7, %xmm7
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7
    movsd   %xmm7, 8(%rsp)    # save partial for b2

    # t2b = s1 - s3
    movsd   64(%rsp), %xmm7
    subsd   80(%rsp), %xmm7
    mulpd   %xmm7, %xmm7
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7
    addsd   %xmm7, 8(%rsp)    # b2

    # --- Compute b3 ---
    # t3a = s2 - 2*s3 + s4
    movsd   72(%rsp), %xmm7   # s2
    movsd   80(%rsp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s3
    subsd   %xmm6, %xmm7      # s2 - 2*s3
    addsd   88(%rsp), %xmm7   # + s4
    mulpd   %xmm7, %xmm7
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7
    movsd   %xmm7, 16(%rsp)   # save partial for b3

    # t3b = 3*s2 - 4*s3 + s4
    movsd   72(%rsp), %xmm7   # s2
    addsd   %xmm7, %xmm7      # 2*s2
    addsd   72(%rsp), %xmm7   # 3*s2
    movsd   80(%rsp), %xmm6   # s3
    addsd   %xmm6, %xmm6      # 2*s3
    addsd   %xmm6, %xmm6      # 4*s3
    subsd   %xmm6, %xmm7      # 3*s2 - 4*s3
    addsd   88(%rsp), %xmm7   # + s4
    mulpd   %xmm7, %xmm7
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7
    addsd   %xmm7, 16(%rsp)   # b3

    # tau = |b1 - b3|
    movsd   0(%rsp), %xmm7
    subsd   16(%rsp), %xmm7
    andpd   $.LCmask, %xmm7
    movsd   %xmm7, 24(%rsp)

    # ck1 = 1 + tau/(b1 + 1e-36)
    movsd   0(%rsp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   24(%rsp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 32(%rsp)   # ck1

    # ck2 = 1 + tau/(b2 + 1e-36)
    movsd   8(%rsp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   24(%rsp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 40(%rsp)   # ck2

    # ck3 = 1 + tau/(b3 + 1e-36)
    movsd   16(%rsp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   24(%rsp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 48(%rsp)   # ck3

    # Right face weights
    # a1 = 0.1 * ck1, a2 = 0.6 * ck2, a3 = 0.3 * ck3
    movsd   32(%rsp), %xmm7
    mulpd   $.LC01, %xmm7
    # a1 in xmm7

    movsd   40(%rsp), %xmm6
    mulpd   $.LC06, %xmm6
    # a2 in xmm6

    movsd   48(%rsp), %xmm0
    mulpd   $.LC03, %xmm0
    # a3 in xmm0

    # sum = a1 + a2 + a3
    addsd   %xmm6, %xmm7      # a1 + a2
    addsd   %xmm0, %xmm7      # sum in xmm7

    # w1 = a1/sum
    movsd   32(%rsp), %xmm6
    mulpd   $.LC01, %xmm6
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 112(%rsp)  # w1_right

    # w2 = a2/sum
    movsd   40(%rsp), %xmm6
    mulpd   $.LC06, %xmm6
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 120(%rsp)  # w2_right

    # w3 = a3/sum
    movsd   48(%rsp), %xmm6
    mulpd   $.LC03, %xmm6
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 128(%rsp)  # w3_right

    # Compute right face interpolants
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   56(%rsp), %xmm7   # s0
    addsd   %xmm7, %xmm7      # 2*s0
    movsd   64(%rsp), %xmm6   # s1
    mulpd   $.LC7, %xmm6      # 7*s1
    subsd   %xmm6, %xmm7      # 2*s0 - 7*s1
    movsd   72(%rsp), %xmm6
    mulpd   $.LC11, %xmm6     # 11*s2
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 0(%rsp)    # R1 (temp)

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   72(%rsp), %xmm7   # s2
    mulpd   $.LC5, %xmm7      # 5*s2
    movsd   80(%rsp), %xmm6   # s3
    addsd   %xmm6, %xmm6      # 2*s3
    addsd   %xmm6, %xmm7      # 5*s2 + 2*s3
    movsd   64(%rsp), %xmm6   # s1
    negsd   %xmm6, %xmm6      # -s1
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 8(%rsp)    # R2 (temp)

    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd   72(%rsp), %xmm7   # s2
    addsd   %xmm7, %xmm7      # 2*s2
    movsd   80(%rsp), %xmm6   # s3
    mulpd   $.LC5, %xmm6      # 5*s3
    addsd   %xmm6, %xmm7      # 2*s2 + 5*s3
    movsd   88(%rsp), %xmm6   # s4
    negsd   %xmm6, %xmm6      # -s4
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 16(%rsp)   # R3 (temp)

    # r = w1*R1 + w2*R2 + w3*R3
    movsd   112(%rsp), %xmm7  # w1
    mulpd   0(%rsp), %xmm7
    movsd   120(%rsp), %xmm6  # w2
    mulpd   8(%rsp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   128(%rsp), %xmm6  # w3
    mulpd   16(%rsp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 96(%rsp)   # r

    # Left face weights
    # a1 = 0.3 * ck1, a2 = 0.6 * ck2, a3 = 0.1 * ck3
    movsd   32(%rsp), %xmm7
    mulpd   $.LC03, %xmm7
    # a1 in xmm7

    movsd   40(%rsp), %xmm6
    mulpd   $.LC06, %xmm6
    # a2 in xmm6

    movsd   48(%rsp), %xmm0
    mulpd   $.LC01, %xmm0
    # a3 in xmm0

    # sum = a1 + a2 + a3
    addsd   %xmm6, %xmm7      # a1 + a2
    addsd   %xmm0, %xmm7      # sum in xmm7

    # w1 = a1/sum
    movsd   32(%rsp), %xmm6
    mulpd   $.LC03, %xmm6
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 136(%rsp)  # w1_left

    # w2 = a2/sum
    movsd   40(%rsp), %xmm6
    mulpd   $.LC06, %xmm6
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 144(%rsp)  # w2_left

    # w3 = a3/sum
    movsd   48(%rsp), %xmm6
    mulpd   $.LC01, %xmm6
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 152(%rsp)  # w3_left

    # Compute left face interpolants
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   56(%rsp), %xmm7   # s0
    negsd   %xmm7, %xmm7      # -s0
    movsd   64(%rsp), %xmm6   # s1
    mulpd   $.LC5, %xmm6      # 5*s1
    addsd   %xmm6, %xmm7      # -s0 + 5*s1
    movsd   72(%rsp), %xmm6   # s2
    addsd   %xmm6, %xmm6      # 2*s2
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 0(%rsp)    # L1 (temp)

    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd   64(%rsp), %xmm7   # s1
    addsd   %xmm7, %xmm7      # 2*s1
    movsd   72(%rsp), %xmm6   # s2
    mulpd   $.LC5, %xmm6      # 5*s2
    addsd   %xmm6, %xmm7      # 2*s1 + 5*s2
    movsd   80(%rsp), %xmm6   # s3
    negsd   %xmm6, %xmm6      # -s3
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 8(%rsp)    # L2 (temp)

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   72(%rsp), %xmm7   # s2
    mulpd   $.LC11, %xmm7     # 11*s2
    movsd   80(%rsp), %xmm6   # s3
    mulpd   $.LC7, %xmm6      # 7*s3
    subsd   %xmm6, %xmm7      # 11*s2 - 7*s3
    movsd   88(%rsp), %xmm6   # s4
    addsd   %xmm6, %xmm6      # 2*s4
    addsd   %xmm6, %xmm7
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 16(%rsp)   # L3 (temp)

    # l = w1*L1 + w2*L2 + w3*L3
    movsd   136(%rsp), %xmm7  # w1
    mulpd   0(%rsp), %xmm7
    movsd   144(%rsp), %xmm6  # w2
    mulpd   8(%rsp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   152(%rsp), %xmm6  # w3
    mulpd   16(%rsp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 104(%rsp)  # l

    # Apply flux limiter:
    # r <- f*r + (1-f)*s2
    # l <- f*l + (1-f)*s2
    # if (r - s2)*(s2 - l) <= 0: r = s2, l = s2

    movsd   96(%rsp), %xmm7   # r
    mulpd   %xmm5, %xmm7      # f*r
    movsd   72(%rsp), %xmm6   # s2
    movsd   %xmm5, %xmm0
    subsd   %xmm0, $.LC1      # 1-f
    mulpd   %xmm6, %xmm0      # (1-f)*s2
    addsd   %xmm0, %xmm7      # f*r + (1-f)*s2
    movsd   %xmm7, 96(%rsp)   # updated r

    movsd   104(%rsp), %xmm7  # l
    mulpd   %xmm5, %xmm7      # f*l
    movsd   72(%rsp), %xmm6   # s2
    movsd   %xmm5, %xmm0
    subsd   %xmm0, $.LC1      # 1-f
    mulpd   %xmm6, %xmm0      # (1-f)*s2
    addsd   %xmm0, %xmm7      # f*l + (1-f)*s2
    movsd   %xmm7, 104(%rsp)  # updated l

    # Check: (r - s2)*(s2 - l) <= 0
    movsd   96(%rsp), %xmm7   # r
    movsd   72(%rsp), %xmm6   # s2
    subsd   %xmm6, %xmm7      # r - s2

    movsd   72(%rsp), %xmm0   # s2
    movsd   104(%rsp), %xmm1  # l
    subsd   %xmm1, %xmm0      # s2 - l

    mulpd   %xmm0, %xmm7      # (r-s2)*(s2-l)
    # If <= 0, set r = s2, l = s2
    # We check sign bit: if negative or zero
    # Use cmple (less than or equal) to check if value <= 0
    # Actually we want to check if (r-s2)*(s2-l) <= 0
    # Use cmple 0.0, product
    movapd  %xmm7, %xmm6
    cmplesd $.LC0, %xmm6      # 1.0 if product <= 0
    # If 1.0, we need to set r and l to s2
    # Test the sign bit of xmm6
    # Extract high bit of xmm6 (since it's 0.0 or 1.0, the sign bit is 0 for 0.0, 0 for 1.0? Wait.)
    # 1.0 = 0x3FF0000000000000, sign bit 0
    # 0.0 = 0x0000000000000000, sign bit 0
    # Hmm, cmple returns 1.0 if condition true, 0.0 if false. Both have sign bit 0.
    # Let's use a different approach: check if product is negative or zero.
    # We can use the sign bit of the product itself.
    # If product <= 0, the sign bit is 1 (for negative) or 0 (for zero).
    # Actually, -0.0 has sign bit 1, but our product should be +0.0 or negative.
    # Let's just check: if product < 0 OR product == 0.
    # Simpler: if (r-s2)*(s2-l) > 0, then keep r and l. Otherwise, set to s2.
    # So if product > 0, skip. Otherwise set.
    # cmpgt product, 0 -> 1.0 if product > 0
    movapd  %xmm7, %xmm6
    cmpgtsd $.LC0, %xmm6      # 1.0 if product > 0
    # If 1.0, do nothing. If 0.0, set r=s2, l=s2.
    # Test: is xmm6 == 0.0?
    # We can use: if (product > 0) is false, then set.
    # Extract low 64 bits of xmm6 and test.
    movq    %xmm6, %rax
    # If rax == 0, then condition false, need to set
    testq   %rax, %rax
    jnz     .Lskip_limit
    # Set r = s2, l = s2
    movsd   72(%rsp), %xmm7   # s2
    movsd   %xmm7, 96(%rsp)   # r = s2
    movsd   %xmm7, 104(%rsp)  # l = s2

.Lskip_limit:
    # Store to qm and qp
    # qm[7*i+v] = l
    # qp[7*i+v] = r

    # Compute offset: 7*i*8 + v*8 = 56*i + 8*v = 8*(7*i+v)
    # We have rcx = 56*i, and rdx = v
    # offset = rcx + 8*rdx = 8*(7*i + v)
    # But 56*i + 8*v = 8*(7*i + v). Yes.

    leaq    (%r11,%rcx,%rdx,8), %r8
    movsd   104(%rsp), %xmm7   # l
    movsd   %xmm7, (%r8)

    leaq    (%rbx,%rcx,%rdx,8), %r9
    movsd   96(%rsp), %xmm7    # r
    movsd   %xmm7, (%r9)

    # Next variable
    addq    $1, %rdx
    jmp     .Lvar_loop

.Lend_cell:
    # Apply density and pressure limits
    # qm[7*i+0] = max(qm[7*i+0], smalldens)
    # qp[7*i+0] = max(qp[7*i+0], smalldens)
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    # qp[7*i+4] = max(qp[7*i+4], smallpres)

    movq    %rax, %r8
    imulq   $7, %r8
    shlq    $3, %r8

    # qm density
    leaq    (%r11,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   160(%rsp), %xmm6   # smalldens
    # If xmm7 < xmm6, set to xmm6
    cmpltsd %xmm7, %xmm6       # 1.0 if value < smalldens
    andpd   %xmm6, %xmm6       # mask: all 1s if condition true
    movapd  %xmm7, %xmm0
    andnandpd %xmm6, %xmm0     # value if condition false
    orpd    %xmm6, %xmm0       # value if false, smalldens if true
    movsd   %xmm0, (%r9)

    # qp density
    leaq    (%rbx,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   160(%rsp), %xmm6   # smalldens
    cmpltsd %xmm7, %xmm6
    andpd   %xmm6, %xmm6
    movapd  %xmm7, %xmm0
    andnandpd %xmm6, %xmm0
    orpd    %xmm6, %xmm0
    movsd   %xmm0, (%r9)

    # qm pressure
    leaq    32(%r11,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   168(%rsp), %xmm6   # smallpres
    cmpltsd %xmm7, %xmm6
    andpd   %xmm6, %xmm6
    movapd  %xmm7, %xmm0
    andnandpd %xmm6, %xmm0
    orpd    %xmm6, %xmm0
    movsd   %xmm0, (%r9)

    # qp pressure
    leaq    32(%rbx,%r8), %r9
    movsd   (%r9), %xmm7
    movsd   168(%rsp), %xmm6   # smallpres
    cmpltsd %xmm7, %xmm6
    andpd   %xmm6, %xmm6
    movapd  %xmm7, %xmm0
    andnandpd %xmm6, %xmm0
    orpd    %xmm6, %xmm0
    movsd   %xmm0, (%r9)

    # Next cell
    incq    %rax
    jmp     .Lcell_loop

.Lend:
    addq    $160, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC13by12:    .double 1.08333333333333333333333333333333
.LC025:       .double 0.25
.LC1e36:      .double 1e-36
.LC1:         .double 1.0
.LC01:        .double 0.1
.LC03:        .double 0.3
.LC06:        .double 0.6
.LC5:         .double 5.0
.LC6:         .double 6.0
.LC7:         .double 7.0
.LC11:        .double 11.0
.LCmask:      .double 0x7FFFFFFFFFFFFFFF
              .quad   0x7FFFFFFFFFFFFFFF
.LC0:         .double 0.0
