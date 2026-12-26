.globl dot
dot:
    # rdi = n
    # rsi = x pointer
    # rdx = y pointer
    # Result returned in xmm0
    
    xorpd %xmm0, %xmm0  # accumulator = 0.0
    
    mov %rdi, %rax
    shr $1, %rax        # rax = n >> 1 (number of pairs)
    
    xor %rcx, %rcx      # rcx = pair index (0, 1, 2, ...)
    
    test %rax, %rax     # if no pairs to process
    jz .scalar_part
    
    # Process pairs of doubles (2 elements per iteration)
.loop:
    movupd (%rsi,%rcx,16), %xmm1  # load 2 doubles from x[2*rcx:2*rcx+2]
    movupd (%rdx,%rcx,16), %xmm2  # load 2 doubles from y[2*rcx:2*rcx+2]
    mulpd %xmm2, %xmm1            # element-wise multiply
    addpd %xmm1, %xmm0            # add to accumulator
    
    inc %rcx
    cmp %rax, %rcx
    jl .loop
    
    # Handle remaining odd element if n is odd
.scalar_part:
    test $1, %rdi        # if (n & 1) == 0, skip
    jz .done
    
    lea -1(%rdi), %rcx   # rcx = n - 1 (index of last element)
    movsd (%rsi,%rcx,8), %xmm1  # load x[n-1]
    movsd (%rdx,%rcx,8), %xmm2  # load y[n-1]
    mulsd %xmm2, %xmm1          # multiply
    addsd %xmm1, %xmm0          # add to accumulator (low 64 bits)
    
.done:
    ret
