/* histogram.S - x86-64 implementation of histogram function
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */

.text
.global histogram
.type histogram, @function
histogram:
    /* ---------- Zero-initialize hist[0..nbins-1] ---------- */
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = 0 (4 x 64-bit zeros)
    mov     %rcx, %r11                   # r11 = hist base pointer
    mov     %rdx, %r9                    # r9  = nbins

    /* Vectorized zeroing: 4 elements (32 bytes) per iteration */
.Lzero_vec:
    cmp     $4, %r9
    jl      .Lzero_scalar
    vmovdqu %ymm0, (%r11)                # store 4 zeros (unaligned)
    add     $32, %r11                    # advance by 4 * 8 bytes
    sub     $4, %r9
    jmp     .Lzero_vec

.Lzero_scalar:
    test    %r9, %r9
    jz      .Lzero_done
    movq    $0, (%r11)
    add     $8, %r11
    dec     %r9
    jnz     .Lzero_scalar

.Lzero_done:
    /* ---------- Main histogram loop ---------- */
    mov     %rdi, %r8                    # r8 = remaining element count (n)

    /* Unrolled 4× loop */
.Loop4:
    cmp     $4, %r8
    jl      .Loop1

    /* iteration 0 */
    mov     (%rsi), %r10                 # load data[i]
    incq    (%rcx, %r10, 8)              # hist[data[i]]++
    /* iteration 1 */
    mov     8(%rsi), %r10                # load data[i+1]
    incq    (%rcx, %r10, 8)
    /* iteration 2 */
    mov     16(%rsi), %r10               # load data[i+2]
    incq    (%rcx, %r10, 8)
    /* iteration 3 */
    mov     24(%rsi), %r10               # load data[i+3]
    incq    (%rcx, %r10, 8)

    add     $32, %rsi                    # advance data pointer by 4 elements
    sub     $4, %r8
    jmp     .Loop4

    /* Scalar remainder */
.Loop1:
    test    %r8, %r8
    jz      .Ldone
    mov     (%rsi), %r10
    incq    (%rcx, %r10, 8)
    add     $8, %rsi
    dec     %r8
    jnz     .Loop1

.Ldone:
    ret

.size histogram, .-histogram
