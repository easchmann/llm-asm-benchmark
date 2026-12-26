    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # Arguments (System V AMD64):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # ---- Phase A: hist[b] = 0 for b in [0, nbins) ----
    xorq    %rax, %rax              # b = 0
    movq    %rdx, %r9
    andq    $-4, %r9                # r9 = nbins rounded down to a multiple of 4
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = all zeros
    jmp     .Lzero_vec_test
.Lzero_vec_loop:
    vmovdqu %ymm0, (%rcx,%rax,8)    # hist[b..b+3] = 0 (unaligned-safe)
    addq    $4, %rax
.Lzero_vec_test:
    cmpq    %r9, %rax
    jl      .Lzero_vec_loop
    vzeroupper                      # avoid SSE/AVX transition penalties
    jmp     .Lzero_tail_test
.Lzero_tail_loop:
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0 (remaining 0-3 elements)
    addq    $1, %rax
.Lzero_tail_test:
    cmpq    %rdx, %rax
    jl      .Lzero_tail_loop

    # ---- Phase B: hist[data[i]]++ for i in [0, n) ----
    xorq    %rax, %rax              # i = 0
    jmp     .Lcount_test
.Lcount_loop:
    movq    (%rsi,%rax,8), %r8      # r8 = data[i]
    incq    (%rcx,%r8,8)            # hist[data[i]]++
    addq    $1, %rax
.Lcount_test:
    cmpq    %rdi, %rax
    jl      .Lcount_loop

    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
