    .text
    .globl axpy
    .type axpy, @function
    .p2align 4

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # System V ABI, x86-64 Linux
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    # Save 16 bytes for 'a' (double)
    subq    $16, %rsp
    movsd   %xmm0, -8(%rsp)  # Save 'a'

    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %rbx   # rbx = x pointer
    movq    %rdx, %r13   # r13 = y pointer
    
    # Process elements. We'll use SSE2 for scalar operations since
    # AVX2 requires aligned access and more complex setup.
    # Let's do a simple scalar loop for correctness and clarity.
    # For better performance, we could unroll, but let's keep it simple.
    
    # Load 'a' into xmm0
    movsd   -8(%rsp), %xmm0
    
.Laxpy_loop:
    # Check if we have more elements
    testq   %r12, %r12
    je      .Laxpy_done
    
    # Load x element
    movsd   (%rbx), %xmm1
    
    # Multiply by a
    mulsd   %xmm0, %xmm1
    
    # Load y element and add
    movsd   (%r13), %xmm2
    addsd   %xmm1, %xmm2
    
    # Store back to y
    movsd   %xmm2, (%r13)
    
    # Advance
    addq    $8, %rbx
    addq    $8, %r13
    decq    %r12
    
    # Check if more
    jne     .Laxpy_loop
    
.Laxpy_done:
    # Restore
    addq    $16, %rsp
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size axpy, .-axpy
