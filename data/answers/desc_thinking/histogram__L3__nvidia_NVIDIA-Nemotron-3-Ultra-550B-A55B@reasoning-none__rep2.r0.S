.section .text
.global histogram
.type histogram, @function

histogram:
    # Arguments per System V AMD64 ABI:
    # rdi = n (long)
    # rsi = data (const long *)
    # rdx = nbins (long)
    # rcx = hist (long *)

    # Initialize hist[0..nbins-1] to 0 using AVX2 (256-bit) stores: 4 longs per instruction.
    mov     %rdx, %r8           # r8 = nbins
    xor     %r9, %r9            # r9 = index i
    vpxor   %ymm0, %ymm0, %ymm0 # ymm0 = 256-bit zero (four 64-bit zeros)

init_loop:
    cmp     %r8, %r9
    jae     init_done
    vmovdqu %ymm0, (%rcx,%r9,8) # store 4 zeros to hist[i..i+3]
    add     $4, %r9
    jmp     init_loop

init_done:
    # Vectorized histogram loop: process 4 elements per iteration using vpgatherdd (AVX2).
    # We'll load 4 indices from data, gather 4 counts from hist, increment, and scatter back.
    mov     %rdi, %r8           # r8 = n
    xor     %r9, %r9            # r9 = index i (element index in data)
    vpxor   %ymm1, %ymm1, %ymm1 # ymm1 = zero (for gathering)

vec_loop:
    cmp     %r8, %r9
    jae     vec_done

    # Load 4 indices from data[i..i+3] into ymm2 (as 32-bit ints, zero-extended to 64-bit)
    vmovdqu (%rsi,%r9,8), %ymm2 # load 4 longs (64-bit) from data
    # Convert to 32-bit indices for vpgatherdd (indices are 32-bit)
    vpmovq2dq %ymm2, %xmm3      # pack low 4 qwords to 4 dwords in xmm3
    vpmovzxdq %xmm3, %ymm3      # zero-extend 4 dwords to 4 qwords in ymm3 (indices)

    # Gather 4 counts from hist using indices in ymm3 (scale=8 for 64-bit elements)
    vpgatherdd %ymm1, (%rcx,%ymm3,8), %ymm4  # ymm4 = gathered counts (4 x 32-bit)
    # Convert gathered 32-bit counts to 64-bit for increment
    vpmovzxdq %xmm4, %ymm4      # ymm4 = 4 x 64-bit counts

    # Increment counts
    vpxor   %ymm5, %ymm5, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm4 # actually just vpaddq with 1? Need constant 1.
    # Better: create a vector of four 1's
    vmovd   $1, %xmm5
    vpbroadcastq %xmm5, %ymm5   # ymm5 = {1,1,1,1}
    vpaddq  %ymm5, %ymm4, %ymm4 # ymm4 = incremented counts

    # Scatter updated counts back to hist
    # vpscatterdd requires AVX-512, not available. Use scalar stores.
    # Extract 4 counts and store individually.
    vmovq   %xmm4, %rax         # low 64 bits
    mov     %rax, (%rcx,%r9,8)  # hist[i]
    vpextrq $1, %xmm4, %rax
    mov     %rax, 8(%rcx,%r9,8) # hist[i+1]
    vpextrq $2, %xmm4, %rax
    mov     %rax, 16(%rcx,%r9,8)
    vpextrq $3, %xmm4, %rax
    mov     %rax, 24(%rcx,%r9,8)

    add     $4, %r9
    jmp     vec_loop

vec_done:
    # Handle remaining elements (n % 4) with scalar loop
    mov     %rdi, %r8           # n
    sub     %r9, %r8            # r8 = remaining
    test    %r8, %r8
    jz      done

scalar_loop:
    mov     (%rsi,%r9,8), %rax  # load data[i]
    inc     (%rcx,%rax,8)       # hist[data[i]]++
    inc     %r9
    dec     %r8
    jnz     scalar_loop

done:
    vzeroupper
    ret

.size histogram, .-histogram
