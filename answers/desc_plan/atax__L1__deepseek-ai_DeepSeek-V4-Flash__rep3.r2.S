    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbp          # m
    movq    %rsi, %rbx          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # x
    movq    %r8,  %r14          # y
    movq    %r9,  %r15          # tmp

    # Zero the y array (n elements)
    xorl    %eax, %eax          # i = 0
    vxorps  %ymm0, %ymm0, %ymm0 # zero vector

    # Vectorized zeroing loop - process 4 doubles at a time
    movq    %rbx, %r10
    andq    $-4, %r10           # r10 = n rounded down to multiple of 4
    testq   %r10, %r10
    je      .zero_remainder

.zero_vector_loop:
    cmpq    %r10, %rax
    jae     .zero_remainder
    leaq    (%r14,%rax,8), %r11  # address of y[i]
    vmovupd %ymm0, (%r11)
    addq    $4, %rax
    jmp     .zero_vector_loop

.zero_remainder:
    cmpq    %rbx, %rax
    jae     .zero_done
    leaq    (%r14,%rax,8), %r11
    vmovsd  %xmm0, (%r11)
    incq    %rax
    jmp     .zero_remainder

.zero_done:
    vzeroupper

    # Outer loop over rows i = 0 to m-1
    xorl    %eax, %eax          # i = 0

.row_loop:
    cmpq    %rbp, %rax          # if i >= m, done
    jge     .done

    # Compute tmp[i] = sum_j A[i][j] * x[j]
    # Row start address = A + i*n*8
    movq    %rax, %r10          # i
    imulq   %rbx, %r10          # i*n
    shlq    $3, %r10            # i*n*8
    leaq    (%r12,%r10), %r11   # row pointer for A

    # Dot product loop - vectorized
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator for vector part
    vxorpd  %ymm6, %ymm6, %ymm6 # separate accumulator for remainder
    xorl    %ecx, %ecx          # j = 0

    # Vectorized dot product - process 4 columns at a time
    movq    %rbx, %r10
    andq    $-4, %r10           # multiple of 4 columns
    testq   %r10, %r10
    je      .dot_scalar

.dot_vector_loop:
    cmpq    %r10, %rcx
    jae     .dot_vector_done
    leaq    (%r11,%rcx,8), %r8    # &A[i][j]
    leaq    (%r13,%rcx,8), %r9    # &x[j]
    vmovupd (%r8), %ymm1          # A[i][j..j+3]
    vmovupd (%r9), %ymm2          # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # acc += A*x
    addq    $4, %rcx
    jmp     .dot_vector_loop

.dot_vector_done:
    # For the remainder, use scalar accumulation into ymm6
    # First, handle any remaining columns with scalar loop
    cmpq    %rbx, %rcx
    jae     .dot_finish

.dot_scalar:
    leaq    (%r11,%rcx,8), %r8    # &A[i][j]
    leaq    (%r13,%rcx,8), %r9    # &x[j]
    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6   # accumulate remainder
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .dot_scalar

.dot_finish:
    # Combine vector accumulator and scalar remainder
    # Horizontal sum of ymm0 (vector part)
    # Extract the four doubles from ymm0
    vextractf128 $1, %ymm0, %xmm1  # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [y0+y2, y1+y3]
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0 = [y0+y2+y1+y3, y0+y2+y1+y3]
    vaddsd  %xmm6, %xmm0, %xmm0    # add scalar remainder

    # Store tmp[i]
    leaq    (%r15,%rax,8), %r8    # &tmp[i]
    vmovsd  %xmm0, (%r8)

    # Broadcast tmp[i] for y update
    vbroadcastsd %xmm0, %ymm5     # ymm5 = tmp[i] repeated

    # Update y: y[j] += A[i][j] * tmp[i]
    xorl    %ecx, %ecx            # j = 0

    # Vectorized y update - process 4 columns at a time
    movq    %rbx, %r10
    andq    $-4, %r10
    testq   %r10, %r10
    je      .y_scalar

.y_vector_loop:
    cmpq    %r10, %rcx
    jae     .y_vector_done
    leaq    (%r11,%rcx,8), %r8    # &A[i][j]
    leaq    (%r14,%rcx,8), %r9    # &y[j]
    vmovupd (%r8), %ymm3          # A[i][j..j+3]
    vmovupd (%r9), %ymm4          # y[j..j+3]
    vfmadd231pd %ymm3, %ymm5, %ymm4  # y += A*tmp
    vmovupd %ymm4, (%r9)
    addq    $4, %rcx
    jmp     .y_vector_loop

.y_vector_done:
    # Handle remainder for y update (scalar)
.y_scalar:
    cmpq    %rbx, %rcx
    jae     .y_done
    leaq    (%r11,%rcx,8), %r8    # &A[i][j]
    leaq    (%r14,%rcx,8), %r9    # &y[j]
    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1   # A*tmp
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    incq    %rcx
    jmp     .y_scalar

.y_done:
    vzeroupper

    # Increment row counter
    incq    %rax
    jmp     .row_loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
