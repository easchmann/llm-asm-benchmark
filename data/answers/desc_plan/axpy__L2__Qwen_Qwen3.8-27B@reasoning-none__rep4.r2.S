    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V x86-64):
    #   rdi = n
    #   xmm0 = a (double)
    #   rsi = x
    #   rdx = y

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space
    subq    $32, %rsp

    # Store scalar 'a' at 16-byte aligned stack location [rsp+8]
    # This allows vbroadcastsd to work efficiently (and satisfies alignment requirements)
    movsd   8(%rsp), %xmm0

    # Setup registers
    movq    %rsi, %r13      # r13 = x pointer
    movq    %rdx, %r14      # r14 = y pointer
    movq    %rdi, %rcx      # rcx = loop counter (elements remaining)

    # Main loop: process 4 doubles at a time (AVX 256-bit)
.Lmain_loop:
    cmpq    $4, %rcx
    jl      .Lremainder     # If remaining < 4, go to scalar remainder

    # Load 4 doubles from x
    vmovupd (%r13), %ymm1

    # Load 4 doubles from y
    vmovupd (%r14), %ymm2

    # Broadcast 'a' to ymm3
    # vbroadcastsd ymm, m64
    vbroadcastsd 8(%rsp), %ymm3

    # Compute a * x
    vmulpd    %ymm1, %ymm3, %ymm1

    # Compute a*x + y
    vaddpd    %ymm1, %ymm2, %ymm1

    # Store result to y
    vmovupd   %ymm1, (%r14)

    # Update pointers
    addq      $32, %r13     # 4 doubles * 8 bytes
    addq      $32, %r14

    # Decrement counter
    subq      $4, %rcx

    # Loop back
    cmpq      $4, %rcx
    jge       .Lmain_loop

.Lremainder:
    # Handle remaining 1-3 elements (scalar SSE)
    # If rcx is 0, we are done
    testq     %rcx, %rcx
    je        .Lend_loop

.Lrem_loop:
    # Load x[i]
    movsd     (%r13), %xmm1

    # Load y[i]
    movsd     (%r14), %xmm2

    # Multiply x[i] by a
    # mulsd xmm1, xmm0  (x[i] * a)
    mulsd     %xmm0, %xmm1

    # Add to y[i]
    # addsd xmm2, xmm1 (y[i] + a*x[i])
    addsd     %xmm1, %xmm2

    # Store to y[i]
    movsd     %xmm2, (%r14)

    # Update pointers
    addq      $8, %r13
    addq      $8, %r14

    # Decrement
    subq      $1, %rcx

    # Check if more
    testq     %rcx, %rcx
    jg        .Lrem_loop

.Lend_loop:
    # Restore stack and registers
    addq      $32, %rsp
    popq      %r15
    popq      %r14
    popq      %r13
    popq      %r12
    popq      %rbx

    ret

    .size axpy, .-axpy
