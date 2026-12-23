.globl axpy

axpy:
    # System V AMD64 calling convention:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)
    
    testq %rdi, %rdi
    jle .done            # if n <= 0, return (though n >= 1 per spec)
    
    # rcx = loop counter (i)
    # r8  = end pointer (x + n*8)
    # r9  = end pointer (y + n*8)
    
    movq %rdi, %rcx      # i = n
    # Set up end pointers
    leaq (%rsi,%rcx,8), %r8   # r8 = x + n*8
    leaq (%rdx,%rcx,8), %r9   # r9 = y + n*8
    
    # Vectorized processing: process 4 doubles at a time (AVX)
    # Check if we can do 4-wide (n >= 4)
    cmpq $4, %rdi
    jl  .scalar           # if n < 4, do scalar
    
    # Align y? Not required but we'll just use unaligned loads/stores for simplicity.
    # Use vbroadcastsd to broadcast scalar a to all lanes
    vbroadcastsd %xmm0, %ymm1   # ymm1 = {a, a, a, a}
    
    xorq %rax, %rax       # index i = 0
    # Main 4-wide loop
    .align 16
.Lloop4:
    # Load 4 doubles from x
    vmovupd (%rsi,%rax,8), %ymm2
    # Load 4 doubles from y
    vmovupd (%rdx,%rax,8), %ymm3
    # y = a*x + y   (use separate multiplication and addition)
    vmulpd %ymm2, %ymm1, %ymm4     # ymm4 = a * x[i..i+3]
    vaddpd %ymm3, %ymm4, %ymm4     # ymm4 = a*x + y
    # Store result back to y
    vmovupd %ymm4, (%rdx,%rax,8)
    
    addq $4, %rax
    cmpq %rax, %rcx       # if i < n, continue
    jg .Lloop4
    
    # After the loop, rax is the count of elements processed (multiple of 4)
    # If rax == n, we're done
    cmpq %rcx, %rax
    je .done
    
    # Otherwise, handle remainder (1-3 elements)
    # rsi and rdx now point to the right positions
    jmp .scalar_rem

.scalar:
    # scalar loop for all n (including small n)
    xorq %rax, %rax       # index i = 0
.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1   # x[i]
    mulsd %xmm0, %xmm1           # a*x[i]
    addsd (%rdx,%rax,8), %xmm1   # + y[i]
    movsd %xmm1, (%rdx,%rax,8)   # store y[i]
    incq %rax
    cmpq %rax, %rcx
    jg .Lscalar_loop
    jmp .done

.scalar_rem:
    # Handle remainder (1-3) elements, starting at index rax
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

.done:
    vzeroupper          # clear upper halves of YMM registers (good practice)
    ret
