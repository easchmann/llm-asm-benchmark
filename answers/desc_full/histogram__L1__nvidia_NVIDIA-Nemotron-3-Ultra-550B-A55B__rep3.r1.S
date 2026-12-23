.global histogram
.text
.align 16
histogram:
    # rdi = n (number of elements)
    # rsi = data (input array)
    # rdx = nbins (number of bins)
    # rcx = hist (output histogram array)

    # Zero the histogram array using AVX2 (32-byte stores = 4 x long)
    testq   %rdx, %rdx
    jz      .Lhist_loop_entry       # nbins == 0 (though spec says nbins >= 1)
    
    vxorps  %ymm0, %ymm0, %ymm0     # zero ymm0
    movq    %rcx, %r8               # r8 = hist pointer (base)
    movq    %rdx, %r9               # r9 = nbins (counter)
    shrq    $2, %r9                 # r9 = nbins / 4 (number of ymm stores)
    jz      .Lzero_remainder
    .p2align 4
.Lzero_vec:
    vmovdqu %ymm0, (%r8)            # unaligned store for safety
    addq    $32, %r8
    decq    %r9
    jnz     .Lzero_vec

.Lzero_remainder:
    andq    $3, %rdx                # rdx = nbins % 4
    jz      .Lhist_loop_entry
    .p2align 4
.Lzero_scalar:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     .Lzero_scalar

    # Main histogram loop: for each data[i], do hist[data[i]]++
.Lhist_loop_entry:
    testq   %rdi, %rdi
    jz      .Ldone
    movq    %rsi, %r8               # r8 = data pointer
    movq    %rcx, %r9               # r9 = hist pointer
    movq    %rdi, %r10              # r10 = n (loop counter)

    # Process 4 elements per iteration to reduce loop overhead
    shrq    $2, %r10
    jz      .Lhist_scalar
    .p2align 4
.Lhist_vec:
    # Load 4 indices from data
    movq    (%r8), %r11
    movq    8(%r8), %r12
    movq    16(%r8), %r13
    movq    24(%r8), %r14

    # Increment corresponding histogram bins
    incq    (%r9,%r11,8)
    incq    (%r9,%r12,8)
    incq    (%r9,%r13,8)
    incq    (%r9,%r14,8)

    addq    $32, %r8
    decq    %r10
    jnz     .Lhist_vec

    # Handle remaining 0-3 elements
    movq    %rdi, %r10
    andq    $3, %r10
    jz      .Ldone
    .p2align 4
.Lhist_scalar:
    movq    (%r8), %r11
    incq    (%r9,%r11,8)
    addq    $8, %r8
    decq    %r10
    jnz     .Lhist_scalar

.Ldone:
    ret
