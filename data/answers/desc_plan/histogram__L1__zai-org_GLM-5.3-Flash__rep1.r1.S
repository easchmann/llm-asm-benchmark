# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 (GNU assembler, AT&T syntax):
#   %rdi = n           (>= 1)
#   %rsi = data        (n longs)
#   %rdx = nbins       (>= 1)
#   %rcx = hist        (nbins longs, output only)
#
# Sets hist[0..nbins-1] = 0, then for each element v in data: hist[v] += 1.
#
# Register plan (all caller-saved, no push/pop prologue needed):
#   %rdi: data trip counter (n, counts down)
#   %rsi: cursor into data (advanced by 8 bytes per element)
#   %rcx: base of hist, used with scale-8 indexed addressing
#   %rdx: zero-loop chunk counter; later scratch (second unrolled load)
#   %rax: loaded data value / index into hist
#   %r8 : zero-fill cursor into hist
#   %ymm0/%xmm0: zero register (AVX2 used, so vzeroupper before ret)

    .text
    .globl  histogram
    .type   histogram, @function
    .align  16
histogram:
    # ------------------------------------------------------------------
    # Phase 1: zero hist (nbins * 8 bytes)
    # ------------------------------------------------------------------
    vpxor   %ymm0, %ymm0, %ymm0    # clear full ymm0 (VEX-128-less form zeroes all)

    mov     %rcx, %r8              # %r8 = byte cursor into hist
    mov     %rdx, %rax             # %rax = nbins
    and     $3, %rax               # %rax = nbins % 4   (tail, in longs)
    shr     $2, %rdx               # %rdx = nbins / 4   (32-byte chunks)

    test    %rdx, %rdx
    jz      .Lzero_tail
.Lzero_loop:
    vmovdqu %ymm0, (%r8)           # 4 longs of zeros (unaligned store)
    add     $32, %r8
    dec     %rdx
    jnz     .Lzero_loop
.Lzero_tail:
    test    $2, %rax               # nbins % 4 >= 2 ?
    jz      .Lzero_tail1
    vmovdqu %xmm0, (%r8)           # 2 longs of zeros
    add     $16, %r8
.Lzero_tail1:
    test    $1, %rax               # odd remainder ?
    jz      .Lzero_done
    movq    $0, (%r8)              # last long
.Lzero_done:

    # ------------------------------------------------------------------
    # Phase 2: counting loop.
    # Inherently scalar: hist[data[i]] += 1 is a dependent read-modify-write
    # per loaded value; SSE/AVX offer no qword scatter/increment primitive
    # without AVX-512, so we unroll by 2 in scalar code instead.
    # ------------------------------------------------------------------
    # %rdi = n (>= 1), %rsi = data, %rcx = hist; %rdx free again.

    test    $1, %rdi
    jz      .Lcount_main           # n even -> straight to unrolled loop
    movq    (%rsi), %rax           # peel one iteration when n is odd
    addq    $1, (%rcx,%rax,8)
    add     $8, %rsi
    dec     %rdi                   # %rdi now even (may be 0)
.Lcount_main:
    cmp     $2, %rdi
    jb      .Lcount_done           # %rdi == 0 (even), nothing left
.Lcount_loop:
    movq    (%rsi), %rax           # data[i]
    movq    8(%rsi), %rdx          # data[i+1]
    addq    $1, (%rcx,%rax,8)      # full 64-bit increment of hist[data[i]]
    addq    $1, (%rcx,%rdx,8)
    add     $16, %rsi
    sub     $2, %rdi
    jnz     .Lcount_loop
.Lcount_done:

    vzeroupper                     # AVX2 was used; clear upper YMM halves
    ret

    .size   histogram, .-histogram
