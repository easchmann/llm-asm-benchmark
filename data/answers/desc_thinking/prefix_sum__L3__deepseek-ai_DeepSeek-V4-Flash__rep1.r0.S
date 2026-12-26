    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    # Load n and pointers
    movq    %rdi, %rcx          # rcx = n (count)
    movq    %rsi, %r8           # r8  = a
    movq    %rdx, %r9           # r9  = out

    # Handle n == 0? (not required but safe)
    testq   %rcx, %rcx
    jz      .Ldone

    # If n is small (<=4), handle scalar
    cmpq    $4, %rcx
    jle     .Lscalar

    # Vectorized loop for full 4-element chunks
    xorl    %eax, %eax          # carry = 0 (running sum)
    movq    %rcx, %r10
    shrq    $2, %r10            # number of 4-element chunks
    testq   %r10, %r10
    jz      .Lhandle_remainder

    # Process chunks of 4
    xorl    %r11d, %r11d        # chunk index
.Lvector_loop:
    vmovdqu (%r8,%r11,8), %ymm0 # load 4 longs from a
    vpsllq  $3, %ymm0, %ymm0    # multiply by 8 (shift left 3) – actually intact via scale
    # Wait, we need to work on longs directly; above shift not needed, keep raw
    # Re-load raw
    vmovdqu (%r8,%r11,8), %ymm0
    vmovdqa %ymm0, %ymm1
    vpalignr $8, %ymm1, %ymm1, %ymm2  # get element 1..3,0 (rotate right 1)
    vpaddq  %ymm1, %ymm2, %ymm2      # [a0+a1, a1+a2, a2+a3, a3+a0]
    vpalignr $8, %ymm2, %ymm2, %ymm3  # rotate another
    vpaddq  %ymm2, %ymm3, %ymm3      # [a0+a1+a2, a1+a2+a3, a2+a3+a0, a3+a0+a1]
    vpalignr $8, %ymm3, %ymm3, %ymm4  # rotate
    vpaddq  %ymm3, %ymm4, %ymm4      # [a0+a1+a2+a3, a1+a2+a3+a0, a2+a3+a0+a1, a3+a0+a1+a2]
    # Now we have in ymm4: [sum_all, sum_all (shifted), sum_all (shifted), sum_all (shifted)]
    # But we need cumulative: 
    # We'll rebuild using scalar carry: simpler approach below.
    # Use a simpler method: horizontal add manually per element.

    # Correct simple approach:
    vmovdqu (%r8,%r11,8), %ymm0
    vmovdqa %ymm0, %ymm1
    vpslldq $8, %ymm1, %ymm1    # shift left 1 element (zero fill)
    vpaddq  %ymm0, %ymm1, %ymm1 # [a0, a0+a1, a1+a2, a2+a3]
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm2 # [a0, a0+a1, a0+a1+a2, a1+a2+a3]
    vpslldq $8, %ymm2, %ymm3
    vpaddq  %ymm2, %ymm3, %ymm3 # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    # Now add carry
    vmovq   %rax, %xmm4
    vpbroadcastq %xmm4, %ymm4
    vpaddq  %ymm3, %ymm4, %ymm3
    # Store
    vmovdqu %ymm3, (%r9,%r11,8)
    # Update carry: last element of result
    vextracti128 $1, %ymm3, %xmm5
    vmovq   %xmm5, %rax
    # Increment index
    addq    $4, %r11
    decq    %r10
    jnz     .Lvector_loop

.Lhandle_remainder:
    # Handle remaining elements (0..3)
    movq    %rcx, %r10
    andq    $3, %r10            # remaining count
    testq   %r10, %r10
    jz      .Ldone

.Lscalar_loop:
    movq    (%r8,%r11,8), %rdx
    addq    %rdx, %rax          # carry += a[i]
    movq    %rax, (%r9,%r11,8)  # out[i] = carry
    incq    %r11
    decq    %r10
    jnz     .Lscalar_loop
    jmp     .Ldone

.Lscalar:
    # Scalar path for n <= 4 (no vectorization)
    xorl    %eax, %eax
    xorl    %r11d, %r11d
.Lscalar_small:
    movq    (%r8,%r11,8), %rdx
    addq    %rdx, %rax
    movq    %rax, (%r9,%r11,8)
    incq    %r11
    cmpq    %rcx, %r11
    jl      .Lscalar_small

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
