    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax          # s = 0
    movq    %rdi, %rcx          # i = n (count down)

    # Handle scalar prefix (until we have at least 4 elements for AVX2)
    cmpq    $4, %rcx
    jl      .Lscalar_loop

    # Vectorized loop using AVX2 (4 x 64-bit lanes)
    leaq    (%rsi), %r8         # pointer to a
    leaq    (%rdx), %r9         # pointer to out

.Lvector_loop:
    cmpq    $4, %rcx
    jl      .Lvector_done

    # Load 4 elements from a
    vmovdqu (%r8), %ymm2

    # Extract individual 64-bit values using vmovq/vpextrq with correct operand sizes
    vmovq   %xmm2, %r10         # a0 (low 64 bits)
    vpextrq $1, %xmm2, %r11     # a1 (bits 64-127)
    vextracti128 $1, %ymm2, %xmm3 # upper 128 bits (a2, a3)
    vmovq   %xmm3, %r12         # a2
    vpextrq $1, %xmm3, %r13     # a3

    # compute prefix
    addq    %r10, %rax          # s += a0
    movq    %rax, (%r9)         # out[i] = s
    addq    %r11, %rax
    movq    %rax, 8(%r9)
    addq    %r12, %rax
    movq    %rax, 16(%r9)
    addq    %r13, %rax
    movq    %rax, 24(%r9)

    subq    $4, %rcx
    addq    $32, %r8
    addq    $32, %r9
    jmp     .Lvector_loop

.Lvector_done:

    # If remaining count is 0, we're done
    testq   %rcx, %rcx
    jz      .Ldone

    # Otherwise, we need to reset rsi, rdx to point to the correct position
    # because r8, r9 have advanced. Compute original pointers:
    # Original rsi = original r8 = current r8 - (n - rcx)*8
    # Original rdx = current r9 - (n - rcx)*8
    # But easier: use current r8, r9 directly for remaining elements
    movq    %r8, %rsi
    movq    %r9, %rdx

.Lscalar_loop:
    testq   %rcx, %rcx
    jle     .Ldone
    movq    (%rsi), %r10
    addq    %r10, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
