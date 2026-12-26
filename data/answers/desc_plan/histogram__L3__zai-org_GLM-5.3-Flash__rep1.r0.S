# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
#
# Phase A: zero hist[0..nbins-1] using AVX2 (32-byte stores + 16/8-byte tails)
# Phase B: scalar counting loop: for each datum v, hist[v]++

        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # ---- Phase A: zero-fill hist (nbins * 8 bytes) ----
        vpxor   %xmm0, %xmm0, %xmm0        # zero full %ymm0 (implicit widening)

        # %r8 = hist + ((nbins & ~3) * 8) : end of 32-byte-granular fill
        movq    %rdx, %r8                  # %r8 = nbins
        andq    $-4, %r8                   # clear low 2 bits  (~3 == -4)
        shlq    $3, %r8                    # bytes: 8 * floor(nbins/4)*4
        addq    %rcx, %r8                  # %r8 = hist + 32*floor(nbins/4)

        movq    %rcx, %r10                 # save hist base
.Lzeroloop:
        cmpq    %r8, %rcx
        jae     .Lzero_tail
        vmovdqu %ymm0, (%rcx)              # 4 longs at a time (hist may be unaligned)
        addq    $32, %rcx
        jmp     .Lzeroloop

.Lzero_tail:
        # 2-long tail (covers nbins & 2)
        testb   $2, %dl                    # test bit 1 of nbins (%rdx)
        je      .Lzero_one
        vmovdqu %xmm0, (%rcx)              # 16 bytes = 2 longs
        addq    $16, %rcx
.Lzero_one:
        # 1-long tail (covers nbins & 1)
        testb   $1, %dl
        je      .Lcount_setup
        vmovq   %xmm0, (%rcx)              # low 64 bits of zero vector -> last long

        # ---- Phase B: counting loop ----
.Lcount_setup:
        movq    %r10, %r9                  # %r9 = hist base for indexed addressing
        # %rsi = data cursor, %rdi = n (>= 1), count down
.Lcount_loop:
        movq    (%rsi), %rax               # v = data[i]
        incq    (%r9,%rax,8)               # hist[v]++   (byte address = hist + 8*v)
        addq    $8, %rsi                   # next long
        decq    %rdi
        jnz     .Lcount_loop

        ret
        .size   histogram, .-histogram
