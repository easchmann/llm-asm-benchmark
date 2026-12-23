# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n        (number of elements in data)
#   rsi = data     (input array, n elements)
#   rdx = nbins    (number of histogram bins)
#   rcx = hist     (output array, nbins elements, contents undefined on entry)
#
# The function first zeroes the hist array (the caller does not guarantee
# it is pre-zeroed), then counts occurrences: for each value v in data,
# hist[v] is incremented. Since every value is guaranteed to be in
# [0, nbins-1], no bounds checking is needed.
#
# Zeroing is done with 32-byte AVX stores; the remaining 0..3 qwords
# (when nbins is not a multiple of 4) are handled one qword at a time.
# The counting pass is a scalar loop with a read-modify-write on hist.

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # --- Zero the hist array (nbins qwords at rcx) -------------------------
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = 0

    mov     %rdx, %r9
    shl     $3, %r9                      # r9 = nbins * 8 (bytes to clear)
    mov     %r9, %r10
    and     $-32, %r10                   # r10 = bytes clearable in 32B chunks

    xor     %r8, %r8                     # r8 = byte offset
.Lzero_vec:
    cmp     %r10, %r8
    jae     .Lzero_vec_done
    vmovups %ymm0, (%rcx,%r8)            # unaligned 32-byte zero store
    add     $32, %r8
    jmp     .Lzero_vec
.Lzero_vec_done:

    # Handle the remaining nbins % 4 qwords (if any).
    mov     %rdx, %r11
    and     $3, %r11                     # r11 = leftover qword count
    je      .Lzero_done
    lea     (%rcx,%r10), %rax            # rax = first unhandled qword
.Lzero_tail:
    movq    $0, (%rax)
    add     $8, %rax
    sub     $1, %r11
    jne     .Lzero_tail
.Lzero_done:

    # --- Counting pass ------------------------------------------------------
    test    %rdi, %rdi
    je      .Ldone                       # n == 0: nothing to count
    xor     %r8, %r8                     # r8 = index i into data
.Lcount:
    mov     (%rsi,%r8,8), %rax           # rax = data[i], guaranteed in [0, nbins-1]
    incq    (%rcx,%rax,8)                # hist[data[i]]++
    add     $1, %r8
    cmp     %rdi, %r8
    jb      .Lcount
.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
