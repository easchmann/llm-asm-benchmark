    .globl nrm2
    .text
    .type nrm2, @function
nrm2:
    # System V: %rdi = n, %rsi = x, return in %xmm0
    # n >= 1 guaranteed

    # Handle n == 0 just in case
    test %rdi, %rdi
    jle .Lreturn_zero

    # We'll use SSE2. Process 2 doubles at a time using XMM.
    # To avoid the high-half issue, we'll explicitly set both halves.
    
    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0    # [0, 0]
    
    movq %rsi, %rax       # %rax = pointer
    movq %rdi, %rcx       # %rcx = n
    
    # Process pairs
    # n >> 1 pairs
    shrq $1, %rcx
    test %rcx, %rcx
    jz .Lhandle_single
    
.Lpair_loop:
    # Load x[i] into both halves of %xmm1
    movsd (%rax), %xmm1
    movlpd %xmm1, %xmm2   # Duplicate low to high? No, movlpd moves low 64-bit.
    # Actually, let's use unpcklpd or just do two scalar multiplies.
    
    # Simpler: load, square low, add; load next, square low, add
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    addq $8, %rax
    
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    
    addq $8, %rax
    decq %rcx
    jnz .Lpair_loop
    
.Lhandle_single:
    # Check if original n was odd
    movq %rdi, %rcx
    andq $1, %rcx
    test %rcx, %rcx
    jz .Lsqrt
    
    movsd (%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
.Lsqrt:
    sqrtsd %xmm0, %xmm0
    ret
    
.Lreturn_zero:
    xorpd %xmm0, %xmm0
    ret
    
    .size nrm2, .-nrm2
