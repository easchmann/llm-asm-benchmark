.section .text
.globl histogram
.type histogram, @function

histogram:
    # Parameters:
    #   rdi = n (number of elements)
    #   rsi = data (pointer to input array)
    #   rdx = nbins (number of bins)
    #   rcx = hist (pointer to output histogram array)

    # Zero-initialize hist array using AVX2 (256-bit stores, 4 longs per iteration)
    mov     %rdx, %r8            # r8 = nbins (counter)
    mov     %rcx, %r9            # r9 = hist pointer (will be advanced)
    vxorps  %ymm0, %ymm0, %ymm0  # zero ymm0

.Lzero_vector:
    cmp     $4, %r8
    jl      .Lzero_scalar
    vmovdqu %ymm0, (%r9)         # store 4 zeros (32 bytes)
    add     $32, %r9
    sub     $4, %r8
    jmp     .Lzero_vector

.Lzero_scalar:
    test    %r8, %r8
    jz      .Lhist_loop
    movq    $0, (%r9)
    dec     %r8
    jz      .Lhist_loop
    add     $8, %r9
    movq    $0, (%r9)
    dec     %r8
    jz      .Lhist_loop
    add     $8, %r9
    movq    $0, (%r9)
    # r8 becomes 0

.Lhist_loop:
    # Main histogram loop, unrolled by 4
    # rdi = n (remaining count), rsi = data pointer, rcx = hist base
    cmp     $4, %rdi
    jl      .Lhist_tail

    # Process 4 elements
    mov     (%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    mov     8(%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    mov     16(%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    mov     24(%rsi), %rax
    addq    $1, (%rcx, %rax, 8)

    add     $32, %rsi            # advance data pointer by 4*8 = 32 bytes
    sub     $4, %rdi
    jmp     .Lhist_loop

.Lhist_tail:
    # Process remaining 0-3 elements
    test    %rdi, %rdi
    jz      .Ldone
    mov     (%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    add     $8, %rsi
    dec     %rdi
    jmp     .Lhist_tail

.Ldone:
    vzeroupper                   # clear upper halves of YMM registers to avoid SSE penalty
    ret

.size histogram, .-histogram
