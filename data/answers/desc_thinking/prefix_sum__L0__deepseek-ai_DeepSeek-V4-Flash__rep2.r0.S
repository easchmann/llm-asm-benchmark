    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    # Initialize sum = 0
    xorl    %eax, %eax          # scalar accumulator (low 64 bits)
    
    # Check if n is large enough to use SIMD
    cmpq    $8, %rdi
    jl      .Lscalar_loop       # if n < 8, just use scalar

    # We'll process 4 elements at a time with AVX2
    movq    %rdi, %r8           # save n
    movq    %rdi, %r9           # remaining count
    
    # Vector accumulator for 4-way parallel prefix
    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = [0,0,0,0]
    
    # Process main blocks of 4
.Lvector_loop:
    cmpq    $4, %r9
    jl      .Lvector_done
    
    # Load 4 elements
    vmovupd (%rsi), %ymm1       # ymm1 = [a[i], a[i+1], a[i+2], a[i+3]]
    
    # Compute prefix sums within the vector
    # First, horizontal add for the prefix
    vpermq  $0x00, %ymm1, %ymm2 # broadcast element 0
    vpaddq   %ymm2, %ymm0, %ymm2 # add previous sum
    vpermq  $0x55, %ymm1, %ymm3 # broadcast element 1
    vpaddq   %ymm2, %ymm3, %ymm3 # element0+prev+element1
    vpermq  $0xAA, %ymm1, %ymm4 # broadcast element 2
    vpaddq   %ymm3, %ymm4, %ymm4 # element0+prev+element1+element2
    vpermq  $0xFF, %ymm1, %ymm5 # broadcast element 3
    vpaddq   %ymm4, %ymm5, %ymm5 # element0+prev+...+element3
    
    # Now we have partial sums in ymm2, ymm3, ymm4, ymm5
    # We need to combine them properly
    # Actually simpler: process scalar prefix across vector lanes
    
    # This is getting complex, let's do a simpler approach:
    # Just compute the running sum and store 4 at a time
    
    xorl    %eax, %eax           # sum = 0
    vpxor   %ymm0, %ymm0, %ymm0  # ymm0 = [0,0,0,0]
    
.align 16
.Lvector_loop2:
    cmpq    $4, %r9
    jl      .Lvector_done
    
    # Load 4 elements
    vmovupd (%rsi), %ymm1
    
    # Add previous sum to first element
    vpaddq   %ymm0, %ymm1, %ymm2   # [s, a1+s, a2+s, a3+s]
    
    # Build prefix within vector
    vpermq  $0x00, %ymm1, %ymm3     # broadcast a0
    vpaddq   %ymm0, %ymm3, %ymm3    # s + a0
    vpermq  $0x55, %ymm1, %ymm4     # broadcast a1
    vpaddq   %ymm3, %ymm4, %ymm4    # s+a0+a1
    vpermq  $0xAA, %ymm1, %ymm5     # broadcast a2
    vpaddq   %ymm4, %ymm5, %ymm5    # s+a0+a1+a2
    vpermq  $0xFF, %ymm1, %ymm6     # broadcast a3
    vpaddq   %ymm5, %ymm6, %ymm6    # s+a0+a1+a2+a3
    
    # Now we have:
    # ymm2 = [s, a0+s, a1+s, a2+s]   (not correct)
    # Actually we want:
    # result[0] = s + a0
    # result[1] = s + a0 + a1
    # result[2] = s + a0 + a1 + a2
    # result[3] = s + a0 + a1 + a2 + a3
    
    # Let's do it properly:
    vmovupd (%rsi), %ymm1           # a0,a1,a2,a3
    
    # Compute prefix sum vector
    vpsllq   $1, %ymm1, %ymm2       # shift left? No, that's not useful.
    
    # Use a different approach: accumulate scalar
    movq    %rax, %r10              # running sum
    movq    (%rsi), %r11
    addq    %r10, %r11
    movq    %r11, (%rdx)
    movq    %r11, %r10
    movq    8(%rsi), %r11
    addq    %r10, %r11
    movq    %r11, 8(%rdx)
    movq    %r11, %r10
    movq    16(%rsi), %r11
    addq    %r10, %r11
    movq    %r11, 16(%rdx)
    movq    %r11, %r10
    movq    24(%rsi), %r11
    addq    %r10, %r11
    movq    %r11, 24(%rdx)
    movq    %r11, %r10
    
    movq    %r10, %rax              # update sum
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r9
    jmp     .Lvector_loop2
    
.Lvector_done:
    # Process remaining elements
    movq    %rax, %r10              # current sum
    movq    %r9, %rcx               # remaining count
    testq   %rcx, %rcx
    jz      .Ldone
    
.Lscalar_loop:
    movq    (%rsi), %r11
    addq    %r11, %r10
    movq    %r10, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop
    
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
