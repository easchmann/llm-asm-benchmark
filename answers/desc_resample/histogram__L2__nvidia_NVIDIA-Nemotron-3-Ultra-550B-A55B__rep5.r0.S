.text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero the histogram array (hist) using AVX2 vector stores
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rdx, %r10                   # r10 = nbins
    xor     %r8, %r8                     # r8 = bin index
    cmp     $4, %r10
    jl      .Lzero_scalar

.Lzero_vector:
    vmovdqu %ymm0, (%rcx,%r8,8)          # store 4 zeros
    add     $4, %r8
    mov     %r10, %rax
    sub     %r8, %rax                    # remaining bins
    cmp     $4, %rax
    jge     .Lzero_vector

.Lzero_scalar:
    test    %rax, %rax
    jz      .Lcount
    xor     %r9, %r9
.Lzero_scalar_loop:
    mov     %r9, (%rcx,%r8,8)
    inc     %r8
    dec     %rax
    jnz     .Lzero_scalar_loop

    # Count occurrences
.Lcount:
    mov     %rdi, %rax                   # rax = n
    test    %rax, %rax
    jz      .Lend
    xor     %r8, %r8                     # r8 = data index

    cmp     $4, %rax
    jl      .Lcount_tail

.Lcount_loop:
    mov     (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    mov     8(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    mov     16(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    mov     24(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    add     $4, %r8
    sub     $4, %rax
    cmp     $4, %rax
    jge     .Lcount_loop

.Lcount_tail:
    test    %rax, %rax
    jz      .Lend
    mov     (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    dec     %rax
    jz      .Lend
    mov     8(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    dec     %rax
    jz      .Lend
    mov     16(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)

.Lend:
    vzeroupper
    ret

.size histogram, .-histogram
