.text
.globl dot
.type dot, @function
.p2align 4

dot:
    # rdi = n, rsi = x, rdx = y
    # Return double in xmm0
    
    xorpd   %xmm0, %xmm0
    test    %rdi, %rdi
    je      .Lret
    
    # Use a simple scalar loop for clarity and correctness
    # This is O(n) with no fancy vectorization but correct.
    # However, the problem says we may use SSE2/AVX/AVX2, implying we should.
    # Let's do a vectorized approach.
    
    mov     %rsi, %r8    # r8 = x pointer
    mov     %rdx, %r9    # r9 = y pointer
    mov     %rdi, %rcx   # rcx = n
    
    # Process 4 doubles at a time using SSE2
    mov     %rcx, %rdx
    shr     %rdx, 2      # rdx = n / 4
    
.Lvec:
    test    %rdx, %rdx
    je      .Lrem
    
    # Process one group of 4
    # Load two doubles at a time
    movupd  (%r8), %xmm1
    movupd  16(%r8), %xmm2
    movupd  (%r9), %xmm3
    movupd  16(%r9), %xmm4
    
    mulpd   %xmm3, %xmm1
    mulpd   %xmm4, %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    
    addq    $32, %r8
    addq    $32, %r9
    decq    %rdx
    jmp     .Lvec
    
.Lrem:
    # Handle remaining 0-3 elements
    mov     %rcx, %rdx
    andq    $3, %rdx     # rdx = n % 4
    test    %rdx, %rdx
    je      .Lret
    
.Lrem_loop:
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    decq    %rdx
    jnz     .Lrem_loop
    
.Lret:
    ret

.size dot, .-dot
