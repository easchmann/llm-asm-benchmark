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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A pointer
    movq %rcx, %r15      # x pointer
    movq %r8, %rbx       # y pointer
    # rsi = tmp pointer (caller-saved, will advance)

    # Step 1: Zero out y[0..n-1]
    xorq %rdi, %rdi      # index = 0
    vxorpd %xmm0, %xmm0, %xmm0  # zero

    testq %r13, %r13
    je .Lzero_y_done

    .Lzero_y_loop:
    movsd %xmm0, (%rbx,%rdi,8)
    incq %rdi
    cmpq %r13, %rdi
    jl .Lzero_y_loop
    .Lzero_y_done:

    # Step 2: Main loop over rows
    # rsi = tmp pointer (points to tmp[0] initially)
    movq %r14, %rdx      # rdx = A base

    testq %r12, %r12
    je .Ldone

    .Lrow_loop:
    # Compute dot product: dot = sum(A[i][j] * x[j])
    # rdx = A + i*n*8 (start of current row)
    # r15 = x pointer

    # Initialize accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Vector part: process 4 doubles at a time
    leaq (%rdx), %r10    # r10 = A_row pointer
    leaq (%r15), %r9     # r9 = x pointer

    # Compute n_vec = n & ~3
    movq %r13, %r11
    andq $-4, %r11

    testq %r11, %r11
    je .Ldot_scalar_start

    .Ldot_vec_loop:
    vmovuppd (%r10), %ymm1
    vmovuppd (%r9), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r10
    addq $32, %r9
    subq $4, %r11
    jne .Ldot_vec_loop

    # Reduce ymm0 to scalar
    vmovhps $16(%ymm0), %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    vmovsd $8(%xmm0), %xmm1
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
    vmovsd %xmm0, (%rsi)

    # Step 3: Update y[j] += A[i][j] * tmp[i]
    vbroadcastsd (%rsi), %ymm1  # ymm1 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    # Reload A row pointer
    leaq (%rdx), %r10
    leaq (%rbx), %r9           # r9 = y pointer

    # Vector part
    movq %r13, %r11
    andq $-4, %r11

    testq %r11, %r11
    je .Ly_scalar_start

    .Ly_vec_loop:
    vmovuppd (%r10), %ymm2     # A[i][j..j+3]
    vmulpd %ymm1, %ymm2, %ymm2 # A * tmp[i]
    vmovuppd (%r9), %ymm3      # y[j..j+3]
    vaddpd %ymm2, %ymm3, %ymm3 # y += A * tmp[i]
    vmovuppd %ymm3, (%r9)      # store y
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
    addq %r13, %r13            # No, need to advance rdx by n*8
    # rdx += n * 8
    leaq (%r13,1), %rax       # rax = n
    addq $8, %rax              # rax = n*8
    addq %rax, %rdx            # rdx = A + (i+1)*n*8

    addq $8, %rsi              # rsi = tmp[i+1]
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
