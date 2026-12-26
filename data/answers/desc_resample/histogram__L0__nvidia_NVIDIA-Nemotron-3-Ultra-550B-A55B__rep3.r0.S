.section .text
.globl histogram
.type histogram, @function
.align 16
histogram:
    # Zero-initialize hist[0..nbins-1]
    # Arguments: n (RDI), data (RSI), nbins (RDX), hist (RCX)
    vxorps  %ymm0, %ymm0, %ymm0          # YMM0 = 0 (4 x 64-bit zeros)

    # Vectorized zeroing: process 4 bins per iteration
    mov     %rdx, %r8                    # r8 = nbins
    shr     $2, %r8                      # r8 = nbins / 4 (number of full YMM stores)
    test    %r8, %r8
    jz      .Lzero_remainder
    xor     %rax, %rax                   # byte index = 0
.Lzero_vector:
    vmovdqu %ymm0, (%rcx,%rax,8)         # store 4 zeros
    add     $4, %rax
    dec     %r8
    jnz     .Lzero_vector

.Lzero_remainder:
    cmp     %rdx, %rax                   # rax = bins already zeroed
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)            # scalar store for remainder
    inc     %rax
    jmp     .Lzero_remainder
.Lzero_done:

    # Histogram computation: for each data[i], hist[data[i]]++
    # Vectorized loop: unroll by 4 (scalar increments, but 4 loads per iteration)
    mov     %rdi, %r8                    # r8 = n
    shr     $2, %r8                      # r8 = n / 4
    test    %r8, %r8
    jz      .Lhist_remainder
    xor     %rax, %rax                   # i = 0
.Lhist_vector:
    mov     (%rsi,%rax,8), %rdx          # load data[i]
    addq    $1, (%rcx,%rdx,8)            # hist[data[i]]++
    mov     8(%rsi,%rax,8), %rdx
    addq    $1, (%rcx,%rdx,8)
    mov     16(%rsi,%rax,8), %rdx
    addq    $1, (%rcx,%rdx,8)
    mov     24(%rsi,%rax,8), %rdx
    addq    $1, (%rcx,%rdx,8)
    add     $4, %rax
    dec     %r8
    jnz     .Lhist_vector

.Lhist_remainder:
    cmp     %rdi, %rax                   # i < n ?
    jge     .Lhist_done
    mov     (%rsi,%rax,8), %rdx
    addq    $1, (%rcx,%rdx,8)
    inc     %rax
    jmp     .Lhist_remainder

.Lhist_done:
    ret
.size histogram, .-histogram
