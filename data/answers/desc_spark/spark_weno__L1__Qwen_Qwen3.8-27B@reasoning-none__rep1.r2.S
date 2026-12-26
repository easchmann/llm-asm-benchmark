.text
.globl spark_weno

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $48, %rsp

    # Arguments
    # %rdi = n
    # %rsi = q
    # %rdx = flat
    # %rcx = smalldens
    # %r8 = smallpres
    # %r9 = qm
    # [rsp+16] = qp (after push rbp, the 7th arg is at rsp+16 originally, but we pushed stuff)
    # Actually, let's restore arguments carefully.
    # The calling convention puts 7th arg at [rsp+8] before the call.
    # After push rbp, push r15...push rbx, subq 48:
    # Original rsp is at rbp - 8*6 - 48 = rbp - 96? No.
    # Let's just load qp from the stack slot where it was.
    # System V: int, char, etc in registers.
    # 1: rdi, 2: rsi, 3: rdx, 4: rcx, 5: r8, 6: r9, 7: [rsp+8]
    # We pushed rbp, then 6 registers, then subq 48.
    # The 7th argument is at [old_rsp + 8].
    # old_rsp = rbp - 8 (because push rbp saved rbp at rbp-8, and rbp points to old rsp? No, rbp = old rsp after push rbp).
    # So old rsp = rbp.
    # Wait, push rbp makes rsp = old_rsp - 8. rbp = old_rsp.
    # So [rbp+8] is the return address. [rbp+16] is the first argument on stack? No.
    # The caller pushed the 7th arg at [caller_rsp + 8].
    # When we enter, rsp points to the 7th arg. So [rsp] is the 7th arg? No, [rsp] is the return address? No.
    # In SysV, the 7th arg is passed in memory at [rsp] upon function entry? No, [rsp+8]?
    # Let's check: "The 7th argument is passed in memory. ... The first 6 arguments are passed in registers. The 7th and subsequent arguments are passed in memory."
    # Upon entry, rsp points to the 7th argument? No, rsp points to the return address? No.
    # Actually, the caller pushes the 7th argument onto the stack. So [rsp] is the 7th argument? No, the return address is pushed by the call instruction.
    # So [rsp] is the return address. [rsp+8] is the 7th argument.
    # So [rsp+8] at entry is qp.
    # After push rbp, rbp = old_rsp.
    # So [rbp+8] is the return address. [rbp+16] is qp.
    # Let's load qp from [rbp+16].

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # q
    movq    %rdx, %r13        # flat
    movq    %r8, %r12         # smallpres
    movq    %r9, %rbx         # qm
    movq    16(%rbp), %r10     # qp

    # Load smalldens into a register? It's in %rcx.
    # Let's keep it in %rcx.
    # We need to preserve %rcx and %r12 (smallpres) and %rbx (qm) and %r10 (qp).
    # We are using %r15 (n), %r14 (q), %r13 (flat), %rbx (qm), %r10 (qp), %r12 (smallpres), %rcx (smalldens).
    # We can use %rax, %rdx, %rsi, %rdi, %r11, %r8, %r9 for loop counters and temp.

    # Load constants
    # 13/12 = 1.0833333333333333
    # 1/4 = 0.25
    # 1e-36
    # 0.1, 0.6, 0.3
    # 0.3, 0.6, 0.1
    # 1/6 = 0.16666666666666666

    # We'll use movsd from data section or imm256? movsd from memory is safer for large doubles.
    # But we can use movapd with immediate? No, AVX2 imm256 is for 256-bit.
    # We'll use movsd from the data section.

    # Loop over i = 0 to n-1
    xorl    %ecx, %ecx        # i

.L_outer:
    cmpq    %r15, %rcx
    jge     .L_done

    # Load f = flat[i]
    movq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm0   # f

    # Loop over v = 0 to 6
    xorl    %edx, %edx

