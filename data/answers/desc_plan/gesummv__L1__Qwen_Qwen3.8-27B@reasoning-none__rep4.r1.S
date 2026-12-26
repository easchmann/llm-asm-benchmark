gesummv:
    # Prologue
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12      # n
    vmovsd  %xmm0, %xmm6    # alpha
    vmovsd  %xmm1, %xmm7    # beta
    movq    %rsi, %r14      # A_base
    movq    %rdx, %r15      # B_base
    movq    %rcx, %rbx      # tmp
    movq    %r8,  %r13      # x_base
    movq    %r9,  %r10      # y

    # Check if n == 0 (though problem says n >= 1)
    testq   %r12, %r12
    jle     .done

    # Calculate row_stride = n * 8
    movq    %r12, %r11
    salq    $3, %r11        # n * 8 in %r11

    # Outer loop counter: %r8 = n
    movq    %r12, %r8

.outer_loop:
    # Set up pointers for this row
    movq    %r13, %r9       # x_ptr = x_base
    movq    %r14, %r12      # A_ptr = current row
    movq    %r15, %r13      # B_ptr = current row (reuse r13 temporarily)
    # Actually, let's use dedicated registers:
    # We need A_ptr, B_ptr, x_ptr
    # Let's use %rax for A_ptr, %rcx for B_ptr, %r9 for x_ptr
    movq    %r14, %rax      # A_ptr
    movq    %r15, %rcx      # B_ptr
    movq    %r13, %r9       # x_ptr = x_base

    # Inner loop counter: %rdx = n
    movq    %r12, %rdx

    # Initialize accumulators to zero
    vpxor   %ymm0, %ymm0, %ymm0   # sum_A
    vpxor   %ymm1, %ymm1, %ymm1   # sum_B

    # Vectorized inner loop
.inner_vector:
    cmpq    $4, %rdx
    jl      .inner_scalar

    vmovupd %ymm2, (%rax)   # A elements
    vmovupd %ymm3, (%rcx)   # B elements
    vmovupd %ymm4, (%r9)    # x elements

    vmulpd  %ymm4, %ymm2, %ymm2   # A * x
    vmulpd  %ymm4, %ymm3, %ymm3   # B * x
    vaddpd  %ymm2, %ymm0, %ymm0   # sum_A += A*x
    vaddpd  %ymm3, %ymm1, %ymm1   # sum_B += B*x

    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4, %rdx

    jmp     .inner_vector

.inner_scalar:
    # Handle remaining 1-3 elements
    testq   %rdx, %rdx
    je      .reduce

.inner_scalar_loop:
    vmovsd  %xmm2, (%rax)   # A scalar
    vmovsd  %xmm3, (%rcx)   # B scalar
    vmovsd  %xmm4, (%r9)    # x scalar

    vmulpd  %xmm4, %xmm2, %xmm2   # A * x
    vmulpd  %xmm4, %xmm3, %xmm3   # B * x
    vaddpd  %xmm2, %xmm0, %xmm0   # sum_A += A*x (low 64 bits)
    vaddpd  %xmm3, %xmm1, %xmm1   # sum_B += B*x (low 64 bits)

    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %r9
    decq    %rdx
    jnz     .inner_scalar_loop

.reduce:
    # Reduce %ymm0 to scalar sum_A in %xmm2
    vextractf128 %xmm2, %ymm0, 1
    vaddpd   %xmm2, %xmm0, %xmm0
    vshufpd  $0x01, %xmm0, %xmm0, %xmm3
    vaddpd   %xmm0, %xmm3, %xmm2

    # Reduce %ymm1 to scalar sum_B in %xmm3
    vextractf128 %xmm3, %ymm1, 1
    vaddpd   %xmm3, %xmm1, %xmm1
    vshufpd  $0x01, %xmm1, %xmm1, %xmm4
    vaddpd   %xmm1, %xmm4, %xmm3

    # Store sum_A to tmp[i]
    movsd   %xmm2, (%rbx)

    # Compute y[i] = alpha * sum_A + beta * y[i]
    vmovsd  (%r10), %xmm4      # load y[i]
    vmulpd  %xmm7, %xmm4, %xmm4  # beta * y[i]
    vmulpd  %xmm6, %xmm2, %xmm5  # alpha * sum_A
    vaddpd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, (%r10)      # store y[i]

    # Update pointers for next row
    addq    %r11, %r14      # A_base += row_stride
    addq    %r11, %r15      # B_base += row_stride
    addq    $8, %rbx        # tmp += 8
    addq    $8, %r10        # y += 8

    decq    %r8
    jnz     .outer_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    ret

    .globl gesummv
    .type gesummv, @function
    .size gesummv, .-gesummv
