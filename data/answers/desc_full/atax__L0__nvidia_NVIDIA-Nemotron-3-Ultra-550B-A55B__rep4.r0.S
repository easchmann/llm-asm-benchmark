.section .text
.globl atax
.type atax, @function
atax:
    pushq   %r12                    # save callee-saved register

    # Zero y array
    movq    %r8, %rax               # y pointer
    movq    %rsi, %r10              # copy of n
    vxorpd  %ymm0, %ymm0, %ymm0     # zero vector
    testq   %r10, %r10
    jz      .init_row_stride
.zero_y_vec:
    cmpq    $4, %r10
    jl      .zero_y_scalar
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r10
    jmp     .zero_y_vec
.zero_y_scalar:
    testq   %r10, %r10
    jz      .init_row_stride
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r10
    jmp     .zero_y_scalar

.init_row_stride:
    movq    %rsi, %r11
    shlq    $3, %r11                # r11 = n * 8 (row stride in bytes)
    movq    %rdx, %r10              # r10 = current row pointer (A)
    movq    %r9, %r12               # r12 = current tmp pointer

.outer_loop:
    testq   %rdi, %rdi              # m counter
    jz      .done

    # Compute dot product: tmp[i] = A[i,:] * x
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator
    movq    %rsi, %rax              # n copy
    xorq    %rdx, %rdx              # byte index = 0
.dot_vec_loop:
    cmpq    $4, %rax
    jl      .dot_scalar_loop
    vmovupd (%r10,%rdx), %ymm2      # load 4 elements from A row
    vmovupd (%rcx,%rdx), %ymm3      # load 4 elements from x
    vmulpd  %ymm3, %ymm2, %ymm2     # ymm2 = A * x
    vaddpd  %ymm2, %ymm1, %ymm1     # accumulate
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .dot_vec_loop
.dot_scalar_loop:
    testq   %rax, %rax
    jz      .dot_done
    vmovsd  (%r10,%rdx), %xmm2
    vmovsd  (%rcx,%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rdx
    decq    %rax
    jmp     .dot_scalar_loop
.dot_done:
    # Horizontal sum of ymm1 -> scalar in xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)           # store tmp[i]

    # Broadcast tmp[i] to all lanes of ymm4
    vbroadcastsd %xmm1, %ymm4

    # Update y: y += A[i,:] * tmp[i]
    movq    %rsi, %rax
    xorq    %rdx, %rdx
.y_vec_loop:
    cmpq    $4, %rax
    jl      .y_scalar_loop
    vmovupd (%r10,%rdx), %ymm2      # load A row elements
    vmovupd (%r8,%rdx), %ymm3       # load y elements
    vmulpd  %ymm4, %ymm2, %ymm2     # ymm2 = A * tmp[i]
    vaddpd  %ymm2, %ymm3, %ymm3     # ymm3 += ymm2
    vmovupd %ymm3, (%r8,%rdx)       # store back to y
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .y_vec_loop
.y_scalar_loop:
    testq   %rax, %rax
    jz      .y_done
    vmovsd  (%r10,%rdx), %xmm2
    vmovsd  (%r8,%rdx), %xmm3
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rdx)
    addq    $8, %rdx
    decq    %rax
    jmp     .y_scalar_loop
.y_done:
    # Advance to next row
    addq    %r11, %r10              # next row of A
    addq    $8, %r12                # next tmp element
    decq    %rdi                    # m--
    jmp     .outer_loop

.done:
    popq    %r12
    ret
.size atax, .-atax
