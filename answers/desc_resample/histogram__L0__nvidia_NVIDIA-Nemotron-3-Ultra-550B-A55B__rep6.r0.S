.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (number of elements)
    #   rsi = data (pointer to input array)
    #   rdx = nbins (number of bins)
    #   rcx = hist (pointer to output histogram array)

    # Zero the histogram array using AVX2 256-bit stores (4 x 64-bit per store)
    vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rdx, %r8                    # r8 = nbins (copy, will be decremented)
    mov     %rcx, %rax                   # rax = current hist pointer
    test    %r8, %r8
    jz      .zero_done

.zero_vec_loop:
    cmp     $4, %r8
    jl      .zero_scalar
    vmovdqu %ymm0, (%rax)                # store 4 zeros (32 bytes)
    add     $32, %rax
    sub     $4, %r8
    jmp     .zero_vec_loop

.zero_scalar:
    test    %r8, %r8
    jz      .zero_done
    movq    $0, (%rax)                   # store one zero (8 bytes)
    add     $8, %rax
    dec     %r8
    jmp     .zero_scalar

.zero_done:
    # Compute histogram: for each data[i], do hist[data[i]]++
    mov     %rdi, %r8                    # r8 = n (loop counter)
    test    %r8, %r8
    jz      .hist_done
    mov     %rsi, %r9                    # r9 = data pointer

.hist_loop:
    mov     (%r9), %rax                  # load data[i] (index)
    add     $8, %r9                      # advance data pointer
    incq    (%rcx, %rax, 8)              # hist[index]++
    dec     %r8
    jnz     .hist_loop

.hist_done:
    vzeroupper                           # avoid AVX-SSE transition penalty
    ret

.size histogram, .-histogram
