    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax          # s = 0
    movq    %rdi, %rcx          # i = n (count down)

    # If n < 4, skip vectorized loop entirely
    cmpq    $4, %rcx
    jl      .Lscalar_loop

    # Vectorized loop using AVX2 (4 x 64-bit lanes)
    # We use r8 (pointer to a), r9 (pointer to out), r10-r11 as scratch
    movq    %rsi, %r8
    movq    %rdx, %r9

.Lvector_loop:
    cmpq    $4, %rcx
    jl      .Lvector_done

    # Load 4 elements from a
    vmovdqu (%r8), %ymm2

    # Extract individual 64-bit values
    vmovq   %xmm2, %r10         # a0 (low 64 bits)
    vpextrq $1, %xmm2, %r11     # a1 (bits 64-127)
    vextracti128 $1, %ymm2, %xmm3 # upper 128 bits (a2, a3)
    vmovq   %xmm3, %rsi         # a2 (reuse rsi as scratch, will restore later)
    vpextrq $1, %xmm3, %rdi     # a3 (reuse rdi as scratch)

    # compute prefix
    addq    %r10, %rax          # s += a0
    movq    %rax, (%r9)         # out[0] = s
    addq    %r11, %rax          # s += a1
    movq    %rax, 8(%r9)        # out[1] = s
    addq    %rsi, %rax          # s += a2
    movq    %rax, 16(%r9)       # out[2] = s
    addq    %rdi, %rax          # s += a3
    movq    %rax, 24(%r9)       # out[3] = s

    subq    $4, %rcx
    addq    $32, %r8
    addq    $32, %r9
    jmp     .Lvector_loop

.Lvector_done:
    # If remaining count is 0, done
    testq   %rcx, %rcx
    jz      .Ldone

    # Set up pointers for remaining scalar elements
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
