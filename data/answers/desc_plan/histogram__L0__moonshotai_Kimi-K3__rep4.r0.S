    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
histogram:
    # ---- Phase A: zero hist[0..nbins-1] with 256-bit stores + exact tail ----
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = 0 (VEX form zeroes the upper bits)
    xorl    %r8d, %r8d              # r8 = byte offset into hist = 0
    movq    %rdx, %r9
    shrq    $2, %r9                 # r9 = number of full 32-byte blocks (4 longs)
    je      .Lzero_tail             # nbins < 4: go straight to the tail
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%r8)       # store 4 zeroed longs
    addq    $32, %r8
    subq    $1, %r9
    jne     .Lzero_vec
.Lzero_tail:
    testl   $2, %edx                # nbins & 2 -> one 16-byte store
    je      .Lskip16
    vmovdqu %xmm0, (%rcx,%r8)
    addq    $16, %r8
.Lskip16:
    testl   $1, %edx                # nbins & 1 -> one 8-byte store
    je      .Lskip8
    movq    $0, (%rcx,%r8)
.Lskip8:
    vzeroupper                      # no AVX state left live for caller/scalar loop

    # ---- Phase B: hist[data[i]]++ for i in [0,n), 4x unrolled + remainder ----
    movq    %rdi, %r9
    andq    $-4, %r9                # r9 = n rounded down to a multiple of 4
    xorl    %r8d, %r8d              # r8 = element index i = 0
    testq   %r9, %r9
    je      .Lrem_check             # n < 4: main loop must not execute
.Lcount4:
    movq    0(%rsi,%r8,8), %rax     # bin = data[i+0]
    addq    $1, (%rcx,%rax,8)       # hist[bin]++
    movq    8(%rsi,%r8,8), %rax     # bin = data[i+1]
    addq    $1, (%rcx,%rax,8)
    movq    16(%rsi,%r8,8), %rax    # bin = data[i+2]
    addq    $1, (%rcx,%rax,8)
    movq    24(%rsi,%r8,8), %rax    # bin = data[i+3]
    addq    $1, (%rcx,%rax,8)
    addq    $4, %r8
    cmpq    %r9, %r8
    jne     .Lcount4
.Lrem_check:
    cmpq    %rdi, %r8               # any leftover elements (n & 3)?
    jae     .Ldone
.Lrem_loop:
    movq    (%rsi,%r8,8), %rax
    addq    $1, (%rcx,%rax,8)
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrem_loop
.Ldone:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
