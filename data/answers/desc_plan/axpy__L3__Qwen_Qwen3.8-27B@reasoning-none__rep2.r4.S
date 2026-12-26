    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V AMD64 calling convention):
    #   rdi = n (long)
    #   xmm0 = a (double, passed in xmm0)
    #   rdx = x (const double *)
    #   rcx = y (double *)

    # We'll use:
    # r8 = remaining count
    # ymm3 = broadcast of a (for vector loop)
    # xmm0 = a (for scalar loop)

    movq    %rdi, %r8           # r8 = n

    # Broadcast a to ymm3 for the vector loop
    vbroadcastsd %xmm0, %ymm3

    # Check if we have at least 4 elements for the vector loop
    cmpq    $4, %r8
    jb      .tail_start

.avx_loop:
    # Load 4 doubles from x
    vmovupd (%rdx), %ymm0
    # Multiply by a
    vmulpd  %ymm3, %ymm0, %ymm0
    # Load 4 doubles from y
    vmovupd (%rcx), %ymm1
    # Add: ymm1 = y + a*x
    vaddpd  %ymm0, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rcx)
    # Advance pointers
    addq    $32, %rdx
    addq    $32, %rcx
    # Decrement remaining count by 4
    subq    $4, %r8
    # Check if we have at least 4 more elements
    cmpq    $4, %r8
    jae     .avx_loop

.tail_start:
    # Handle remainder (0, 1, 2, or 3 elements)
    testq   %r8, %r8
    jz      .done

.tail_loop:
    # Load x[i]
    movsd   (%rdx), %xmm1
    # Multiply: xmm1 = a * x[i]
    mulsd   %xmm0, %xmm1
    # Load y[i]
    movsd   (%rcx), %xmm2
    # Add: xmm2 = y[i] + a*x[i]
    addsd   %xmm1, %xmm2
    # Store result
    movsd   %xmm2, (%rcx)
    # Advance pointers
    addq    $8, %rdx
    addq    $8, %rcx
    # Decrement remaining count
    decq    %r8
    jnz     .tail_loop

.done:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
