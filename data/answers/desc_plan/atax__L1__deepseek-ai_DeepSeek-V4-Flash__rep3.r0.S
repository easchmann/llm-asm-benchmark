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
    xorl    %eax, %eax          # j = 0
    vxorps  %ymm0, %ymm0, %ymm0 # zero vector

    # Check if n >= 4 for vectorized zeroing
    cmpq    $4, %rbx
    jl      .zero_scalar

.zero_vector:
    # Vectorized zeroing: 4 doubles per iteration
    cmpq    %rbx, %rax
    jae     .zero_done
    leaq    (%r14,%rax,8), %r10  # address of y[j]
    vmovupd %ymm0, (%r10)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jbe     .zero_vector
    # Handle potential remainder (should not go past end if we check correctly)
    subq    $4, %rax
    addq    $4, %rax
    jmp     .zero_scalar

.zero_scalar:
    # Scalar remainder zeroing
    cmpq    %rbx, %rax
    jae     .zero_done
    leaq    (%r14,%rax,8), %r10
    vmovsd  %xmm0, (%r10)
    incq    %rax
    jmp     .zero_scalar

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

    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0
    xorl    %ecx, %ecx          # j = 0

    # Vectorized dot product (4 columns per iteration)
    cmpq    $4, %rbx
    jl      .dot_scalar

.dot_vector:
    cmpq    %rbx, %rcx
    jae     .dot_finish_vector
    leaq    (%r11,%rcx,8), %r10   # &A[i][j]
    leaq    (%r13,%rcx,8), %r8    # &x[j]
    vmovupd (%r10), %ymm1         # A[i][j..j+3]
    vmovupd (%r8), %ymm2          # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # acc += A*x
    addq    $4, %rcx
    jmp     .dot_vector

.dot_finish_vector:
    # Horizontal sum of ymm0 into scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .dot_store

.dot_scalar:
    cmpq    %rbx, %rcx
    jae     .dot_store
    leaq    (%r11,%rcx,8), %r10   # &A[i][j]
    leaq    (%r13,%rcx,8), %r8    # &x[j]
    vmovsd  (%r10), %xmm1
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .dot_scalar

.dot_store:
    # Store tmp[i]
    leaq    (%r15,%rax,8), %r10   # &tmp[i]
    vmovsd  %xmm0, (%r10)

    # Broadcast tmp[i] for y update
    vbroadcastsd %xmm0, %ymm5     # ymm5 = tmp[i] repeated

    # Update y: y[j] += A[i][j] * tmp[i]
    xorl    %ecx, %ecx            # j = 0

    cmpq    $4, %rbx
    jl      .y_scalar

.y_vector:
    cmpq    %rbx, %rcx
    jae     .y_done
    leaq    (%r11,%rcx,8), %r10   # &A[i][j]
    leaq    (%r14,%rcx,8), %r8    # &y[j]
    vmovupd (%r10), %ymm3         # A[i][j..j+3]
    vmovupd (%r8), %ymm4          # y[j..j+3]
    vfmadd231pd %ymm3, %ymm5, %ymm4  # y += A*tmp
    vmovupd %ymm4, (%r8)
    addq    $4, %rcx
    jmp     .y_vector

.y_scalar:
    cmpq    %rbx, %rcx
    jae     .y_done
    leaq    (%r11,%rcx,8), %r10   # &A[i][j]
    leaq    (%r14,%rcx,8), %r8    # &y[j]
    vmovsd  (%r10), %xmm1
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1   # A*tmp
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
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
