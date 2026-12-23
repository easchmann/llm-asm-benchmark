.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before pushing callee-saved registers
    movq    8(%rsp), %r10          # r pointer

    # Save callee-saved registers we will use
    pushq   %r12
    pushq   %r13

    # Zero output vector s (length m)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xorq    %r12, %r12             # j = 0
    movq    %rdi, %r13             # r13 = m
    shrq    $2, %r13               # m/4
    testq   %r13, %r13
    jz      1f
.zero_vec_loop:
    vmovupd %ymm0, (%rcx,%r12,8)   # store 4 zeros to s
    addq    $4, %r12
    decq    %r13
    jnz     .zero_vec_loop
1:
    movq    %rdi, %r13
    andq    $3, %r13               # remainder = m % 4
    testq   %r13, %r13
    jz      .outer_loop_start
.zero_scalar_loop:
    vmovsd  %xmm0, (%rcx,%r12,8)   # store one zero
    incq    %r12
    decq    %r13
    jnz     .zero_scalar_loop

.outer_loop_start:
    xorq    %r11, %r11             # i = 0

.outer_loop:
    # row_ptr = A + i * m * 8
    movq    %r11, %rax
    imulq   %rdi, %rax             # rax = i * m
    leaq    (%rdx,%rax,8), %r12    # r12 = row_ptr

    # Load r_i and broadcast to ymm1
    vmovsd  (%r10,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Dot product accumulator (vector part)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0

    # Vector loop over columns (step 4)
    movq    %rdi, %r13
    andq    $-4, %r13              # m_vec = m & ~3
    testq   %r13, %r13
    jz      .scalar_part
    xorq    %rax, %rax             # j = 0
.vec_loop:
    vmovupd (%r12,%rax,8), %ymm2       # load 4 elements of row
    vmovupd (%r9,%rax,8), %ymm3        # load 4 elements of p
    vmulpd  %ymm2, %ymm3, %ymm4        # row * p
    vaddpd  %ymm4, %ymm0, %ymm0        # accumulate dot product

    vmovupd (%rcx,%rax,8), %ymm4       # load 4 elements of s
    vmulpd  %ymm1, %ymm2, %ymm5        # r_i * row
    vaddpd  %ymm5, %ymm4, %ymm4        # s += r_i * row
    vmovupd %ymm4, (%rcx,%rax,8)       # store back to s

    addq    $4, %rax
    cmpq    %r13, %rax
    jne     .vec_loop

.scalar_part:
    # Scalar remainder loop
    movq    %rdi, %r13
    subq    %rax, %r13               # remainder count = m - m_vec
    testq   %r13, %r13
    jz      .horizontal_sum
    vxorpd  %xmm6, %xmm6, %xmm6      # scalar dot accumulator = 0
.scalar_loop:
    vmovsd  (%r12,%rax,8), %xmm2       # row_j
    vmovsd  (%r9,%rax,8), %xmm3        # p_j
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6        # scalar dot += row_j * p_j

    vmovsd  (%rcx,%rax,8), %xmm4       # s_j
    vmulsd  %xmm1, %xmm2, %xmm5        # r_i * row_j (xmm1 holds r_i)
    vaddsd  %xmm5, %xmm4, %xmm4        # s_j += r_i * row_j
    vmovsd  %xmm4, (%rcx,%rax,8)       # store s_j

    incq    %rax
    decq    %r13
    jnz     .scalar_loop

.horizontal_sum:
    # Horizontal sum of ymm0 (vector dot product)
    vextractf128 $1, %ymm0, %xmm7    # high 128 bits
    vaddpd  %xmm7, %xmm0, %xmm0      # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0      # horizontal add: xmm0[0] += xmm0[1]
    vaddsd  %xmm6, %xmm0, %xmm0      # add scalar part

    # Store q[i]
    vmovsd  %xmm0, (%r8,%r11,8)

    # Next row
    incq    %r11
    cmpq    %rsi, %r11
    jne     .outer_loop

    # Restore callee-saved registers and return
    popq    %r13
    popq    %r12
    ret

.size bicg, .-bicg
