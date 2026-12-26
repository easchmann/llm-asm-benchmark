    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    # ---- zero hist[0..nbins-1] ----
    xorl        %eax, %eax
    movq        %rdx, %r8               # r8 = remaining bins
    movq        %rcx, %r9               # r9 = cursor into hist

    cmpq        $4, %r8
    jb          .Lzero_tail

    pxor        %xmm0, %xmm0
.Lzero_loop:                            # 4 longs (32 bytes) per iteration
    movups      %xmm0, 0(%r9)
    movups      %xmm0, 16(%r9)
    addq        $32, %r9
    subq        $4, %r8
    cmpq        $4, %r8
    jae         .Lzero_loop

.Lzero_tail:
    testq       %r8, %r8
    je          .Lzero_done
.Lzero_tail_loop:
    movq        $0, (%r9)
    addq        $8, %r9
    decq        %r8
    jne         .Lzero_tail_loop
.Lzero_done:

    # ---- accumulate ----
    # rdi = n (>= 1 guaranteed), rsi = data, rcx = hist
    # Unroll by 4: load four indices first, then do the four
    # read-modify-writes. Loading all indices up front lets the
    # address computations overlap with the (serialized on conflict)
    # increments.

    movq        %rdi, %r8               # r8 = i counter
    cmpq        $4, %r8
    jb          .Lacc_tail

.Lacc_loop:
    movq        0(%rsi), %rax
    movq        8(%rsi), %r9
    movq        16(%rsi), %r10
    movq        24(%rsi), %r11

    incq        (%rcx,%rax,8)
    incq        (%rcx,%r9,8)
    incq        (%rcx,%r10,8)
    incq        (%rcx,%r11,8)

    addq        $32, %rsi
    subq        $4, %r8
    cmpq        $4, %r8
    jae         .Lacc_loop

.Lacc_tail:
    testq       %r8, %r8
    je          .Lacc_done
.Lacc_tail_loop:
    movq        (%rsi), %rax
    addq        $8, %rsi
    incq        (%rcx,%rax,8)
    decq        %r8
    jne         .Lacc_tail_loop

.Lacc_done:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
