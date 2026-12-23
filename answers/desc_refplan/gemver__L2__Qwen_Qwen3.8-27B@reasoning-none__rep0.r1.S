.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # After 7 pushes (56 bytes): w at 64(%rsp), x at 72(%rsp), y at 80(%rsp), z at 88(%rsp)
    movq    64(%rsp), %r10   # w
    movq    72(%rsp), %r11   # x
    movq    80(%rsp), %rbx   # y
    movq    88(%rsp), %r12   # z

    movq    %rdi, %r14       # n
    movq    %rdi, %r15
    andq    $-4, %r15        # n4 = n & ~3 (largest multiple of 4 <= n)

    # STEP 1: A += u1*v1^T + u2*v2^T
    # rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    leaq    0(%rsi), %r13    # r13 = pointer to current row of A (starts at A[0][0])
    xorl    %eax, %eax       # row index i = 0

.L1_row_loop:
    # r13 points to A[i][0], rax = i
    vbroadcastsd (%rdx,%rax,8), %ymm5   # u1[i]
    vbroadcastsd (%r8,%rax,8), %ymm6    # u2[i]

    # Vector part: j = 0 to n4-1 in steps of 4
    movq    %r15, %r14
    shrq    $2, %r14         # number of 4-element groups
    jz      .L1_scalar_start
    movq    %r13, %r10       # r10 = A row ptr
    movq    %rcx, %r11       # r11 = v1 ptr (temp)
    movq    %r9, %r12        # r12 = v2 ptr (temp)

.L1_vec_loop:
    vmovupd   (%r10), %ymm2
    vmovupd   (%r11), %ymm3
    vmovupd   (%r12), %ymm4
    vmulpd    %ymm3, %ymm5, %ymm3   # u1[i] * v1[j..j+3]
    vmulpd    %ymm4, %ymm6, %ymm4   # u2[i] * v2[j..j+3]
    vaddpd    %ymm2, %ymm3, %ymm3   # A[i][j..] + u1[i]*v1[j..]
    vaddpd    %ymm3, %ymm4, %ymm3   # + u2[i]*v2[j..]
    vmovupd   %ymm3, (%r10)
    addq      $32, %r10
    addq      $32, %r11
    addq      $32, %r12
    decq      %r14
    jnz       .L1_vec_loop

.L1_scalar_start:
    # Scalar tail: j from n4 to n-1
    movq    %r15, %r14       # r14 = n4 (start index for scalar part)
.L1_scalar_loop:
    cmpq    %r14, %rdi
    jge     .L1_row_advance
    movsd   0(%rcx,%r14,8), %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3       # u1[i] * v1[j]
    movsd   0(%r9,%r14,8), %xmm4
    vmulsd  %xmm6, %xmm4, %xmm4       # u2[i] * v2[j]
    vaddsd  %xmm3, %xmm4, %xmm4       # sum
    movsd   0(%r13,%r14,8), %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7       # A[i][j] + sum
    movsd   %xmm7, 0(%r13,%r14,8)
    incq    %r14
    jmp     .L1_scalar_loop

.L1_row_advance:
    # Advance to next row
    imulq   %rdi, %rax, %rax_tmp  # Can't use this syntax cleanly
    # r13 += n*8
    leaq    0(%r13,%rdi,8), %r13  # r13 = r13 + n*8... wait, rdi is n, so r13 + rdi*8 is one row
    # Actually each row is n doubles = n*8 bytes
    leaq    0(%r13,%rdi,8), %r13  # Hmm, but rdi was modified? No, rdi still has n
    # Wait, I used rdi in cmpq above. Let me use r14 for n consistently.
    # Actually rdi still holds n. leaq 0(%r13,%rdi,8) = r13 + rdi*8. But I need r13 + n*8 = r13 + rdi*8. Yes.
    # But wait, I'm overwriting r13. Let me compute new_r13 = r13 + rdi*8.
    # That's what leaq does. Good.
    incq    %rax
    cmpq    %rdi, %rax
    jge     .L1_done

    # Restore r11 and r12 from stack since they were clobbered
    movq    72(%rsp), %r11   # x
    movq    88(%rsp), %r12   # z
    jmp     .L1_row_loop

.L1_done:
    # Restore r11=x, r12=z (they may have been clobbered in last iteration)
    movq    72(%rsp), %r11   # x
    movq    88(%rsp), %r12   # z

    # STEP 2: x += beta * A^T * y
    # For each row r of A: x[c] += beta * A[r][c] * y[r]
    # Equivalent: for each r, t = beta * y[r]; x[c] += t * A[r][c] for all c
    leaq    0(%rsi), %r13    # r13 = A base
    xorl    %eax, %eax       # r = 0

