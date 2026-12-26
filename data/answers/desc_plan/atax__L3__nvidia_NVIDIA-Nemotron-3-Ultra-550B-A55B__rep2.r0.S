.section .text
.global atax
.type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13

    # Arguments on entry (System V AMD64):
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    # Compute row_stride = n * 8 (bytes per row) -> r13
    movq    %rsi, %r13
    shlq    $3, %r13          # r13 = n * 8

    # Save n in r11 for remainder calculations in both steps
    movq    %rsi, %r11

    ################################################################
    # Step 1: tmp = A * x  (matrix-vector product)
    # Result stored in tmp[0..m-1]
    ################################################################

    movq    %rdi, %r10        # r10 = row counter (m)
    movq    %rdx, %rdi        # rdi = current row pointer (starts at A)
    movq    %rcx, %rcx        # rcx = x base pointer (unchanged)
    movq    %r9, %r12         # r12 = current tmp element pointer (starts at tmp)

.outer_row_step1:
    # Initialize vector accumulator to zero
    vxorpd  %ymm1, %ymm1, %ymm1

    # Vector loop counter: n / 4
    movq    %r11, %rsi
    shrq    $2, %rsi          # rsi = n / 4
    xorq    %rdx, %rdx        # rdx = byte offset within row (0)

    testq   %rsi, %rsi
    jz      .scalar_remainder_step1

.vector_loop_step1:
    vmovupd (%rdi,%rdx), %ymm2        # load 4 doubles from A[row]
    vmovupd (%rcx,%rdx), %ymm3        # load 4 doubles from x
    vmulpd  %ymm3, %ymm2, %ymm2       # multiply
    vaddpd  %ymm2, %ymm1, %ymm1       # accumulate
    addq    $32, %rdx                 # advance by 4 doubles (32 bytes)
    decq    %rsi
    jnz     .vector_loop_step1

.scalar_remainder_step1:
    # Horizontal reduction of ymm1 to scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1

    # Store accumulated sum to tmp[i]
    vmovsd  %xmm1, (%r12)

    # Scalar remainder loop for n % 4 elements
    movq    %r11, %rax
    andq    $3, %rax                  # rax = n % 4
    testq   %rax, %rax
    jz      .advance_row_step1

    # rdx already points to the first remainder element in the row
.scalar_loop_step1:
    vmovsd  (%rdi,%rdx), %xmm2        # load A[row][col]
    vmulsd  (%rcx,%rdx), %xmm2, %xmm2 # multiply by x[col]
    vaddsd  (%r12), %xmm2, %xmm2      # add to tmp[i]
    vmovsd  %xmm2, (%r12)             # store back
    addq    $8, %rdx
    decq    %rax
    jnz     .scalar_loop_step1

.advance_row_step1:
    addq    %r13, %rdi                # next row of A
    addq    $8, %r12                  # next element of tmp
    decq    %r10
    jnz     .outer_row_step1

    ################################################################
    # Step 2: y = A^T * tmp  (matrix-transpose-vector product)
    # Result stored in y[0..n-1]
    ################################################################

    # First, zero y array (vectorized)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %rdi                 # rdi = y base pointer
    movq    %r11, %rax
    shrq    $2, %rax                  # rax = n / 4
    testq   %rax, %rax
    jz      .zero_scalar_remainder

.zero_vector_loop:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .zero_vector_loop

.zero_scalar_remainder:
    movq    %r11, %rax
    andq    $3, %rax                  # rax = n % 4
    testq   %rax, %rax
    jz      .step2_outer_init

.zero_scalar_loop:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .zero_scalar_loop

.step2_outer_init:
    # Re-initialize pointers for step 2
    movq    %rdi, %r10                # r10 = m (row counter)
    movq    %rdx, %rdi                # rdi = current row pointer (A)
    movq    %r9, %r12                 # r12 = current tmp pointer
    movq    %r8, %r8                  # r8 = y base pointer (unchanged)
    movq    %r13, %rcx                # rcx = row_stride (saved in caller-saved)

.outer_row_step2:
    # Broadcast tmp[i] to all lanes of ymm4
    vbroadcastsd (%r12), %ymm4

    # Vector loop counter: n / 4
    movq    %r11, %rax
    shrq    $2, %rax                  # rax = n / 4
    xorq    %rsi, %rsi                # rsi = byte offset within row (0)

    testq   %rax, %rax
    jz      .scalar_remainder_step2

.vector_loop_step2:
    vmovupd (%r8,%rsi), %ymm5         # load y[j..j+3]
    vmovupd (%rdi,%rsi), %ymm6        # load A[row][j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6       # scale by tmp[i]
    vaddpd  %ymm6, %ymm5, %ymm5       # accumulate
    vmovupd %ymm5, (%r8,%rsi)         # store back to y
    addq    $32, %rsi
    decq    %rax
    jnz     .vector_loop_step2

.scalar_remainder_step2:
    # Scalar remainder for n % 4 elements
    movq    %r11, %rax
    andq    $3, %rax                  # rax = n % 4
    testq   %rax, %rax
    jz      .advance_row_step2

.scalar_loop_step2:
    vmovsd  (%rdi,%rsi), %xmm5        # load A[row][col]
    vmulsd  %xmm4, %xmm5, %xmm5       # multiply by tmp[i] (xmm4 holds broadcast)
    vaddsd  (%r8,%rsi), %xmm5, %xmm5  # add to y[col]
    vmovsd  %xmm5, (%r8,%rsi)         # store back
    addq    $8, %rsi
    decq    %rax
    jnz     .scalar_loop_step2

.advance_row_step2:
    addq    %rcx, %rdi                # next row of A (row_stride)
    addq    $8, %r12                  # next element of tmp
    decq    %r10
    jnz     .outer_row_step2

    # Epilogue: restore callee-saved registers and return
    popq    %r13
    popq    %r12
    ret

.size atax, .-atax
