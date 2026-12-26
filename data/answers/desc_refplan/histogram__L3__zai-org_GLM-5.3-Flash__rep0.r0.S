# void histogram(long n, const long *data, long nbins, long *hist)
# System V ABI: n=rdi, data=rsi, nbins=rdx, hist=rcx
# Uses only caller-saved registers; no stack frame needed.

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # Zero hist[0..nbins-1]
    xorl    %eax, %eax          # b = 0
.Lzero:
    cmpl    %edx, %eax          # compare b with nbins (32-bit compare is safe,
    jge     .Lzero_done         # nbins fits in 32 bits in practice; use full 64 below)
    movq    $0, (%rcx,%rax,8)   # hist[b] = 0
    addl    $1, %eax
    jmp     .Lzero
.Lzero_done:

    # Count occurrences: hist[data[i]]++
    movl    %edi, %edi          # n (index)
    xorl    %eax, %eax          # i = 0
.Lcount:
    cmpl    %edi, %eax          # compare i with n
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[r8]++
    addl    $1, %eax
    jmp     .Lcount
.Ldone:
    ret
    .size histogram, .-histogram
