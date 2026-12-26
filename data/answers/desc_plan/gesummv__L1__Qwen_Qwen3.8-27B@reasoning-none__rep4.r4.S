.globl gesummv
.type gesummv, @function
.size gesummv, .-gesummv

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# System V calling convention:
# %rdi = n
# %xmm0 = alpha
# %xmm1 = beta
# %rsi = A
# %rdx = B
# %rcx = tmp
# %r8 = x
# %r9 = y

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save arguments to callee-saved or local registers
    movq    %rdi, %r12      # r12 = n
    vmovsd  %xmm0, %xmm6    # xmm6 = alpha
    vmovsd  %xmm1, %xmm7    # xmm7 = beta
    movq    %rsi, %r14      # r14 = A_base
    movq    %rdx, %r15      # r15 = B_base
    movq    %rcx, %rbx      # rbx = tmp_ptr
    movq    %r8,  %r13      # r13 = x_base
    movq    %r9,  %r10      # r10 = y_ptr

    # Check n
    testq   %r12, %r12
    jle     .done

    # Calculate row stride in bytes: n * 8
    movq    %r12, %r11
    salq    $3, %r11        # r11 = n * 8

    # Outer loop counter
    movq    %r12, %r8       # r8 = outer loop counter (n)

.outer_loop:
    # Setup row pointers
    movq    %r14, %rax      # rax = A_row pointer
    movq    %r15, %rcx      # rcx = B_row pointer
    movq    %r13, %r9       # r9 = x pointer (start of x)

    # Inner loop counter
    movq    %r12, %rdx      # rdx = n (inner loop count)

    # Initialize accumulators to zero
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = sum_A accumulator
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = sum_B accumulator

    # Vectorized inner loop (process 4 doubles at a time)
.inner_vector:
    cmpq    $4, %rdx
    jl      .inner_scalar

    # Load 4 doubles each
    vmovupd %ymm2, (%rax)   # ymm2 = A[j..j+3]
    vmovupd %ymm3, (%rcx)   # ymm3 = B[j..j+3]
    vmovupd %ymm4, (%r9)    # ymm4 = x[j..j+3]

    # Multiply and accumulate
    vmulpd  %ymm4, %ymm2, %ymm2   # ymm2 = A * x
    vaddpd  %ymm2, %ymm0, %ymm0   # sum_A += A*x

    vmulpd  %ymm4, %ymm3, %ymm3   # ymm3 = B * x
    vaddpd  %ymm3, %ymm1, %ymm1   # sum_B += B*x

    # Advance pointers
    addq    $32, %rax
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4, %rdx

    jmp     .inner_vector

.inner_scalar:
    # Handle remaining 0-3 elements
    testq   %rdx, %rdx
    je      .reduce

.inner_scalar_loop:
    # Load scalar doubles
    vmovsd  %xmm2, (%rax)   # xmm2 = A[j]
    vmovsd  %xmm3, (%rcx)   # xmm3 = B[j]
    vmovsd  %xmm4, (%r9)    # xmm4 = x[j]

    # Multiply and accumulate (using low 64 bits)
    vmulpd  %xmm4, %xmm2, %xmm2   # xmm2 = A[j] * x[j]
    vaddpd  %xmm2, %xmm0, %xmm0   # add to low 64 bits of ymm0

    vmulpd  %xmm4, %xmm3, %xmm3   # xmm3 = B[j] * x[j]
    vaddpd  %xmm3, %xmm1, %xmm1   # add to low 64 bits of ymm1

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rcx
    addq    $8, %r9
    decq    %rdx
    jnz     .inner_scalar_loop

.reduce:
    # Reduce ymm0 to scalar sum_A
    # ymm0 has 4 partial sums in lanes 0-3
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm2    # xmm2 = high 128 bits of ymm0
    # Add low and high 128 bits
    vaddpd   %xmm2, %xmm0, %xmm0    # xmm0 = [lane0+lane2, lane1+lane3]
    # Horizontal reduce: [a, b] + [b, a] = [a+b, a+b]
    vshufpd  $0x11, %xmm0, %xmm0, %xmm2  # xmm2 = [lane1, lane1]
    vaddpd   %xmm0, %xmm2, %xmm2         # xmm2 = [lane0+lane1, lane0+lane1]
    # sum_A is in low 64 bits of xmm2

    # Reduce ymm1 to scalar sum_B
    vextractf128 $1, %ymm1, %xmm3    # xmm3 = high 128 bits of ymm1
    vaddpd   %xmm3, %xmm1, %xmm1    # xmm1 = [lane0+lane2, lane1+lane3]
    vshufpd  $0x11, %xmm1, %xmm1, %xmm4  # xmm4 = [lane1, lane1]
    vaddpd   %xmm1, %xmm4, %xmm3    # xmm3 = [lane0+lane1, lane0+lane1]
    # sum_B is in low 64 bits of xmm3

    # Store sum_A to tmp[i]
    movsd   %xmm2, (%rbx)

    # Compute y[i] = alpha * sum_A + beta * sum_B
    vmulpd  %xmm6, %xmm2, %xmm4   # xmm4 = alpha * sum_A
    vmulpd  %xmm7, %xmm3, %xmm5   # xmm5 = beta * sum_B
    vaddpd  %xmm4, %xmm5, %xmm5   # xmm5 = alpha*sum_A + beta*sum_B
    movsd   %xmm5, (%r10)         # store y[i]

    # Update pointers for next row
    addq    %r11, %r14      # A_base += row_stride
    addq    %r11, %r15      # B_base += row_stride
    addq    $8, %rbx        # tmp_ptr += 8
    addq    $8, %r10        # y_ptr += 8

    decq    %r8
    jnz     .outer_loop

.done:
    vzeroupper

    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret
