/*
 * histogram.S - x86-64 histogram implementation using AVX2 for zeroing
 * and scalar unrolled loop for counting.
 *
 * Calling convention: System V AMD64 ABI
 * Arguments:
 *   RDI = n       (number of data elements)
 *   RSI = data    (pointer to const long array)
 *   RDX = nbins   (number of histogram bins)
 *   RCX = hist    (pointer to long output array)
 */
.section .text
.globl histogram
.type histogram, @function
histogram:
    /*
     * ------------------------------------------------------------
     * Zero the histogram array (hist) using AVX2 256-bit stores.
     * Each store writes 4 x 64-bit elements (32 bytes).
     * ------------------------------------------------------------
     */
    mov     %rcx, %r10            # R10 = running pointer for zeroing (hist)
    mov     %rdx, %r8             # R8  = nbins
    shr     $2, %r8               # R8  = nbins / 4  (number of full YMM chunks)
    vxorpd  %ymm0, %ymm0, %ymm0   # YMM0 = all-zeros

.Lzero_vec:
    test    %r8, %r8
    jz      .Lzero_rem
    vmovdqu %ymm0, (%r10)         # unaligned store 4 * long = 32 bytes
    add     $32, %r10
    dec     %r8
    jnz     .Lzero_vec

.Lzero_rem:
    mov     %rdx, %r8             # R8 = nbins
    and     $3, %r8               # R8 = nbins % 4  (remainder 0..3)
    test    %r8, %r8
    jz      .Lzero_done
.Lzero_scalar:
    movq    $0, (%r10)
    add     $8, %r10
    dec     %r8
    jnz     .Lzero_scalar

.Lzero_done:
    vzeroupper                    # avoid AVX/SSE transition penalty

    /*
     * ------------------------------------------------------------
     * Counting loop: for each data[i] do hist[data[i]]++.
     * Unrolled by 4 to reduce branch overhead.
     * ------------------------------------------------------------
     */
    mov     %rdi, %r8             # R8 = original n (save for remainder)
    shr     $2, %rdi              # RDI = n / 4  (unrolled iteration count)
    test    %rdi, %rdi
    jz      .Lscalar_remainder

.Lunrolled:
    /* iteration 0 */
    mov     (%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    /* iteration 1 */
    mov     8(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    /* iteration 2 */
    mov     16(%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    /* iteration 3 */
    mov     24(%rsi), %rax
    addq    $1, (%rcx,%rax,8)

    add     $32, %rsi             # advance data pointer by 4 elements
    dec     %rdi
    jnz     .Lunrolled

.Lscalar_remainder:
    and     $3, %r8               # R8 = n % 4
    test    %r8, %r8
    jz      .Lreturn
.Lscalar_loop:
    mov     (%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    add     $8, %rsi
    dec     %r8
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size histogram, .-histogram
