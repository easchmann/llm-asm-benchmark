.section .text
.globl histogram
.type histogram, @function
histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # RDI = n
    # RSI = data
    # RDX = nbins
    # RCX = hist

    # Zero-initialize hist[0..nbins-1] using AVX2 (256-bit stores, 4 longs per iter)
    vxorpd  %ymm0, %ymm0, %ymm0         # YMM0 = 0
    mov     %rdx, %r8                   # R8 = remaining bins (nbins)
    xor     %rax, %rax                  # RAX = index (in longs)
    test    %r8, %r8
    jz      .L_hist_loop                # nbins >= 1 per spec, but handle 0 safely

.L_zero_vec:
    cmp     $4, %r8
    jl      .L_zero_scalar
    vmovupd %ymm0, (%rcx,%rax,8)        # Store 4 zeros
    add     $4, %rax
    sub     $4, %r8
    jmp     .L_zero_vec

.L_zero_scalar:
    test    %r8, %r8
    jz      .L_hist_loop
    movq    $0, (%rcx,%rax,8)           # Store single zero
    inc     %rax
    dec     %r8
    jmp     .L_zero_scalar

.L_hist_loop:
    # Accumulate histogram: for i in 0..n-1: hist[data[i]]++
    # RDI = n (remaining)
    # RSI = data pointer
    # RCX = hist base
    test    %rdi, %rdi
    jz      .L_done
    mov     (%rsi), %rax                # Load data[i] (index)
    incq    (%rcx,%rax,8)               # hist[index]++
    add     $8, %rsi                    # Advance data pointer
    dec     %rdi                        # Decrement count
    jmp     .L_hist_loop

.L_done:
    vzeroupper                          # Clean up AVX state before return
    ret
.size histogram, .-histogram
