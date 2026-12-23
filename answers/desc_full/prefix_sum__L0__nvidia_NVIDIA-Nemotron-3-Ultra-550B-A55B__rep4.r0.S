.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = a (const long *)
    # rdx = out (long *)

    testq   %rdi, %rdi          # if n == 0 return (though n >= 1 per spec)
    jz      .Lreturn

    xorq    %rax, %rax          # i = 0 (element index)
    xorq    %rcx, %rcx          # s = 0 (running sum)
    movq    %rdi, %r8           # r8 = n
    andq    $-4, %r8            # r8 = n & ~3 (largest multiple of 4 <= n)
    jz      .Lscalar            # if n < 4, skip vector loop

.Lvector_loop:
    # Load 4 elements (256 bits) from a
    vmovdqu (%rsi, %rax, 8), %ymm0

    # Inclusive prefix sum within the vector (4 x int64)
    # Step 1: add element i and i-1 (distance 1)
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Step 2: add element i and i-2 (distance 2)
    vpslldq $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Broadcast running sum 's' (in rcx) to all 4 lanes
    vpbroadcastq %rcx, %ymm1

    # Add running sum to the vector prefix sums
    vpaddq  %ymm1, %ymm0, %ymm0

    # Store 4 results to out
    vmovdqu %ymm0, (%rdx, %rax, 8)

    # Update running sum 's' with the last element of this chunk (index 3)
    # Address: out + (rax + 3) * 8 = out + rax*8 + 24
    movq    24(%rdx, %rax, 8), %rcx

    # Advance index by 4
    addq    $4, %rax
    cmpq    %r8, %rax
    jne     .Lvector_loop

.Lscalar:
    # Handle remaining 1, 2, or 3 elements
    # rdi = original n, rax = processed count
    subq    %rax, %rdi          # rdi = remaining count
    jz      .Lreturn

.Lscalar_loop:
    movq    (%rsi, %rax, 8), %r8  # load a[i]
    addq    %r8, %rcx             # s += a[i]
    movq    %rcx, (%rdx, %rax, 8) # out[i] = s
    incq    %rax
    decq    %rdi
    jne     .Lscalar_loop

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
