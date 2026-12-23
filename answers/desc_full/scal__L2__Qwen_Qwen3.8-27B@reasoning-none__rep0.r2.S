    .text
    .globl scal
    .type scal, @function
scal:
    # scal(long n, double a, double *x)
    # System V: %rdi = n, %xmm0 = a, %rsi = x

    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r14
    pushq   %rbx

    # Save 'a' to the stack so we can use it for both scalar and broadcast
    subq    $8, %rsp
    movsd   %xmm0, (%rsp)

    # Load a into %xmm1, then broadcast to all 4 lanes for ymm operations
    # Actually, we'll just keep a in a register for scalar use and use it for broadcast
    # Let's use %xmm1 to hold 'a' and broadcast to %ymm1

    movsd   (%rsp), %xmm1
    # Broadcast %xmm1 to %ymm1: [a, a, a, a]
    vpshufd $0, %xmm1, %xmm1      # this doesn't help for 256-bit broadcast
    # Better approach: use vpbroadcastsd from memory
    vpbroadcastsd (%rsp), %ymm1

    # Set up registers
    movq    %rdi, %r12                # r12 = n
    movq    %rsi, %r14                # r14 = current x pointer
    movq    %rdi, %rbx                # rbx = remaining count

    # Main loop: process 4 doubles at a time
.Lmain_loop:
    cmpq    $4, %rbx
    jl      .Ltail                    # if remaining < 4, go to tail

    # Load 4 doubles (unaligned to be safe)
    vmovupd 0(%r14), %ymm0
    # Multiply element-wise by [a, a, a, a]
    vmulpd  %ymm1, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, 0(%r14)

    addq    $32, %r14
    subq    $4, %rbx
    jmp     .Lmain_loop

.Ltail:
    # Handle remaining 0, 1, 2, or 3 doubles
    testq   %rbx, %rbx
    jz      .Ldone

    # Process remaining elements one at a time
.Ltail_loop:
    testq   %rbx, %rbx
    jz      .Ldone

    # Scalar double multiply: x[i] = a * x[i]
    vmovsd  (%r14), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0    # xmm0 = a * x[i]
    vmovsd  %xmm0, (%r14)

    addq    $8, %r14
    decq    %rbx
    jmp     .Ltail_loop

.Ldone:
    addq    $8, %rsp
    popq    %rbx
    popq    %r14
    popq    %r12
    popq    %rbp
    ret

    .size scal, .-scal
