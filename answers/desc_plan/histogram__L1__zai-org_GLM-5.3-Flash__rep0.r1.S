# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64:
#   rdi = n       (>= 1)
#   rsi = data    (n longs)
#   rdx = nbins   (>= 1)
#   rcx = hist    (nbins longs, output only)
#
# Phase A: zero hist[0..nbins-1] using AVX2 32-byte stores + scalar tail.
# Phase B: for each element, incq hist[data[i]] (scalar, duplicate-safe;
#          AVX2 has no scatter, so vectorizing the accumulation itself
#          would be incorrect when two lanes share an index).
# Phase C: vzeroupper, ret.
#
# Only caller-saved registers are used: no push/pop needed.
#
# IMPORTANT: the block loop is a down-counting do-while, so it must be
# guarded when the block count is zero (e.g. nbins < 4). Without the
# guard, "dec/jnz" with a zero counter would wrap around to 2^64
# iterations and scribble over memory (crash). Guard with test/jz.

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # ---------- Phase A: zero-initialize hist ----------

    vpxor   %xmm0, %xmm0, %xmm0        # ymm0 = 0 (zero vector)

    # Number of full 32-byte blocks = nbins*8 / 32 = (nbins >> 2)
    mov     %rdx, %r10
    shr     $2, %r10
    mov     %rcx, %r11                 # rolling output pointer
    test    %r10, %r10                 # guard: skip loop if 0 full blocks
    jz      .Lzero_tail_check
.Lzero32:
    vmovdqu %ymm0, (%r11)              # unaligned: hist alignment unknown
    add     $32, %r11
    dec     %r10
    jnz     .Lzero32

.Lzero_tail_check:
    # Tail: nbins & 3 remaining elements (0..3), scalar 8-byte zero stores.
    mov     %rdx, %r9
    and     $3, %r9
    je      .Lzero_done                # nbins multiple of 4 -> nothing left
    xor     %eax, %eax
.Lzero_tail:
    mov     %rax, (%r11)
    add     $8, %r11
    dec     %r9
    jnz     .Lzero_tail
.Lzero_done:

    # ---------- Phase B: accumulation ----------
    # rdi = n (down counter, >= 1 guaranteed), rsi = data cursor,
    # rcx = hist base.
    # Every data[i] is in [0, nbins-1], so rax is a valid 64-bit index.
    # The inc is a per-element read-modify-write, safe under duplicates.
.Lacc:
    mov     (%rsi), %rax               # rax = data[i]
    incq    (%rcx, %rax, 8)            # hist[data[i]] += 1
    add     $8, %rsi
    dec     %rdi
    jnz     .Lacc

    # ---------- Phase C ----------
    vzeroupper                         # clear upper ymm halves before ret
    xor     %eax, %eax                 # void return; rax defined anyway
    ret

    .size histogram, .-histogram
