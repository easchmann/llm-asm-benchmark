# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n        (>= 1)
#   rsi = data     (n elements, values in [0, nbins-1])
#   rdx = nbins    (>= 1)
#   rcx = hist     (nbins elements, output only, contents undefined)
#
# Uses AVX2 (256-bit) for zero-filling the histogram, scalar increments
# for the counting pass. No calls, no external memory assumed.

    .text
    .globl histogram

histogram:
    # ---- register setup -------------------------------------------------
    # r11 = hist base (saved, since r8 will be used as a moving pointer)
    # r10 = n (element count for the counting pass)
    mov     r11, rcx               # r11 = hist base
    mov     r10, rdi               # r10 = n
    mov     rax, rdx               # rax = nbins (loop counter for zeroing)
    mov     r8,  r11               # r8  = hist write pointer

    # ---- zero the histogram using AVX2 ----------------------------------
    vpxor   xmm0, xmm0, xmm0       # zero 256-bit register (full ymm0)

.Lzero_loop:
    cmp     rax, 4
    jb .Lzero_tail
    vmovdqu [r8], ymm0             # store 4 longs (32 bytes, unaligned ok)
    add     r8, 32
    sub     rax, 4
    jmp .Lzero_loop

.Lzero_tail:
    test    rax, rax
    jz .Lcount_start
    mov     qword ptr [r8], 0      # scalar zero for remaining 0-3 elements
    add     r8, 8
    dec     rax
    jnz .Lzero_tail

    # ---- counting pass ---------------------------------------------------
.Lcount_start:
    mov     r8, r11                # restore hist base pointer
    mov     rsi, rsi               # (data pointer already in rsi)
    mov     rax, r10               # hmm: use dedicated counter instead

.Lcount_loop:
    test    r10, r10
    jz .Ldone
    mov     rax, [rsi]             # rax = data[i]  (0 <= rax < nbins)
    inc     qword ptr [r8 + rax*8] # hist[data[i]]++
    add     rsi, 8
    dec     r10
    jnz .Lcount_loop

.Ldone:
    vzeroupper                     # clear upper ymm bits before returning
    ret

    .size histogram, .-histogram
