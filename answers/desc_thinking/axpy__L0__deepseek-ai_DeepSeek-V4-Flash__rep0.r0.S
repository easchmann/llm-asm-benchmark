.globl axpy
.type axpy, @function

axpy:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)
    
    # Determine number of elements (assume n >= 1)
    movq %rdi, %rcx
    
    # Vector loop: process 4 doubles at a time using AVX
    xorq %rax, %rax          # i = 0
    
    # Check if we can do at least 4 elements at once
    cmpq $4, %rcx
    jl .L_scalar_loop       # if n < 4, skip to scalar
    
    # Main vector loop (process 4 doubles per iteration)
.L_vector_loop:
    # Load 4 doubles from x[i..i+3]
    vmovupd (%rsi,%rax,8), %ymm1    # ymm1 = x[i..i+3]
    
    # Broadcast 'a' (xmm0) into all 4 lanes of ymm2
    vbroadcastsd %xmm0, %ymm2       # ymm2 = [a, a, a, a]
    
    # Multiply element-wise
    vmulpd %ymm1, %ymm2, %ymm1      # ymm1 = a * x[i..i+3]
    
    # Load current y[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3
    
    # Add
    vaddpd %ymm3, %ymm1, %ymm1      # ymm1 = a*x + y
    
    # Store back to y[i..i+3]
    vmovupd %ymm1, (%rdx,%rax,8)
    
    # Increment i by 4
    addq $4, %rax
    subq $4, %rcx
    cmpq $4, %rcx
    jge .L_vector_loop
    
    # Handle remaining elements
.L_scalar_loop:
    testq %rcx, %rcx
    jz .L_done
    
.L_scalar_iter:
    # Load x[i]
    movsd (%rsi,%rax,8), %xmm1
    # Multiply by a
    mulsd %xmm0, %xmm1
    # Load y[i]
    movsd (%rdx,%rax,8), %xmm2
    # Add
    addsd %xmm2, %xmm1
    # Store
    movsd %xmm1, (%rdx,%rax,8)
    
    incq %rax
    decq %rcx
    jnz .L_scalar_iter
    
.L_done:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
.size axpy, .-axpy
