# prefix_sum - compute prefix sums of an array of longs
# void prefix_sum(long n, const long *a, long *out)
#   a and out are non-overlapping, n >= 1.
# Uses AVX2 for vectorized processing of 4 longs per iteration.

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V: rdi = n, rsi = a, rdx = out
    xorl    %r8d, %r8d          # total = 0
    movq    %rdi, %r9           # r9 = n (loop counter)
    movq    %rsi, %r10          # r10 = a pointer
    movq    %rdx, %r11          # r11 = out pointer

    # If n < 4, skip vectorized loop
    cmpq    $4, %r9
    jl      .Ltail

    # Main loop: process 4 longs per iteration
.Lloop4:
    # Load 4 longs from a (unaligned)
    vmovdqu (%r10), %ymm0       # ymm0 = [a0,a1,a2,a3]

    # Split into low and high 128-bit halves
    vextracti128 $0, %ymm0, %xmm1   # xmm1 = [a0,a1]
    vextracti128 $1, %ymm0, %xmm2   # xmm2 = [a2,a3]

    # Prefix sum for low half: p0 = [a0, a0+a1]
    vpslldq   $8, %xmm1, %xmm3       # xmm3 = [0, a0]
    vpaddq    %xmm1, %xmm3, %xmm1    # xmm1 = [a0, a0+a1]

    # Prefix sum for high half: p1 = [a2, a2+a3]
    vpslldq   $8, %xmm2, %xmm4       # xmm4 = [0, a2]
    vpaddq    %xmm2, %xmm4, %xmm2    # xmm2 = [a2, a2+a3]

    # Broadcast sum of low half to high half
    vpextrq   $1, %xmm1, %rax        # rax = a0+a1
    vmovq     %rax, %xmm5
    vpunpcklqdq %xmm5, %xmm5, %xmm5 # xmm5 = [a0+a1, a0+a1]
    vpaddq    %xmm2, %xmm5, %xmm2    # xmm2 = [a0+a1+a2, a0+a1+a2+a3]

    # Combine into 256-bit prefix vector
    vpxor     %ymm6, %ymm6, %ymm6    # clear ymm6
    vinserti128 $0, %xmm1, %ymm6, %ymm6   # low half = p0
    vinserti128 $1, %xmm2, %ymm6, %ymm6   # high half = p1_final

    # Add running total to all elements
    vpbroadcastq %r8, %ymm7          # broadcast total
    vpaddq    %ymm6, %ymm7, %ymm6    # prefix sums for this chunk

    # Store 4 results
    vmovdqu   %ymm6, (%r11)

    # Update total to last element of chunk
    vextracti128 $1, %ymm6, %xmm0
    vpextrq   $1, %xmm0, %r8

    # Advance pointers and decrement counter
    addq      $32, %r10              # 4 longs = 32 bytes
    addq      $32, %r11
    subq      $4, %r9
    cmpq      $4, %r9
    jge       .Lloop4

    # Handle remaining elements (0 <= n < 4)
.Ltail:
    testq     %r9, %r9
    jle       .Ldone

.Lloop1:
    movq      (%r10), %rax
    addq      %r8, %rax              # total + a[i]
    movq      %rax, (%r11)           # out[i] = result
    movq      %rax, %r8              # update total
    addq      $8, %r10
    addq      $8, %r11
    decq      %r9
    jg        .Lloop1

.Ldone:
    vzeroupper                       # clear upper YMM state
    ret

    .size prefix_sum, .-prefix_sum
