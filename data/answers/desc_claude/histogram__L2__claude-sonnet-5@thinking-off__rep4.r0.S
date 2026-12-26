# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.text
histogram:
    # zero the histogram array
    xorq    %rax, %rax
    movq    %rdx, %r8          # r8 = nbins (counter for zeroing)
    movq    %rcx, %r9          # r9 = hist pointer (for zeroing loop)
    testq   %r8, %r8
    jz      .Lzero_done
.Lzero_loop:
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .Lzero_loop
.Lzero_done:

    testq   %rdi, %rdi
    jz      .Ldone

    xorq    %r8, %r8           # r8 = index i
.Lmain_loop:
    movq    (%rsi, %r8, 8), %r9    # bin index
    incq    (%rcx, %r9, 8)
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lmain_loop

.Ldone:
    ret
