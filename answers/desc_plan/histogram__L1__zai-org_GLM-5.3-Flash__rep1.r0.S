# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64:
#   rdi = n           (>= 1)
#   rsi = data        (n longs)
#   rdx = nbins       (>= 1)
#   rcx = hist        (nbins longs, output only)
#
# Sets hist[0..nbins-1] = 0, then for each element v in data: hist[v] += 1.
#
# Register plan (all caller-saved, no push/pop prologue needed):
#   rdi: data trip counter (n, counts down)
#   rsi: cursor into data (advanced by 8 bytes per element)
#   rcx: base of hist, used with scale-8 indexed addressing
#   rdx: zero-loop chunk counter; later scratch (second unrolled load)
#   rax: loaded data value / index into hist
#   r8 : zero-fill cursor into hist
#   ymm0/xmm0: zero register (AVX2 used, so vzeroupper before ret)

    .text
    .globl histogram
    .align 16
histogram:
    # ------------------------------------------------------------------
    # Phase 1: zero hist (nbins * 8 bytes)
    # ------------------------------------------------------------------
    vpxor   xmm0, xmm0, xmm0        # ymm0 = 0 (vpxor xmm clears full ymm)

    mov     r8, rcx                 # r8 = byte cursor into hist
    mov     rax, rdx                # save nbins
    and     rax, 3                  # rax = nbins % 4  (tail in longs)
    shr     rdx, 2                  # rdx = nbins / 4  (32-byte chunks)

    test    rdx, rdx
    jz      .Lzero_tail
.Lzero_loop:
    vmovdqu [r8], ymm0              # 4 longs of zeros (unaligned store)
    add     r8, 32
    dec     rdx
    jnz     .Lzero_loop
.Lzero_tail:
    test    rax, 2
    jz      .Lzero_tail1
    vmovdqu [r8], xmm0              # 2 longs of zeros
    add     r8, 16
.Lzero_tail1:
    test    rax, 1
    jz      .Lzero_done
    mov     qword ptr [r8], 0       # last long
.Lzero_done:

    # ------------------------------------------------------------------
    # Phase 2: counting loop.
    # Inherently scalar: hist[data[i]] += 1 is a dependent read-modify-write
    # per loaded value; SSE/AVX offers no qword scatter/increment primitive
    # without AVX-512, so we unroll by 2 in scalar code instead.
    # ------------------------------------------------------------------
    # rdi = n (>= 1), rsi = data, rcx = hist; rdx free again.

    test    rdi, 1
    jz      .Lcount_main            # n even -> straight to unrolled loop
    mov     rax, [rsi]              # peel one iteration when n is odd
    add     qword ptr [rcx + rax*8], 1
    add     rsi, 8
    dec     rdi                     # rdi now even (may be 0)
.Lcount_main:
    cmp     rdi, 2
    jb      .Lcount_done            # rdi == 0 (even), nothing left
.Lcount_loop:
    mov     rax, [rsi]              # data[i]
    mov     rdx, [rsi+8]            # data[i+1]
    add     qword ptr [rcx + rax*8], 1
    add     qword ptr [rcx + rdx*8], 1
    add     rsi, 16
    sub     rdi, 2
    jnz     .Lcount_loop
.Lcount_done:
    vzeroupper                      # AVX2 was used; clear upper halves
    ret
