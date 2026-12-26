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
    movaps  %xmm0, -24(%rsp)  # Save 'a'
    
    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %rbx   # rbx = x pointer
    movq    %rdx, %r13   # r13 = y pointer
    
    # If n == 0, just return (but problem says n >= 1)
    
    # Process elements. We'll do a simple approach:
    # Handle up to 7 elements scalar to align, then process in 8s, then remainder.
    # But since x and y don't overlap and n can be any value >= 1, let's just
    # do a loop that processes 8 at a time when possible, and handle remainder.
    
    # Check if we can do at least one AVX2 iteration (8 doubles = 64 bytes)
    cmpq    $8, %r12
    jl      .Laxpy_tail
    
.Laxpy_body:
    # Load 'a' into YMM register
    movaps  -24(%rsp), %xmm0
    vmovapd %xmm0, %ymm1        # Broadcast 'a' to all 8 lanes
    
    # Load 8 doubles from x
    vmovapd (%rbx), %ymm0       # x[0..7]
    
    # Multiply: ymm0 = a * x[0..7]
    vmulpd  %ymm1, %ymm0
    
    # Load 8 doubles from y and add
    vmovapd (%r13), %ymm2       # y[0..7]
    vaddpd  %ymm2, %ymm0, %ymm0  # ymm0 = a*x + y
    
    # Store back to y
    vmovapd %ymm0, (%r13)
    
    # Advance pointers
    addq    $8, %rbx
    addq    $64, %r13
    subq    $8, %r12
    
    # Check if we have more than 8 elements
    cmpq    $8, %r12
    jge     .Laxpy_body
    
.Laxpy_tail:
    # Handle remaining elements (0 < n < 8)
    testq   %r12, %r12
    je      .Laxpy_done
    
    # Load 'a' into xmm0
    movaps  -24(%rsp), %xmm0
    
.Laxpy_tail_loop:
    # Load x element
    vmovsd  (%rbx), %xmm1
    
    # Multiply by a
    vmulsd  %xmm0, %xmm1
    
    # Load y element and add
    vmovsd  (%r13), %xmm2
    vaddsd  %xmm1, %xmm2
    
    # Store back to y
    vmovsd  %xmm2, (%r13)
    
    # Advance
    addq    $8, %rbx
    addq    $8, %r13
    decq    %r12
    
    # Check if more
    jne     .Laxpy_tail_loop
    
.Laxpy_done:
    # Restore
    addq    $16, %rsp
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size axpy, .-axpy
