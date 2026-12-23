# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Zeroes hist[0..nbins-1], then for each element of data increments
# the corresponding bin.  Bin values are guaranteed to be in
# [0, nbins-1], so no bounds checks are needed.

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # r9 = one-past-the-end of data (data + n)
    leaq    (%rsi,%rdi,8), %r9

    # Save hist base pointer
    movq    %rcx, %r10

    # r8 = number of longs still to zero
    movq    %rdx, %r8

    # Zero a full 256-bit register for the vector zeroing loop
    vpxor   %xmm0, %xmm0, %xmm0

.Lzero_vec:
    cmpq    $4, %r8
    jb      .Lzero_tail
    vmovdqu %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r8
    jmp     .Lzero_vec

.Lzero_tail:
    testq   %r8, %r8
    jz      .Lzero_done
.Lzero_loop:
    movq    $0, (%rcx)
    addq    $8, %rcx
    decq    %r8
    jnz     .Lzero_loop
.Lzero_done:
    vzeroupper

    # restore hist base for the counting loop
    movq    %r10, %rcx

    # Handle n % 4 elements one at a time first, so that the main
    # loop can be unrolled 4x and always terminate on rsi == r9.
    movq    %rdi, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Lcount_main
.Lcount_tail:
    movq    (%rsi), %rdx        # value v = data[i]
    incq    (%rcx,%rdx,8)       # hist[v]++
    addq    $8, %rsi
    decq    %r8
    jnz     .Lcount_tail

.Lcount_main:
    cmpq    %r9, %rsi
    je      .Ldone
.Lcount_loop:
    movq    (%rsi), %rdx
    incq    (%rcx,%rdx,8)
    movq    8(%rsi), %rdx
    incq    (%rcx,%rdx,8)
    movq    16(%rsi), %rdx
    incq    (%rcx,%rdx,8)
    movq    24(%rsi), %rdx
    incq    (%rcx,%rdx,8)
    addq    $32, %rsi
    cmpq    %r9, %rsi
    jne     .Lcount_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
