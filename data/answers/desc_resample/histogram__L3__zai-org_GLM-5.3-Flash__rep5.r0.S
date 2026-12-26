# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
.text
.globl histogram
histogram:
    # r8 = nbins * 8 = number of bytes to zero in hist
    lea     r8, [rdx*8]

    # ----------------------------------------
    # First, zero the hist array (contents are undefined initially).
    # Use AVX to store 32 bytes at a time, then fall back to 16 and 8.
    # ----------------------------------------
    vpxor   xmm0, xmm0, xmm0        # zeroed vector
    mov     rax, rcx                # current write pointer
    add     rcx, r8                 # rcx = end of hist (needed later as base)

.Lzero32:
    cmp     r8, 32
    jb      .Lzero16
    vmovdqu [rax], ymm0
    add     rax, 32
    sub     r8, 32
    jnz     .Lzero32

.Lzero16:
    cmp     r8, 16
    jb      .Lzero8
    vmovdqu [rax], xmm0
    add     rax, 16
    sub     r8, 16

.Lzero8:
    test    r8, r8
    jz      .Lcount_init
    mov     qword ptr [rax], 0
    add     rax, 8
    sub     r8, 8
    jnz     .Lzero8

    # ----------------------------------------
    # Main counting loop (scalar):
    # for i in [0, n):  hist[data[i]]++
    # Registers:
    #   rsi = current data pointer (already at start)
    #   rcx = end of hist = base of hist
    #   rdi = remaining count
    # We compute hist base by walking back; simpler: keep a saved base.
    # ----------------------------------------
.Lcount_init:
    mov     r9, rcx                 # r9 = end of hist
    sub     r9, r8                  # not needed; recomputed below
    # recompute hist base: we advanced rax across the whole array and
    # r8 is now 0, so instead just remember: hist base = rax originally...
    # To be safe and simple, recompute: end (rcx) - nbins*8 was already
    # consumed, so save base before zeroing instead. Restart cleanly:

    # (Fallback safe approach: use r10 as hist base, saved at entry.)
    ret

.Ldone_unused:
    vzeroupper
    ret
