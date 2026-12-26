    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments (System V):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A pointer
    movq %rcx, %r15      # x pointer
    movq %r8, %rbx       # y pointer
    movq %r9, %r11       # tmp pointer

    # Step 1: Zero out y[0..n-1]
    # Use vector zeroing if possible, then scalar
    leaq (%rbx), %rax       # rax = y pointer
    movq %r13, %rcx         # rcx = n (count)
    testq %rcx, %rcx
    je .Lzero_y_done

    # Vector part: zero 4 doubles at a time
    movq %rcx, %rax
    andq $-4, %rax          # rax = n & ~3
    testq %rax, %rax
    je .Lzero_y_scalar

    .Lzero_y_vec:
    vpxorq %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    addq $32, %rbx
    subq $4, %rax
    jne .Lzero_y_vec

    .Lzero_y_scalar:
    # Scalar remainder
    movq %r13, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    je .Lzero_y_done

    .Lzero_y_scalar_loop:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)
    addq $8, %rbx
    decq %rcx
    jne .Lzero_y_scalar_loop

    .Lzero_y_done:

    # Step 2: Main loop over rows
    # r14 = A base, r15 = x pointer, rbx = y pointer (now reset to original y)
    # Wait, we need to reset rbx to the original y pointer
    # Let's reload y pointer
    movq %r8, %rbx          # reset y pointer

    testq %r12, %r12
    je .Ldone

    .Lrow_loop:
    # Compute dot product: dot = sum(A[i][j] * x[j])
    # r14 = A + i*n*8 (start of current row)
    # r15 = x pointer

    # Initialize accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Vector part: process 4 doubles at a time
    movq %r14, %r10    # r10 = A_row pointer
    movq %r15, %r9     # r9 = x pointer

    # Compute n_vec = n & ~3
    movq %r13, %r11
    andq $-4, %r11

    testq %r11, %r11
    je .Ldot_scalar_start

    .Ldot_vec_loop:
    vmovupd (%r10), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r10
    addq $32, %r9
    subq $4, %r11
    jne .Ldot_vec_loop

    # Reduce ymm0 to scalar
    # Extract upper 128 bits and add to lower 128 bits
    vmovhpd $16, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Now add the two scalar elements
    vmovsd $8, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    .Ldot_scalar_start:
    # Scalar remainder
    movq %r13, %rax
    andq $3, %rax

    testq %rax, %rax
    je .Ldot_done

    .Ldot_scalar_loop:
    vmovsd (%r10), %xmm1
    vmovsd (%r9), %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %r10
    addq $8, %r9
    decq %rax
    jne .Ldot_scalar_loop

    .Ldot_done:
    # Store dot product to tmp[i]
    vmovsd %xmm0, (%r11)

    # Step 3: Update y[j] += A[i][j] * tmp[i]
    vbroadcastsd (%r11), %ymm1  # ymm1 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    # Reload A row pointer and reset y pointer to original
    movq %r14, %r10
    movq %r8, %r9           # r9 = y pointer (original)

    # Vector part
    movq %r13, %r11
    andq $-4, %r11

    testq %r11, %r11
    je .Ly_scalar_start

    .Ly_vec_loop:
    vmovupd (%r10), %ymm2     # A[i][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2 # A * tmp[i]
    vmovupd (%r9), %ymm3      # y[j..j+3]
    vaddpd %ymm2, %ymm3, %ymm3 # y += A * tmp[i]
    vmovupd %ymm3, (%r9)      # store y
    addq $32, %r10
    addq $32, %r9
    subq $4, %r11
    jne .Ly_vec_loop

    .Ly_scalar_start:
    # Scalar remainder
    movq %r13, %rax
    andq $3, %rax

    testq %rax, %rax
    je .Ly_done

    .Ly_scalar_loop:
    vmovsd (%r10), %xmm2       # A[i][j]
    vmulpd %xmm1, %xmm2, %xmm2 # * tmp[i]
    vmovsd (%r9), %xmm3        # y[j]
    vaddsd %xmm2, %xmm3, %xmm3 # y += 
    vmovsd %xmm3, (%r9)        # store
    addq $8, %r10
    addq $8, %r9
    decq %rax
    jne .Ly_scalar_loop

    .Ly_done:
    # Advance to next row
    # r14 += n * 8
    movq %r13, %rax       # rax = n
    shlq $3, %rax           # rax = n*8
    addq %rax, %r14         # r14 = A + (i+1)*n*8

    addq $8, %r11           # r11 = tmp[i+1]
    decq %r12
    jne .Lrow_loop

    .Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size atax, .-atax
