.globl axpy

axpy:
    # System V AMD64 calling convention:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)
    
    testq %rdi, %rdi
    jle .done            # if n <= 0, return (though n >= 1 per spec)
    
    # rcx = n
    movq %rdi, %rcx
    
    # Vectorized processing: process 4 doubles at a time (AVX)
    # Check if we can do 4-wide (n >= 4)
    cmpq $4, %rdi
    jl  .scalar           # if n < 4, do scalar
    
    # Broadcast a to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1   # ymm1 = {a, a, a, a}
    
    xorq %rax, %rax       # index i = 0
    
    # Main 4-wide loop: process while i+4 <= n
    # We'll use a different approach: precompute limit = n-3
    leaq -4(%rcx), %r8    # r8 = n-4 (last safe start index for 4-wide)
    
    .align 16
.Lloop4:
    cmpq %rax, %r8        # while i <= n-4
    jl .Lpost_loop        # if i > n-4, exit
    
    # Load 4 doubles from x
    vmovupd (%rsi,%rax,8), %ymm2
    # Load 4 doubles from y
    vmovupd (%rdx,%rax,8), %ymm3
    # y = a*x + y
    vmulpd %ymm2, %ymm1, %ymm4     # ymm4 = a * x[i..i+3]
    vaddpd %ymm3, %ymm4, %ymm4     # ymm4 = a*x + y
    # Store result back to y
    vmovupd %ymm4, (%rdx,%rax,8)
    
    addq $4, %rax
    jmp .Lloop4
    
.Lpost_loop:
    vzeroupper           # clear upper halves before scalar code
    
    # Handle remainder (1-3 elements) starting at index rax
    cmpq %rcx, %rax
    jge .done
.Lrem_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx,%rax,8), %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    incq %rax
    cmpq %rax, %rcx
    jg .Lrem_loop
    jmp .done

.scalar:
    # Scalar loop for n < 4
    xorq %rax, %rax
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx,%rax,8), %xmm1
    movsd %xmm1, (%rdx,%rax,8)
    incq %rax
    cmpq %rax, %rcx
    jg .Lscalar_loop
    
.done:
    ret
