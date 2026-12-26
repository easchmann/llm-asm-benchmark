    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
histogram:
    # -------- Phase 1: zero hist[0 .. nbins-1] --------
    # Use scalar zero register and a 32-byte (4 longs) vector zero register.
    xorl    %eax, %eax
    vpxor   %xmm0, %xmm0, %xmm0

    movq    %rdx, %r8           # r8 = nbins
    shrq    $2, %r8             # r8 = number of full 4-long (32-byte) blocks
    xorl    %r9d, %r9d          # r9 = current element index

    testq   %r8, %r8
    jz      .Lzero_tail
.Lzero_vec_loop:
    vmovdqu %ymm0, (%rcx, %r9, 8)
    addq    $4, %r9
    decq    %r8
    jnz     .Lzero_vec_loop

.Lzero_tail:
    cmpq    %rdx, %r9
    jae     .Lzero_done
    movq    %rax, (%rcx, %r9, 8)
    incq    %r9
    jmp     .Lzero_tail
.Lzero_done:

    vzeroupper

    # -------- Phase 2: accumulate --------
    # for i in 0 .. n-1:
    #     hist[data[i]] += 1
    xorl    %r9d, %r9d          # r9 = i
    testq   %rdi, %rdi
    jz      .Ldone
.Lhist_loop:
    movq    (%rsi, %r9, 8), %r10    # r10 = data[i], guaranteed 0 <= r10 < nbins
    incq    (%rcx, %r10, 8)         # hist[data[i]] += 1
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lhist_loop
.Ldone:
    ret

    .size histogram, .-histogram
