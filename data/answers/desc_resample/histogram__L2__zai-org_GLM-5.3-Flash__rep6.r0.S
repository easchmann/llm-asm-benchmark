# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n=%rdi, data=%rsi, nbins=%rdx, hist=%rcx
#
# Strategy:
#   1. Zero the nbins-long output array (vectorized with AVX, falling
#      back to 128-bit, 64-bit and byte stores for the tails).
#   2. Walk over the data array and increment hist[data[i]].

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        # ---- Zero hist (nbins * 8 bytes) -------------------------------
        vpxor   %ymm0, %ymm0, %ymm0         # ymm0 = 0

        mov     %rdx, %r9                   # nbins
        shl     $3, %r9                     # nbins * 8 bytes
        mov     %rcx, %r11                  # pointer into hist

.Lzero32:
        cmp     $32, %r9
        jb      .Lzero16
        vmovdqu %ymm0, (%r11)
        add     $32, %r11
        sub     $32, %r9
        jmp     .Lzero32

.Lzero16:
        cmp     $16, %r9
        jb      .Lzero8
        vmovdqu %xmm0, (%r11)
        add     $16, %r11
        sub     $16, %r9
        jmp     .Lzero16

.Lzero8:
        cmp     $8, %r9
        jb      .Lzerotail
        movq    $0, (%r11)
        add     $8, %r11
        sub     $8, %r9
        jmp     .Lzero8

.Lzerotail:
        test    %r9, %r9
        je      .Lcount_prep
        xorl    %eax, %eax
.Lzerotail_loop:
        movb    %al, (%r11)
        inc     %r11
        dec     %r9
        jne     .Lzerotail_loop

        # ---- Counting pass ---------------------------------------------
.Lcount_prep:
        xorl    %r8d, %r8d                  # i = 0
        test    %rdi, %rdi
        je      .Ldone                      # n == 0 (n>=1 per spec, but safe)

.Lcount_loop:
        movq    (%rsi,%r8,8), %rax          # rax = data[i], 0 <= rax < nbins
        incq    (%rcx,%rax,8)               # hist[data[i]]++
        inc     %r8
        cmp     %r8, %rdi
        jne     .Lcount_loop

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
