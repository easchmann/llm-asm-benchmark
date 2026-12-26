.section .text
.global gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r13          # r13 = A
    movq    %rdx, %r14          # r14 = B
    movq    %rcx, %r15          # r15 = tmp
    movq    %r8,  %rsi          # rsi = x
    movq    %r9,  %rdi          # rdi = y

    # Save alpha, beta in xmm14, xmm15
    vmovsd  %xmm0, %xmm14       # xmm14 = alpha
    vmovsd  %xmm1, %xmm15       # xmm15 = beta

    xorq    %r12, %r12          # i = 0

.outer_loop:
    cmpq    %r12, %rbx
    jge     .outer_done

    # Compute row pointers: A_row = A + i*n*8, B_row = B + i*n*8
    movq    %r12, %rax
    imulq   %rbx, %rax          # rax = i * n
    leaq    (%r13,%rax,8), %r8  # r8 = A_row
    leaq    (%r14,%rax,8), %r9  # r9 = B_row

    # Zero vector accumulators (ymm0 for A, ymm4 for B)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm4, %ymm4, %ymm4

    # Vector loop: process 4 elements per iteration
    movq    %rbx, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    testq   %rcx, %rcx
    jz      .scalar_setup

    movq    %rsi, %r10          # r10 = x_ptr
    movq    %r8,  %r11          # r11 = A_ptr
    # r9 is B_ptr

.vector_loop:
    vmovupd (%r10), %ymm8       # load 4 x
    vmovupd (%r11), %ymm9       # load 4 A
    vmovupd (%r9),  %ymm10      # load 4 B
    vfmadd231pd %ymm9, %ymm8, %ymm0   # accA += A * x
    vfmadd231pd %ymm10, %ymm8, %ymm4  # accB += B * x
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %r9
    decq    %rcx
    jnz     .vector_loop

.scalar_setup:
    # Scalar remainder: n % 4 elements
    movq    %rbx, %rcx
    andq    $3, %rcx            # rcx = n % 4
    jz      .horizontal_sum

    # Scalar accumulators in xmm8 (sumA), xmm9 (sumB)
    vxorpd  %xmm8, %xmm8, %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9

.scalar_loop:
    vmovsd  (%r10), %xmm10      # x[j]
    vmovsd  (%r11), %xmm11      # A[i][j]
    vfmadd231sd %xmm11, %xmm10, %xmm8   # sumA += A*x
    vmovsd  (%r9),  %xmm11      # B[i][j]
    vfmadd231sd %xmm11, %xmm10, %xmm9   # sumB += B*x
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %r9
    decq    %rcx
    jnz     .scalar_loop

.horizontal_sum:
    # Horizontal sum of ymm0 (accA) -> xmm0
    vextractf128 $1, %ymm0, %xmm10
    vaddpd  %xmm10, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar sumA (xmm8)
    vaddsd  %xmm8, %xmm0, %xmm0     # xmm0 = sumA

    # Horizontal sum of ymm4 (accB) -> xmm4
    vextractf128 $1, %ymm4, %xmm10
    vaddpd  %xmm10, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    # Add scalar sumB (xmm9)
    vaddsd  %xmm9, %xmm4, %xmm4     # xmm4 = sumB

    # Store tmp[i] = sumA
    vmovsd  %xmm0, (%r15,%r12,8)

    # Compute y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm14, %xmm0, %xmm0    # alpha * sumA
    vmulsd  %xmm15, %xmm4, %xmm4    # beta * sumB
    vaddsd  %xmm4, %xmm0, %xmm0     # y[i]
    vmovsd  %xmm0, (%rdi,%r12,8)

    incq    %r12
    jmp     .outer_loop

.outer_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
