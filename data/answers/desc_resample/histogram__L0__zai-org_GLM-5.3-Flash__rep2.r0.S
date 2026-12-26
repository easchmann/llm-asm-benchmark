# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Zeroes hist[0..nbins-1], then for each element v in data[0..n-1]
# performs hist[v]++.

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    # ---- Save working copies of the arguments ------------------------------
    movq    %rdi, %r11          # r11 = n
    movq    %rsi, %r12          # r12 = data pointer (advanced in count loop)
    movq    %rdx, %r13          # r13 = nbins
    movq    %rcx, %r14          # r14 = hist base pointer

    # -----------------------------------------------------------------------
    # Phase 1: zero the histogram (nbins * 8 bytes)
    # -----------------------------------------------------------------------
    leaq    (%rdx,%rdx,8), %r9  # r9 = nbins * 8 = total bytes to clear
    leaq    (%rcx,%r9), %r10    # r10 = one-past-the-end byte address of hist
    pxor    %xmm0, %xmm0        # xmm0 = 0

.Lzero32:
    leaq    32(%rcx), %rax      # speculative
    leaq    -32(%r10), %r8      # r8 = end - 32
    cmpq    %r8, %rax
    ja      .Lzero16
    movdqu  %xmm0, (%rcx)
    movdqu  %xmm0, 16(%rcx)
    movq    %rax, %rcx
    jmp     .Lzero32

.Lzero16:
    leaq    16(%rcx), %rax
    leaq    -16(%r10), %r8      # r8 = end - 16
    cmpq    %r8, %rax
    ja      .Lzero8
    movdqu  %xmm0, (%rcx)
    movq    %rax, %rcx

.Lzero8:
    cmpq    %r10, %rcx          # any 8-byte unit left?
    jae     .Lcount_init
    movq    %xmm0, (%rcx)       # store low 8 bytes (one long)

    # -----------------------------------------------------------------------
    # Phase 2: count occurrences
    # -----------------------------------------------------------------------
.Lcount_init:
    testq   %r11, %r11
    jz      .Ldone
    leaq    (%r12,%r11,8), %r15 # r15 = one-past-the-end of data

    .p2align 4
.Lcount_loop:
    prefetcht0 64(%r12)         # touch next cache line ahead of use
    movq    (%r12), %rax        # rax = data[i] (guaranteed in [0, nbins-1])
    incq    (%r14,%rax,8)       # hist[data[i]]++
    addq    $8, %r12            # advance to next element
    cmpq    %r15, %r12
    jb      .Lcount_loop

.Ldone:
    ret
.Lsize:
    .size histogram, .Lsize - histogram
