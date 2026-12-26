.section .text
.global histogram
.type histogram, @function
histogram:
    # Arguments:
    #   rdi = n (number of elements)
    #   rsi = data (pointer to input array)
    #   rdx = nbins (number of bins)
    #   rcx = hist (pointer to output histogram array)

    # Zero the histogram array (hist) using 256-bit stores (4 bins per iteration)
    test    %rdx, %rdx
    jz      .zero_done
    mov     %rdx, %rax
    shr     $2, %rax                # rax = nbins / 4 (number of full ymm stores)
    test    %rax, %rax
    jz      .zero_rem_start
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xor     %r9, %r9                # r9 = vector index
.zero_vec_loop:
    vmovdqu %ymm0, (%rcx,%r9,32)    # store 4 zeros (32 bytes)
    inc     %r9
    cmp     %rax, %r9
    jne     .zero_vec_loop
.zero_rem_start:
    shl     $2, %r9                 # r9 = number of bins zeroed so far (rax * 4)
.zero_rem_loop:
    cmp     %rdx, %r9
    jae     .zero_done
    movq    $0, (%rcx,%r9,8)        # zero remaining 0-3 bins
    inc     %r9
    jmp     .zero_rem_loop
.zero_done:

    # Count occurrences in data
    test    %rdi, %rdi
    jz      .count_done
    mov     %rdi, %rax
    shr     $2, %rax                # rax = number of 4-element chunks
    test    %rax, %rax
    jz      .count_rem_start
    xor     %r8, %r8                # r8 = element index
.count_vec_loop:
    # Load 4 data elements and increment corresponding histogram bins
    mov     (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    mov     8(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    mov     16(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    mov     24(%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    add     $4, %r8
    dec     %rax
    jnz     .count_vec_loop
.count_rem_start:
    cmp     %rdi, %r8
    jae     .count_done
.count_rem_loop:
    mov     (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    inc     %r8
    cmp     %rdi, %r8
    jne     .count_rem_loop
.count_done:
    vzeroupper                      # clear upper ymm state for ABI compliance
    ret

.size histogram, .-histogram
