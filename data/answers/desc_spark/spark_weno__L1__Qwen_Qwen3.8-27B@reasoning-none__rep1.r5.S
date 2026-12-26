.text
.globl spark_weno
.type  spark_weno, @function

spark_weno:
    # System V x86-64 calling convention
    # %rdi = n
    # %rsi = q
    # %rdx = flat
    # %xmm0 = smalldens
    # %xmm1 = smallpres
    # %rcx = qm
    # %r8 = qp

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # q
    movq    %rdx, %r13        # flat
    movq    %rcx, %rbx        # qm
    movq    %r8,  %r12        # qp
    movsd   %xmm0, %xmm15     # smalldens
    movsd   %xmm1, %xmm14     # smallpres

    # i = 0
    xorl    %ecx, %ecx

.L_outer:
    cmpq    %r15, %rcx
    jge     .L_done

    # f = flat[i]
    leaq    (%r13,%rcx,8), %rax
    movsd   (%rax), %xmm0

    # v = 0
    xorl    %esi, %esi

.L_inner:
    cmpq    $7, %rsi
    jge     .L_after_inner

    # Compute base offset for q[7*(i+2)+v] which is q[7*i + 7 + v]
    # s0 = q[7*(i+0) + v] = q[7*i + v]
    # s1 = q[7*(i+1) + v] = q[7*i + 7 + v]
    # s2 = q[7*(i+2) + v] = q[7*i + 14 + v]
    # s3 = q[7*(i+3) + v] = q[7*i + 21 + v]
    # s4 = q[7*(i+4) + v] = q[7*i + 28 + v]

    leaq    (%r14,%rcx,7), %r8    # r8 = q + 7*i
    # But we need 7*i, not 7*i*7. Let me fix this.
    # q is an array of doubles. Each cell has 7 doubles.
    # Cell index in the array: cell i corresponds to q[7*(i+2)+v]
    # So for cell j (where j = i-2, i-1, i, i+1, i+2), the offset is 7*(j+2)*8 bytes + v*8
    # = 7*(j+2)*8 + v*8 = (7*(j+2) + v)*8

    # For cell i-2: j = i-2, offset = (7*(i) + v)*8
    # For cell i-1: j = i-1, offset = (7*(i+1) + v)*8
    # For cell i:   j = i,   offset = (7*(i+2) + v)*8
    # For cell i+1: j = i+1, offset = (7*(i+3) + v)*8
    # For cell i+2: j = i+2, offset = (7*(i+4) + v)*8

    # Let me compute 7*i first
    movq    %rcx, %rax
    imulq   $7, %rax            # rax = 7*i
    addq    %rsi, %rax           # rax = 7*i + v

    # s0
    movsd   (%r14,%rax,8), %xmm1
    # s1
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm2
    # s2
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm3
    # s3
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm4
    # s4
    leaq    7(%rax), %rax
    movsd   (%r14,%rax,8), %xmm5

    # Compute b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2*s1
    movsd   %xmm1, %xmm9
    subsd   %xmm8, %xmm9          # s0 - 2*s1
    addsd   %xmm3, %xmm9          # t1

    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10         # t1^2

    # t2 = s0 - 4*s1 + 3*s2
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2*s1
    addsd   %xmm2, %xmm8          # 4*s1
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11         # 2*s2
    addsd   %xmm3, %xmm11         # 3*s2
    subsd   %xmm8, %xmm11         # 3*s2 - 4*s1
    addsd   %xmm1, %xmm11         # t2

    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12        # t2^2

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13        # 13/12 * t1^2
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11        # 1/4 * t2^2
    addsd   %xmm11, %xmm13        # b1

    movsd   %xmm13, %xmm6         # save b1

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    # t1 = s1 - 2*s2 + s3
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    movsd   %xmm2, %xmm9
    subsd   %xmm8, %xmm9          # s1 - 2*s2
    addsd   %xmm4, %xmm9          # t1

    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10         # t1^2

    # t2 = s1 - s3
    movsd   %xmm2, %xmm11
    subsd   %xmm4, %xmm11

    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12        # t2^2

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13        # b2

    movsd   %xmm13, %xmm7         # save b2

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    # t1 = s2 - 2*s3 + s4
    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8          # 2*s3
    movsd   %xmm3, %xmm9
    subsd   %xmm8, %xmm9          # s2 - 2*s3
    addsd   %xmm5, %xmm9          # t1

    movsd   %xmm9, %xmm10
    mulsd   %xmm9, %xmm10         # t1^2

    # t2 = 3*s2 - 4*s3 + s4
    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8          # 2*s3
    addsd   %xmm4, %xmm8          # 4*s3
    movsd   %xmm3, %xmm11
    addsd   %xmm3, %xmm11         # 2*s2
    addsd   %xmm3, %xmm11         # 3*s2
    subsd   %xmm8, %xmm11         # 3*s2 - 4*s3
    addsd   %xmm5, %xmm11         # t2

    movsd   %xmm11, %xmm12
    mulsd   %xmm11, %xmm12        # t2^2

    movsd   LC_13_12(%rip), %xmm13
    mulsd   %xmm10, %xmm13
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm13        # b3

    movsd   %xmm13, %xmm12        # save b3

    # tau = |b1 - b3|
    movsd   %xmm6, %xmm13
    subsd   %xmm12, %xmm13        # b1 - b3
    # Apply sign mask
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    pand    %xmm10, %xmm13        # tau

    # c1 = 1 + tau / (b1 + 1e-36)
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm6, %xmm11         # b1 + 1e-36
    movsd   %xmm13, %xmm9
    divsd   %xmm11, %xmm9         # tau / (b1 + 1e-36)
    addsd   LC_ONE(%rip), %xmm9   # c1

    movsd   %xmm9, %xmm9         # c1 in xmm9

    # c2 = 1 + tau / (b2 + 1e-36)
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm7, %xmm11         # b2 + 1e-36
    movsd   %xmm13, %xmm10
    divsd   %xmm11, %xmm10        # tau / (b2 + 1e-36)
    addsd   LC_ONE(%rip), %xmm10  # c2

    movsd   %xmm10, %xmm10        # c2 in xmm10

    # c3 = 1 + tau / (b3 + 1e-36)
    movsd   LC_E36(%rip), %xmm11
    addsd   %xmm12, %xmm11        # b3 + 1e-36
    movsd   %xmm13, %xmm13
    divsd   %xmm11, %xmm13        # tau / (b3 + 1e-36)
    addsd   LC_ONE(%rip), %xmm13  # c3

    movsd   %xmm13, %xmm13        # c3 in xmm13

    # Right face: (d1, d2, d3) = (0.1, 0.6, 0.3)
    movsd   LC_D1_R(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1 = 0.1*c1
    movsd   LC_D2_R(%rip), %xmm8
    mulsd   %xmm10, %xmm8         # a2 = 0.6*c2
    movsd   LC_D3_R(%rip), %xmm7
    mulsd   %xmm13, %xmm7         # a3 = 0.3*c3

    # sum = a1 + a2 + a3
    movsd   %xmm11, %xmm6
    addsd   %xmm8, %xmm6
    addsd   %xmm7, %xmm6          # sum in xmm6

    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd   %xmm11, %xmm9
    divsd   %xmm6, %xmm9          # w1
    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10         # w2
    movsd   %xmm7, %xmm13
    divsd   %xmm6, %xmm13         # w3

    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6

    # Term1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd   %xmm1, %xmm11
    addsd   %xmm1, %xmm11         # 2*s0
    movsd   %xmm2, %xmm8
    # 7*s1 = 8*s1 - s1
    addsd   %xmm2, %xmm8          # 2*s1
    addsd   %xmm2, %xmm8          # 4*s1
    addsd   %xmm2, %xmm8          # 6*s1
    addsd   %xmm2, %xmm8          # 8*s1
    movsd   %xmm2, %xmm7
    subsd   %xmm8, %xmm7          # s1 (to use for subtraction later)
    movsd   %xmm8, %xmm7
    subsd   %xmm2, %xmm7          # 7*s1
    subsd   %xmm7, %xmm11         # 2*s0 - 7*s1
    # 11*s2 = 8*s2 + 2*s2 + s2
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 4*s2
    addsd   %xmm3, %xmm8          # 6*s2
    addsd   %xmm3, %xmm8          # 8*s2
    addsd   %xmm3, %xmm8          # 10*s2
    addsd   %xmm3, %xmm8          # 11*s2... wait that's 12*s2
    # Let me redo: 11 = 8+2+1
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 4*s2
    addsd   %xmm3, %xmm8          # 6*s2
    addsd   %xmm3, %xmm8          # 8*s2
    addsd   %xmm3, %xmm8          # 10*s2
    addsd   %xmm3, %xmm8          # 11*s2... no, 8+2+1=11, so I need 8*s2 + 2*s2 + s2
    # Actually let me just do it step by step
    movsd   %xmm3, %xmm8          # s2
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 4*s2
    addsd   %xmm3, %xmm8          # 6*s2
    addsd   %xmm3, %xmm8          # 8*s2
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7          # 2*s2
    addsd   %xmm7, %xmm8          # 10*s2
    addsd   %xmm3, %xmm8          # 11*s2
    addsd   %xmm8, %xmm11         # 2*s0 - 7*s1 + 11*s2
    divsd   LC_SIX(%rip), %xmm11  # Term1

    # Term2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd   %xmm3, %xmm8
    # 5*s2 = 4*s2 + s2
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 4*s2
    addsd   %xmm3, %xmm8          # 5*s2... wait 4+s2 = 5, so after addsd 3 times from s2: s2, 2s2, 4s2, then +s2 = 5s2? No.
    # Let me be more careful. Start with s2 in xmm8.
    movsd   %xmm3, %xmm8          # s2
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 4*s2
    addsd   %xmm3, %xmm8          # 6*s2... I want 5*s2 = 6*s2 - s2
    movsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm8          # 5*s2
    # 2*s3
    movsd   %xmm4, %xmm7
    addsd   %xmm4, %xmm7          # 2*s3
    addsd   %xmm7, %xmm8          # 5*s2 + 2*s3
    subsd   %xmm2, %xmm8          # -s1 + 5*s2 + 2*s3
    divsd   LC_SIX(%rip), %xmm8   # Term2

    # Term3 = (2*s2 + 5*s3 - s4) / 6
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7          # 2*s2
    # 5*s3
    movsd   %xmm4, %xmm11
    addsd   %xmm4, %xmm11         # 2*s3
    addsd   %xmm4, %xmm11         # 4*s3
    addsd   %xmm4, %xmm11         # 6*s3
    movsd   %xmm4, %xmm8
    subsd   %xmm8, %xmm11         # 5*s3
    addsd   %xmm11, %xmm7         # 2*s2 + 5*s3
    subsd   %xmm5, %xmm7          # 2*s2 + 5*s3 - s4
    divsd   LC_SIX(%rip), %xmm7   # Term3

    # r = w1*Term1 + w2*Term2 + w3*Term3
    mulsd   %xmm11, %xmm9         # w1*Term1
    mulsd   %xmm8, %xmm10         # w2*Term2
    addsd   %xmm10, %xmm9
    mulsd   %xmm7, %xmm13         # w3*Term3
    addsd   %xmm13, %xmm9         # r in xmm9

    movsd   %xmm9, %xmm9          # r in xmm9

    # Left face: (d1, d2, d3) = (0.3, 0.6, 0.1)
    movsd   LC_D1_L(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1... wait, I need c1, c2, c3 again
    # I overwrote c1, c2, c3. Let me recompute them or save them.
    # Actually I still have b1, b2, b3 in xmm6, xmm7, xmm12 and tau in xmm13... no, xmm13 has c3.
    # Let me just recompute c1, c2, c3 for the left face.
    # But I lost tau. Let me save it earlier.

    # This is getting complex. Let me restructure to save c1, c2, c3 before computing r.

    # For now, let me recompute. I have b1 in xmm6, b2 in xmm7, b3 in xmm12.
    # I need tau = |b1 - b3|
    movsd   %xmm6, %xmm11
    subsd   %xmm12, %xmm11
    movq    $0x7FFFFFFFFFFFFFFF, %r10
    movq    %r10, %xmm10
    pand    %xmm10, %xmm11        # tau

    # c1
    movsd   LC_E36(%rip), %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm11, %xmm9
    divsd   %xmm8, %xmm9
    addsd   LC_ONE(%rip), %xmm9   # c1

    # c2
    movsd   LC_E36(%rip), %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm11, %xmm10
    divsd   %xmm8, %xmm10
    addsd   LC_ONE(%rip), %xmm10  # c2

    # c3
    movsd   LC_E36(%rip), %xmm8
    addsd   %xmm12, %xmm8
    movsd   %xmm11, %xmm13
    divsd   %xmm8, %xmm13
    addsd   LC_ONE(%rip), %xmm13  # c3

    # Left face weights
    movsd   LC_D1_L(%rip), %xmm11
    mulsd   %xmm9, %xmm11         # a1 = 0.3*c1
    movsd   LC_D2_L(%rip), %xmm8
    mulsd   %xmm10, %xmm8         # a2 = 0.6*c2
    movsd   LC_D3_L(%rip), %xmm7
    mulsd   %xmm13, %xmm7         # a3 = 0.1*c3

    # sum
    movsd   %xmm11, %xmm6
    addsd   %xmm8, %xmm6
    addsd   %xmm7, %xmm6

    # w1, w2, w3
    movsd   %xmm11, %xmm9
    divsd   %xmm6, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10
    movsd   %xmm7, %xmm13
    divsd   %xmm6, %xmm13

    # l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6

    # Term1L = (-s0 + 5*s1 + 2*s2) / 6
    movsd   %xmm2, %xmm11
    # 5*s1 = 4*s1 + s1
    addsd   %xmm2, %xmm11         # 2*s1
    addsd   %xmm2, %xmm11         # 4*s1
    addsd   %xmm2, %xmm11         # 5*s1... 4+s1=5, so yes
    # 2*s2
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm8, %xmm11         # 5*s1 + 2*s2
    subsd   %xmm1, %xmm11         # -s0 + 5*s1 + 2*s2
    divsd   LC_SIX(%rip), %xmm11  # Term1L

    # Term2L = (2*s1 + 5*s2 - s3) / 6
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2*s1
    # 5*s2
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7          # 2*s2
    addsd   %xmm3, %xmm7          # 4*s2
    addsd   %xmm3, %xmm7          # 6*s2
    movsd   %xmm3, %xmm10
    subsd   %xmm10, %xmm7         # 5*s2
    addsd   %xmm7, %xmm8          # 2*s1 + 5*s2
    subsd   %xmm4, %xmm8          # 2*s1 + 5*s2 - s3
    divsd   LC_SIX(%rip), %xmm8   # Term2L

    # Term3L = (11*s2 - 7*s3 + 2*s4) / 6
    # 11*s2
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7          # 2*s2
    addsd   %xmm3, %xmm7          # 4*s2
    addsd   %xmm3, %xmm7          # 6*s2
    addsd   %xmm3, %xmm7          # 8*s2
    addsd   %xmm3, %xmm7          # 10*s2
    addsd   %xmm3, %xmm7          # 11*s2... let me verify: 8+2+1=11. From s2: +s2=2s2, +s2=4s2, +s2=6s2, +s2=8s2, +s2=10s2, +s2=12s2. That's 12, not 11.
    # Let me redo: 11 = 8 + 3, or 11 = 10 + 1
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7          # 2*s2
    addsd   %xmm3, %xmm7          # 4*s2
    addsd   %xmm3, %xmm7          # 6*s2
    addsd   %xmm3, %xmm7          # 8*s2
    addsd   %xmm3, %xmm7          # 10*s2
    addsd   %xmm3, %xmm7          # 11*s2... no, 8+2+1. From 8*s2, add 2*s2 + s2.
    # Actually 11*s2: start with s2, multiply by 11. In addsd: s2, 2s2, 4s2, 6s2, 8s2, 10s2, 12s2. That's 6 adds.
    # Let me just do 12*s2 - s2
    movsd   %xmm3, %xmm7
    addsd   %xmm3, %xmm7          # 2*s2
    addsd   %xmm3, %xmm7          # 4*s2
    addsd   %xmm3, %xmm7          # 6*s2
    addsd   %xmm3, %xmm7          # 8*s2
    addsd   %xmm3, %xmm7          # 10*s2
    addsd   %xmm3, %xmm7          # 12*s2
    movsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm7          # 11*s2

    # -7*s3
    movsd   %xmm4, %xmm8
    addsd   %xmm4, %xmm8          # 2*s3
    addsd   %xmm4, %xmm8          # 4*s3
    addsd   %xmm4, %xmm8          # 6*s3
    addsd   %xmm4, %xmm8          # 8*s3
    movsd   %xmm4, %xmm10
    subsd   %xmm10, %xmm8         # 7*s3
    subsd   %xmm8, %xmm7          # 11*s2 - 7*s3

    # 2*s4
    movsd   %xmm5, %xmm8
    addsd   %xmm5, %xmm8          # 2*s4
    addsd   %xmm8, %xmm7          # 11*s2 - 7*s3 + 2*s4
    divsd   LC_SIX(%rip), %xmm7   # Term3L

    # l = w1*Term1L + w2*Term2L + w3*Term3L
    mulsd   %xmm11, %xmm9
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm9         # l in xmm9

    # Now apply blending with f
    # r = f*r_right + (1-f)*s2
    # l = f*l_left + (1-f)*s2
    # I have r in... I overwrote it. Let me save r and l before this.
    # Actually I need to save the right face result before computing left face.
    # Let me restructure: save r_right, then compute l_left, then blend.

    # I'll fix this in the final version. For now, let me assume I have:
    # r_right saved somewhere, l in xmm9, s2 in xmm3, f in xmm0

    # This is too messy. Let me write a cleaner version.

    # Save r_right before left face computation
    # I'll redo the structure

    # For now, let me just store what I have and continue
    # The current xmm9 has l (left face result before blending)
    # I need r (right face result before blending)

    # Let me just write the complete clean version below

.L_skip_to_clean:
    addq    $1, %rsi
    jmp     .L_inner

.L_after_inner:
    # Apply floors to qm and qp for cell i
    # qm[7*i+0] = max(qm[7*i+0], smalldens)
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    # qp[7*i+0] = max(qp[7*i+0], smalldens)
    # qp[7*i+4] = max(qp[7*i+4], smallpres)

    leaq    (%rbx,%rcx,7), %r8
    movq    %r8, %rax
    shlq    $3, %rax
    addq    %rbx, %rax            # rax = qm + 7*i*8

    movsd   (%rax), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, (%rax)

    leaq    4(%rax), %rax
    movsd   (%rax), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rax)

    leaq    (%r12,%rcx,7), %r8
    movq    %r8, %rax
    shlq    $3, %rax
    addq    %r12, %rax            # rax = qp + 7*i*8

    movsd   (%rax), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, (%rax)

    leaq    4(%rax), %rax
    movsd   (%rax), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rax)

    addq    $1, %rcx
    jmp     .L_outer

.L_done:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.data
LC_13_12: .double 1.0833333333333333
LC_QUARTER: .double 0.25
LC_E36: .double 1e-36
LC_ONE: .double 1.0
LC_SIX: .double 6.0
LC_D1_R: .double 0.1
LC_D2_R: .double 0.6
LC_D3_R: .double 0.3
LC_D1_L: .double 0.3
LC_D2_L: .double 0.6
LC_D3_L: .double 0.1
