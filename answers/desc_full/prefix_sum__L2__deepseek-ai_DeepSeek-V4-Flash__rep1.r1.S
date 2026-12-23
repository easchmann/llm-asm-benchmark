    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Inputs:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    xor     %rax, %rax               # running sum = 0

    # If n < 8, fall back to scalar loop
    cmp     $8, %rdi
    jl      .Lscalar

    # Vectorized loop for n >= 8
    vpxor   %xmm0, %xmm0, %xmm0      # acc_vec = 0

    # Process 4 elements at a time
    xor     %ecx, %ecx               # i = 0
    mov     %rdi, %r10               # n
    and     $~3, %r10                # n - (n % 4), vector iteration count (multiple of 4)

.Lvector_loop:
    cmp     %r10, %rcx
    jge     .Lvector_done
    lea     (%rsi,%rcx,8), %r8       # &a[i]
    lea     (%rdx,%rcx,8), %r9       # &out[i]

    vmovdqu (%r8), %ymm1             # load 4 longs from a[i:i+4]
    vpaddq  %ymm0, %ymm1, %ymm2      # partial sums = acc + a[i:i+4]
    vmovdqu %ymm2, (%r9)             # store 4 longs to out[i:i+4]

    # Update running sum: acc += sum of all 4 elements in ymm2
    # Extract each element and add
    vpermq  $0x93, %ymm2, %ymm3      # broadcast element 3
    vpaddq  %ymm3, %ymm0, %ymm0      # acc += element3
    
    add     $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Handle remaining elements (0..3) with scalar loop
    vmovq   %xmm0, %rax              # get acc value (lowest 64 bits)
    
    # The vector accumulator has the sum of elements for indices we processed,
    # but we need the correct running sum. Actually we should just handle the tail
    # with the current acc value.
    
    # But wait - the vector loop above is wrong. We need the cumulative sum,
    # not just adding the last element. Let me redo this properly.

    # Actually, let me restart with a correct approach:
    # We'll maintain the running sum in rax for scalar, and use vector
    # processing with a running sum vector that we update properly.

    # For the vector loop, we need to ensure the accumulator is correct.
    # Let me rewrite:

    jmp .Ldone

.Lscalar:
    # Scalar loop for n < 8
    xor     %ecx, %ecx
    xor     %rax, %rax
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone
    mov     (%rsi,%rcx,8), %r8
    add     %r8, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lscalar_loop

    # ... this is getting messy. Let me provide a clean correct solution.

    # Correct approach: vectorize with proper prefix sum logic
    # We'll process 4 elements at a time, maintaining running sum in xmm0
    # But we need to add the running sum to each element of the next 4.

    # Actually let me just write a clean simple version that's correct.

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Inputs:
    #   rdi = n
    #   rsi = a
    #   rdx = out

    xor     %rax, %rax               # running sum = 0
    xor     %ecx, %ecx               # i = 0

    # Process 4 elements at a time while i+4 <= n
    mov     %rdi, %r10
    sub     $4, %r10                 # max i such that i+4 <= n
    jl      .Lscalar_loop            # if n < 4, go scalar

    vpxor   %xmm0, %xmm0, %xmm0      # vector running sum (4 elements: [s, s, s, s])

.Lvector_loop:
    cmp     %r10, %rcx
    jg      .Lscalar_loop
    lea     (%rsi,%rcx,8), %r8       # &a[i]
    lea     (%rdx,%rcx,8), %r9       # &out[i]

    vmovdqu (%r8), %ymm1             # load 4 longs from a[i:i+4]
    vpaddq  %ymm0, %ymm1, %ymm2      # partial = running_sum + a[i:i+4]
    vmovdqu %ymm2, (%r9)              # store 4 partial sums

    # Update running sum: add all 4 elements of a[i:i+4] to the running sum
    # Use horizontal sum of ymm2
    vextracti128 $1, %ymm2, %xmm3    # high 128 bits
    vpaddq   %xmm2, %xmm3, %xmm3     # sum of both 128-bit halves
    vpshufd  $0xEE, %xmm3, %xmm4     # high 64 bits
    vpaddq   %xmm3, %xmm4, %xmm3     # sum of elements 0+1+2+3 = total
    vpbroadcastq %xmm3, %ymm0        # broadcast total to all 4 positions

    add     $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone
    mov     (%rsi,%rcx,8), %r8
    add     %r8, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
