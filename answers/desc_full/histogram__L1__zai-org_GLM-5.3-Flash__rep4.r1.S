# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n       (number of elements in data, >= 1)
#   rsi = data    (pointer to n longs, values in [0, nbins-1])
#   rdx = nbins   (number of bins, >= 1)
#   rcx = hist    (pointer to nbins longs, output only)

    .text
    .globl histogram
    .type histogram, @function
histogram:
    pushq   %r12                    # r12 is callee-saved; must be preserved

    # ---- Phase 1: zero hist[] ----------------------------------------
    # r10 = current pointer into hist, r11 = one-past-end of hist
    xorl    %eax, %eax              # value to store (0)
    movq    %rcx, %r10              # r10 = hist
    leaq    (%rcx,%rdx,8), %r11     # r11 = hist + nbins*8 (end pointer)

.Lzero_loop:
    movq    %rax, (%r10)            # *hist_ptr = 0
    addq    $8, %r10
    cmpq    %r11, %r10
    jb      .Lzero_loop

    # ---- Phase 2: accumulate ------------------------------------------
    # r12 = one-past-end of data
    leaq    (%rsi,%rdi,8), %r12     # r12 = data + n*8

.Lmain_loop:
    movq    (%rsi), %rax            # rax = data[i]
    addq    $1, (%rcx,%rax,8)       # hist[data[i]]++
    addq    $8, %rsi
    cmpq    %r12, %rsi
    jb      .Lmain_loop

    popq    %r12
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
