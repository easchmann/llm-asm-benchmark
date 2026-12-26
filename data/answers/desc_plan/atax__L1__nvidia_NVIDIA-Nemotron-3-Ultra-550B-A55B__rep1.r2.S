.file "atax.S"
.text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers (rbx, rbp, r12-r15)
    # Stack alignment: 6 pushes = 48 bytes, 16-byte aligned.
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers (System V AMD64):
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    movq    %rdi, %r12           # r12 = m (outer loop counter)
    movq    %rsi, %r13           # r13 = n (constant)
    movq    %rdx, %r15           # r15 = current row pointer (A)
    movq    %rcx, %rbx           # rbx = x base pointer
    # r8 = y base pointer (keep in r8, caller-saved but we don't call anything)
    # r9 = tmp base pointer (keep in r9)
    leaq    (%r9), %r10          # r10 = current tmp element pointer (starts at tmp)

    # Compute row stride in bytes: n * 8
    imulq   $8, %r13, %r14       # r14 = row_stride = n * 8

    # Zero y vector
    vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = 0

    # Zero y: vector part (4 doubles per iteration)
    movq    %r13, %rcx           # rcx = n
    shrq    $2, %rcx             # rcx = n_vec = n / 4
    xorq    %r11, %r11           # r11 = byte offset = 0
.L_zero_y_vec:
    vmovupd %ymm0, (%r8,%r11)    # store 4 zeros to y
    addq    $32, %r11            # offset += 32 bytes
    decq    %rcx
    jnz     .L_zero_y_vec

    # Zero y: remainder part (1-3 doubles)
    movq    %r13, %rdx           # rdx = n
    andq    $3, %rdx             # rdx = n_rem = n % 4
    testq   %rdx, %rdx
    jz      .L_zero_y_done
.L_zero_y_rem:
    vmovsd  %xmm0, (%r8,%r11)    # store 1 zero to y
    addq    $8, %r11
    decq    %rdx
    jnz     .L_zero_y_rem
.L_zero_y_done:

    # Outer loop over rows i = 0 .. m-1
    testq   %r12, %r12
    jz      .L_outer_done        # m >= 1 per spec, but safe guard

.L_outer_loop:
    # Dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1  # ymm1 = 0 (vector accumulator)
    vxorpd  %xmm2, %xmm2, %xmm2  # xmm2 = 0 (scalar remainder accumulator)

    # Vector part of dot product
    movq    %r13, %rcx           # rcx = n
    shrq    $2, %rcx             # rcx = n_vec
    xorq    %r11, %r11           # r11 = 0
.L_dot_vec:
    vmovupd (%r15,%r11), %ymm3   # load 4 doubles from A[i]
    vmovupd (%rbx,%r11), %ymm4   # load 4 doubles from x
    vmulpd  %ymm4, %ymm3, %ymm3  # ymm3 = A * x
    vaddpd  %ymm3, %ymm1, %ymm1  # ymm1 += ymm3
    addq    $32, %r11
    decq    %rcx
    jnz     .L_dot_vec

    # Remainder part of dot product
    movq    %r13, %rdx
    andq    $3, %rdx             # rdx = n_rem
    testq   %rdx, %rdx
    jz      .L_dot_rem_done
.L_dot_rem:
    vmovsd  (%r15,%r11), %xmm3   # load A[i][j]
    vmovsd  (%rbx,%r11), %xmm4   # load x[j]
    vmulsd  %xmm4, %xmm3, %xmm3  # xmm3 = A * x
    vaddsd  %xmm3, %xmm2, %xmm2  # xmm2 += xmm3
    addq    $8, %r11
    decq    %rdx
    jnz     .L_dot_rem
.L_dot_rem_done:

    # Horizontal sum of ymm1 (4 partial sums) -> xmm1 (low 64 bits)
    vextractf128 $1, %ymm1, %xmm3   # xmm3 = high 128 bits of ymm1
    vaddpd  %xmm3, %xmm1, %xmm1     # xmm1 (low 128) += xmm3
    vhaddpd %xmm1, %xmm1, %xmm1     # hadd: low 64 = sum of all 4

    # Add scalar remainder
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 += xmm2

    # Store tmp[i]
    vmovsd  %xmm1, (%r10)           # tmp[i] = dot product

    # Update y: y[j] += A[i][j] * tmp[i]
    vbroadcastsd (%r10), %ymm2      # ymm2 = tmp[i] in all 4 lanes

    # Vector part of update
    movq    %r13, %rcx
    shrq    $2, %rcx                # rcx = n_vec
    xorq    %r11, %r11              # r11 = 0
.L_update_vec:
    vmovupd (%r15,%r11), %ymm3      # load A[i][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # ymm3 = A * tmp[i]
    vmovupd (%r8,%r11), %ymm4       # load y[j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4     # ymm4 += ymm3
    vmovupd %ymm4, (%r8,%r11)       # store y[j..j+3]
    addq    $32, %r11
    decq    %rcx
    jnz     .L_update_vec

    # Remainder part of update (xmm1 holds tmp[i] in low 64 bits)
    movq    %r13, %rdx
    andq    $3, %rdx                # rdx = n_rem
    testq   %rdx, %rdx
    jz      .L_update_rem_done
.L_update_rem:
    vmovsd  (%r15,%r11), %xmm3      # load A[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3     # xmm3 = A * tmp[i]
    vmovsd  (%r8,%r11), %xmm4       # load y[j]
    vaddsd  %xmm3, %xmm4, %xmm4     # xmm4 += xmm3
    vmovsd  %xmm4, (%r8,%r11)       # store y[j]
    addq    $8, %r11
    decq    %rdx
    jnz     .L_update_rem
.L_update_rem_done:

    # Advance to next row
    addq    %r14, %r15              # r15 += row_stride
    addq    $8, %r10                # r10 += 8 (next tmp slot)
    decq    %r12                    # m--
    jnz     .L_outer_loop

.L_outer_done:
    # Epilogue
    vzeroupper                      # avoid AVX-SSE transition penalty
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
