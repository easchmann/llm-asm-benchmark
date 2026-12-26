.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = a (const long *)
    # rdx = out (long *)

    # Early exit if n <= 0 (spec says n >= 1, but safe)
    testq   %rdi, %rdi
    jle     .Lreturn

    # Zero vector constant
    vpxor   %ymm15, %ymm15, %ymm15

    # Running sum in rax (scalar)
    xorq    %rax, %rax

    # Remaining count in rcx
    movq    %rdi, %rcx

.Lvector_loop:
    # Process 4 elements per iteration (AVX2, 256-bit = 4 x 64-bit)
    cmpq    $4, %rcx
    jl      .Lscalar_loop

    # Load 4 elements from a (unaligned)
    vmovdqu (%rsi), %ymm0

    # Inclusive scan of 4 elements (Hillis-Steele)
    # Step 1: stride 1
    vpalignr $8, %ymm0, %ymm15, %ymm1    # ymm1 = [0, a0, a1, a2]
    vpaddq   %ymm1, %ymm0, %ymm0         # ymm0 = [a0, a0+a1, a1+a2, a2+a3]

    # Step 2: stride 2
    vpalignr $16, %ymm0, %ymm15, %ymm1   # ymm1 = [0, 0, a0, a0+a1]
    vpaddq   %ymm1, %ymm0, %ymm0         # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum (broadcast rax to all 4 lanes)
    vpbroadcastq %rax, %ymm1
    vpaddq   %ymm1, %ymm0, %ymm0

    # Store 4 results to out (unaligned)
    vmovdqu %ymm0, (%rdx)

    # Update running sum to last element (index 3)
    vextracti128 $1, %ymm0, %xmm1        # xmm1 = [elem2, elem3]
    vpextrq      $1, %xmm1, %rax         # rax = elem3

    # Advance pointers and counter
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    # Handle remaining 1-3 elements
    testq   %rcx, %rcx
    jz      .Lreturn

.Lscalar_iter:
    movq    (%rsi), %r8      # load a[i]
    addq    %r8, %rax        # sum += a[i]
    movq    %rax, (%rdx)     # out[i] = sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_iter

.Lreturn:
    # Clean up AVX state for caller
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
