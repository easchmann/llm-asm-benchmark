.text
.globl histogram
.type histogram, @function
histogram:
    # Zero hist array using AVX2 256-bit stores (4 longs per store)
    vxorps  %ymm0, %ymm0, %ymm0      # YMM0 = 0
    mov     %rcx, %r8                # R8 = current hist pointer for zeroing
    mov     %rdx, %r9                # R9 = nbins
    mov     %r9, %r10                # R10 = nbins (save for remainder)
    shr     $2, %r9                  # R9 = nbins / 4 (number of 4-element chunks)
    test    %r9, %r9
    jz      .Lzero_remainder

.Lzero_loop:
    vmovdqu %ymm0, (%r8)             # store 4 zeros (32 bytes)
    add     $32, %r8                 # advance to next chunk
    dec     %r9
    jnz     .Lzero_loop

.Lzero_remainder:
    and     $3, %r10                 # R10 = nbins % 4
    test    %r10, %r10
    jz      .Lhistogram_loop

.Lzero_scalar_loop:
    movq    $0, (%r8)                # scalar store 8 bytes
    add     $8, %r8
    dec     %r10
    jnz     .Lzero_scalar_loop

# Histogram loop: for each data[i], hist[data[i]]++
.Lhistogram_loop:
    test    %rdi, %rdi               # n == 0?
    jz      .Ldone

.Lhist_loop:
    mov     (%rsi), %rax             # load data[i] (index)
    add     $8, %rsi                 # advance data pointer
    mov     (%rcx, %rax, 8), %rdx    # load hist[index]
    inc     %rdx                     # increment
    mov     %rdx, (%rcx, %rax, 8)    # store back
    dec     %rdi
    jnz     .Lhist_loop

.Ldone:
    ret

.size histogram, .-histogram
