.section .text
.globl atax
.type atax, @function
atax:
    pushq   %rbp                    # save frame pointer (optional, but good practice)
    pushq   %rbx                    # save callee-saved registers we will use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # rdi = m (will be decremented)
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # Zero y array (n elements)
    movq    %rsi, %rax              # rax = n
    movq    %r8, %r10               # r10 = y pointer (base)
    vxorpd  %ymm0, %ymm0, %ymm0     # zero vector
    testq   %rax, %rax
    jz      .init_row_stride        # n == 0 (not possible per spec, but safe)
.zero_y_vec:
    cmpq    $4, %rax
    jl      .zero_y_scalar
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    subq    $4, %rax
    jmp     .zero_y_vec
.zero_y_scalar:
    testq   %rax, %rax
    jz      .init_row_stride
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jmp     .zero_y_scalar

.init_row_stride:
    movq    %rsi, %r11              # r11 = n
    shlq    $3, %r11                # r11 = n * 8 (row stride in bytes)
    movq    %rdx, %r12              # r12 = current row pointer (A)
    movq    %r9, %r13               # r13 = current tmp pointer
    movq    %rcx, %r14              # r14 = x pointer (constant)
    movq    %r8, %r15               # r15 = y pointer (constant)

.outer_loop:
    testq   %rdi, %rdi              # m counter
    jz      .done

    # Compute dot product: tmp[i] = A[i,:] * x
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator
    movq    %rsi, %rax              # rax = n (element counter)
    xorq    %rdx, %rdx              # rdx = byte index
.dot_vec_loop:
    cmpq    $4, %rax
    jl      .dot_scalar_loop
    vmovupd (%r12,%rdx), %ymm2      # load 4 elements from A row
    vmovupd (%r14,%rdx), %ymm3      # load 4 elements from x
    vmulpd  %ymm3, %ymm2, %ymm2     # ymm2 = A * x
    vaddpd  %ymm2, %ymm1, %ymm1     # accumulate
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .dot_vec_loop
.dot_scalar_loop:
    testq   %rax, %rax
    jz      .dot_done
    vmovsd  (%r12,%rdx), %xmm2
    vmovsd  (%r14,%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     # add to low 64 bits of xmm1 (lane 0 of ymm1)
    addq    $8, %rdx
    decq    %rax
    jmp     .dot_scalar_loop
.dot_done:
    # Horizontal sum of ymm1 -> scalar in xmm1
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1     # xmm1 = low128 + high128 (two doubles)
    vhaddpd %xmm1, %xmm1, %xmm1     # xmm1[0] = sum of the two doubles
    vmovsd  %xmm1, (%r13)           # store tmp[i]

    # Broadcast tmp[i] to all lanes of ymm4
    vbroadcastsd %xmm1, %ymm4

    # Update y: y += A[i,:] * tmp[i]
    movq    %rsi, %rax              # rax = n
    xorq    %rdx, %rdx              # rdx = byte index
.y_vec_loop:
    cmpq    $4, %rax
    jl      .y_scalar_loop
    vmovupd (%r12,%rdx), %ymm2      # load A row elements
    vmovupd (%r15,%rdx), %ymm3      # load y elements
    # ymm3 = ymm3 + ymm4 * ymm2  (fused multiply-add, AVX2)
    vfmadd231pd %ymm4, %ymm2, %ymm3
    vmovupd %ymm3, (%r15,%rdx)      # store back to y
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .y_vec_loop
.y_scalar_loop:
    testq   %rax, %rax
    jz      .y_done
    vmovsd  (%r12,%rdx), %xmm2
    vmovsd  (%r15,%rdx), %xmm3
    vmulsd  %xmm4, %xmm2, %xmm2     # xmm2 = A * tmp[i]
    vaddsd  %xmm2, %xmm3, %xmm3     # xmm3 += xmm2
    vmovsd  %xmm3, (%r15,%rdx)
    addq    $8, %rdx
    decq    %rax
    jmp     .y_scalar_loop
.y_done:
    # Advance to next row
    addq    %r11, %r12              # next row of A
    addq    $8, %r13                # next tmp element
    decq    %rdi                    # m--
    jmp     .outer_loop

.done:
    vzeroupper                      # avoid AVX-SSE transition penalty
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size atax, .-atax
