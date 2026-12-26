    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n (long)
    #   rsi = a (pointer to const long)
    #   rdx = out (pointer to long)
    
    # Handle small arrays with scalar loop
    cmp     $8, %rdi
    jl      .Lscalar
    
    # Vectorized path for n >= 8
    xor     %eax, %eax              # i = 0 (index in elements)
    xor     %ecx, %ecx              # running sum (scalar)
    
    # Process 4 elements at a time with AVX2
.Lvector_loop:
    cmp     $4, %rdi
    jl      .Lvector_done
    
    # Load 4 elements from a[i..i+3]
    vmovdqu (%rsi,%rax,8), %ymm0
    
    # Horizontal prefix sum within the vector:
    # out[0] = a[0]
    # out[1] = a[0]+a[1]
    # out[2] = a[0]+a[1]+a[2]
    # out[3] = a[0]+a[1]+a[2]+a[3]
    
    # First, extract the vector prefix sums relative to the block
    vpermq   $0x00, %ymm0, %ymm1   # ymm1 = a[i] repeated
    vpermq   $0x55, %ymm0, %ymm2   # ymm2 = a[i+1] repeated (in wrong lanes)
    vpermq   $0xAA, %ymm0, %ymm3   # ymm3 = a[i+2] repeated (in wrong lanes)
    vpermq   $0xFF, %ymm0, %ymm4   # ymm4 = a[i+3] repeated
    
    # But this approach is complex; instead use a simpler method
    # We'll compute block prefix sums sequentially with scalar additions
    
    # Load individual scalars from the vector
    vmovq    %xmm0, %r8            # r8 = a[i]
    vpextrq  $1, %xmm0, %r9        # r9 = a[i+1]
    vpextrq  $2, %xmm0, %r10       # r10 = a[i+2]
    vpextrq  $3, %xmm0, %r11       # r11 = a[i+3]
    
    # Compute block prefix sums
    add      %r8, %rcx             # running sum += a[i]
    mov      %rcx, (%rdx,%rax,8)   # out[i] = running_sum
    add      %r9, %rcx             # running sum += a[i+1]
    mov      %rcx, 8(%rdx,%rax,8)  # out[i+1] = running_sum
    add      %r10, %rcx            # running sum += a[i+2]
    mov      %rcx, 16(%rdx,%rax,8) # out[i+2] = running_sum
    add      %r11, %rcx            # running sum += a[i+3]
    mov      %rcx, 24(%rdx,%rax,8) # out[i+3] = running_sum
    
    add      $4, %rax              # i += 4
    sub      $4, %rdi              # n -= 4
    jmp      .Lvector_loop
    
.Lvector_done:
    # Handle remaining elements (< 4) with scalar loop
    test     %rdi, %rdi
    jz       .Ldone
    
.Lscalar_rem:
    mov      (%rsi,%rax,8), %r8
    add      %r8, %rcx
    mov      %rcx, (%rdx,%rax,8)
    inc      %rax
    dec      %rdi
    jnz      .Lscalar_rem
    jmp      .Ldone

.Lscalar:
    # Scalar loop for n < 8
    xor     %ecx, %ecx              # running sum
    xor     %eax, %eax              # i = 0
.Lscalar_loop:
    mov      (%rsi,%rax,8), %r8
    add      %r8, %rcx
    mov      %rcx, (%rdx,%rax,8)
    inc      %rax
    dec      %rdi
    jnz      .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
