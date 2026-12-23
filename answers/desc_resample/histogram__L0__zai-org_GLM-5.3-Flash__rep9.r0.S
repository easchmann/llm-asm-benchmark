# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Computes:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++)     hist[data[i]]++;

    .text
    .globl histogram
    .p2align 4
histogram:
    # rdi = n (kept), rsi = data (kept), rdx = nbins, rcx = hist
    movq    %rcx, %r9             # r9 = hist pointer (working)

    # ---------------- zero-fill hist[0..nbins-1] ----------------
    vpxor   %xmm0, %xmm0, %xmm0   # ymm0 = 0
    movq    %rdx, %r10            # r10 = remaining bins

.Lzero_vec:
    cmpq    $4, %r10
    jb      .Lzero_tail
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %r10
    jmp     .Lzero_vec

.Lzero_tail:
    testq   %r10, %r10
    je      .Lzero_done
.Lzero_one:
    movq    $0, (%r9)
    addq    $8, %r9
    subq    $1, %r10
    jne     .Lzero_one
.Lzero_done:
    vzeroupper

    # ---------------- count occurrences ----------------
    # for (i = 0; i < n; i++) hist[data[i]]++;
    # every data[i] is in [0, nbins-1], so qword increment is safe.
    xorl    %r8d, %r8d            # i = 0

.Lhist_loop:
    cmpq    %rdi, %r8
    jae     .Lhist_done
    movq    (%rsi,%r8,8), %rax    # rax = data[i]
    addq    $1, (%r9,%rax,8)      # hist[data[i]]++
    incq    %r8

    cmpq    %rdi, %r8
    jae     .Lhist_done
    movq    (%rsi,%r8,8), %rax    # rax = data[i+1]
    addq    $1, (%r9,%rax,8)      # hist[data[i+1]]++
    incq    %r8
    jmp     .Lhist_loop

.Lhist_done:
    ret
    .type   histogram, @function
    .size   histogram, .-histogram
