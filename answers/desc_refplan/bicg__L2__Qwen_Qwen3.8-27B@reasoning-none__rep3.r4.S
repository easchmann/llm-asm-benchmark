    .text
    .globl bicg

bicg:
    # System V calling convention:
    # rdi = m
    # rsi = n
    # rdx = A (const double*)
    # rcx = s (double*)
    # r8  = q (double*)
    # r9  = p (const double*)
    # [rsp+8] = r (const double*)

    movq    8(%rsp), %r10              # r10 = r

    # Save pointers that get clobbered
    movq    %rcx, %r12                 # r12 = s
    movq    %rdx, %r13                 # r13 = A
    movq    %r9,  %r14                 # r14 = p
    movq    %rdi, %r15                 # r15 = m

    # m & ~3
    movq    %r15, %rax
    andq    $-4, %rax                  # rax = m_aligned

    # Clear s[0..m-1]
    # Vector part
    movq    %r12, %rdx                 # rdx = s pointer
    movq    %rax, %rcx
    shrq    $2, %rcx                   # rcx = m_aligned / 4
    vpxor   %ymm0, %ymm0, %ymm0

    testq   %rcx, %rcx
    jz      .L_s_scalar

.L_s_vec:
    vmovups %ymm0, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jnz     .L_s_vec

.L_s_scalar:
    movq    %r15, %rcx
    subq    %rax, %rcx                 # rcx = m % 4
    testq   %rcx, %rcx
    jz      .L_main

.L_s_tail:
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_s_tail

.L_main:
    # rsi = n (row counter)
    testq   %rsi, %rsi
    jz      .L_done

    # r13 = A, r14 = p, r12 = s, r15 = m, rax = m_aligned
    # r10 = r, r8 = q

.L_row:
    # Load r[i] and broadcast to ymm3
    vbroadcastsd (%r10), %ymm3

    # Initialize accumulator for q[i]
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %xmm6, %xmm6, %xmm6

    # Pointers for this row
    movq    %r13, %rdx                 # rdx = A row pointer
    movq    %r14, %rcx                 # rcx = p pointer
    movq    %r12, %r11                 # r11 = s pointer

    # Vector loop: m_aligned / 4 iterations
    movq    %rax, %rbx
    shrq    $2, %rbx                   # rbx = iterations

    testq   %rbx, %rbx
    jz      .L_row_scalar

.L_row_vec:
    vmovupd (%rdx), %ymm4              # A[i][j..j+3]
    vmovupd (%rcx), %ymm5              # p[j..j+3]

    # dot += A * p
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm5        # A * r[i]
    vmovupd (%r11), %ymm4              # load s[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11)

    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %r11
    decq    %rbx
    jnz     .L_row_vec

.L_row_scalar:
    # Remaining: m - m_aligned
    movq    %r15, %rbx
    subq    %rax, %rbx                 # rbx = tail count
    testq   %rbx, %rbx
    jz      .L_row_reduce

.L_row_tail:
    vmovsd  (%rdx), %xmm4              # A[i][j]
    vmovsd  (%rcx), %xmm5              # p[j]

    vmulsd  %xmm4, %xmm5, %xmm5        # A * p
    vaddsd  %xmm5, %xmm6, %xmm6

    vmulsd  %xmm4, %xmm3, %xmm4        # A * r[i]
    vmovsd  (%r11), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11)

    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r11
    decq    %rbx
    jnz     .L_row_tail

.L_row_reduce:
    # Add scalar tail to vector accumulator
    vaddsd  %xmm6, %xmm2, %xmm2

    # Horizontal sum of ymm2 (4 doubles)
    # After: ymm2 = [a, b, c, d]
    # vextractf128 $1 -> xmm4 = [c, d]  (as 128-bit)
    # vaddpd xmm4, ymm2, ymm2 -> ymm2 = [a+c, b+d, ?, ?]
    # Now we need (a+c) + (b+d)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2

    # Now xmm2 has [a+c, b+d, ?, ?]
    # We want to add the two 64-bit doubles in the low 128 bits
    # Use vshufps to move the upper 64 bits to the lower position
    # vshufps $0x81, %xmm2, %xmm2, %xmm4
    #   xmm4 = [xmm2[1], xmm2[1], xmm2[0], xmm2[0]] in 32-bit lanes
    #   This gives us the upper 32-bit of b+d in lanes 0 and 1, and upper 32-bit of a+c in lanes 2 and 3
    # That's not quite what we want for doubles.
    #
    # Better: use vpermpd or just extract the upper double
    # For two doubles in xmm2: [lo, hi] where lo is bits [63:0] and hi is bits [127:64]
    # We want lo + hi
    # Use: vmovhlps %xmm2, %xmm4  (not available for 128-bit in AVX? Actually it is)
    # Wait, vmovhlps is SSE instruction: MOV High Low Packed Single-Precision Floating-Point Values
    # It takes 2 operands. In AT&T syntax: vmovhlps src, dest
    # src's bits [127:64] go to dest's bits [63:0], rest of dest is zero.
    
    # Actually, let's use a simpler approach with AVX:
    # vextractf128 is for YMM. For XMM, we can use:
    # vshufps to get the upper 64 bits
    # Or just use:
    # movhpd %xmm2, %xmm4  (SSE2 instruction, 2 operands)
    # movhpd src, dest: dest's low 64 bits = src's high 64 bits
    
    movhpd  %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Store q[i]
    vmovsd  %xmm2, (%r8)

    # Advance pointers
    leaq    0(,%r15,8), %rdx
    addq    %rdx, %r13                 # A += m*8
    addq    $8, %r8                    # q += 8
    addq    $8, %r10                   # r += 8
    decq    %rsi
    jnz     .L_row

.L_done:
    vzeroupper
    ret
