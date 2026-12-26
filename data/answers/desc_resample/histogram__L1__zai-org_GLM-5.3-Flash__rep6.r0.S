# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 arguments:
#   rdi = n        (at least 1)
#   rsi = data     (n elements)
#   rdx = nbins    (at least 1)
#   rcx = hist     (nbins elements, output only)
#
# Semantics:
#   zero all nbins entries of hist, then
#   for i in [0, n):  hist[data[i]] += 1
#
# Every value in data is guaranteed to be in [0, nbins-1].

        .text
        .globl  histogram
        .type   histogram, @function

histogram:
        /* Keep the original arguments in scratch registers.
           rax, r8-r11, rcx, rdi are all caller-saved (or rep stosq
           style clobbered), so no stack frame is needed for a leaf. */
        mov     %rdi, %r9              /* r9  = n                   */
        mov     %rsi, %r10             /* r10 = data pointer        */
        mov     %rcx, %r11             /* r11 = hist pointer        */
        mov     %rdx, %rax             /* rax = remaining element count */
        mov     %r11, %rdi             /* rdi = running hist pointer    */

        /* ---- Zero hist (nbins * 8 bytes) with AVX stores ---- */
        vpxor   %ymm0, %ymm0, %ymm0    /* ymm0 = 0                  */

.Lzero32:
        cmp     $4, %rax               /* 4 elements = 32 bytes     */
        jb      .Lzero2
        vmovdqu %ymm0, (%rdi)
        add     $32, %rdi
        sub     $4, %rax
        jmp     .Lzero32

.Lzero2:
        cmp     $2, %rax               /* 2 elements = 16 bytes     */
        jb      .Lzero1
        vmovdqu %xmm0, (%rdi)
        add     $16, %rdi
        sub     $2, %rax

.Lzero1:
        test    %rax, %rax             /* 1 element = 8 bytes       */
        je      .Lzeroed
        vmovq   %xmm0, (%rdi)

.Lzeroed:
        /* ---- Counting loop over n elements of data ---- */
        test    %r9, %r9
        je      .Ldone
        mov     %r9, %rcx              /* rcx = elements remaining  */

        /* Process two elements per iteration while possible. */
.Lcount:
        cmp     $1, %rcx
        je      .Llast
        mov     (%r10), %rax
        incq    (%r11,%rax,8)
        mov     8(%r10), %rax
        incq    (%r11,%rax,8)
        add     $16, %r10
        sub     $2, %rcx
        jne     .Lcount
        jmp     .Ldone

.Llast:
        mov     (%r10), %rax
        incq    (%r11,%rax,8)

.Ldone:
        vzeroupper
        ret

.Lsize:
        .size   histogram, .Lsize - histogram

        .section .note.GNU-stack,"",@progbits
