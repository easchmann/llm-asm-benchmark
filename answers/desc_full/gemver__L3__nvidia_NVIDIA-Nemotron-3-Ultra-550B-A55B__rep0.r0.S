.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (9th..12th)
    movq    16(%rbp), %r10      # w
    movq    24(%rbp), %r11      # x
    movq    32(%rbp), %r8       # y
    movq    40(%rbp), %r9       # z

    # Move register arguments to callee-saved registers
    movq    %rsi, %r12          # A
    movq    %rdx, %r13          # u1
    movq    %rcx, %r14          # v1
    movq    %r8,  %r15          # u2
    movq    %r9,  %rbx          # v2

    # n in %rdi, alpha in %xmm0, beta in %xmm1
    # Compute row stride = n * 8
    movq    %rdi, %rsi
    shlq    $3, %rsi            # %rsi = stride

    # Precompute n_vec = n / 4 for vector loops
    movq    %rdi, %r11
    shrq    $2, %r11            # %r11 = n_vec

    # ============================================================
    # Step 1: A += u1*v1^T + u2*v2^T
    # ============================================================
    movq    %r12, %rax          # current row pointer = A
    xorq    %rcx, %rcx          # i = 0
.Lstep1_outer:
    cmpq    %rdi, %rcx
    jge     .Lstep1_outer_end

    # Load u1[i] and u2[i], broadcast to YMM
    vmovsd  (%r13, %rcx, 8), %xmm0
    vmovsd  (%r15, %rcx, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0   # ymm0 = u1[i]
    vbroadcastsd %xmm1, %ymm1   # ymm1 = u2[i]

    # Vector loop over j (4 doubles per iteration)
    movq    %r11, %r10          # r10 = n_vec (counter)
    xorq    %r8, %r8            # j = 0 (double index)
    testq   %r10, %r10
    jz      .Lstep1_scalar
.Lstep1_vec:
    vmovupd (%r14, %r8, 8), %ymm2       # v1[j..j+3]
    vmovupd (%rbx, %r8, 8), %ymm3       # v2[j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm4         # u1[i] * v1
    vmulpd  %ymm3, %ymm1, %ymm5         # u2[i] * v2
    vaddpd  %ymm5, %ymm4, %ymm4         # sum of outer products
    vmovupd (%rax, %r8, 8), %ymm6       # A[i][j..j+3]
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rax, %r8, 8)       # store back
    addq    $4, %r8
    decq    %r10
    jnz     .Lstep1_vec

    # Scalar remainder loop
.Lstep1_scalar:
    cmpq    %rdi, %r8
    jge     .Lstep1_scalar_end
    vmovsd  (%r14, %r8, 8), %xmm2
    vmovsd  (%rbx, %r8, 8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rax, %r8, 8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax, %r8, 8)
    incq    %r8
    jmp     .Lstep1_scalar
.Lstep1_scalar_end:

    # Next row
    addq    %rsi, %rax          # row pointer += stride
    incq    %rcx
    jmp     .Lstep1_outer
.Lstep1_outer_end:

    # ============================================================
    # Step 2: x += z + beta * A^T * y
    # ============================================================
    # Reload x, y, z (w not needed yet)
    movq    24(%rbp), %r11      # x
    movq    32(%rbp), %r8       # y
    movq    40(%rbp), %r9       # z

    # Broadcast beta to YMM
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta

    # -- Step 2a: x += z --
    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n_vec
    xorq    %rdx, %rdx          # i = 0
    testq   %rcx, %rcx
    jz      .Lstep2a_scalar
.Lstep2a_vec:
    vmovupd (%r9, %rdx, 8), %ymm0       # z[i..i+3]
    vmovupd (%r11, %rdx, 8), %ymm2      # x[i..i+3]
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rdx, 8)
    addq    $4, %rdx
    decq    %rcx
    jnz     .Lstep2a_vec
.Lstep2a_scalar:
    cmpq    %rdi, %rdx
    jge     .Lstep2a_end
    vmovsd  (%r9, %rdx, 8), %xmm0
    vmovsd  (%r11, %rdx, 8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11, %rdx, 8)
    incq    %rdx
    jmp     .Lstep2a_scalar
.Lstep2a_end:

    # -- Step 2b: x += beta * A^T * y --
    xorq    %rcx, %rcx          # j = 0 (row index)
.Lstep2b_outer:
    cmpq    %rdi, %rcx
    jge     .Lstep2b_outer_end

    # Load y[j], compute beta * y[j], broadcast
    vmovsd  (%r8, %rcx, 8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0       # beta * y[j]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = beta * y[j]

    # Row pointer = A + j * stride
    movq    %r12, %rax
    movq    %rcx, %r10
    imulq   %rsi, %r10
    addq    %r10, %rax                # rax = row pointer

    # Inner loop over i (columns)
    movq    %rdi, %r10
    shrq    $2, %r10                  # r10 = n_vec
    xorq    %rdx, %rdx                # i = 0
    testq   %r10, %r10
    jz      .Lstep2b_scalar
.Lstep2b_vec:
    vmovupd (%rax, %rdx, 8), %ymm2    # A[j][i..i+3]
    vmovupd (%r11, %rdx, 8), %ymm3    # x[i..i+3]
    vmulpd  %ymm0, %ymm2, %ymm2       # beta*y[j] * A[j][i]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rdx, 8)
    addq    $4, %rdx
    decq    %r10
    jnz     .Lstep2b_vec
.Lstep2b_scalar:
    cmpq    %rdi, %rdx
    jge     .Lstep2b_scalar_end
    vmovsd  (%rax, %rdx, 8), %xmm2
    vmovsd  (%r11, %rdx, 8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %rdx, 8)
    incq    %rdx
    jmp     .Lstep2b_scalar
.Lstep2b_scalar_end:

    incq    %rcx
    jmp     .Lstep2b_outer
.Lstep2b_outer_end:

    # ============================================================
    # Step 3: w += alpha * A * x
    # ============================================================
    movq    16(%rbp), %r10      # w
    # alpha in %xmm0

    xorq    %rcx, %rcx          # i = 0 (row index)
.Lstep3_outer:
    cmpq    %rdi, %rcx
    jge     .Lstep3_outer_end

    # Row pointer = A + i * stride
    movq    %r12, %rax
    movq    %rcx, %r8
    imulq   %rsi, %r8
    addq    %r8, %rax           # rax = row pointer

    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator = 0
    vxorpd  %xmm4, %xmm4, %xmm4 # scalar remainder = 0

    # Vector loop over j
    movq    %rdi, %r8
    shrq    $2, %r8             # r8 = n_vec
    xorq    %rdx, %rdx          # j = 0
    testq   %r8, %r8
    jz      .Lstep3_scalar
.Lstep3_vec:
    vmovupd (%rax, %rdx, 8), %ymm2    # A[i][j..j+3]
    vmovupd (%r11, %rdx, 8), %ymm3    # x[j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rdx
    decq    %r8
    jnz     .Lstep3_vec
.Lstep3_scalar:
    cmpq    %rdi, %rdx
    jge     .Lstep3_scalar_end
    vmovsd  (%rax, %rdx, 8), %xmm2
    vmovsd  (%r11, %rdx, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    incq    %rdx
    jmp     .Lstep3_scalar
.Lstep3_scalar_end:

    # Horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1       # total dot product

    # Multiply by alpha
    vmulsd  %xmm0, %xmm1, %xmm1

    # Add to w[i]
    vmovsd  (%r10, %rcx, 8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10, %rcx, 8)

    incq    %rcx
    jmp     .Lstep3_outer
.Lstep3_outer_end:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
