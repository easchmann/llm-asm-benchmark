# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:
#   %rdi = n        (number of elements in data, >= 1)
#   %rsi = data     (pointer to n longs)
#   %rdx = nbins    (number of bins, >= 1)
#   %rcx = hist     (pointer to nbins longs, output only)
#
# Computes:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++)     hist[data[i]]++;
#
# Only AVX (YMM zeroing stores) is used; SSE2/AVX2-level ops are trivial.
# No calls, no stack frame needed; all touched registers are caller-saved.

    .text
    .globl  histogram
    .p2align 4
histogram:
    # ---- Zero the histogram ---------------------------------------------
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = all zeros
    lea     (%rcx,%rdx,8), %r9           # r9 = hist + nbins*8  (one-past end)
    mov     %r9, %r11
    sub     $32, %r11                    # r11 = last address at which a full
                                         # 32-byte store still fits

    lea     (%rcx), %r10                 # r10 = current write position
.Lzero32:
    cmp     %r11, %r10
    ja      .Lzero_tail
    vmovdqu %ymm0, (%r10)                # clear 32 bytes (4 longs)
    add     $32, %r10
    jmp     .Lzero32

.Lzero_tail:
    cmp     %r9, %r10
    jae     .Lcount                      # hist fully zeroed
    movq    $0, (%r10)                   # clear remaining 8-byte granules
    add     $8, %r10
    jmp     .Lzero_tail

    # ---- Count elements ---------------------------------------------------
.Lcount:
    lea     (%rsi,%rdi,8), %r8           # r8 = data + n*8  (one-past end)
    cmp     %r8, %rsi
    jae     .Ldone                       # n == 0 -> nothing to count
.Lcount_loop:
    mov     (%rsi), %rax                 # rax = data[i]  (0 <= rax < nbins)
    incq    (%rcx,%rax,8)                # hist[data[i]]++
    add     $8, %rsi
    cmp     %r8, %rsi
    jb      .Lcount_loop

.Ldone:
    ret
    .size   histogram, . - histogram
