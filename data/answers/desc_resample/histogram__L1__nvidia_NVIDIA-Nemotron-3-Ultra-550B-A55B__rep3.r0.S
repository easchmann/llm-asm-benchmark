.section .text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero the histogram array using AVX2 (256-bit stores)
    vxorps  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rdx, %r8                    # r8 = nbins
    shr     $2, %r8                      # r8 = nbins / 4 (number of 4-element chunks)
    test    %r8, %r8
    jz      .zero_remainder
    xor     %rax, %rax                   # rax = chunk index
    .p2align 4
.zero_loop:
    vmovdqu %ymm0, (%rcx,%rax,8)         # store 4 zeros (32 bytes)
    add     $4, %rax
    dec     %r8
    jnz     .zero_loop

.zero_remainder:
    mov     %rdx, %r8                    # r8 = nbins
    and     $3, %r8                      # r8 = nbins % 4
    test    %r8, %r8
    jz      .zero_done
    mov     %rdx, %rax
    sub     %r8, %rax                    # rax = start index of remainder
    .p2align 4
.zero_rem_loop:
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    dec     %r8
    jnz     .zero_rem_loop

.zero_done:
    # Histogram computation
    # Use r8 as element index i, r9 as chunk counter
    xor     %r8, %r8                     # i = 0
    mov     %rdi, %r9                    # r9 = n
    shr     $2, %r9                      # r9 = n / 4
    test    %r9, %r9
    jz      .hist_remainder

    .p2align 4
.hist_loop4:
    mov     (%rsi,%r8,8), %rax           # data[i]
    mov     8(%rsi,%r8,8), %r10          # data[i+1]
    mov     16(%rsi,%r8,8), %r11         # data[i+2]
    mov     24(%rsi,%r8,8), %rdx         # data[i+3]
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    add     $4, %r8
    dec     %r9
    jnz     .hist_loop4

.hist_remainder:
    mov     %rdi, %r9                    # r9 = n
    and     $3, %r9                      # r9 = n % 4
    test    %r9, %r9
    jz      .hist_done

    .p2align 4
.hist_rem_loop:
    mov     (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    inc     %r8
    dec     %r9
    jnz     .hist_rem_loop

.hist_done:
    ret
.size histogram, .-histogram
