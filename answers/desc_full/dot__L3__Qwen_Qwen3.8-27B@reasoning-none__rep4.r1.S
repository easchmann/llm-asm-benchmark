.file   "dot.S"
.globl  dot
.type   dot, @function
.p2align 4

dot:
    # System V x86-64 calling convention:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # Return in xmm0

    # Save callee-saved registers we'll use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Save arguments
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = x
    movq    %rdx, %r13      # r13 = y

    # Initialize accumulator to zero
    xorps   %xmm0, %xmm0

    # Loop: process one element at a time
    # We'll use rcx as the loop counter
    movq    %rbx, %rcx

.Lloop:
    testq   %rcx, %rcx
    je      .Lloop_end

    # Load x[i] into xmm1
    movsd   (%r12), %xmm1
    # Multiply by y[i]
    mulsd   (%r13), %xmm1
    # Add to accumulator
    addsd   %xmm1, %xmm0

    # Advance pointers
    addq    $8, %r12
    addq    $8, %r13

    # Decrement counter
    decq    %rcx

    jmp     .Lloop

.Lloop_end:
    # Result is in xmm0

    # Epilogue
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   dot, .-dot
