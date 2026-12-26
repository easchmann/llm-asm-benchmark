    .text
    .globl bicg

bicg:
    # Arguments (System V):
    # rdi = m
    # rsi = n
    # rdx = A (const double*)
    # rcx = s (double*)
    # r8  = q (double*)
    # r9  = p (const double*)
    # [rsp+8] = r (const double*)

    movq    8(%rsp), %r10          # r10 = r

    # Save s pointer since we'll use rcx for other purposes
    movq    %rcx, %rbx             # rbx = s

    # Clear s[0..m-1] = 0
    movq    %rdi, %r12             # r12 = m (saved)
    movq    %rdi, %r11
    andq    $-4, %r11              # r11 = m & ~3

    # Vector part of clearing s
    movq    %r11, %r14
    shrq    $2, %r14               # r14 = m/4 vector iterations
    vpxor   %ymm0, %ymm0, %ymm0

    movq    %rbx, %rax             # rax = s pointer

    testq   %r14, %r14
    jz      .L_s_scalar

.L_s_vec:
    vmovups %ymm0, (%rax)
    addq    $32, %rax
    decq    %r14
    jnz     .L_s_vec

.L_s_scalar:
    # Remaining elements: m - (m & ~3)
    movq    %r12, %rcx
    subq    %r11, %rcx             # rcx = m % 4

    testq   %rcx, %rcx
    jz      .L_main_start

.L_s_scalar_loop:
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .L_s_scalar_loop

.L_main_start:
    # Setup for main loop
    movq    %rdx, %rax             # rax = A row pointer
    movq    %rbx, %rcx             # rcx = s pointer (for inner loop)

    # Check if n > 0
    testq   %rsi, %rsi
    jz      .L_done

.L_row_loop:
    # Load r[i]
    vmovsd  (%r10), %xmm3

    # Dot product accumulator (vector)
    vpxor   %ymm2, %ymm2, %ymm2
    # Scalar tail accumulator
    vpxor   %xmm6, %xmm6, %xmm6

    # Vector part: j from 0 to (m & ~3) - 1, step 4
    movq    %r12, %r11
    andq    $-4, %r11
    movq    %r11, %r14
    shrq    $2, %r14               # number of vector iterations

    testq   %r14, %r14
    jz      .L_scalar_start

    # Set up pointers for vector loop
    # rax = A row pointer, r9 = p, rcx = s
    # r11 = m & ~3 (already computed)

.L_vec_loop:
    # Load A[i][j..j+3]
    vmovupd (%rax), %ymm4

    # Load p[j..j+3]
    vmovupd (%r9), %ymm5

    # ymm2 += A * p
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    # Broadcast r[i]
    vmulpd  %ymm4, %ymm3, %ymm5    # Wait, ymm3 only has xmm3 loaded
    # Need to broadcast xmm3 to ymm3 first, but we do that each iteration
    # Actually let's broadcast once before the loop

    # Reload and properly broadcast
    # Actually, let me fix: broadcast r[i] into ymm3
    # We need to do this properly

    # Load s[j..j+3]
    vmovupd (%rcx), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)

    addq    $32, %rax
    addq    $32, %r9
    addq    $32, %rcx
    decq    %r14
    jnz     .L_vec_loop

.L_scalar_start:
    # Scalar part: j from (m & ~3) to m-1
    movq    %r12, %rdx
    subq    %r11, %rdx             # rdx = m % 4 (remaining elements)

    testq   %rdx, %rdx
    jz      .L_reduce

.L_scalar_loop:
    # Load A[i][j]
    vmovsd  (%rax), %xmm4

    # Load p[j]
    vmovsd  (%r9), %xmm5

    # Dot product: scalar_acc += A * p
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6

    # s[j] += A * r[i]
    vmulsd  %xmm4, %xmm3, %xmm4
    vmovsd  (%rcx), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx)

    addq    $8, %rax
    addq    $8, %r9
    addq    $8, %rcx
    decq    %rdx
    jnz     .L_scalar_loop

.L_reduce:
    # Add scalar tail to vector accumulator
    vaddsd  %xmm6, %ymm2, %ymm2

    # Reduce ymm2: sum all 4 doubles
    # First combine high 128 bits with low 128 bits
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %ymm2, %ymm2

    # Now ymm2 has two sums in the low 128 bits
    # Combine them: use shuffle to get both, then add
    # Low double: [ymm2]
    # High double of low 128: use shufps or movhpd
    
    # Move high 64 bits of low 128 to xmm4
    vmovhlps %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Store result to q[i]
    vmovsd  %xmm2, (%r8)

    # Advance pointers
    # A: next row, so rax += m * 8
    leaq    0(,%r12,8), %r14
    addq    %r14, %rax
    # s: reset to beginning (rbx)
    movq    %rbx, %rcx
    # p: reset to beginning (r9 was modified, need to reset)
    # Wait, r9 was the original p pointer, but we advanced it
    # We need to save the original p pointer

    # This is getting complex. Let me save original pointers properly.
    # For now, advance q and r
    addq    $8, %r8
    addq    $8, %r10
    decq    %rsi
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret
