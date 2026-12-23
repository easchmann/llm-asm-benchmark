.text
.globl axpy
.type axpy, @function
axpy:
    # Function arguments (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Check if n <= 0 (though problem states n >= 1, good practice)
    testq   %rdi, %rdi
    jle     .Lreturn

    # Broadcast scalar 'a' to all lanes of a YMM register (AVX)
    # xmm0 holds 'a'. vbroadcastsd duplicates it to 4 lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0

    # Main vectorized loop: process 4 doubles (256 bits) per iteration
    # Use rcx as index/counter, initialized to 0
    xorq    %rcx, %rcx
    cmpq    $4, %rdi
    jl      .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles from x (unaligned, since no alignment guarantee)
    vmovupd (%rsi,%rcx,8), %ymm1
    # Load 4 doubles from y
    vmovupd (%rdx,%rcx,8), %ymm2
    # Multiply x * a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Add y
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rdx,%rcx,8)

    # Increment index by 4
    addq    $4, %rcx
    # Compare index with n
    cmpq    %rdi, %rcx
    jl      .Lvector_loop

    # Check for remaining elements (n % 4 != 0)
    cmpq    %rdi, %rcx
    je      .Lreturn

.Lscalar_loop:
    # Process remaining 1-3 elements using scalar SSE2 instructions
    # Load x[i] -> xmm1 (low 64 bits)
    vmovsd  (%rsi,%rcx,8), %xmm1
    # Load y[i] -> xmm2
    vmovsd  (%rdx,%rcx,8), %xmm2
    # Multiply xmm1 * xmm0 (xmm0 still holds 'a' in low 64 bits from broadcast)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Add y[i]
    vaddsd  %xmm2, %xmm1, %xmm1
    # Store result
    vmovsd  %xmm1, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Lreturn:
    # Clean up upper YMM state (good practice for AVX/SSE transition, though not strictly required here)
    vzeroupper
    ret

.size axpy, .-axpy
