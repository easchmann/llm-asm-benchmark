.section .text
.globl histogram
.type histogram, @function
.align 16
histogram:
    # Arguments:
    #   rdi = n (number of data elements)
    #   rsi = data (pointer to input array)
    #   rdx = nbins (number of histogram bins)
    #   rcx = hist (pointer to output histogram array)

    # Zero out histogram array using 256-bit stores (4 x 64-bit per iteration)
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rcx, %r8                    # r8 = hist (destination)
    mov     %rdx, %r9                    # r9 = nbins
    test    %r9, %r9
    jz      .L_hist_loop                 # nbins >= 1 per spec, but safe

    # Vectorized zeroing: process 4 bins (32 bytes) per iteration
    mov     %r9, %r10
    shr     $2, %r10                     # r10 = nbins / 4
    jz      .L_zero_remainder
.L_zero_vec:
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    dec     %r10
    jnz     .L_zero_vec

.L_zero_remainder:
    and     $3, %r9                      # r9 = nbins % 4
    jz      .L_hist_loop
    xor     %rax, %rax                   # rax = 0
.L_zero_scalar:
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .L_zero_scalar

    # Main histogram loop: increment hist[data[i]] for each element
.L_hist_loop:
    mov     %rsi, %r8                    # r8 = data pointer
    mov     %rdi, %r9                    # r9 = n
    mov     %rcx, %r10                   # r10 = hist base
    test    %r9, %r9
    jz      .L_end

    # Process 4 elements per iteration (unrolled)
    mov     %r9, %r11
    and     $-4, %r11                    # round down to multiple of 4
    jz      .L_hist_remainder
.L_hist_vec:
    mov     (%r8), %rax
    incq    (%r10,%rax,8)
    mov     8(%r8), %rax
    incq    (%r10,%rax,8)
    mov     16(%r8), %rax
    incq    (%r10,%rax,8)
    mov     24(%r8), %rax
    incq    (%r10,%rax,8)
    add     $32, %r8
    sub     $4, %r11
    jnz     .L_hist_vec

.L_hist_remainder:
    and     $3, %r9                      # remaining elements (0-3)
    jz      .L_end
.L_hist_scalar:
    mov     (%r8), %rax
    incq    (%r10,%rax,8)
    add     $8, %r8
    dec     %r9
    jnz     .L_hist_scalar

.L_end:
    vzeroupper                           # avoid AVX-SSE transition penalty
    ret

.size histogram, .-histogram
