# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI arguments:
#   rdi = n          (number of elements in data, >= 1)
#   rsi = data       (pointer to n longs; values in [0, nbins-1])
#   rdx = nbins      (number of bins, >= 1)
#   rcx = hist       (pointer to nbins longs; output only, undefined initially)
#
# Strategy:
#   1. Zero hist[0..nbins-1] (initial contents are undefined).
#      Use 32-byte AVX stores for the bulk, scalar stores for the tail.
#   2. For each element v = data[i], increment hist[v] with a single
#      memory-operand increment: incq (%rcx,%rax,8).
#      (Since the bins are data-dependent, count updates must be applied
#      in order to every element; scatters are not available in AVX2.)

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    /* r8 = nbins, r9 = hist cursor (avoids clobbering rdx/rcx we still need) */
    movq    %rdx, %r8
    movq    %rcx, %r9

    /* ---- Phase 1: zero hist[0..nbins-1] ---- */
    vpxor   %ymm0, %ymm0, %ymm0          # zero vector

.Lzero_vec:
    cmpq    $4, %r8                      # 4 longs = 32 bytes per store
    jl      .Lzero_tail
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %r8
    jmp     .Lzero_vec

.Lzero_tail:
    xorl    %eax, %eax                   # zero for scalar stores
.Lzero_tail_loop:
    testq   %r8, %r8
    jz      .Lcount
    movq    %rax, (%r9)
    addq    $8, %r9
    subq    $1, %r8
    jmp     .Lzero_tail_loop

    /* ---- Phase 2: count occurrences ---- */
.Lcount:
    vzeroupper                           # exit AVX state (transition safety)
    leaq    (%rsi,%rdi,8), %r10          # r10 = one-past-the-end of data
.Lcount_loop:
    cmpq    %r10, %rsi
    je      .Ldone
    movq    (%rsi), %rax                 # v = data[i]  (already a 64-bit long)
    incq    (%rcx,%rax,8)                # hist[v]++
    addq    $8, %rsi
    jmp     .Lcount_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
