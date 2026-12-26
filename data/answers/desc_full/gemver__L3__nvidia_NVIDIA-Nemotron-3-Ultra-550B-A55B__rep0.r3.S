.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Load stack arguments (9th..12th) relative to current %rsp
    # After 6 pushes, %rsp = original_rsp - 48.
    # Stack args: w at original_rsp+8 -> 56(%rsp), x at 64(%rsp), y at 72(%rsp), z at 80(%rsp)
    movq    56(%rsp), %r8       # w
    movq    64(%rsp), %r9       # x
    movq    72(%rsp), %r10      # y
    movq    80(%rsp), %r11      # z

    # Move register arguments to callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # u1
    movq    %rcx, %r15          # v1
    movq    %r8,  %rbx          # u2 (r8 was u2, now saved to rbx)
    movq    %r9,  %rbp          # v2 (r9 was v2, now saved to rbp)
    # alpha in %xmm0, beta in %xmm1

    # Save alpha and beta to caller-saved XMM registers (we don't call functions)
    vmovapd %xmm0, %xmm5        # save alpha
    vmovapd %xmm1, %xmm6        # save beta

    # Compute stride = n * 8
    movq    %r12, %rsi
    shlq    $3, %rsi            # %rsi = stride

    # ============================================================
    # Step 1: A += u1*v1^T + u2*v2^T
    # ============================================================
    xorq    %rcx, %rcx          # i = 0
.Lstep1_outer:
    cmpq    %r12, %rcx
    jge     .Lstep1_outer_end

    # Row pointer = A + i * stride
    movq    %r13, %rax
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    addq    %rdi, %rax          # %rax = row pointer

    # Load u1[i] and u2[i], broadcast to YMM
    vmovsd  (%r14, %rcx, 8), %xmm0
    vmovsd  (%rbx, %rcx, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0   # ymm0 = u1[i]
    vbroadcastsd %xmm1, %ymm1   # ymm1 = u2[i]

    # Vector loop over j (4 doubles per iteration)
    movq    %r12, %rdx
    shrq    $2, %rdx            # %rdx = n_vec
    xorq    %rdi, %rdi          # j = 0
    testq   %rdx, %rdx
    jz      .Lstep1_scalar
.Lstep1_vec:
    vmovupd (%r15, %rdi, 8), %ymm2       # v1[j..j+3]
    vmovupd (%rbp, %rdi, 8), %ymm3       # v2[j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm4          # u1[i] * v1
    vmulpd  %ymm3, %ymm1, %ymm6          # u2[i] * v2 (use ymm6 to avoid clobbering xmm5)
    vaddpd  %ymm6, %ymm4, %ymm4          # sum of outer products
    vmovupd (%rax, %rdi, 8), %ymm6       # A[i][j..j+3] (reuse ymm6)
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rax, %rdi, 8)       # store back
    addq    $4, %rdi
    decq    %rdx
    jnz     .Lstep1_vec

    # Scalar remainder loop
.Lstep1_scalar:
    cmpq    %r12, %rdi
    jge     .Lstep1_scalar_end
    vmovsd  (%r15, %rdi, 8), %xmm2
    vmovsd  (%rbp, %rdi, 8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm6          # use xmm6 (low half of ymm6)
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  (%rax, %rdi, 8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax, %rdi, 8)
    incq    %rdi
    jmp     .Lstep1_scalar
.Lstep1_scalar_end:

    incq    %rcx
    jmp     .Lstep1_outer
.Lstep1_outer_end:

    # ============================================================
    # Step 2: x += z + beta * A^T * y
    # ============================================================
    # -- Step 2a: x += z (element-wise) --
    movq    %r12, %rdx
    shrq    $2, %rdx            # %rdx = n_vec
    xorq    %rdi, %rdi          # i = 0
    testq   %rdx, %rdx
    jz      .Lstep2a_scalar
.Lstep2a_vec:
    vmovupd (%r11, %rdi, 8), %ymm0       # z[i..i+3]
    vmovupd (%r9,  %rdi, 8), %ymm2       # x[i..i+3]
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %rdi, 8)
    addq    $4, %rdi
    decq    %rdx
    jnz     .Lstep2a_vec
