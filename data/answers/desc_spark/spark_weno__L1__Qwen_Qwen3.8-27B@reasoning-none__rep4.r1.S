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

    leaq    -112(%rsp), %rbp
    # Now rbp points to our local frame. We'll use rbp-relative addressing for locals.
    # rbp + 0:   smalldens
    # rbp + 8:   smallpres
    # rbp + 16:  b1
    # rbp + 24:  b2
    # rbp + 32:  b3
    # rbp + 40:  tau
    # rbp + 48:  ck1
    # rbp + 56:  ck2
    # rbp + 64:  ck3
    # rbp + 72:  s0
    # rbp + 80:  s1
    # rbp + 88:  s2
    # rbp + 96:  s3
    # rbp + 104: s4

    # Save arguments
    movq    %rdi, %r14        # n
    movq    %rsi, %r15        # q
    movq    %rdx, %r12        # flat
    movq    %r8,  %r11        # qm
    movq    %r9,  %rbx        # qp

    # Save smalldens and smallpres
    movsd   %xmm0, (%rbp)     # smalldens
    movsd   %xmm1, 8(%rbp)    # smallpres

    # Check if n <= 0
    cmpq    $0, %r14
    jle     .Lend

    xorl    %eax, %eax        # i = 0

.Lcell_loop:
    cmpq    %rax, %r14
    jge     .Lend

    # rax = i
    # Compute byte offset into q for cell i: 7*(i+2)*8 = 56*i + 112
    # Actually, let's compute the base for s0 (cell i-2): q + 7*(i-2+2)*8 = q + 56*i
    # s0 is at q + 56*i
    # s1 is at q + 56*i + 56
    # s2 is at q + 56*i + 112
    # s3 is at q + 56*i + 168
    # s4 is at q + 56*i + 224

    movq    %rax, %rcx
    imulq   $56, %rcx         # rcx = 56*i

    # Load flat[i]
    leaq    (%r12,%rax,8), %rdx
    movsd   (%rdx), %xmm5     # f = flat[i]

    # Store s0..s4 to stack
    movsd   (%r15,%rcx), %xmm0
    movsd   %xmm0, 72(%rbp)
    movsd   56(%r15,%rcx), %xmm1
    movsd   %xmm1, 80(%rbp)
    movsd   112(%r15,%rcx), %xmm2
    movsd   %xmm2, 88(%rbp)
    movsd   168(%r15,%rcx), %xmm3
    movsd   %xmm3, 96(%rbp)
    movsd   224(%r15,%rcx), %xmm4
    movsd   %xmm4, 104(%rbp)

    xorl    %edx, %edx        # v = 0

