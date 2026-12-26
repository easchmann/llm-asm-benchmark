.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    # %rdi = n (long)
    # %rsi = data (const long*)
    # %rdx = nbins (long)
    # %rcx = hist (long*)

    # --- Zero hist array using AVX2 (YMM registers, 4 longs per store) ---
    vpxor   %ymm0, %ymm0, %ymm0        # ymm0 = 0
    mov     %rcx, %r8                  # r8 = hist pointer for zeroing
    mov     %rdx, %r9                  # r9 = nbins
    shr     $2, %r9                    # r9 = nbins / 4
    jz      2f                         # if nbins < 4, skip vector loop
1:
    vmovdqu %ymm0, (%r8)               # store 4 zeros (32 bytes)
    add     $32, %r8                   # advance pointer
    dec     %r9
    jnz     1b
2:
    and     $3, %rdx                   # rdx = nbins % 4
    jz      3f                         # no remainder
    movq    $0, (%r8)                  # zero 1st remainder element
    dec     %rdx
    jz      3f
    movq    $0, 8(%r8)                 # zero 2nd remainder element
    dec     %rdx
    jz      3f
    movq    $0, 16(%r8)                # zero 3rd remainder element
3:

    # --- Main histogram loop (unrolled by 4) ---
    # %rdi = remaining count (n)
    # %rsi = data pointer
    # %rcx = hist base pointer
    test    %rdi, %rdi
    jz      9f                         # n == 0 (should not happen per constraints, but safe)

    cmp     $4, %rdi
    jl      5f                         # if n < 4, jump to scalar cleanup

4:  # Vectorized index load, scalar update (4 elements per iteration)
    mov     (%rsi), %rax               # load data[i+0]
    mov     8(%rsi), %r9               # load data[i+1]
    mov     16(%rsi), %r10             # load data[i+2]
    mov     24(%rsi), %r11             # load data[i+3]
    add     $32, %rsi                  # advance data pointer by 4 elements

    # Update hist[data[i+0]]
    mov     (%rcx,%rax,8), %r8
    inc     %r8
    mov     %r8, (%rcx,%rax,8)

    # Update hist[data[i+1]]
    mov     (%rcx,%r9,8), %r8
    inc     %r8
    mov     %r8, (%rcx,%r9,8)

    # Update hist[data[i+2]]
    mov     (%rcx,%r10,8), %r8
    inc     %r8
    mov     %r8, (%rcx,%r10,8)

    # Update hist[data[i+3]]
    mov     (%rcx,%r11,8), %r8
    inc     %r8
    mov     %r8, (%rcx,%r11,8)

    sub     $4, %rdi
    cmp     $4, %rdi
    jge     4b

5:  # Scalar cleanup loop (handles remaining 0-3 elements)
    test    %rdi, %rdi
    jz      9f
    mov     (%rsi), %rax
    add     $8, %rsi
    mov     (%rcx,%rax,8), %r8
    inc     %r8
    mov     %r8, (%rcx,%rax,8)
    dec     %rdi
    jnz     5b

9:
    ret
.size histogram, .-histogram
