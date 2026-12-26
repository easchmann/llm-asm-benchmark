    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V AMD64):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # ---- Zero out hist[0 .. nbins-1] ----
    movq    %rcx, %r8      # r8 = pointer into hist
    movq    %rdx, %r9      # r9 = remaining count (nbins >= 1 guaranteed)
.Lzero_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzero_loop

    # ---- Count occurrences ----
    movq    %rsi, %r8      # r8 = pointer into data
    movq    %rdi, %r9      # r9 = remaining count
    testq   %r9, %r9
    jz      .Ldone
.Lcount_loop:
    movq    (%r8), %rax        # rax = data[i]
    leaq    (%rcx,%rax,8), %r10 # r10 = &hist[data[i]]
    incq    (%r10)
    addq    $8, %r8
    decq    %r9
    jnz     .Lcount_loop
.Ldone:
    ret

    .size histogram, .-histogram
