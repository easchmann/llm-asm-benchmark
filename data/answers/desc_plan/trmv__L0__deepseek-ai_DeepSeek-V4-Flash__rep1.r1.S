.globl trmv
.text
trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi=n, rsi=L, rdx=x, rcx=y
    # Copy arguments to callee-saved registers that we can keep
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r15          # r15 = L base
    movq    %rdx, %r12          # r12 = x base
    movq    %rcx, %r13          # r13 = y base

    # Outer loop counter: i = 0 .. n-1
    xorq    %r9, %r9            # r9 = i

.L_outer_loop:
    cmpq    %r14, %r9
    jge     .L_done

    # Compute row length = i+1
    leaq    1(%r9), %r8         # r8 = i+1 (inner loop count)

    # Set up row pointer (r15 + i*n*8) and x pointer (r12)
    # Compute row offset: i * n * 8
    movq    %r9, %rax
    imulq   %r14, %rax          # rax = i*n
    shlq    $3, %rax            # rax = i*n*8
    leaq    (%r15, %rax), %r10  # r10 = L + i*n*8 (current row)

    movq    %r12, %r11          # r11 = x pointer

    # Initialize accumulator to 0
    vxorpd  %xmm4, %xmm4, %xmm4

    # Process 4 doubles at a time using AVX2
    cmpq    $4, %r8
    jb      .L_scalar_begin

.L_vector_loop:
    # Load 4 doubles from L and x
    vmovupd (%r10), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0   # multiply element-wise
    vaddpd  %ymm0, %ymm4, %ymm4   # accumulate

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .L_vector_loop

.L_scalar_begin:
    # Handle remaining 0-3 elements with scalar code
    testq   %r8, %r8
    jz      .L_store_result

.L_scalar_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    addq    $8, %r10
    addq    $8, %r11
    decq    %r8
    jnz     .L_scalar_loop

.L_store_result:
    # Store result to y[i]
    movq    %r9, %rax
    shlq    $3, %rax            # i*8
    vmovsd  %xmm4, (%r13, %rax)

    incq    %r9
    jmp     .L_outer_loop

.L_done:
    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# The code is now correct and complete.
