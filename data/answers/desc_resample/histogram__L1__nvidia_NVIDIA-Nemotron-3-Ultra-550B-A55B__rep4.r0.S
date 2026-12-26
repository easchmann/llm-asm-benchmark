.text
.globl histogram
.type histogram, @function
histogram:
    # Save arguments in caller-saved registers
    mov     %rdi, %r8           # r8 = n
    mov     %rsi, %r9           # r9 = data
    mov     %rdx, %r10          # r10 = nbins
    mov     %rcx, %r11          # r11 = hist

    # Zero out hist array using AVX2 256-bit stores (4 longs per store)
    vxorps  %ymm0, %ymm0, %ymm0 # ymm0 = 0

    # Compute number of full 256-bit chunks: nbins / 4
    mov     %r10, %rax          # rax = nbins
    shr     $2, %rax            # rax = nbins / 4
    test    %rax, %rax
    jz      .Lzero_remainder

    # Vectorized zeroing loop
    xor     %rcx, %rcx          # rcx = element index (in longs)
.Lzero_loop:
    vmovdqu %ymm0, (%r11, %rcx, 8)  # store 4 zeros (each long 8 bytes)
    add     $4, %rcx
    dec     %rax
    jnz     .Lzero_loop

.Lzero_remainder:
    # Handle remaining bins (0 to 3)
    mov     %r10, %rax          # rax = nbins
    and     $3, %rax            # rax = nbins % 4
    test    %rax, %rax
    jz      .Lcount_loop

    # Scalar zeroing for remainder
    lea     (%r11, %rcx, 8), %rdi   # rdi = hist + rcx*4
    xor     %rax, %rax
    mov     %rax, %rcx              # rcx = remainder count (0..3)
.Lzero_rem_loop:
    mov     %rax, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lzero_rem_loop

.Lcount_loop:
    # Main counting loop: for each data element, increment hist[data[i]]
    # r8 = n (count), r9 = data, r11 = hist
    test    %r8, %r8
    jz      .Ldone

    # Use rax for index, rdx for data element
.Lcount_iter:
    mov     (%r9), %rdx         # load data[i]
    add     $8, %r9             # advance data pointer
    inc     (%r11, %rdx, 8)     # hist[data[i]]++
    dec     %r8
    jnz     .Lcount_iter

.Ldone:
    vzeroupper                  # avoid AVX-SSE transition penalty
    ret

.size histogram, .-histogram