.L2_row_loop:
    # r13 points to A[r][0], rax = r
    # t = beta * y[r]
    movsd   0(%rbx,%rax,8), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7       # t = beta * y[r]
    vbroadcastsd %xmm7, %ymm7

    # Vector part
    movq    %r15, %r14
    shrq    $2, %r14
    jz      .L2_scalar_start
    movq    %r13, %r10       # A row ptr
    movq    %r11, %r14_x     # Can't use r14x... let me use different regs
    # I need x pointer and A row pointer. Use r10 for A, r11 for x (r11 is x)
    # But I also need to advance both. Let me use r10 for A, and a temp for x.
    movq    %r11, %r15_x    # Nope. Let me use rbp... not saved.
    # Let me just use r10 for A row and r11 is x, but I need a separate counter.
    # Actually I can advance r11 (x) in parallel with r10 (A row). But I need to restore r11 after.
    # Let me save x in a different way. Actually, let me just use r10 for A and advance r11 for x.
    movq    %r11, %r14       # No, r14 is my loop counter.
    
    # Let me restructure: use r10 for A row, and for x, since r11 IS x, I'll just use it directly
    # and advance it, then restore. But I need the original x base. It's in r11.
    # So let me save it.
    movq    %r11, %r13_x    # Can't.
    
    # OK new plan: I'll save the x pointer in a register I haven't used. 
    # Available: rax (row idx), rbx (y), rcx (v1), rdx (u1), r8 (u2), r9 (v2), r10, r11 (x), r12 (z), r13 (A row), r14, r15
    # I need: A row ptr, x ptr, loop counter
    # Let me use: r10 = A row, r12 = x ptr (save z first), r14 = loop count
    movq    %r12, %r15       # save z to r15
    movq    %r11, %r12       # r12 = x ptr

.L2_vec_loop:
    vmovupd   (%r10), %ymm2
    vmovupd   (%r12), %ymm3
    vmulpd    %ymm2, %ymm7, %ymm2   # A[r][c..] * t
    vaddpd    %ymm3, %ymm2, %ymm3   # x[c..] += ...
    vmovupd   %ymm3, (%r12)
    addq      $32, %r10
    addq      $32, %r12
    decq      %r14
    jnz       .L2_vec_loop

.L2_scalar_start:
    movq    %r15, %r14       # n4
.L2_scalar_loop:
    cmpq    %rdi, %r14
    jge     .L2_row_advance
    movsd   0(%r13,%r14,8), %xmm3
    vmulsd  %xmm7, %xmm3, %xmm3
    movsd   0(%r11,%r14,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, 0(%r11,%r14,8)
    incq    %r14
    jmp     .L2_scalar_loop

.L2_row_advance:
    movq    %r15, %r12       # restore z
    leaq    0(%r13,%rdi,8), %r13
    incq    %rax
    cmpq    %rdi, %rax
    jge     .L2_done
    jmp     .L2_row_loop

.L2_done:
    # Restore
    movq    %r15, %r12       # z

    # STEP 3: x += z
    movq    %r15, %r14
    shrq    $2, %r14
    jz      .L3_scalar_start
    movq    %r11, %r10       # x
    movq    %r12, %r13       # z

.L3_vec_loop:
    vmovupd   (%r10), %ymm2
    vmovupd   (%r13), %ymm3
    vaddpd    %ymm2, %ymm3, %ymm3
    vmovupd   %ymm3, (%r10)
    addq      $32, %r10
    addq      $32, %r13
    decq      %r14
    jnz       .L3_vec_loop

.L3_scalar_start:
    movq    %r15, %r14
.L3_scalar_loop:
    cmpq    %rdi, %r14
    jge     .L3_done
    movsd   0(%r11,%r14,8), %xmm2
    movsd   0(%r12,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, 0(%r11,%r14,8)
    incq    %r14
    jmp     .L3_scalar_loop

.L3_done:
    # STEP 4: w += alpha * A * x
    # For each row i: dot = sum_j A[i][j] * x[j]; w[i] += alpha * dot
    leaq    0(%rsi), %r13    # A row ptr
    xorl    %eax, %eax       # i = 0

.L4_row_loop:
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator
    
    movq    %r15, %r14
    shrq    $2, %r14
    jz      .L4_scalar_start
    movq    %r13, %r10       # A row
    movq    %r11, %r12       # x (temp, will restore)

.L4_vec_loop:
    vmovupd   (%r10), %ymm3
    vmovupd   (%r12), %ymm4
    vmulpd    %ymm3, %ymm4, %ymm3
    vaddpd    %ymm2, %ymm3, %ymm2
    addq      $32, %r10
    addq      $32, %r12
    decq      %r14
    jnz       .L4_vec_loop

.L4_scalar_start:
    movq    %r15, %r14
.L4_scalar_loop:
    cmpq    %rdi, %r14
    jge     .L4_reduce
    movsd   0(%r13,%r14,8), %xmm3
    movsd   0(%r11,%r14,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm2
    incq    %r14
    jmp     .L4_scalar_loop

.L4_reduce:
    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd    %xmm2, %xmm3, %xmm2
    vshufpd   $0x41, %xmm2, %xmm2, %xmm3
    vaddpd    %xmm2, %xmm3, %xmm2

    # w[i] += alpha * dot
    movsd   0(%r10,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, 0(%r10,%rax,8)

    # Restore r12 = z
    movq    %r15, %r12

    leaq    0(%r13,%rdi,8), %r13
    incq    %rax
    cmpq    %rdi, %rax
    jge     .L4_done
    jmp     .L4_row_loop

.L4_done:
    movq    %r15, %r12       # ensure z is restored

    addq    $56, %rsp
    vzeroupper
    ret
