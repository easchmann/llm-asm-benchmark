    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = out
    
    # Save registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    
    # Initialize sum = 0
    xorl    %eax, %eax              # eax = 0 (accumulator for scalar part)
    vpxor   %ymm0, %ymm0, %ymm0     # ymm0 = 0 (carry sum broadcast)
    
    # Check if n is large enough to use SIMD (process 4 at a time)
    cmpq    $4, %rdi
    jl      .Lscalar_only           # if n < 4, just use scalar
    
    # Process 4 elements at a time with AVX2
    movq    %rdi, %r8               # r8 = n (remaining)
    xorl    %r9d, %r9d              # r9 = index = 0
    
.Lvector_loop:
    cmpq    $4, %r8
    jl      .Lvector_tail           # if remaining < 4, go to tail
    
    # Load 4 elements: a[index], a[index+1], a[index+2], a[index+3]
    vmovupd (%rsi,%r9,8), %ymm1     # ymm1 = [a0,a1,a2,a3]
    
    # Compute prefix sums within the vector:
    # out[0] = s + a0
    # out[1] = s + a0 + a1
    # out[2] = s + a0 + a1 + a2
    # out[3] = s + a0 + a1 + a2 + a3
    
    vpermq  $0x00, %ymm1, %ymm2     # broadcast a0
    vpaddq  %ymm0, %ymm2, %ymm2     # s+a0
    vmovupd %ymm2, (%rdx,%r9,8)     # out[0] = s+a0
    
    vpermq  $0x55, %ymm1, %ymm3     # broadcast a1
    vpaddq  %ymm2, %ymm3, %ymm3     # s+a0+a1
    vmovupd %ymm3, 8(%rdx,%r9,8)    # out[1] = s+a0+a1
    
    vpermq  $0xAA, %ymm1, %ymm4     # broadcast a2
    vpaddq  %ymm3, %ymm4, %ymm4     # s+a0+a1+a2
    vmovupd %ymm4, 16(%rdx,%r9,8)   # out[2] = s+a0+a1+a2
    
    vpermq  $0xFF, %ymm1, %ymm5     # broadcast a3
    vpaddq  %ymm4, %ymm5, %ymm5     # s+a0+a1+a2+a3
    vmovupd %ymm5, 24(%rdx,%r9,8)   # out[3] = s+a0+a1+a2+a3
    
    # Extract the last sum (s+a0+a1+a2+a3) to accumulate for next iteration
    vextracti128 $1, %ymm5, %xmm6
    vmovq   %xmm6, %rax             # rax = s + a0+a1+a2+a3
    
    # Update carry sum for next 4 elements
    vmovq   %xmm6, %xmm7
    vpermq  $0x00, %ymm7, %ymm0     # ymm0 = [s', s', s', s']
    
    # Advance pointers
    addq    $4, %r9                 # index += 4
    subq    $4, %r8                 # remaining -= 4
    jmp     .Lvector_loop

.Lvector_tail:
    # Handle remaining elements with scalar loop (if any)
    testq   %r8, %r8
    jle     .Ldone
    
    # If there are remaining elements, compute scalar
    leaq    (%rsi,%r9,8), %rsi      # rsi = a + index*8
    leaq    (%rdx,%r9,8), %rdx      # rdx = out + index*8
    movq    %r8, %rdi               # rdi = remaining count
    jmp     .Lscalar_only

.Lscalar_only:
    # Process remaining elements scalar
    testq   %rdi, %rdi
    jle     .Ldone
    
.Lscalar_loop:
    movq    (%rsi), %r10
    addq    %rax, %r10
    movq    %r10, (%rdx)
    movq    %r10, %rax              # update sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    # Restore registers and return
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size prefix_sum, .-prefix_sum