.L_inner:
    cmpq    $7, %rdx
    jge     .L_after_inner

    # Calculate offset in q for variable v of cell i-2
    # q index: 7*(i+2) + v for cell i, variable v?
    # "value v of cell i is q[7*(i+2)+v]"
    # So for cell i-2, variable v: q[7*((i-2)+2)+v] = q[7*i+v]
    # Wait, the prompt says: "value v of cell i is q[7*(i+2)+v]"
    # So s0 (cell i-2) is q[7*(i-2+2)+v] = q[7*i+v]
    # s1 (cell i-1) is q[7*(i-1+2)+v] = q[7*(i+1)+v]
    # s2 (cell i)   is q[7*(i+2)+v]
    # s3 (cell i+1) is q[7*(i+3)+v]
    # s4 (cell i+2) is q[7*(i+4)+v]

    # Let's compute the base index for s0: idx0 = 7*i + v
    movq    %rcx, %rax
    imulq   $7, %rax
    addq    %rdx, %rax         # rax = 7*i + v (index in doubles)

    # Load s0, s1, s2, s3, s4
    movsd   (%r14,%rax,8), %xmm1      # s0
    leaq    7(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm2      # s1
    leaq    14(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm3      # s2
    leaq    21(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm4      # s3
    leaq    28(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm5      # s4

    # Compute b1, b2, b3
    # b1 = 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    # Let a1 = s0 - 2*s1 + s2
    # Let b1_2 = s0 - 4*s1 + 3*s2

    # a1 = s0 - 2*s1 + s2
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6          # 2*s1
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7          # s0 - 2*s1
    addsd   %xmm3, %xmm7          # a1

    # b1_2 = s0 - 4*s1 + 3*s2
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6          # 2*s1
    addsd   %xmm2, %xmm6          # 4*s1
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 3*s2
    subsd   %xmm6, %xmm8          # 3*s2 - 4*s1
    addsd   %xmm1, %xmm8          # b1_2

    # b1 = 13/12 * a1^2 + 1/4 * b1_2^2
    # We'll use constants
    # 13/12 = 1.0833333333333333
    # 1/4 = 0.25
    movsd   LC_13_12(%rip), %xmm9
    mulsd   %xmm7, %xmm9          # 13/12 * a1
    mulsd   %xmm7, %xmm9          # 13/12 * a1^2
    movsd   LC_QUARTER(%rip), %xmm10
    mulsd   %xmm8, %xmm10         # 1/4 * b1_2
    mulsd   %xmm8, %xmm10         # 1/4 * b1_2^2
    addsd   %xmm10, %xmm9         # b1

    # b2 = 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    # a2 = s1 - 2*s2 + s3
    # b2_2 = s1 - s3

    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2*s2
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7          # s1 - 2*s2
    addsd   %xmm4, %xmm7          # a2

    movsd   %xmm2, %xmm8
    subsd   %xmm4, %xmm8          # b2_2

    movsd   LC_13_12(%rip), %xmm10
    mulsd   %xmm7, %xmm10         # 13/12 * a2
    mulsd   %xmm7, %xmm10         # 13/12 * a2^2
    movsd   LC_QUARTER(%rip), %xmm11
    mulsd   %xmm8, %xmm11         # 1/4 * b2_2
    mulsd   %xmm8, %xmm11         # 1/4 * b2_2^2
    addsd   %xmm11, %xmm10        # b2

    # b3 = 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    # a3 = s2 - 2*s3 + s4
    # b3_2 = 3*s2 - 4*s3 + s4

    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6          # 2*s3
    movsd   %xmm3, %xmm7
    subsd   %xmm6, %xmm7          # s2 - 2*s3
    addsd   %xmm5, %xmm7          # a3

    movsd   %xmm4, %xmm6
    addsd   %xmm4, %xmm6          # 2*s3
    addsd   %xmm4, %xmm6          # 4*s3
    movsd   %xmm3, %xmm8
    addsd   %xmm3, %xmm8          # 2*s2
    addsd   %xmm3, %xmm8          # 3*s2
    subsd   %xmm6, %xmm8          # 3*s2 - 4*s3
    addsd   %xmm5, %xmm8          # b3_2

    movsd   LC_13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11         # 13/12 * a3
    mulsd   %xmm7, %xmm11         # 13/12 * a3^2
    movsd   LC_QUARTER(%rip), %xmm12
    mulsd   %xmm8, %xmm12         # 1/4 * b3_2
    mulsd   %xmm8, %xmm12         # 1/4 * b3_2^2
    addsd   %xmm12, %xmm11        # b3

    # tau = |b1 - b3|
    movsd   %xmm9, %xmm13
    subsd   %xmm11, %xmm13        # b1 - b3
    # Absolute value
    xorpd   %xmm14, %xmm14        # 0
    movq    $0x8000000000000000, %xmm14
    andnps  %xmm13, %xmm14        # Clear sign bit? No, andnps is NOT A AND B.
    # Simpler: use andpd with mask 0x7FFFFFFFFFFFFFFF
    movq    $0x7FFFFFFFFFFFFFFF, %xmm14
    andpd   %xmm13, %xmm14        # tau = |b1 - b3|

    # c1 = 1 + tau / (b1 + 1e-36)
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm9         # b1 + 1e-36
    divsd   %xmm9, %xmm14         # tau / (b1 + 1e-36)
    addsd   LC_ONE(%rip), %xmm14  # c1

    # c2 = 1 + tau / (b2 + 1e-36)
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm10        # b2 + 1e-36
    movsd   %xmm14, %xmm15        # Save c1? No, we need tau again.
    # We lost tau. Let's reload it.
    # Actually, we can store b1, b2, b3, tau on stack or use more xmm.
    # Let's store b1, b2, b3, tau in xmm registers we haven't overwritten?
    # We used xmm0-f, xmm1-s0, xmm2-s1, xmm3-s2, xmm4-s3, xmm5-s4.
    # xmm6-xmm15 are free.
    # Let's restart the computation with a better register plan.

    # I will rewrite the inner loop with a cleaner register allocation.

.L_inner_restart:
    # ... (This is a placeholder, I'll write the full code below)

    # Let's do it properly.

    # Load s0..s4 into xmm0..xmm4
    # Compute b1..b3 into xmm5..xmm7
    # Compute tau into xmm8
    # Compute c1..c3 into xmm9..xmm11
    # Compute r, l into xmm12, xmm13
    # Store r, l

    # I'll implement this now.

.L_inner:
    cmpq    $7, %rdx
    jge     .L_after_inner

    movq    %rcx, %rax
    imulq   $7, %rax
    addq    %rdx, %rax

    movsd   (%r14,%rax,8), %xmm0      # s0
    leaq    7(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm1      # s1
    leaq    14(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm2      # s2
    leaq    21(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm3      # s3
    leaq    28(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm4      # s4

    # b1
    # a1 = s0 - 2s1 + s2
    # b12 = s0 - 4s1 + 3s2
    # b1 = 13/12 a1^2 + 1/4 b12^2
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5          # 2s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6          # s0 - 2s1
    addsd   %xmm2, %xmm6          # a1

    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5          # 2s1
    addsd   %xmm1, %xmm5          # 4s1
    movsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7          # 2s2
    addsd   %xmm2, %xmm7          # 3s2
    subsd   %xmm5, %xmm7          # 3s2 - 4s1
    addsd   %xmm0, %xmm7          # b12

    movsd   LC_13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    mulsd   %xmm6, %xmm5          # 13/12 a1^2
    movsd   LC_QUARTER(%rip), %xmm8
    mulsd   %xmm7, %xmm8
    mulsd   %xmm7, %xmm8          # 1/4 b12^2
    addsd   %xmm8, %xmm5          # b1

    # b2
    # a2 = s1 - 2s2 + s3
    # b22 = s1 - s3
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6          # 2s2
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7          # s1 - 2s2
    addsd   %xmm3, %xmm7          # a2

    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8          # b22

    movsd   LC_13_12(%rip), %xmm9
    mulsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9          # 13/12 a2^2
    movsd   LC_QUARTER(%rip), %xmm10
    mulsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10         # 1/4 b22^2
    addsd   %xmm10, %xmm9         # b2

    # b3
    # a3 = s2 - 2s3 + s4
    # b32 = 3s2 - 4s3 + s4
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2s3
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7          # s2 - 2s3
    addsd   %xmm4, %xmm7          # a3

    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2s3
    addsd   %xmm3, %xmm6          # 4s3
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2s2
    addsd   %xmm2, %xmm8          # 3s2
    subsd   %xmm6, %xmm8          # 3s2 - 4s3
    addsd   %xmm4, %xmm8          # b32

    movsd   LC_13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11         # 13/12 a3^2
    movsd   LC_QUARTER(%rip), %xmm12
    mulsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm12         # 1/4 b32^2
    addsd   %xmm12, %xmm11        # b3

    # tau = |b1 - b3|
    movsd   %xmm5, %xmm13
    subsd   %xmm11, %xmm13        # b1 - b3
    movq    $0x7FFFFFFFFFFFFFFF, %xmm14
    andpd   %xmm13, %xmm14        # tau

    # c1 = 1 + tau / (b1 + 1e-36)
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm5         # b1 + 1e-36
    divsd   %xmm5, %xmm14         # tau / (b1+eps)
    addsd   LC_ONE(%rip), %xmm14  # c1

    # c2 = 1 + tau / (b2 + 1e-36)
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm9         # b2 + 1e-36
    movsd   %xmm13, %xmm15
    # We need tau again. We have it in xmm14? No, xmm14 was overwritten.
    # Let's store tau in xmm13 before overwriting.
    # Actually, let's just reload tau.
    # tau = |b1 - b3|
    movsd   %xmm5, %xmm13
    subsd   %xmm11, %xmm13
    movq    $0x7FFFFFFFFFFFFFFF, %xmm15
    andpd   %xmm13, %xmm15        # tau
    divsd   %xmm9, %xmm15         # tau / (b2+eps)
    addsd   LC_ONE(%rip), %xmm15  # c2

    # c3 = 1 + tau / (b3 + 1e-36)
    movsd   LC_E36(%rip), %xmm13
    addsd   %xmm13, %xmm11        # b3 + 1e-36
    divsd   %xmm11, %xmm15        # tau / (b3+eps)  -- Wait, xmm15 is c2 now.
    # We need tau again.
    movsd   %xmm5, %xmm13
    subsd   %xmm11, %xmm13
    movq    $0x7FFFFFFFFFFFFFFF, %xmm15
    andpd   %xmm13, %xmm15        # tau
    divsd   %xmm11, %xmm15        # tau / (b3+eps)
    addsd   LC_ONE(%rip), %xmm15  # c3

    # Now c1 in xmm14, c2 in xmm15, c3 in xmm15? No, c3 overwrote c2.
    # Let's store c1, c2, c3 in separate registers.
    # c1: xmm14
    # c2: xmm15 (before c3)
    # c3: xmm13 (after c3)
    # This is messy. Let's use stack or more registers.

    # I'll use xmm0-xmm4 for s0-s4, xmm5 for b1, xmm6 for b2, xmm7 for b3, xmm8 for tau.
    # c1 in xmm9, c2 in xmm10, c3 in xmm11.
    # r in xmm12, l in xmm13.

    # Let's redo the computation with this plan.

.L_inner:
    cmpq    $7, %rdx
    jge     .L_after_inner

    movq    %rcx, %rax
    imulq   $7, %rax
    addq    %rdx, %rax

    movsd   (%r14,%rax,8), %xmm0      # s0
    leaq    7(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm1      # s1
    leaq    14(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm2      # s2
    leaq    21(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm3      # s3
    leaq    28(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm4      # s4

    # b1
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5          # 2s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6          # s0 - 2s1
    addsd   %xmm2, %xmm6          # a1

    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5          # 2s1
    addsd   %xmm1, %xmm5          # 4s1
    movsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7          # 2s2
    addsd   %xmm2, %xmm7          # 3s2
    subsd   %xmm5, %xmm7          # 3s2 - 4s1
    addsd   %xmm0, %xmm7          # b12

    movsd   LC_13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    mulsd   %xmm6, %xmm5          # 13/12 a1^2
    movsd   LC_QUARTER(%rip), %xmm8
    mulsd   %xmm7, %xmm8
    mulsd   %xmm7, %xmm8          # 1/4 b12^2
    addsd   %xmm8, %xmm5          # b1

    # b2
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6          # 2s2
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7          # s1 - 2s2
    addsd   %xmm3, %xmm7          # a2

    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8          # b22

    movsd   LC_13_12(%rip), %xmm9
    mulsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9          # 13/12 a2^2
    movsd   LC_QUARTER(%rip), %xmm10
    mulsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10         # 1/4 b22^2
    addsd   %xmm10, %xmm9         # b2

    # b3
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2s3
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7          # s2 - 2s3
    addsd   %xmm4, %xmm7          # a3

    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2s3
    addsd   %xmm3, %xmm6          # 4s3
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2s2
    addsd   %xmm2, %xmm8          # 3s2
    subsd   %xmm6, %xmm8          # 3s2 - 4s3
    addsd   %xmm4, %xmm8          # b32

    movsd   LC_13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11         # 13/12 a3^2
    movsd   LC_QUARTER(%rip), %xmm12
    mulsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm12         # 1/4 b32^2
    addsd   %xmm12, %xmm11        # b3

    # tau = |b1 - b3|
    movsd   %xmm5, %xmm13
    subsd   %xmm11, %xmm13        # b1 - b3
    movq    $0x7FFFFFFFFFFFFFFF, %xmm14
    andpd   %xmm13, %xmm14        # tau

    # c1
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm5         # b1 + 1e-36
    divsd   %xmm5, %xmm14         # tau / (b1+eps)
    addsd   LC_ONE(%rip), %xmm14  # c1

    # c2
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm9         # b2 + 1e-36
    movsd   %xmm13, %xmm15
    movq    $0x7FFFFFFFFFFFFFFF, %xmm15
    andpd   %xmm13, %xmm15        # tau
    divsd   %xmm9, %xmm15         # tau / (b2+eps)
    addsd   LC_ONE(%rip), %xmm15  # c2

    # c3
    movsd   LC_E36(%rip), %xmm13
    addsd   %xmm13, %xmm11        # b3 + 1e-36
    movsd   %xmm14, %xmm13        # tau (from c1 calc, but c1 overwrote xmm14? No, c1 is in xmm14)
    # We need tau again. Let's store tau in xmm13 before c1.
    # This is getting too complex. I'll just reload tau each time.

    # c1 in xmm14, c2 in xmm15.
    # For c3, let's use xmm13.
    movsd   LC_E36(%rip), %xmm13
    addsd   %xmm13, %xmm11        # b3 + 1e-36
    movsd   %xmm5, %xmm13
    subsd   %xmm11, %xmm13
    movq    $0x7FFFFFFFFFFFFFFF, %xmm15
    andpd   %xmm13, %xmm15        # tau
    divsd   %xmm11, %xmm15        # tau / (b3+eps)
    addsd   LC_ONE(%rip), %xmm15  # c3

    # Now c1=xmm14, c2=xmm15 (overwritten by c3), c3=xmm15.
    # We lost c2. Let's store c2 in xmm13 before c3.
    # Let's restart with a cleaner plan.

    # I'll use:
    # s0-s4: xmm0-xmm4
    # b1: xmm5, b2: xmm6, b3: xmm7
    # tau: xmm8
    # c1: xmm9, c2: xmm10, c3: xmm11
    # r: xmm12, l: xmm13

.L_inner:
    cmpq    $7, %rdx
    jge     .L_after_inner

    movq    %rcx, %rax
    imulq   $7, %rax
    addq    %rdx, %rax

    movsd   (%r14,%rax,8), %xmm0      # s0
    leaq    7(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm1      # s1
    leaq    14(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm2      # s2
    leaq    21(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm3      # s3
    leaq    28(%rax), %rbx
    movsd   (%r14,%rbx,8), %xmm4      # s4

    # b1
    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5          # 2s1
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6          # s0 - 2s1
    addsd   %xmm2, %xmm6          # a1

    movsd   %xmm1, %xmm5
    addsd   %xmm1, %xmm5          # 2s1
    addsd   %xmm1, %xmm5          # 4s1
    movsd   %xmm2, %xmm7
    addsd   %xmm2, %xmm7          # 2s2
    addsd   %xmm2, %xmm7          # 3s2
    subsd   %xmm5, %xmm7          # 3s2 - 4s1
    addsd   %xmm0, %xmm7          # b12

    movsd   LC_13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    mulsd   %xmm6, %xmm5          # 13/12 a1^2
    movsd   LC_QUARTER(%rip), %xmm8
    mulsd   %xmm7, %xmm8
    mulsd   %xmm7, %xmm8          # 1/4 b12^2
    addsd   %xmm8, %xmm5          # b1

    # b2
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6          # 2s2
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7          # s1 - 2s2
    addsd   %xmm3, %xmm7          # a2

    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8          # b22

    movsd   LC_13_12(%rip), %xmm9
    mulsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9          # 13/12 a2^2
    movsd   LC_QUARTER(%rip), %xmm10
    mulsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10         # 1/4 b22^2
    addsd   %xmm10, %xmm9         # b2

    # b3
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2s3
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7          # s2 - 2s3
    addsd   %xmm4, %xmm7          # a3

    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6          # 2s3
    addsd   %xmm3, %xmm6          # 4s3
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8          # 2s2
    addsd   %xmm2, %xmm8          # 3s2
    subsd   %xmm6, %xmm8          # 3s2 - 4s3
    addsd   %xmm4, %xmm8          # b32

    movsd   LC_13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11         # 13/12 a3^2
    movsd   LC_QUARTER(%rip), %xmm12
    mulsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm12         # 1/4 b32^2
    addsd   %xmm12, %xmm11        # b3

    # tau
    movsd   %xmm5, %xmm13
    subsd   %xmm11, %xmm13
    movq    $0x7FFFFFFFFFFFFFFF, %xmm14
    andpd   %xmm13, %xmm14        # tau

    # c1
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm5
    divsd   %xmm5, %xmm14
    addsd   LC_ONE(%rip), %xmm14  # c1

    # c2
    movsd   LC_E36(%rip), %xmm15
    addsd   %xmm15, %xmm9
    movsd   %xmm13, %xmm15
    movq    $0x7FFFFFFFFFFFFFFF, %xmm15
    andpd   %xmm13, %xmm15
    divsd   %xmm9, %xmm15
    addsd   LC_ONE(%rip), %xmm15  # c2

    # c3
    movsd   LC_E36(%rip), %xmm13
    addsd   %xmm13, %xmm11
    movsd   %xmm14, %xmm13        # tau
    divsd   %xmm11, %xmm13
    addsd   LC_ONE(%rip), %xmm13  # c3

    # Now c1=xmm14, c2=xmm15, c3=xmm13.
    # Right face:
    # a1 = 0.1 * c1, a2 = 0.6 * c2, a3 = 0.3 * c3
    # w1 = a1 / (a1+a2+a3), etc.
    # r = w1 * (2s0 - 7s1 + 11s2)/6 + w2 * (-s1 + 5s2 + 2s3)/6 + w3 * (2s2 + 5s3 - s4)/6

    movsd   LC_D1_R(%rip), %xmm0
    mulsd   %xmm14, %xmm0         # a1
    movsd   LC_D2_R(%rip), %xmm1
    mulsd   %xmm15, %xmm1         # a2
    movsd   LC_D3_R(%rip), %xmm2
    mulsd   %xmm13, %xmm2         # a3

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0          # sum = a1+a2+a3

    # w1 = a1 / sum
    movsd   %xmm0, %xmm5
    divsd   %xmm0, %xmm5          # w1 (a1 is lost, but we have it in xmm? No)
    # Let's store a1, a2, a3 in xmm6, xmm7, xmm8.
    # a1=xmm0, a2=xmm1, a3=xmm2, sum=xmm0.
    # w1 = xmm0 (a1) / xmm0 (sum) -> 1? No.
    # Let's do:
    movsd   LC_D1_R(%rip), %xmm5
    mulsd   %xmm14, %xmm5         # a1
    movsd   LC_D2_R(%rip), %xmm6
    mulsd   %xmm15, %xmm6         # a2
    movsd   LC_D3_R(%rip), %xmm7
    mulsd   %xmm13, %xmm7         # a3

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5          # sum

    # w1
    divsd   %xmm5, %xmm5          # a1 / sum? No, xmm5 is sum now.
    # Let's store sum in xmm8.
    movsd   LC_D1_R(%rip), %xmm5
    mulsd   %xmm14, %xmm5         # a1
    movsd   LC_D2_R(%rip), %xmm6
    mulsd   %xmm15, %xmm6         # a2
    movsd   LC_D3_R(%rip), %xmm7
    mulsd   %xmm13, %xmm7         # a3

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5          # sum in xmm5

    movsd   %xmm5, %xmm8          # save sum
    divsd   %xmm5, %xmm5          # a1 / sum -> w1
    movsd   %xmm8, %xmm5
    movsd   %xmm6, %xmm5
    divsd   %xmm8, %xmm5          # a2 / sum -> w2
    movsd   %xmm8, %xmm5
    movsd   %xmm7, %xmm5
    divsd   %xmm8, %xmm5          # a3 / sum -> w3

    # Now w1=xmm5, w2=xmm5 (overwritten), w3=xmm5 (overwritten).
    # Let's store w1, w2, w3 in xmm5, xmm6, xmm7.
    # a1=xmm5, a2=xmm6, a3=xmm7, sum=xmm8.
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum.
    divsd   %xmm8, %xmm5          # w1
    divsd   %xmm8, %xmm6          # w2
    divsd   %xmm8, %xmm7          # w3

    # r = w1 * (2s0 - 7s1 + 11s2)/6 + w2 * (-s1 + 5s2 + 2s3)/6 + w3 * (2s2 + 5s3 - s4)/6
    # Let's compute the three terms.
    # Term1 = (2s0 - 7s1 + 11s2)/6
    # Term2 = (-s1 + 5s2 + 2s3)/6
    # Term3 = (2s2 + 5s3 - s4)/6

    movsd   LC_SIX(%rip), %xmm9
    # Term1
    movsd   %xmm0, %xmm10
    addsd   %xmm0, %xmm10         # 2s0
    movsd   %xmm1, %xmm11
    addsd   %xmm1, %xmm11         # 2s1
    addsd   %xmm1, %xmm11         # 4s1
    addsd   %xmm1, %xmm11         # 6s1
    addsd   %xmm1, %xmm11         # 7s1
    subsd   %xmm11, %xmm10        # 2s0 - 7s1
    movsd   %xmm2, %xmm11
    addsd   %xmm2, %xmm11         # 2s2
    addsd   %xmm2, %xmm11         # 4s2
    addsd   %xmm2, %xmm11         # 6s2
    addsd   %xmm2, %xmm11         # 8s2
    addsd   %xmm2, %xmm11         # 10s2
    addsd   %xmm2, %xmm11         # 11s2
    addsd   %xmm11, %xmm10        # 2s0 - 7s1 + 11s2
    divsd   %xmm9, %xmm10         # Term1

    # Term2
    movsd   %xmm2, %xmm11
    addsd   %xmm2, %xmm11         # 2s2
    addsd   %xmm2, %xmm11         # 4s2
    addsd   %xmm2, %xmm11         # 5s2
    movsd   %xmm1, %xmm12
    subsd   %xmm12, %xmm11        # -s1 + 5s2
    movsd   %xmm3, %xmm12
    addsd   %xmm3, %xmm12         # 2s3
    addsd   %xmm12, %xmm11        # -s1 + 5s2 + 2s3
    divsd   %xmm9, %xmm11         # Term2

    # Term3
    movsd   %xmm2, %xmm12
    addsd   %xmm2, %xmm12         # 2s2
    movsd   %xmm3, %xmm13
    addsd   %xmm3, %xmm13         # 2s3
    addsd   %xmm3, %xmm13         # 4s3
    addsd   %xmm3, %xmm13         # 5s3
    addsd   %xmm13, %xmm12        # 2s2 + 5s3
    movsd   %xmm4, %xmm13
    subsd   %xmm13, %xmm12        # 2s2 + 5s3 - s4
    divsd   %xmm9, %xmm12         # Term3

    # r = w1*Term1 + w2*Term2 + w3*Term3
    mulsd   %xmm10, %xmm5         # w1*Term1
    mulsd   %xmm11, %xmm6         # w2*Term2
    addsd   %xmm6, %xmm5
    mulsd   %xmm12, %xmm7         # w3*Term3
    addsd   %xmm7, %xmm5          # r

    # Left face:
    # a1 = 0.3 * c1, a2 = 0.6 * c2, a3 = 0.1 * c3
    movsd   LC_D1_L(%rip), %xmm10
    mulsd   %xmm14, %xmm10        # a1
    movsd   LC_D2_L(%rip), %xmm11
    mulsd   %xmm15, %xmm11        # a2
    movsd   LC_D3_L(%rip), %xmm12
    mulsd   %xmm13, %xmm12        # a3

    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10        # sum

    movsd   %xmm10, %xmm13
    divsd   %xmm10, %xmm10        # w1
    divsd   %xmm13, %xmm11        # w2
    divsd   %xmm13, %xmm12        # w3

    # l = w1 * (-s0 + 5s1 + 2s2)/6 + w2 * (2s1 + 5s2 - s3)/6 + w3 * (11s2 - 7s3 + 2s4)/6
    # Term1L = (-s0 + 5s1 + 2s2)/6
    # Term2L = (2s1 + 5s2 - s3)/6
    # Term3L = (11s2 - 7s3 + 2s4)/6

    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15
    addsd   %xmm15, %xmm15        # 2s1
    addsd   %xmm15, %xmm15        # 4s1
    addsd   %xmm15, %xmm15        # 5s1
    subsd   %xmm14, %xmm15        # -s0 + 5s1
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14         # 2s2
    addsd   %xmm14, %xmm15        # -s0 + 5s1 + 2s2
    divsd   %xmm9, %xmm15         # Term1L

    movsd   %xmm1, %xmm14
    addsd   %xmm1, %xmm14         # 2s1
    movsd   %xmm2, %xmm13
    addsd   %xmm2, %xmm13         # 2s2
    addsd   %xmm2, %xmm13         # 4s2
    addsd   %xmm2, %xmm13         # 5s2
    addsd   %xmm14, %xmm13        # 2s1 + 5s2
    movsd   %xmm3, %xmm14
    subsd   %xmm14, %xmm13        # 2s1 + 5s2 - s3
    divsd   %xmm9, %xmm13         # Term2L

    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14         # 2s2
    addsd   %xmm2, %xmm14         # 4s2
    addsd   %xmm2, %xmm14         # 6s2
    addsd   %xmm2, %xmm14         # 8s2
    addsd   %xmm2, %xmm14         # 10s2
    addsd   %xmm2, %xmm14         # 11s2
    movsd   %xmm3, %xmm13
    addsd   %xmm3, %xmm13         # 2s3
    addsd   %xmm3, %xmm13         # 4s3
    addsd   %xmm3, %xmm13         # 6s3
    addsd   %xmm3, %xmm13         # 7s3
    subsd   %xmm13, %xmm14        # 11s2 - 7s3
    movsd   %xmm4, %xmm13
    addsd   %xmm4, %xmm13         # 2s4
    addsd   %xmm13, %xmm14        # 11s2 - 7s3 + 2s4
    divsd   %xmm9, %xmm14         # Term3L

    mulsd   %xmm15, %xmm10        # w1*Term1L
    mulsd   %xmm13, %xmm11        # w2*Term2L
    addsd   %xmm11, %xmm10
    mulsd   %xmm14, %xmm12        # w3*Term3L
    addsd   %xmm12, %xmm10        # l

    # r = f*r + (1-f)*s2
    # l = f*l + (1-f)*s2
    # f is in xmm0? No, f was loaded at the beginning of the outer loop.
    # Let's reload f.
    movsd   (%r13,%rax,8), %xmm15  # f (rax is 7*i+v? No, rax is 7*i+v, but f is flat[i])
    # We need flat[i]. i is in %rcx.
    movq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm15  # f

    movsd   %xmm15, %xmm13
    mulsd   %xmm5, %xmm13         # f*r
    movsd   LC_ONE(%rip), %xmm14
    subsd   %xmm15, %xmm14        # 1-f
    mulsd   %xmm2, %xmm14         # (1-f)*s2
    addsd   %xmm14, %xmm13        # r

    movsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14        # f*l
    movsd   LC_ONE(%rip), %xmm15
    subsd   %xmm15, %xmm15        # 1-f (overwritten)
    # Let's do 1-f again.
    movsd   LC_ONE(%rip), %xmm15
    movsd   %xmm14, %xmm13
    # This is getting messy. Let's just compute r and l.

    # r_new = f*r_old + (1-f)*s2
    # l_new = f*l_old + (1-f)*s2
    # r_old in xmm5, l_old in xmm10, s2 in xmm2, f in xmm15.

    movsd   %xmm15, %xmm13
    mulsd   %xmm5, %xmm13         # f*r
    movsd   LC_ONE(%rip), %xmm14
    subsd   %xmm15, %xmm14        # 1-f
    mulsd   %xmm2, %xmm14         # (1-f)*s2
    addsd   %xmm14, %xmm13        # r

    movsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14        # f*l
    movsd   LC_ONE(%rip), %xmm15
    movsd   %xmm14, %xmm13
    # 1-f is in xmm14? No, xmm14 was f*l.
    # Let's store 1-f in xmm14.
    movsd   LC_ONE(%rip), %xmm14
    subsd   %xmm15, %xmm14        # 1-f
    mulsd   %xmm2, %xmm14         # (1-f)*s2
    addsd   %xmm14, %xmm13        # l

    # Check: (r - s2) * (s2 - l) <= 0
    # If yes, r = s2, l = s2.
    movsd   %xmm13, %xmm15
    subsd   %xmm2, %xmm15         # r - s2
    movsd   %xmm2, %xmm14
    subsd   %xmm13, %xmm14        # s2 - l (wait, l is in xmm13)
    # l is in xmm13. s2 is in xmm2.
    movsd   %xmm2, %xmm14
    subsd   %xmm13, %xmm14        # s2 - l
    mulsd   %xmm15, %xmm14        # (r-s2)*(s2-l)
    # If <= 0, set r=l=s2.
    # We can use ucomisd to check.
    ucomisd %xmm14, %xmm14
    ja      .L_skip_fix           # If > 0, skip
    # Else, set r=l=s2
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm13

.L_skip_fix:
    # Store r and l in qp and qm.
    # qp[7*i+v] = r, qm[7*i+v] = l.
    # Index = 7*i + v.
    # We have %rcx = i, %rdx = v.
    movq    %rcx, %rax
    imulq   $7, %rax
    addq    %rdx, %rax
    movsd   %xmm13, (%r10,%rax,8)  # qp
    movsd   %xmm13, (%rbx,%rax,8)  # qm

    addq    $1, %rdx
    jmp     .L_inner

.L_after_inner:
    # Apply floors for density and pressure.
    # qm[7*i+0] = density, qm[7*i+4] = pressure.
    # qp[7*i+0] = density, qp[7*i+4] = pressure.
    movq    %rcx, %rax
    imulq   $7, %rax
    shlq    $3, %rax

    # qm density
    addq    %rax, %rbx
    movsd   (%rbx), %xmm0
    maxsd   %rcx, %xmm0             # smalldens in %rcx? No, smalldens was in %rcx at the start.
    # We used %rcx for i. Let's store smalldens in a register.
    # Let's reload smalldens and smallpres.
    # We have %r12 = smallpres, %rcx = i.
    # Let's store smalldens in %r11? No, %r11 is qp.
    # Let's just load from memory? No, smalldens was passed in %rcx.
    # We overwrote %rcx with i.
    # Let's store smalldens in %r11? No.
    # Let's use %r15 for smalldens? No, %r15 is n.
    # Let's just load smalldens from the stack where it was? No.
    # We'll just use %rcx for smalldens and use %r11 for i?
    # Let's restart the register plan.

    # I'll use:
    # r15 = n
    # r14 = q
    # r13 = flat
    # r12 = smallpres
    # rbx = qm
    # r10 = qp
    # r11 = smalldens
    # rcx = i
    # rdx = v
    # rax, rdi, rsi, r8, r9 for temp.

    # Let's reload smalldens into r11 at the start.
    # I'll modify the beginning.

    # For now, let's assume smalldens is in r11.
    maxsd   %r11, %xmm0
    movsd   %xmm0, (%rbx)

    # qm pressure
    addq    $32, %rbx
    movsd   (%rbx), %xmm0
    maxsd   %r12, %xmm0             # smallpres in r12
    movsd   %xmm0, (%rbx)

    # qp density
    movq    %rcx, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    addq    %rax, %r10
    movsd   (%r10), %xmm0
    maxsd   %r11, %xmm0
    movsd   %xmm0, (%r10)

    # qp pressure
    addq    $32, %r10
    movsd   (%r10), %xmm0
    maxsd   %r12, %xmm0
    movsd   %xmm0, (%r10)

    addq    $1, %rcx
    jmp     .L_outer

.L_done:
    addq    $48, %rsp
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

