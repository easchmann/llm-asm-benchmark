    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V AMD64 calling convention):
    #   rdi = n (long)
    #   xmm0 = a (double, passed in xmm0)
    #   rdx = x (const double *)
    #   rcx = y (double *)

    # Save n
    movq    %rdi, %r8       # r8 = n

    # Compute number of full 4-element blocks and remainder
    movq    %r8, %rax
    andq    $3, %rax        # rax = n % 4 (remainder)
    movq    %r8, %rcx
    shrq    $2, %rcx        # rcx = n / 4 (loop count)

    # Broadcast a to all 4 lanes of ymm3
    # We need to broadcast xmm0 (which holds a) to ymm3
    # vbroadcastsd ymm, xmm works in AVX2
    vbroadcastsd %xmm0, %ymm3

    # If no full blocks, skip to tail
    testq   %rcx, %rcx
    jz      .tail_start

.avx_loop:
    # Load 4 doubles from x
    vmovupd (%rdx), %ymm0
    # Multiply by a: ymm0 = a * x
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
    # Decrement loop counter
    decq    %rcx
    jnz     .avx_loop

.tail_start:
    # Handle remainder (0, 1, 2, or 3 elements)
    testq   %rax, %rax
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
    # Decrement remainder
    decq    %rax
    jnz     .tail_loop

.done:
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
