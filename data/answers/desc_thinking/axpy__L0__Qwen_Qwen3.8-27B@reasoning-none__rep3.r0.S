# axpy: y[i] = a * x[i] + y[i] for i in [0, n)
# System V ABI x86-64:
#   %rdi = n
#   %xmm0 = a (scalar double)
#   %rsi = x
#   %rdx = y

    .globl axpy
    .type axpy, @function

axpy:
    pushq   %rbp
    movq    %rsp, %rbp
    # Save callee-saved registers we will modify
    # We will use xmm0 for a, but we need to broadcast it.
    # We'll use vector registers and need to preserve them if we clobber.
    # For simplicity, let's handle with scalar first? No, let's try vector.
    
    # Actually, let's think about the best approach.
    # n is at least 1, could be large.
    # We can process 4 doubles at a time with AVX2 (256-bit) or 2 with SSE2 (128-bit).
    # Let's use AVX2 for 4 doubles per iteration if available, but to keep it simple and compatible,
    # maybe SSE2 with 2 doubles, or just scalar. 
    # The problem says "You may use SSE2, AVX and AVX2". Let's use AVX2 for 4 doubles at a time.
    
    # But we need to be careful: the alignment. x and y are pointers to double, 
    # they might not be 32-byte aligned.
    # Let's do a simple loop with scalar operations first to handle misalignment,
    # then do vectorized. Or just do scalar for simplicity? 
    # Given the constraints, a simple scalar loop is correct but not fast.
    # Let's do a hybrid: handle first elements scalar until aligned, then vectorized, then tail.
    
    # Actually, for correctness and simplicity, let's just do a scalar loop.
    # But that's inefficient. Let's try a simple vectorized approach with SSE2 (2 doubles)
    # or just use scalar. The problem doesn't require optimization, just correctness.
    
    # Let's do a straightforward scalar loop. It's simple and correct.
    
    movq    %rdi, %rax        # rax = n
    # a is in xmm0, keep it there
    movsd   %xmm0, (%rsp)     # save a on stack? No, we can keep in xmm0.
    # Actually, let's broadcast a into an xmm register and use vector ops.
    
    # Let's use a simple approach:
    # 1. Broadcast a into xmm1 (for scalar multiply)
    # 2. Loop: for i = 0 to n-1: y[i] = a * x[i] + y[i]
    
    # Even simpler: just use scalar.
    
    # Reload a into xmm0 (it's already there)
    # Loop counter
    movq    $0, %rcx          # i = 0
    jmp     .Laxpy_check

.Laxpy_loop:
    # Load x[i]
    movsd   (%rsi, %rcx, 8), %xmm2
    # Multiply by a
    mulsd   %xmm0, %xmm2
    # Load y[i]
    movsd   (%rdx, %rcx, 8), %xmm3
    # Add
    addsd   %xmm3, %xmm2
    # Store y[i]
    movsd   %xmm2, (%rdx, %rcx, 8)
    # Increment i
    addq    $1, %rcx

.Laxpy_check:
    cmpq    %rax, %rcx
    jl      .Laxpy_loop

    popq    %rbp
    ret

    .size axpy, .-axpy