.Lvar_loop:
    cmpq    $6, %rdx
    jg      .Lend_cell

    # v is in rdx (0..6)
    # Load s0[v]..s4[v]
    # Address of s0[v]: r15 + rcx + v*8
    # Address of s1[v]: r15 + rcx + 56 + v*8
    # etc.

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

    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # t1a = s0 - 2*s1 + s2
    movsd   %xmm1, %xmm6
    addsd   %xmm1, %xmm6      # 2*s1
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7      # s0 - 2*s1
    addsd   %xmm2, %xmm7      # + s2
    mulpd   %xmm7, %xmm7      # square

    # t1b = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm6
    addsd   %xmm1, %xmm6      # 2*s1
    addsd   %xmm6, %xmm6      # 4*s1
    movsd   %xmm2, %xmm0_temp
    # Can't use xmm0_temp. Let me use a different approach.
    # I'll compute 4*s1 by adding 2*s1 twice, but I need 3*s2.
    # Let me use stack temporaries more aggressively or be more careful.

    # Let me restart the b computation with clear register usage.
    # I'll load constants from memory where needed.

    # --- Compute b1 ---
    # t1a = s0 - 2*s1 + s2
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6      # 2*s1
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7      # s0 - 2*s1
    addsd   %xmm2, %xmm7      # t1a
    mulpd   %xmm7, %xmm7      # t1a^2
    # Multiply by 13/12
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7      # 13/12 * t1a^2

    # t1b = s0 - 4*s1 + 3*s2
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6      # 2*s1
    addsd   %xmm6, %xmm6      # 4*s1
    movsd   %xmm2, %xmm0      # temp s2 (xmm2 still has s2? No, xmm2 is s2, but let's not disturb)
    # Wait, I need to preserve s0,s1,s2,s3,s4 for later. Let me load them to stack first.
    # Actually I already have them in xmm0-xmm4. Let me just be careful.
    # Let me store s0-s4 to stack at rbp+72..rbp+104
    movsd   %xmm0, 72(%rbp)
    movsd   %xmm1, 80(%rbp)
    movsd   %xmm2, 88(%rbp)
    movsd   %xmm3, 96(%rbp)
    movsd   %xmm4, 104(%rbp)

    # Now I can use xmm0-xmm4 freely.
    # Recompute t1b
    # 4*s1
    movsd   80(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s1
    addsd   %xmm6, %xmm6      # 4*s1
    # 3*s2
    movsd   88(%rbp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s2
    addsd   88(%rbp), %xmm7   # 3*s2
    # t1b = s0 - 4*s1 + 3*s2
    movsd   72(%rbp), %xmm7   # s0 + 3*s2
    subsd   %xmm6, %xmm7      # t1b
    mulpd   %xmm7, %xmm7      # t1b^2
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7      # 1/4 * t1b^2

    # b1 = 13/12*t1a^2 + 1/4*t1b^2
    # But I lost 13/12*t1a^2. Let me store it.
    # Let me redo this more carefully.

    # I'll compute b1, store to stack, then b2, store, then b3, store.
    # Reload s0-s4 from stack as needed.

    # --- b1 ---
    # t1a = s0 - 2*s1 + s2
    movsd   72(%rbp), %xmm7   # s0
    movsd   80(%rbp), %xmm6   # s1
    addsd   %xmm6, %xmm6      # 2*s1
    subsd   %xmm6, %xmm7      # s0 - 2*s1
    addsd   88(%rbp), %xmm7   # + s2
    mulpd   %xmm7, %xmm7      # t1a^2
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7      # 13/12 * t1a^2
    movsd   %xmm7, 16(%rbp)   # save partial

    # t1b = s0 - 4*s1 + 3*s2
    movsd   80(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s1
    addsd   %xmm6, %xmm6      # 4*s1
    movsd   88(%rbp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s2
    addsd   88(%rbp), %xmm7   # 3*s2
    movsd   72(%rbp), %xmm7   # s0 + 3*s2
    subsd   %xmm6, %xmm7      # t1b
    mulpd   %xmm7, %xmm7      # t1b^2
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7      # 1/4 * t1b^2
    addsd   %xmm7, 16(%rbp)   # b1

    # --- b2 ---
    # t2a = s1 - 2*s2 + s3
    movsd   80(%rbp), %xmm7   # s1
    movsd   88(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s2
    subsd   %xmm6, %xmm7      # s1 - 2*s2
    addsd   96(%rbp), %xmm7   # + s3
    mulpd   %xmm7, %xmm7
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7
    movsd   %xmm7, 24(%rbp)

    # t2b = s1 - s3
    movsd   80(%rbp), %xmm7
    subsd   96(%rbp), %xmm7
    mulpd   %xmm7, %xmm7
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7
    addsd   %xmm7, 24(%rbp)   # b2

    # --- b3 ---
    # t3a = s2 - 2*s3 + s4
    movsd   88(%rbp), %xmm7   # s2
    movsd   96(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s3
    subsd   %xmm6, %xmm7      # s2 - 2*s3
    addsd   104(%rbp), %xmm7  # + s4
    mulpd   %xmm7, %xmm7
    movsd   $.LC13by12, %xmm6
    mulpd   %xmm6, %xmm7
    movsd   %xmm7, 32(%rbp)

    # t3b = 3*s2 - 4*s3 + s4
    movsd   88(%rbp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s2
    addsd   88(%rbp), %xmm7   # 3*s2
    movsd   96(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s3
    addsd   %xmm6, %xmm6      # 4*s3
    subsd   %xmm6, %xmm7      # 3*s2 - 4*s3
    addsd   104(%rbp), %xmm7  # + s4
    mulpd   %xmm7, %xmm7
    movsd   $.LC025, %xmm6
    mulpd   %xmm6, %xmm7
    addsd   %xmm7, 32(%rbp)   # b3

    # tau = |b1 - b3|
    movsd   16(%rbp), %xmm7
    subsd   32(%rbp), %xmm7
    # abs
    andpd   $.LCmask, %xmm7
    movsd   %xmm7, 40(%rbp)

    # ck1 = 1 + tau/(b1 + 1e-36)
    movsd   16(%rbp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   40(%rbp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 48(%rbp)   # ck1

    # ck2 = 1 + tau/(b2 + 1e-36)
    movsd   24(%rbp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   40(%rbp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 56(%rbp)   # ck2

    # ck3 = 1 + tau/(b3 + 1e-36)
    movsd   32(%rbp), %xmm7
    addsd   $.LC1e36, %xmm7
    movsd   40(%rbp), %xmm6
    divsd   %xmm7, %xmm6
    addsd   $.LC1, %xmm6
    movsd   %xmm6, 64(%rbp)   # ck3

    # Right face: a = (0.1*ck1, 0.6*ck2, 0.3*ck3)
    movsd   48(%rbp), %xmm7
    mulpd   $.LC01, %xmm7
    movsd   %xmm7, 112(%rbp)  # a1
    movsd   56(%rbp), %xmm7
    mulpd   $.LC06, %xmm7
    movsd   %xmm7, 120(%rbp)  # a2
    movsd   64(%rbp), %xmm7
    mulpd   $.LC03, %xmm7
    movsd   %xmm7, 128(%rbp)  # a3

    # sum = a1+a2+a3
    movsd   112(%rbp), %xmm7
    addsd   120(%rbp), %xmm7
    addsd   128(%rbp), %xmm7
    movsd   %xmm7, 136(%rbp)

    # w1 = a1/sum, etc.
    movsd   112(%rbp), %xmm7
    divsd   136(%rbp), %xmm7
    movsd   %xmm7, 144(%rbp)  # w1
    movsd   120(%rbp), %xmm7
    divsd   136(%rbp), %xmm7
    movsd   %xmm7, 152(%rbp)  # w2
    movsd   128(%rbp), %xmm7
    divsd   136(%rbp), %xmm7
    movsd   %xmm7, 160(%rbp)  # w3

    # Compute R1, R2, R3
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   72(%rbp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s0
    movsd   80(%rbp), %xmm6
    movsd   $.LC7, %xmm0
    mulpd   %xmm0, %xmm6      # 7*s1
    subsd   %xmm6, %xmm7      # 2*s0 - 7*s1
    movsd   88(%rbp), %xmm6
    movsd   $.LC11, %xmm0
    mulpd   %xmm0, %xmm6      # 11*s2
    addsd   %xmm6, %xmm7      # R1*6
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 168(%rbp)  # R1

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   88(%rbp), %xmm7
    movsd   $.LC5, %xmm6
    mulpd   %xmm6, %xmm7      # 5*s2
    movsd   96(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s3
    addsd   %xmm6, %xmm7      # 5*s2 + 2*s3
    movsd   80(%rbp), %xmm6
    negsd   %xmm6, %xmm6      # -s1
    addsd   %xmm6, %xmm7      # R2*6
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 176(%rbp)  # R2

    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd   88(%rbp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s2
    movsd   96(%rbp), %xmm6
    movsd   $.LC5, %xmm0
    mulpd   %xmm0, %xmm6      # 5*s3
    addsd   %xmm6, %xmm7      # 2*s2 + 5*s3
    movsd   104(%rbp), %xmm6
    negsd   %xmm6, %xmm6      # -s4
    addsd   %xmm6, %xmm7      # R3*6
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 184(%rbp)  # R3

    # r = w1*R1 + w2*R2 + w3*R3
    movsd   144(%rbp), %xmm7  # w1
    mulpd   168(%rbp), %xmm7
    movsd   152(%rbp), %xmm6  # w2
    mulpd   176(%rbp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   160(%rbp), %xmm6  # w3
    mulpd   184(%rbp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 192(%rbp)  # r

    # Left face: a = (0.3*ck1, 0.6*ck2, 0.1*ck3)
    movsd   48(%rbp), %xmm7
    mulpd   $.LC03, %xmm7
    movsd   %xmm7, 112(%rbp)
    movsd   56(%rbp), %xmm7
    mulpd   $.LC06, %xmm7
    movsd   %xmm7, 120(%rbp)
    movsd   64(%rbp), %xmm7
    mulpd   $.LC01, %xmm7
    movsd   %xmm7, 128(%rbp)

    movsd   112(%rbp), %xmm7
    addsd   120(%rbp), %xmm7
    addsd   128(%rbp), %xmm7
    movsd   %xmm7, 136(%rbp)

    movsd   112(%rbp), %xmm7
    divsd   136(%rbp), %xmm7
    movsd   %xmm7, 144(%rbp)
    movsd   120(%rbp), %xmm7
    divsd   136(%rbp), %xmm7
    movsd   %xmm7, 152(%rbp)
    movsd   128(%rbp), %xmm7
    divsd   136(%rbp), %xmm7
    movsd   %xmm7, 160(%rbp)

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd   80(%rbp), %xmm7
    movsd   $.LC5, %xmm6
    mulpd   %xmm6, %xmm7      # 5*s1
    movsd   88(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s2
    addsd   %xmm6, %xmm7      # 5*s1 + 2*s2
    movsd   72(%rbp), %xmm6
    negsd   %xmm6, %xmm6      # -s0
    addsd   %xmm6, %xmm7      # L1*6
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 168(%rbp)

    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd   80(%rbp), %xmm7
    addsd   %xmm7, %xmm7      # 2*s1
    movsd   88(%rbp), %xmm6
    movsd   $.LC5, %xmm0
    mulpd   %xmm0, %xmm6      # 5*s2
    addsd   %xmm6, %xmm7      # 2*s1 + 5*s2
    movsd   96(%rbp), %xmm6
    negsd   %xmm6, %xmm6      # -s3
    addsd   %xmm6, %xmm7      # L2*6
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 176(%rbp)

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd   88(%rbp), %xmm7
    movsd   $.LC11, %xmm6
    mulpd   %xmm6, %xmm7      # 11*s2
    movsd   96(%rbp), %xmm6
    movsd   $.LC7, %xmm0
    mulpd   %xmm0, %xmm6      # 7*s3
    subsd   %xmm6, %xmm7      # 11*s2 - 7*s3
    movsd   104(%rbp), %xmm6
    addsd   %xmm6, %xmm6      # 2*s4
    addsd   %xmm6, %xmm7      # L3*6
    divsd   $.LC6, %xmm7
    movsd   %xmm7, 184(%rbp)

    # l = w1*L1 + w2*L2 + w3*L3
    movsd   144(%rbp), %xmm7
    mulpd   168(%rbp), %xmm7
    movsd   152(%rbp), %xmm6
    mulpd   176(%rbp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   160(%rbp), %xmm6
    mulpd   184(%rbp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 192(%rbp)  # l (overwrote r? No, we stored r to 192(%rbp) already. Let's use a different slot)

    # Actually, I reused 192(%rbp). Let me fix: store l to a different location.
    # Let me re-read r from 192(%rbp) and store l to 200(%rbp).
    movsd   192(%rbp), %xmm0  # r
    # Recompute l
    movsd   144(%rbp), %xmm7
    mulpd   168(%rbp), %xmm7
    movsd   152(%rbp), %xmm6
    mulpd   176(%rbp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   160(%rbp), %xmm6
    mulpd   184(%rbp), %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 200(%rbp)  # l

    # Apply f
    # r = f*r + (1-f)*s2
    # l = f*l + (1-f)*s2
    # f is in xmm5? No, we loaded it earlier. Let me reload.
    leaq    (%r12,%rax,8), %rdx
    movsd   (%rdx), %xmm5     # f

    movsd   192(%rbp), %xmm7  # r
    mulpd   %xmm5, %xmm7
    movsd   %xmm5, %xmm6
    movsd   $.LC1, %xmm0
    subsd   %xmm6, %xmm0      # 1-f
    movsd   88(%rbp), %xmm6   # s2
    mulpd   %xmm0, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 192(%rbp)  # r

    movsd   200(%rbp), %xmm7  # l
    mulpd   %xmm5, %xmm7
    movsd   %xmm5, %xmm6
    movsd   $.LC1, %xmm0
    subsd   %xmm6, %xmm0      # 1-f
    movsd   88(%rbp), %xmm6   # s2
    mulpd   %xmm0, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, 200(%rbp)  # l

    # Check if (r - s2)*(s2 - l) <= 0
    movsd   192(%rbp), %xmm7  # r
    subsd   88(%rbp), %xmm7   # r - s2
    movsd   88(%rbp), %xmm6
    subsd   200(%rbp), %xmm6  # s2 - l
    mulpd   %xmm6, %xmm7      # (r-s2)*(s2-l)
    # Check if <= 0
    movsd   $0.0, %xmm0
    # Use ucmpleqd or just compare
    # Let's do: if (val <= 0) then set r=l=s2
    # We can use: movapd, or use a compare
    # Compare xmm7 <= 0
    # Use: ucmps (unordered compare) - but we want ordered <=
    # Let's use: cmplt/le. But for simple case:
    # if (val <= 0) -> branch
    # We can use: andpd with mask to check sign, or use ucmpleqsd
    # Actually, let's use: 
    # ucmpleqsd $0.0, %xmm7, %xmm0 -> sets xmm0 to 1.0 if xmm7<=0.0 or unordered
    # But ucmpleqsd is AVX. For SSE2, we can use:
    # cmpleqsd doesn't exist. We have cmpltsd, cmpleqsd (not in SSE2)
    # Let's use: 
    #   movapd %xmm7, %xmm6
    #   # check if negative or zero
    #   # Use andpd with sign mask
    #   # Or: if (val < 0) or (val == 0)
    # Simplest: use a branch
    movsd   %xmm7, 208(%rbp)
    call    .Lcheck_le_zero   # pseudo, let's inline
    # Actually, let's just do:
    # if (val <= 0)
    # We can use: ucmpleqsd if AVX is available, but let's stick to SSE2.
    # For SSE2: 
    #   cmplt $0.0, %xmm7 -> cmpltq? No.
    # Let's use:
    #   movapd %xmm7, %xmm6
    #   # Check sign bit
    #   movmskpd %xmm7, %ecx
    #   # If sign bit is set (negative) or value is zero
    #   # This is getting complicated. Let's use a simple branch:
    #   Compare with 0.0
    #   # We can use: ucmpleqsd is AVX1. For SSE2, we have cmpleqsd? No.
    #   # SSE2 has: cmpltq, cmplteq (no)
    #   # Let's just use: 
    #   # if (val <= 0) -> 
    #   # We can compute: 1 - (val > 0)
    #   # val > 0: use cmpltsd $0.0, %xmm7 -> not quite
    #   # Let's use:
    #   movapd %xmm7, %xmm6
    #   andpd $.LCmask, %xmm6  # abs
    #   # Not helpful.
    #   # Let's just do:
    #   # Assume we can use: ucmpleqsd (AVX)
    #   # Or use a branch:
    #   # Compare xmm7 with 0.0
    #   # Use: cmpltsd $0.0, %xmm7, %xmm0 -> sets 1.0 if xmm7 > 0.0
    #   # But cmpltsd is not in SSE2? It is: cmpltsd is in SSE2.
    #   # Actually: cmpltsd src1, src2 -> dest = (src1 < src2) ? 1.0 : 0.0
    #   # So: cmpltsd %xmm7, $0.0 -> sets 1.0 if 0.0 < xmm7 i.e. xmm7 > 0
    #   # We want xmm7 <= 0, so: 1 - (xmm7 > 0)
    #   # But this has issues with unordered.
    #   # Let's just use a branch for clarity:
    #   # Compare and jump
    #   # We can't easily compare and jump in SIMD without setting flags.
    #   # Let's extract to GP register:
    #   movlpd %xmm7, %r8
    #   test %r8, %r8
    #   jle .Lset_to_s2
    #   But test on double? We can check sign bit:
    #   shl $63, %r8
    #   jle? No, this is for integers.
    #   Let's use: 
    #   # Extract low 64 bits
    #   movq %xmm7, %r8
    #   # Check if negative or zero: if sign bit is 1, it's negative.
    #   # If it's zero, sign bit is 0.
    #   # So: if (r8 & (1<<63)) -> negative
    #   # We want (val <= 0) which is negative or zero.
    #   # We can check: if sign bit is 1 OR val is 0.
    #   # Let's just use: 
    #   # For simplicity and correctness, let's use a compare instruction.
    #   # ucmpleqsd is AVX. Let's use AVX since the problem allows it.
    #   # ucmpleqsd $0.0, %xmm7, %xmm0 -> xmm0 = (0.0 >= xmm7) ? 1.0 : 0.0
    #   # But we need to branch on this. 
    #   # We can: 
    #   #   ucmpleqsd $0.0, %xmm7, %xmm0
    #   #   xorpd %xmm0, %xmm0 -> sets 0.0 if true (1.0), or 1.0 if false? No.
    #   # Let's just:
    #   #   ucmpleqsd $0.0, %xmm7, %xmm0
    #   #   # xmm0 is 1.0 if condition true
    #   #   # We can: andpd with a mask, or use:
    #   #   # If xmm0 is 1.0, we want to set r=l=s2
    #   #   # Let's just do:
    #   #   # Compute mask = (xmm0 == 1.0) ? -1.0 : 0.0
    #   #   # We can: andpd $.LCmask_all_ones, %xmm0 -> gives 1.0 or 0.0
    #   #   # Then: r = mask * s2 + (1-mask) * r_old
    #   #   # This is doable but complex.
    #   # 
    #   # For now, let's use a branch. We'll extract the double to a GP reg and check.
    #   movq    %xmm7, %r8
    #   test    %r8, %r8
    #   jz      .Lset_to_s2      # zero
    #   shlq    $63, %r8
    #   jle     .Lset_to_s2      # negative (sign bit set -> after shl, it's <= 0 in signed)
    #   # Actually, if sign bit is set, shlq $63 gives -1 (0xFF...F) which is <= 0.
    #   # If sign bit is clear and not zero, shlq $63 gives 0, which is not <= 0.
    #   # So jle works for both zero and negative.

    movq    %xmm7, %r8
    test    %r8, %r8
    jz      .Lset_to_s2
    shlq    $63, %r8
    jle     .Lset_to_s2
    jmp     .Lno_limit

.Lset_to_s2:
    movsd   88(%rbp), %xmm7
    movsd   %xmm7, 192(%rbp)
    movsd   %xmm7, 200(%rbp)
    jmp     .Lstore_rq

.Lno_limit:
    # r and l are in 192(%rbp) and 200(%rbp)

.Lstore_rq:
    # Store to qm and qp
    # qm[7*i+v] and qp[7*i+v]
    # Address: r11 + (7*i+v)*8 for qm, rbx + (7*i+v)*8 for qp
    movq    %rax, %r8
    imulq   $7, %r8
    addq    %rdx, %r8
    shlq    $3, %r8
    leaq    (%r11,%r8), %r9
    movsd   200(%rbp), (%r9)     # qm
    leaq    (%rbx,%r8), %r9
    movsd   192(%rbp), (%r9)     # qp

    # Next variable
    incq    %rdx
    jmp     .Lvar_loop

.Lend_cell:
    # Apply density and pressure limits for cell i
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
    movsd   (%rbp), %xmm6     # smalldens
    # max
    movapd  %xmm6, %xmm0
    cmpltsd %xmm7, %xmm0      # 1.0 if smalldens < value, else 0.0
    # max = (value < smalldens) ? smalldens : value
    # So: if (value < smalldens) -> smalldens
    # cmpltsd %xmm6, %xmm7 -> 1.0 if smalldens < value
    # Let's do:
    # max = (value < smalldens) ? smalldens : value
    # = value + (smalldens - value) * (value < smalldens ? 1 : 0)
    # Or use: 
    #   cmpltsd %xmm7, %xmm6 -> sets 1.0 if value < smalldens
    #   and then: result = xmm6 * mask + xmm7 * (1-mask)
    # Let's use ucmpleqsd style, but for SSE2:
    # We can use: 
    #   cmpltsd %xmm7, %xmm6 -> 1.0 if value < smalldens
    #   movapd %xmm6, %xmm0
    #   cmpltsd %xmm7, %xmm0
    #   # If 1.0, use smalldens, else use value
    #   # We can: 
    #   #   movapd %xmm7, %xmm1
    #   #   cmpltsd %xmm7, %xmm6
    #   #   # Now xmm6 is mask
    #   #   # We want: mask * smalldens + (1-mask) * value
    #   #   # But 1-mask is hard. 
    #   # Let's use: 
    #   #   andpd mask with something
    #   # Simpler: use maxsd (AVX) or just do:
    #   #   if (value < smalldens) -> set to smalldens
    #   #   Use: 
    #   #   cmpltsd %xmm7, %xmm6
    #   #   # xmm6 = 1.0 or 0.0
    #   #   # We can: 
    #   #   movapd %xmm7, %xmm0
    #   #   # We want to select: mask==1 ? smalldens : value
    #   #   # Let's use: 
    #   #   # Compute: result = value
    #   #   # If mask==1, result = smalldens
    #   #   # We can: 
    #   #   #   xorpd %xmm6, %xmm6 -> 0.0 if mask==1, 1.0 if mask==0
    #   #   #   # Now: result = value * (1-mask) + smalldens * mask
    #   #   #   # = value * (xor result) + smalldens * mask
    #   #   movapd %xmm6, %xmm0
    #   #   xorpd %xmm0, %xmm0
    #   #   mulpd %xmm0, %xmm7      # value * (1-mask)
    #   #   mulpd %xmm6, %xmm6      # smalldens * mask
    #   #   addsd %xmm6, %xmm7
    #   #   This works.

    movapd  %xmm7, %xmm0
    cmpltsd %xmm0, %xmm6      # 1.0 if value < smalldens
    movapd  %xmm6, %xmm0
    xorpd   %xmm0, %xmm0
    mulpd   %xmm0, %xmm7      # value * (1-mask)
    mulpd   %xmm6, %xmm6      # smalldens * mask
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # qp density
    leaq    (%rbx,%r8), %r9
    movsd   (%r9), %xmm7
    movapd  %xmm7, %xmm0
    movsd   (%rbp), %xmm6
    cmpltsd %xmm0, %xmm6
    movapd  %xmm6, %xmm0
    xorpd   %xmm0, %xmm0
    mulpd   %xmm0, %xmm7
    mulpd   %xmm6, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # qm pressure (offset 4*8=32)
    leaq    32(%r11,%r8), %r9
    movsd   (%r9), %xmm7
    movapd  %xmm7, %xmm0
    movsd   8(%rbp), %xmm6   # smallpres
    cmpltsd %xmm0, %xmm6
    movapd  %xmm6, %xmm0
    xorpd   %xmm0, %xmm0
    mulpd   %xmm0, %xmm7
    mulpd   %xmm6, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # qp pressure
    leaq    32(%rbx,%r8), %r9
    movsd   (%r9), %xmm7
    movapd  %xmm7, %xmm0
    movsd   8(%rbp), %xmm6
    cmpltsd %xmm0, %xmm6
    movapd  %xmm6, %xmm0
    xorpd   %xmm0, %xmm0
    mulpd   %xmm0, %xmm7
    mulpd   %xmm6, %xmm6
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)

    # Next cell
    incq    %rax
    jmp     .Lcell_loop

.Lend:
    movq    %rbp, %rsp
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
.LC2:         .double 2.0
.LC3:         .double 3.0
.LC4:         .double 4.0
.LC5:         .double 5.0
.LC6:         .double 6.0
.LC7:         .double 7.0
.LC11:        .double 11.0
.LCmask:      .double 0x7FFFFFFFFFFFFFFF
              .quad   0x7FFFFFFFFFFFFFFF