.Lstep2a_scalar:
    cmpq    %r12, %rdi
    jge     .Lstep2a_end
    vmovsd  (%r11, %rdi, 8), %xmm0
    vmovsd  (%r9,  %rdi, 8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9, %rdi, 8)
    incq    %rdi
    jmp     .Lstep2a_scalar
.Lstep2a_end:

    # -- Step 2b: x += beta * A^T * y --
    # beta is in %xmm6
    xorq    %rcx, %rcx          # j = 0 (row index)
.Lstep2b_outer:
    cmpq    %r12, %rcx
    jge     .Lstep2b_outer_end

    # Load y[j], compute beta * y[j], broadcast
    vmovsd  (%r10, %rcx, 8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0       # beta * y[j]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = beta * y[j]

    # Row pointer = A + j * stride
    movq    %r13, %rax
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    addq    %rdi, %rax                # %rax = row pointer

    # Inner loop over i (columns)
    movq    %r12, %rdx
    shrq    $2, %rdx                  # %rdx = n_vec
    xorq    %rdi, %rdi                # i = 0
    testq   %rdx, %rdx
    jz      .Lstep2b_scalar
.Lstep2b_vec:
    vmovupd (%rax, %rdi, 8), %ymm2     # A[j][i..i+3]
    vmovupd (%r9,  %rdi, 8), %ymm3     # x[i..i+3]
    vmulpd  %ymm0, %ymm2, %ymm2        # beta*y[j] * A[j][i]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r9, %rdi, 8)
    addq    $4, %rdi
    decq    %rdx
    jnz     .Lstep2b_vec
.Lstep2b_scalar:
    cmpq    %r12, %rdi
    jge     .Lstep2b_scalar_end
    vmovsd  (%rax, %rdi, 8), %xmm2
    vmovsd  (%r9,  %rdi, 8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9, %rdi, 8)
    incq    %rdi
    jmp     .Lstep2b_scalar
.Lstep2b_scalar_end:

    incq    %rcx
    jmp     .Lstep2b_outer
.Lstep2b_outer_end:

    # ============================================================
    # Step 3: w += alpha * A * x
    # ============================================================
    # alpha in %xmm5
    xorq    %rcx, %rcx          # i = 0 (row index)
.Lstep3_outer:
    cmpq    %r12, %rcx
    jge     .Lstep3_outer_end

    # Row pointer = A + i * stride
    movq    %r13, %rax
    movq    %rcx, %rdi
    imulq   %rsi, %rdi
    addq    %rdi, %rax           # %rax = row pointer

    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator = 0
    vxorpd  %xmm4, %xmm4, %xmm4 # scalar remainder = 0

    # Vector loop over j
    movq    %r12, %rdx
    shrq    $2, %rdx             # %rdx = n_vec
    xorq    %rdi, %rdi           # j = 0
    testq   %rdx, %rdx
    jz      .Lstep3_scalar
.Lstep3_vec:
    vmovupd (%rax, %rdi, 8), %ymm2    # A[i][j..j+3]
    vmovupd (%r9,  %rdi, 8), %ymm3    # x[j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rdi
    decq    %rdx
    jnz     .Lstep3_vec
.Lstep3_scalar:
    cmpq    %r12, %rdi
    jge     .Lstep3_scalar_end
    vmovsd  (%rax, %rdi, 8), %xmm2
    vmovsd  (%r9,  %rdi, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    incq    %rdi
    jmp     .Lstep3_scalar
.Lstep3_scalar_end:

    # Horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1       # xmm1 has two partial sums
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1[63:0] = total sum
    vaddsd  %xmm4, %xmm1, %xmm1       # add scalar remainder

    # Multiply by alpha
    vmulsd  %xmm5, %xmm1, %xmm1

    # Add to w[i]
    vmovsd  (%r8, %rcx, 8), %xmm2     # w[i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %rcx, 8)

    incq    %rcx
    jmp     .Lstep3_outer
.Lstep3_outer_end:

    # Epilogue: restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
